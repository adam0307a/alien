# Copies the mod into the folder of the launcher. Started by KUR.bat.
# Runs in Windows PowerShell 5.1; keep the byte order mark, or the Turkish letters break.
# Files that are already there are replaced, others stay. The only thing it deletes: the sounds
# an older version of the mod had in its package, once the same ones are in their new place.
param(
    [string]$Target = '',   # the launcher's folder; empty = the one used last
    [switch]$Yes            # do not ask
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Test-Launcher([string]$dir) {
    if (-not $dir) { return $false }
    foreach ($exe in 'vodka-continued.exe', 'vodka-continued-launcher.exe') {
        if (Test-Path -LiteralPath (Join-Path $dir $exe) -PathType Leaf) { return $true }
    }
    return $false
}

# The launcher writes down where it was started from last.
function Find-Launcher {
    try {
        $file = Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json'
        $exe = (Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json).paths.larpExe
        $dir = Split-Path -Parent $exe
        if (Test-Launcher $dir) { return $dir }
    } catch { }
    return ''
}

function Select-Launcher {
    Add-Type -AssemblyName System.Windows.Forms
    $box = New-Object System.Windows.Forms.FolderBrowserDialog
    $box.Description = 'İçinde vodka-continued-launcher.exe olan klasörü seç'
    $box.ShowNewFolderButton = $false
    if ($box.ShowDialog() -eq 'OK') { return $box.SelectedPath }
    return ''
}

# With frame_gen_compat = auto VISE hides everything mods draw as soon as it finds the files for
# frame generation, unless certain other mods are there: the wheel would open and nobody would see it.
# Returns 'set', 'fine', or 'safe' when the user has chosen that themselves.
function Set-Drawing([string]$file) {
    $text = [IO.File]::ReadAllText($file)
    $found = [regex]::Match($text, '(?mi)^[ \t]*frame_gen_compat[ \t]*=[ \t]*([^\s#;]*)')
    if ($found.Success) {
        $value = $found.Groups[1].Value.ToLowerInvariant()
        if ($value -eq 'off') { return 'fine' }
        if ($value -eq 'safe') { return 'safe' }
        $text = $text.Remove($found.Index, $found.Length).Insert($found.Index, 'frame_gen_compat = off')
    } else {
        $head = [regex]::Match($text, '(?mi)^[ \t]*\[vise\][^\n]*\n')
        $eol = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
        if ($head.Success) { $text = $text.Insert($head.Index + $head.Length, "frame_gen_compat = off$eol") }
        else { $text = "[vise]${eol}frame_gen_compat = off$eol$text" }
    }
    [IO.File]::WriteAllText($file, $text, (New-Object Text.UTF8Encoding $false))
    return 'set'
}

function Get-Running([string]$dir) {
    $start = $dir.TrimEnd('\') + '\'
    @(Get-Process | Where-Object {
        $_.ProcessName -like 'game_scarlett*' -or
        ($_.Path -and $_.Path.StartsWith($start, [StringComparison]::OrdinalIgnoreCase))
    })
}

try {
    Write-Host ''
    Write-Host '  Astrolabe: uzaylı modu kurulumu' -ForegroundColor Green
    Write-Host ''

    $package = Join-Path $root 'packages\astrolabe'
    $stream = Join-Path $root 'stream'
    $sounds = Join-Path $root 'scripts\astrolabe_sounds'
    if (-not (Test-Path -LiteralPath (Join-Path $package 'vise.mod.json')) -or
        -not (Test-Path -LiteralPath $stream) -or -not (Test-Path -LiteralPath $sounds)) {
        throw 'Mod dosyaları bulunamadı. KUR.bat; packages, scripts ve stream klasörlerinin yanında durmalı.'
    }

    if ($Target) {
        if (-not (Test-Launcher $Target)) { throw "Bu klasörde launcher yok: $Target" }
    } else {
        $Target = Find-Launcher
        if ($Target -and -not $Yes) {
            Write-Host "  Kurulacak yer: $Target"
            $answer = Read-Host '  Doğruysa Enter, başka klasör seçmek için B yaz'
            if ($answer.Trim() -eq 'b') { $Target = '' }
        }
        if (-not $Target) {
            if ($Yes) { throw 'Launcher klasörü bulunamadı.' }
            Write-Host '  Açılan pencerede launcher klasörünü seç.'
            $Target = Select-Launcher
            if (-not $Target) { throw 'Klasör seçilmedi, hiçbir şey değişmedi.' }
            if (-not (Test-Launcher $Target)) { throw "Bu klasörde launcher yok: $Target" }
        }
    }
    $Target = (Resolve-Path -LiteralPath $Target).ProviderPath

    while ($running = Get-Running $Target) {
        $names = ($running | Select-Object -ExpandProperty ProcessName -Unique) -join ', '
        if ($Yes) { throw "Önce oyunu ve launcher'ı kapat (açık olan: $names)." }
        Write-Host "  Oyun ya da launcher açık: $names" -ForegroundColor Yellow
        $answer = Read-Host '  Kapatıp Enter''a bas, vazgeçmek için V yaz'
        if ($answer.Trim() -eq 'v') { throw 'Vazgeçildi, hiçbir şey değişmedi.' }
    }

    # Every file with its place, so that a missing folder cannot shift anything one level up.
    $jobs = foreach ($pair in @(@($package, 'packages\astrolabe'), @($stream, 'mods\stream'), @($sounds, 'scripts\astrolabe_sounds'))) {
        $from = (Resolve-Path -LiteralPath $pair[0]).ProviderPath
        foreach ($file in Get-ChildItem -LiteralPath $from -Recurse -File -Force) {
            [pscustomobject]@{
                From = $file.FullName
                To   = Join-Path (Join-Path $Target $pair[1]) $file.FullName.Substring($from.Length + 1)
            }
        }
    }

    Write-Host "  Kopyalanıyor: $($jobs.Count) dosya..."
    foreach ($job in $jobs) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($job.To))
        [IO.File]::Copy($job.From, $job.To, $true)
    }

    Write-Host '  Kontrol ediliyor...'
    # .NET directly: Get-FileHash takes minutes for this many files while the computer is busy.
    $sha = [Security.Cryptography.SHA256]::Create()
    $bad = @(foreach ($job in $jobs) {
        $a = [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($job.From)))
        $b = [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($job.To)))
        if ($a -ne $b) { $job }
    })
    if ($bad.Count) { throw "$($bad.Count) dosya doğru kopyalanmadı, ilki: $($bad[0].To)" }

    $newSounds = Join-Path $Target 'scripts\astrolabe_sounds'
    $oldSounds = Join-Path $Target 'packages\astrolabe\assets\sounds'
    if (Test-Path -LiteralPath $oldSounds) {
        foreach ($job in $jobs) {
            if (-not $job.To.StartsWith($newSounds + '\')) { continue }
            $old = $oldSounds + $job.To.Substring($newSounds.Length)
            if ([IO.File]::Exists($old)) { [IO.File]::Delete($old) }
        }
        $folders = @(Get-ChildItem -LiteralPath $oldSounds -Recurse -Directory | Select-Object -ExpandProperty FullName) +
            $oldSounds + (Split-Path -Parent $oldSounds)
        foreach ($folder in $folders | Sort-Object Length -Descending) {
            if (-not [IO.Directory]::GetFileSystemEntries($folder).Count) { [IO.Directory]::Delete($folder) }
        }
    }

    # VISE does not load a package that is bigger than this, and says so only in vise.log.
    $size = Get-ChildItem -LiteralPath (Join-Path $Target 'packages\astrolabe') -Recurse -File -Force | Measure-Object Length -Sum
    if ($size.Count -gt 256 -or $size.Sum -gt 32MB) {
        throw "packages\astrolabe klasöründe fazladan dosyalar var ($($size.Count) dosya), VISE bu yüzden modu açmaz. O klasörü silip yeniden dene."
    }

    Write-Host ''
    Write-Host "  TAMAM: mod kuruldu, $($jobs.Count) dosyanın hepsi doğru." -ForegroundColor Green

    $missing = @('vise_core.dll', 'xinput1_4.dll', 'plugins\vise-luau.asi' | Where-Object {
        -not (Test-Path -LiteralPath (Join-Path $Target $_))
    })
    if ($missing.Count) {
        Write-Host ''
        Write-Host '  DİKKAT: Bu klasörde VISE yok ya da eksik. Mod, VISE olmadan çalışmaz.' -ForegroundColor Yellow
        Write-Host "  Eksik: $($missing -join ', ')" -ForegroundColor Yellow
        Write-Host '  Launcher''da "Settings > Game > Quit Game in the pause menu" ayarı VISE''ı indirir,'
        Write-Host '  ya da buradan kur: https://github.com/letilav0/VISE'
        Write-Host '  VISE''ı kurduktan sonra bu dosyayı bir kez daha çalıştır, VISE''ın ayarını da yapsın.'
    } else {
        $ini = Join-Path $Target 'vise.ini'
        $drawing = if (Test-Path -LiteralPath $ini) { Set-Drawing $ini } else { [IO.File]::WriteAllText($ini, "[vise]`r`nframe_gen_compat = off`r`n"); 'set' }
        if ($drawing -eq 'set') {
            Write-Host '  VISE ayarı yapıldı: frame_gen_compat = off. Çark bununla görünür, kare üretimi (frame generation) kapalı kalır.'
        } elseif ($drawing -eq 'safe') {
            Write-Host '  DİKKAT: vise.ini içinde frame_gen_compat = safe yazıyor. Bununla çark görünmez, off yapman gerekir.' -ForegroundColor Yellow
        }
        Write-Host '  Launcher''ı aç, Mods > VISE > Packages altında "Astrolabe: Ten Aliens" açık olsun.'
    }
    Write-Host ''
    exit 0
} catch {
    Write-Host ''
    Write-Host "  KURULMADI: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host ''
    exit 1
}
