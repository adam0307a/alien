# Astrolabe

A mod for the single player of GTA 6 on PC (VISE 0.9.10): an old alien device that turns the player into one of ten aliens.

**State: stage 1 of 13.** The wheel and the settings are there; none of the ten can be chosen yet.

| Key | What it does |
| --- | --- |
| T | open and close the wheel; as an alien, held for 0.6 s: human again |
| Left / Right, Enter | choose an alien, become it |
| Y | settings, while the wheel is open or as an alien |

As a human the mod listens to no key but T. Every key can be changed in the settings.

## Where things are

- `packages/astrolabe` – the mod: `scripts/main.luau`, one file for each alien in `scripts/lib/aliens`. `scripts/lib/roster.luau` says what such a file gives.
- `model` – makes and checks the model files. `stream` – the finished ones, for `mods/stream`.
- `tests` – a made-up game that the mod runs in.

## Checks

```
python tests/all.py                 every test, in parts side by side
python tests/break.py               breaks the code on purpose and sees whether the tests notice
python tests/screen.py <folder>     pictures of the wheel and the settings
python model/build.py <game>/vodka-win64/mods/stream/superman [names]
python model/check_files.py <game>/vodka-win64/mods/stream/superman
```

The model tools read two files of the superman mod as a pattern. They are not in this repository.
