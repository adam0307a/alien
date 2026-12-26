# Astrolabe

A mod for the single player of GTA 6 on PC (VISE 0.9.10): an old alien device that turns the player into one of ten aliens.

**State: stage 2 of 13.** The astrolabe hangs on the chest, the transformation is there, and KORZAN can be chosen. He walks, but has no powers and no sounds of his own yet. Stage 2 has passed the tests and has not been tried in the game.

| Key | What it does |
| --- | --- |
| T | open and close the wheel; as an alien, held for 0.6 s: human again |
| Left / Right, Enter | choose an alien, become it |
| Y | settings, while the wheel is open or as an alien |

As a human the mod listens to no key but T. Every key can be changed in the settings.

The first transformation takes 2.1 s and has a camera of its own, the later ones 0.9 s; the settings can have all long, all short or none. Back to human takes 0.8 s.

## Installing

With the game and the launcher closed: `packages/astrolabe` goes to `vodka-win64/packages`, the folders in `stream` go to `vodka-win64/mods/stream`. New files in `stream` are only seen after the game has been started again.

## Where things are

- `packages/astrolabe` – the mod: `scripts/main.luau`, one file for each alien in `scripts/lib/aliens`. `scripts/lib/roster.luau` says what such a file gives.
- The transformation: `lib/morph.luau` says when and where everything is, `lib/change.luau` does it in the game, with `device` (the astrolabe), `shell` (the plates), `film` (the camera) and `anim` (the clips).
- `model` – makes and checks the model files; `moves.py` makes the clips. `sounds/spec.py` makes the sounds (needs earshot and ffmpeg). `stream` – the finished models and clips, for `mods/stream`.
- `tests` – a made-up game that the mod runs in.

## Checks

```
python tests/all.py                 every test, in parts side by side
python tests/break.py [files]       breaks the code on purpose and sees whether the tests notice
python tests/screen.py <folder>     pictures of the wheel and the settings
nvim -l tests/pose.lua <folder> [scenes]       then: python model/preview.py <folder>/scenes.json <folder>
python model/moves.py               the clips, and what the tests know about them
python model/build.py <game>/vodka-win64/mods/stream/superman [names]
python model/check_files.py <game>/vodka-win64/mods/stream/superman
```

The model tools read two files of the superman mod as a pattern. They are not in this repository.
