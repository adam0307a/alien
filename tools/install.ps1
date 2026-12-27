# Copies the mod into the folder of the launcher. Started by install.bat.
# Runs in Windows PowerShell 5.1.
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
    $box.Description = 'Choose the folder with vodka-continued-launcher.exe in it'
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
    Write-Host '  Astrolabe: Ten Aliens' -ForegroundColor Green
    Write-Host ''

    $package = Join-Path $root 'packages\astrolabe'
    $stream = Join-Path $root 'stream'
    if (-not (Test-Path -LiteralPath $stream)) { $stream = Join-Path $root 'mods\stream' } # as in the download
    $sounds = Join-Path $root 'scripts\astrolabe_sounds'
    if (-not (Test-Path -LiteralPath (Join-Path $package 'vise.mod.json')) -or
        -not (Test-Path -LiteralPath $stream) -or -not (Test-Path -LiteralPath $sounds)) {
        throw 'The files of the mod are not here. Unpack the whole zip first, and start install.bat from there.'
    }

    if ($Target) {
        if (-not (Test-Launcher $Target)) { throw "There is no launcher in this folder: $Target" }
    } else {
        $Target = Find-Launcher
        if ($Target -and -not $Yes) {
            Write-Host "  It will be installed here: $Target"
            $answer = Read-Host '  Press Enter if that is right, or type O and Enter for another folder'
            if ($answer.Trim() -eq 'o') { $Target = '' }
        }
        if (-not $Target) {
            if ($Yes) { throw 'The folder of the launcher was not found.' }
            Write-Host '  Choose the folder of the launcher in the window that opens.'
            $Target = Select-Launcher
            if (-not $Target) { throw 'No folder was chosen. Nothing has changed.' }
            if (-not (Test-Launcher $Target)) { throw "There is no launcher in this folder: $Target" }
        }
    }
    $Target = (Resolve-Path -LiteralPath $Target).ProviderPath

    while ($running = Get-Running $Target) {
        $names = ($running | Select-Object -ExpandProperty ProcessName -Unique) -join ', '
        if ($Yes) { throw "Close the game and the launcher first (still open: $names)." }
        Write-Host "  The game or the launcher is open: $names" -ForegroundColor Yellow
        $answer = Read-Host '  Close it and press Enter, or type C and Enter to cancel'
        if ($answer.Trim() -eq 'c') { throw 'Cancelled. Nothing has changed.' }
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

    Write-Host "  Copying $($jobs.Count) files..."
    foreach ($job in $jobs) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($job.To))
        [IO.File]::Copy($job.From, $job.To, $true)
    }

    Write-Host '  Checking them...'
    # .NET directly: Get-FileHash takes minutes for this many files while the computer is busy.
    $sha = [Security.Cryptography.SHA256]::Create()
    $bad = @(foreach ($job in $jobs) {
        $a = [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($job.From)))
        $b = [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($job.To)))
        if ($a -ne $b) { $job }
    })
    if ($bad.Count) { throw "$($bad.Count) files were not copied right, the first one: $($bad[0].To)" }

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
        throw "There are files in packages\astrolabe that do not belong there ($($size.Count) files), and VISE will not load the mod because of them. Delete that folder and try again."
    }

    Write-Host ''
    Write-Host "  DONE: the mod is installed, all $($jobs.Count) files are right." -ForegroundColor Green

    $missing = @('vise_core.dll', 'xinput1_4.dll', 'plugins\vise-luau.asi' | Where-Object {
        -not (Test-Path -LiteralPath (Join-Path $Target $_))
    })
    if ($missing.Count) {
        Write-Host ''
        Write-Host '  NOTE: VISE is missing in this folder, or parts of it. The mod does not work without it.' -ForegroundColor Yellow
        Write-Host "  Missing: $($missing -join ', ')" -ForegroundColor Yellow
        Write-Host '  "Settings > Game > Quit Game in the pause menu" in the launcher downloads VISE,'
        Write-Host '  or get it here: https://github.com/letilav0/VISE'
        Write-Host '  Start this file once more after that, so that it can set VISE up as well.'
    } else {
        $ini = Join-Path $Target 'vise.ini'
        $drawing = if (Test-Path -LiteralPath $ini) { Set-Drawing $ini } else { [IO.File]::WriteAllText($ini, "[vise]`r`nframe_gen_compat = off`r`n"); 'set' }
        if ($drawing -eq 'set') {
            Write-Host '  VISE was set up: frame_gen_compat = off. The wheel is seen with it; frame generation stays off.'
        } elseif ($drawing -eq 'safe') {
            Write-Host '  NOTE: vise.ini says frame_gen_compat = safe. The wheel is not seen with that: change it to off.' -ForegroundColor Yellow
        }
        Write-Host '  Open the launcher and see that "Astrolabe: Ten Aliens" is on under Mods > VISE > Packages.'
    }
    Write-Host ''
    exit 0
} catch {
    Write-Host ''
    Write-Host "  NOT INSTALLED: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host ''
    exit 1
}
