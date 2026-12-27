# Astrolabe

A mod for the single player of GTA 6 on PC (VISE 0.9.10): an old alien device that turns the player into one of ten aliens.

![The ten aliens](docs/aliens.jpg)

*The pictures on this page are drawn from the models of the mod; they are not taken in the game.*

**State: stage 12 of 13.** All ten aliens can be chosen, with their powers and sounds; what is left is the final polish.

| Key | What it does |
| --- | --- |
| T | open and close the wheel; as an alien, held for 0.6 s: human again |
| Left / Right, Enter | choose an alien, become it |
| Y | settings, while the wheel is open or as an alien |
| Left mouse, right mouse, E, G, Space, Ctrl, Shift | the powers of the alien |

![The wheel](docs/wheel.jpg)

As a human the mod listens to no key but T. Every key can be changed in the settings.

The first transformation takes 2.1 s and has a camera of its own, the later ones 0.9 s; the settings can have all long, all short or none. Back to human takes 0.8 s.

![From human to TOKMAR](docs/transformation.jpg)

## KORZAN

![KORZAN](docs/korzan.jpg)

| Key | Power | |
| --- | --- | --- |
| Left mouse | Fireball | bursts on what it hits, 2.6 m round; three or four blow up a vehicle |
| Right mouse, held | Fire jet | 8 m ahead, for as long as it is held; he can walk with it |
| E | Ring of fire | spreads to 5 m, throws everybody out and burns for 3 s; again after 5 s |
| G | Ember rift | both fists into the ground: it opens 12 m ahead and throws up who stands there; again after 12 s |

Fire and explosions do not hurt him. In water deeper than his knees his fire goes out and no power works; it comes back three seconds after he has left it. With "Energy runs out" in the settings every power costs some of it, and the three rings at the lower right show how much is left.

## TOKMAR

![TOKMAR](docs/tokmar.jpg)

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

![JEODON](docs/jeodon.jpg)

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

![CAKIN](docs/cakin.jpg)

2 m tall and as lean as a greyhound, on two curved blades, with a red fin from the head down to the waist.

| Key | Power | |
| --- | --- | --- |
| Shift, with W, A, S, D | Run | 60 metres a second, over a car, and off a roof; lines of light stay behind him. A wall ahead is a crash |
| Left mouse | Strike | whoever he passes, up to 1.7 m beside him, the harder the faster he is; standing, he is with somebody 5.5 m away at once. A car flies |
| Right mouse, held | Slow time | the world goes at 22 %, he goes on as ever |
| E | Dash | ten metres in a moment, where the keys say or where he looks, in the air too |
| G | Whirlwind | he runs round whoever is ahead, up to 14 m away, until the air there turns: people and cars go up with it and are flung away; again after 12 s |

No bullet hurts him while he is faster than 15 metres a second. While he runs the picture comes from a camera of the mod's own.

He goes over water, with Shift or without (9 metres a second then), and gets up onto it out of a swim as soon as a key says where to. When he stands still he goes under.

It is not known whether the loader's time follows the world's when that is slowed. He goes by the clock then, and `vise.log` says once what came of it ("slow time: a frame says ...").

## SISVEL

![SISVEL](docs/sisvel.jpg)

2.4 m tall, no legs: layers of cloth that float like a jellyfish, two hands joined to nothing, and three slits of light in the dark of the hood.

| Key | Power | |
| --- | --- | --- |
| W, A, S, D | Float | 8 metres a second, over water too. He has no weight: he stays as high as he is left |
| Space / Ctrl, held | Up, down | 6 metres a second, up to 120 m over the ground |
| Shift, held | Through walls | walls and ceilings up to 40 m thick; let go inside, he comes out on the nearer side. Where there is no other side he stays outside |
| E | Unseen | only a pale line of him is left and nobody looks for him; E again, a scream or somebody else's body end it |
| Left mouse | Scream | everybody within 14 m runs; those before him, up to 5 m away, fall |
| G | Take over | into somebody up to 14 m away, for as long as he likes. The keys walk them, Shift runs, the left mouse button has them go for somebody else, G lets them go, and he can go into the next one at once |

Bullets go through him. Human again in a wall or in the air, the player stands on the ground.

Nobody looks for him while he is in somebody, until that one strikes somebody else. Then whoever saw it, up to 45 m away, calls the police: after 7 s there is a star more (two when the one who was struck dies, never more than three that way). Stop the one who calls, or leave the body before that, and there is none. Police who are near need no call.

Three things only the game can tell, and `vise.log` says what came of them: whether it fades what the mod puts into the world ("fading: asked for ..."; if not, he goes piece by piece), whether somebody who is taken over walks where they are sent ("the one he has taken over went ..."; if not, they are driven on from behind), and how far those who heard the scream ran.

## IZBAR

![IZBAR](docs/izbar.jpg)

A beast on four legs, 1.3 m at the shoulder: the shoulders of a hyena, the head and the ears of a lynx, slabs of mossy stone along the spine, feelers with a light at their tips, a forked tail. Walking, trotting and galloping are worked out by the mod, foot by foot.

| Key | Power | |
| --- | --- | --- |
| Left mouse | Claws | one paw after the other while it is held; he goes for somebody up to 5 m away. A car is dented and loses a window |
| Right mouse | Pounce | at whoever he looks at, up to 18 m away, also onto a roof or down from one; they go down. With nobody there it is a leap of nine metres |
| E | Follow scents | where people within 80 m have walked is a line on the screen, through walls too: amber is fresh, green is old, red is somebody who is after him. E again ends it |
| G | Roar | everybody within 45 m runs, those within 9 m fall, the windows of all cars within 30 m break; again after 14 s |
| Space | Leap | twelve metres; against a wall he holds on. On a wall it takes him off it |
| Shift | Run | 22 metres a second on all fours, and up a wall that is in his way |
| W, A, S, D on a wall | Climb | up, down and round corners; over the edge he is on the roof. Ctrl lets go |

A long fall ends on his feet. Human again on a wall, the player stands on the ground under it.

Two things only the game can tell: whether the windows of the cars break, and how far those who heard the roar ran (a line in `vise.log`).

## VELARA

![VELARA](docs/velara.jpg)

A moth of 1.9 m with four wings, 5 m wide when they are spread; on the ground they lie round her like a cloak.

| Key | Power | |
| --- | --- | --- |
| Space | Take off, beat | every beat lifts her; near the ground she lands by herself |
| W, A, S, D | Fly | where the camera looks |
| Ctrl, held | Glide | without a beat, sinking slowly |
| Shift, held | Dive | the speed of it stays with her when she pulls up |
| Left mouse | Silk ball | from her tail: the first one slows somebody down, the third stops them, vehicles too |
| Right mouse | Sticky web | 3.5 m round, up to 30 m away, for 20 s |
| E | Gust | one beat of both wings blows away what stands up to 17 m ahead |
| G | Dust cloud | whoever is in it moves as if in a dream; again after 14 s |

## DERINGA

![DERINGA](docs/deringa.jpg)

A deep-sea creature, 2.2 m, with a jaw that shoots forward and lights along her sides. In the water her legs become a tail.

| Key | Power | |
| --- | --- | --- |
| W, A, S, D in water | Swim | where the camera looks; Shift: 25 metres a second. She needs no air |
| Space | Leap from water | eight metres out of it |
| Left mouse | Bite | tears a door off a vehicle |
| Right mouse, held | Water jet | 28 m, pushes everything away |
| E | Wave | rolls 34 m to where she looks and takes along who is in its way; it breaks at a wall |
| G | Whirlpool / burst | in water a whirlpool up to 30 m away that draws in boats and swimmers; on land a burst of water, 10 m round; again after 14 s |

After 90 s on land she begins to dry out and gets slow; the "Water" bar shows it. Any water helps.

## MINZU

![MINZU](docs/minzu.jpg)

The size of a hand: a beetle of brass with six legs, two lenses that turn, and a clockwork under glass. The camera is right behind him.

| Key | Power | |
| --- | --- | --- |
| W, A, S, D | Walk | on the ground, up walls and along ceilings; Shift is faster, Ctrl lets go |
| Space | Leap | |
| E | Open and drive | the vehicle ahead, up to 35 m away: its door opens, its engine starts, and the keys drive it from outside, up to 130 m away. E again lets go |
| Right mouse | Break a machine | the engine stops and comes to pieces; E puts it right again |
| Left mouse | Tickle | he leaps at somebody, who drops their weapon and then runs |
| G | Look round | marks on people, vehicles and enemies within 40 m, for 11 s |

Nobody takes any notice of him. A single blow, a wheel that goes over him or deep water makes him human again.

## TELVAR

![TELVAR](docs/telvar.jpg)

2 m: hundreds of small squares of copper and strips of foil that hang together loosely, so every part comes a little after he does. His face is one square lid with turquoise light behind it.

| Key | Power | |
| --- | --- | --- |
| Left mouse | Copper whip | 5 m, from the right, from the left, and from above as the third and strongest |
| Right mouse, held | Shield of scrap | drawn out of the ground; no bullet hurts him. The left mouse button flings it |
| E | Flow into a vehicle | the one ahead, up to 14 m away, or the one he sits in: copper covers it, nothing breaks it, and it is quicker. E again: he stands beside it, and it is as it was |
| in it: left mouse, held | Beam | 45 m, from his face at the front |
| in it: Space | Jump | nearly four metres high, and down on its wheels |
| G | Horns and lights | every vehicle within 60 m blinks and blows its horn; again after 14 s |

There is no command known that blows a horn, so the horns are sounds of the mod's own. `vise.log` says whether the game keeps the plates on the vehicle ("the plates hold on the vehicle"), how many found its real skin, and how fast it went ("in a vehicle for ...").

## Installing

Double-click `install.bat`. It finds the launcher that was used last (or takes a folder that is dropped on it), copies the mod there, compares every file and says so if VISE is missing. It sets `frame_gen_compat = off` in `vise.ini`: with `auto` VISE hides everything the mod draws when it finds the files for frame generation, which stays off that way. It does not install VISE, and deletes nothing but the sounds that an older version of the mod had in its package. What it does is in `tools/install.ps1`.

By hand:

The game's folder is the one with the launcher and VISE in it. With the game and the launcher closed: `packages/astrolabe` goes to its `packages`, the folders in `stream` (in the download: `mods/stream`) go to its `mods/stream`, `scripts/astrolabe_sounds` goes to its `scripts`. If there is an older version, its `packages/astrolabe` has to be deleted first: VISE skips a package of more than 256 files or 32 MB, which is why the sounds are not in it. New files in `stream` are only seen after the game has been started again.

## Where things are

- `packages/astrolabe` – the mod: `scripts/main.luau`, one file for each alien in `scripts/lib/aliens`. `scripts/lib/roster.luau` says what such a file gives.
- The transformation: `lib/morph.luau` says when and where everything is, `lib/change.luau` does it in the game, with `device` (the astrolabe), `shell` (the plates), `film` (the camera) and `anim` (the clips).
- The powers: `lib/aliens/korzan_powers.luau` is the pattern for the others. What they share: `aim` (where the player looks), `around` (who is there), `harm` (what is done to them), `props` (a stock of objects), `sparks` (flames in flight), `powers` (waiting, energy, and the display of both), `growth` (what shoots up out of the ground), `barrier` (a wall people and vehicles do not come through), `guns` (bullets that are stopped), `mover` with `run` and `leap` (the player carried over the ground and through the air), `sprint` (both at sixty metres a second), `whirl` (air that turns), `tough` (blows that hurt less), `drift` (floating, and through walls), `people` (what others are told to do), `ride` (somebody else's body), `prowl` (running, leaping and hanging on walls, with `climb`), `scent` (where people have walked), `flight` (wings), `mire` (what holds people and vehicles up), `swim` (in the water and out of it), `crawl` (on walls and ceilings, very small), `remote` (a vehicle driven from outside), `scan` (marks on what is near), `merge` (a vehicle as somebody's body, with `plating` for what lies on it) and `alarm` (horns and lights).
- `lib/giant.luau` makes a human's bones into those of a broad one with arms down to the ground, `lib/racer.luau` into those of a runner on two blades; `lib/costume.luau` uses them for an alien that gives a shape instead of a size. `lib/veil.luau` is the body of one who has no bones at all, `lib/beast.luau` that of an animal on four legs: `lib/gait.luau` says where its feet are, for any number of legs. `lib/poser.luau` gives a human's bones other lengths and holds of their own, with `sail` (wings), `chain` (a tail, a whip, foil) and `swarm` (a body of loose bits); `lib/scuttle.luau` is the body of a beetle.
- `model` – makes and checks the model files; `moves.py` makes the clips. `sounds/spec.py` makes the sounds (needs earshot and ffmpeg). `stream` – the finished models and clips, for `mods/stream`. `docs` – the pictures on this page.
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
