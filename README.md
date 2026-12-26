# Astrolabe

A mod for the single player of GTA 6 on PC (VISE 0.9.10): an old alien device that turns the player into one of ten aliens.

**State: stage 7 of 13.** The astrolabe hangs on the chest, the transformation is there, and KORZAN, TOKMAR, JEODON, CAKIN and SISVEL can be chosen, with their powers and sounds. The transformation, KORZAN, TOKMAR and JEODON have run in the game; CAKIN and SISVEL have passed the tests and have not been tried in the game.

| Key | What it does |
| --- | --- |
| T | open and close the wheel; as an alien, held for 0.6 s: human again |
| Left / Right, Enter | choose an alien, become it |
| Y | settings, while the wheel is open or as an alien |
| Left mouse, right mouse, E, G, Space, Ctrl, Shift | the powers of the alien |

As a human the mod listens to no key but T. Every key can be changed in the settings.

The first transformation takes 2.1 s and has a camera of its own, the later ones 0.9 s; the settings can have all long, all short or none. Back to human takes 0.8 s.

## KORZAN

| Key | Power | |
| --- | --- | --- |
| Left mouse | Fireball | bursts on what it hits, 2.6 m round; three or four blow up a vehicle |
| Right mouse, held | Fire jet | 8 m ahead, for as long as it is held; he can walk with it |
| E | Ring of fire | spreads to 5 m, throws everybody out and burns for 3 s; again after 5 s |
| G | Ember rift | both fists into the ground: it opens 12 m ahead and throws up who stands there; again after 12 s |

Fire and explosions do not hurt him. In water deeper than his knees his fire goes out and no power works; it comes back three seconds after he has left it. With "Energy runs out" in the settings every power costs some of it, and the three rings at the lower right show how much is left.

## TOKMAR

2.9 m tall, with a shell on his back; he walks on his knuckles. The picture comes from a camera further back than the game's own.

| Key | Power | |
| --- | --- | --- |
| Left mouse | Punch | right and left by turns; throws a human about 10 m, a car about 6 m |
| Right mouse | Lift, throw | the nearest car ahead goes over his head and he walks with it; the second press throws it where he looks |
| E | Ground slam | the ground heaves up to 9 m round him; again after 5 s |
| G | Shell roll | a ball of some 16 m a second for 5 s, steered with W, A, S, D; it crushes who is in its way. G again ends it; again after 14 s |
| Space | Leap | six metres high, some 16 far with a key held; a hard landing shakes 5 m |

Four fifths of every blow are given back to him in the same frame: the game has no command for weaker bullets that is known to work. This counts for everything that hurts him, and a single blow that kills a human kills him too. A long fall ends on his feet.

## JEODON

2.3 m tall: grey stone, split open over the chest, the back and the right arm, with crystal inside. The arm ends in a blade.

| Key | Power | |
| --- | --- | --- |
| Left mouse, with the sword | Splinters | twelve fly in an arc and come down where he looks, up to 45 m away; somebody nearer than 3 m is cut instead |
| Left mouse, with the axe | Axe | a blow into the ground ahead of him, 2.4 m round, with crystals shooting up |
| Right mouse, held | Shield | seven panes ahead of him; no bullet hurts him, and those that come from the front fly back to who fired them |
| E | Crystal wall | four metres wide, 12 s; nobody and no vehicle comes through it but him, and no bullet; again after 8 s |
| G | Crystal ring | three circles of crystals shoot up, as far as 5 m, and throw everybody out; again after 12 s |
| Ctrl | Sword or axe | the arm breaks up and grows into the other one |

The game does not say where a bullet is. `lib/guns.luau` asks who is firing and who has hurt the player, and it is not known yet whether the game answers: `vise.log` says what came of it (lines with "fires", "covered" or "nobody is to blame").

## CAKIN

2 m tall and as lean as a greyhound, on two curved blades, with a red fin from the head down to the waist.

| Key | Power | |
| --- | --- | --- |
| Shift, with W, A, S, D | Run | 60 metres a second, over water too, over a car, and off a roof; lines of light stay behind him. A wall ahead is a crash |
| Left mouse | Strike | whoever he passes, up to 1.7 m beside him, the harder the faster he is; standing, he is with somebody 5.5 m away at once. A car flies |
| Right mouse, held | Slow time | the world goes at 22 %, he goes on as ever |
| E | Dash | ten metres in a moment, where the keys say or where he looks, in the air too |
| G | Whirlwind | he runs round whoever is ahead, up to 14 m away, until the air there turns: people and cars go up with it and are flung away; again after 12 s |

No bullet hurts him while he is faster than 15 metres a second. While he runs the picture comes from a camera of the mod's own.

It is not known whether the loader's time follows the world's when that is slowed. He goes by the clock then, and `vise.log` says once what came of it ("slow time: a frame says ...").

## SISVEL

2.4 m tall, no legs: layers of cloth that float like a jellyfish, two hands joined to nothing, and three slits of light in the dark of the hood.

| Key | Power | |
| --- | --- | --- |
| W, A, S, D | Float | 8 metres a second, over water too. He has no weight: he stays as high as he is left |
| Space / Ctrl, held | Up, down | 6 metres a second, up to 120 m over the ground |
| Shift, held | Through walls | walls and ceilings up to 40 m thick; let go inside, he comes out on the nearer side. Where there is no other side he stays outside |
| E | Unseen | only a pale line of him is left and nobody looks for him; E again, a scream or somebody else's body end it |
| Left mouse | Scream | everybody within 14 m runs; those before him, up to 5 m away, fall |
| G | Take over | into somebody up to 14 m away, for 15 s. The keys walk them, Shift runs, the left mouse button has them go for somebody else, G lets them go; again after 22 s |

Bullets go through him. Human again in a wall or in the air, the player stands on the ground.

Three things only the game can tell, and `vise.log` says what came of them: whether it fades what the mod puts into the world ("fading: asked for ..."; if not, he goes piece by piece), whether somebody who is taken over walks where they are sent ("the one he has taken over went ..."; if not, they are driven on from behind), and how far those who heard the scream ran.

## Installing

The game's folder is the one with the launcher and VISE in it. With the game and the launcher closed: `packages/astrolabe` goes to its `packages`, the folders in `stream` go to its `mods/stream`. New files in `stream` are only seen after the game has been started again.

## Where things are

- `packages/astrolabe` – the mod: `scripts/main.luau`, one file for each alien in `scripts/lib/aliens`. `scripts/lib/roster.luau` says what such a file gives.
- The transformation: `lib/morph.luau` says when and where everything is, `lib/change.luau` does it in the game, with `device` (the astrolabe), `shell` (the plates), `film` (the camera) and `anim` (the clips).
- The powers: `lib/aliens/korzan_powers.luau` is the pattern for the others. What they share: `aim` (where the player looks), `around` (who is there), `harm` (what is done to them), `props` (a stock of objects), `sparks` (flames in flight), `powers` (waiting, energy, and the display of both), `growth` (what shoots up out of the ground), `barrier` (a wall people and vehicles do not come through), `guns` (bullets that are stopped), `mover` with `run` and `leap` (the player carried over the ground and through the air), `sprint` (both at sixty metres a second), `whirl` (air that turns), `tough` (blows that hurt less), `drift` (floating, and through walls), `people` (what others are told to do), `ride` (somebody else's body).
- `lib/giant.luau` makes a human's bones into those of a broad one with arms down to the ground, `lib/racer.luau` into those of a runner on two blades; `lib/costume.luau` uses them for an alien that gives a shape instead of a size. `lib/veil.luau` is the body of one who has no bones at all.
- `model` – makes and checks the model files; `moves.py` makes the clips. `sounds/spec.py` makes the sounds (needs earshot and ffmpeg). `stream` – the finished models and clips, for `mods/stream`.
- `tests` – a made-up game that the mod runs in.

## Checks

```
python tests/all.py                 every test, in parts side by side
python tests/break.py [files]       breaks the code on purpose and sees whether the tests notice
python tests/screen.py <folder>     pictures of the wheel and the settings
nvim -l tests/pose.lua <folder> [scenes]       then: python model/preview.py <folder>/scenes.json <folder>
python model/moves.py               the clips, and what the tests know about them
python model/build.py <superman mod>/mods/stream/superman [names]
python model/check_files.py <superman mod>/mods/stream/superman
```

The model tools read two files of the superman mod as a pattern. They are not in this repository.
