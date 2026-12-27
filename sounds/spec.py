"""Makes the mod's sounds: python sounds/spec.py [names]. Needs the earshot command and ffmpeg.

Every sound is put together from earshot's designs (new takes of public-domain recordings, free to use).
"""
import json
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'scripts', 'astrolabe_sounds')


def air(dur, low, gain, **more):
    return dict(source='noise', color='white', dur=dur, highpass=low, gain=gain, **more)


# name: (how many takes, layers, how loud). scripts/lib/sound.luau knows the names and the takes.
SOUNDS = {
    # A brass ring goes on by one notch.
    'tick': (3, [dict(sound='lock/latch', pitch=5, cut=[0, 0.14], decay=0.07), dict(sound='tick/metal', pitch=-4, gain=-7, decay=0.12)], -26),
    # The rings turn faster and faster while it is raised and the light runs round the body: 1.12 s to the swap.
    'rise': (1, [dict(sound='bicycle/freewheel', pitch=-3, cut=[0.2, 1.3], fade_in=0.05, fade_out=0.15, gain=-7), dict(sound='cymbal/reverse', pitch=-5, cut=[0.35, 1.5], fade_in=0.25, gain=-3),
                 dict(sound='swell/gong', pitch=2, cut=[1.0, 2.15], fade_in=0.2, fade_out=0.05, gain=-4), air(1.1, 2500, -20, swell=0.95, decay=0.1)], -17),
    # The same in 0.4 s.
    'wind': (1, [dict(sound='bicycle/freewheel', pitch=2, cut=[0.2, 0.65], fade_in=0.03, fade_out=0.08, gain=-8), dict(sound='cymbal/reverse', pitch=-2, cut=[1.08, 1.5], fade_in=0.12, fade_out=0.05, gain=-3),
                 dict(sound='whoosh/airy', pitch=-3, cut=[0, 0.4], fade_out=0.1, gain=-5)], -19),
    # The shell bursts: glass, a low blow, and what falls to the ground.
    'burst': (2, [dict(sound='glass/break', pitch=-7), dict(sound='boom/heavy', cut=[0, 1.2], decay=0.6, gain=-1), dict(sound='whoosh/heavy', pitch=-2, gain=-4), dict(sound='bulb/burst', pitch=-4, at=0.05, gain=-9)], -15),
    # The plates close round the alien, and the astrolabe locks.
    'back': (1, [dict(sound='cymbal/reverse', pitch=-9, cut=[1.1, 1.5], fade_in=0.15, fade_out=0.05, gain=-2), dict(sound='whoosh/low', pitch=3, cut=[0.3, 1.1], fade_in=0.35, fade_out=0.3, gain=-8),
                 dict(sound='pot_lid/set', pitch=-5, at=0.34, decay=0.35, gain=-7), dict(sound='lock/latch', pitch=1, at=0.62, gain=-5)], -18),

    # KORZAN: fire and volcanic glass. scripts/lib/aliens/korzan_powers.luau knows these.
    # His fire flares up: he is there.
    'korzan/enter': (2, [dict(sound='fire/whoosh', pitch=-5, cut=[0.1, 1.7], fade_out=0.5), dict(sound='fire/large', cut=[3.0, 4.5], fade_in=0.3, fade_out=0.6, gain=-6), dict(sound='break/rock', pitch=3, at=0.1, decay=0.5, gain=-10)], -17),
    # A foot of glass on the ground, and what it burns there.
    'korzan/step': (4, [dict(sound='step/stone', pitch=-6, gain=-2), dict(sound='glass/set', pitch=-7, decay=0.12, gain=-12), dict(sound='shine/match', pitch=-6, at=0.03, decay=0.12, gain=-17)], -25),
    # A ball leaves his hand.
    'korzan/throw': (3, [dict(sound='swing/heavy', pitch=1, gain=-3), dict(sound='fire/whoosh', pitch=3, cut=[0.15, 0.85], fade_out=0.35, gain=0), dict(sound='shine/match', pitch=-4, gain=-9)], -18),
    # It bursts.
    'korzan/blast': (3, [dict(sound='explosion/small', pitch=-3), dict(sound='fire/whoosh', pitch=-3, cut=[0.2, 1.2], fade_out=0.6, gain=-3), dict(sound='boom/short', pitch=-3, gain=-3)], -14),
    # The jet, for as long as it lasts; the end of it is another sound.
    'korzan/jet': (2, [dict(sound='fire/large', pitch=-1, cut=[1.0, 7.0], fade_in=0.08, fade_out=0.12), dict(sound='swell/air', pitch=-7, cut=[0.5, 2.6], fade_in=0.1, fade_out=0.8, gain=-9), air(6.0, 900, -21, decay=0)], -18),
    'korzan/gutter': (2, [dict(sound='swoosh/out', pitch=-5), dict(sound='fire/whoosh', pitch=-2, cut=[0.9, 1.6], fade_in=0.03, fade_out=0.45, gain=-3)], -20),
    # The ring springs up all round him.
    'korzan/ring': (2, [dict(sound='whoosh/heavy', pitch=-4, gain=-2), dict(sound='fire/whoosh', pitch=-6, cut=[0.1, 2.0], fade_out=0.7), dict(sound='fire/large', pitch=-2, cut=[4.0, 7.2], fade_in=0.3, fade_out=1.4, gain=-5), dict(sound='boom/deep', gain=-4)], -15),
    # Both fists on the ground, and the ground tears open.
    'korzan/slam': (2, [dict(sound='boom/heavy', pitch=-2, cut=[0, 1.6], decay=0.8), dict(sound='break/rock', pitch=-7, at=0.02), dict(sound='break/rock', pitch=-3, at=0.24, gain=-4), dict(sound='tree/fall', pitch=-4, cut=[1.0, 2.0], fade_out=0.4, at=0.1, gain=-10),
                        dict(sound='fire/whoosh', pitch=-7, cut=[0.1, 2.0], at=0.12, fade_out=0.8, gain=-4)], -13),
    # Water puts fire out.
    'korzan/hiss': (2, [dict(sound='water/sizzle', pitch=-3), dict(sound='swell/air', pitch=2, cut=[0.8, 2.2], fade_in=0.05, fade_out=0.9, gain=-6)], -18),

    # TOKMAR: stone, weight and dust. scripts/lib/aliens/tokmar_powers.luau knows these.
    # Stone plates settle on his back: he is there.
    'tokmar/enter': (2, [dict(sound='break/rock', pitch=-5, decay=0.9), dict(sound='heavy_drop/floor', pitch=-4, at=0.12, cut=[0, 1.6], fade_out=0.4, gain=-4), dict(sound='gate/metal', pitch=-9, at=0.05, cut=[0, 1.2], decay=0.4, fade_out=0.3, gain=-14)], -17),
    # A fist or a foot of his on the ground.
    'tokmar/step': (4, [dict(sound='step/stone', pitch=-10, cut=[0, 0.6], fade_out=0.1), dict(sound='bass_drum/orchestral', pitch=-3, cut=[0, 0.7], decay=0.16, fade_out=0.1, gain=-5), dict(sound='step/pebbles', pitch=-5, at=0.02, cut=[0, 0.5], decay=0.14, fade_out=0.1, gain=-11)], -22),
    # The fist goes through the air, and what it meets.
    'tokmar/swing': (3, [dict(sound='swing/heavy', pitch=-5), dict(sound='whoosh/heavy', pitch=-3, gain=-5)], -19),
    'tokmar/hit': (3, [dict(sound='punch/body', pitch=-5, cut=[0.08, 0.7], fade_in=0.004), dict(sound='boom/short', pitch=-2, gain=-1), dict(sound='break/rock', pitch=1, decay=0.25, gain=-10)], -15),
    'tokmar/clang': (3, [dict(sound='car_door/slam', pitch=-4), dict(sound='brake_drum/hit', pitch=-8, decay=0.35, gain=-9), dict(sound='boom/short', pitch=-3, gain=-4)], -14),
    # A car leaves the ground: its springs and its sheet metal.
    'tokmar/lift': (2, [dict(sound='gate/metal', pitch=-5, cut=[0, 1.4], decay=0.7, fade_out=0.3, gain=-4), dict(sound='floor/creak', pitch=-7, cut=[0, 1.2], fade_out=0.3, gain=-6), dict(sound='whoosh/low', pitch=-2, cut=[0.2, 1.1], fade_in=0.2, fade_out=0.3, gain=-5)], -18),
    'tokmar/hurl': (2, [dict(sound='whoosh/heavy', pitch=-6, cut=[0.2, 1.3], fade_in=0.05, fade_out=0.4), dict(sound='swing/heavy', pitch=-8, gain=-2), dict(sound='chain/rattle', pitch=-6, decay=0.4, gain=-15)], -16),
    'tokmar/crash': (2, [dict(sound='car_door/slam', pitch=-6), dict(sound='glass/break', pitch=-4, at=0.03, gain=-4), dict(sound='boom/heavy', cut=[0, 1.2], decay=0.6, gain=-2), dict(sound='metal/drop', pitch=-7, at=0.10, gain=-8)], -13),
    # Both fists, and the road breaks outwards.
    'tokmar/slam': (2, [dict(sound='boom/heavy', pitch=-4, cut=[0, 1.8], decay=0.9), dict(sound='break/rock', pitch=-8), dict(sound='break/rock', pitch=-5, at=0.16, gain=-3), dict(sound='break/rock', pitch=-2, at=0.36, gain=-7), dict(sound='tree/fall', pitch=-6, cut=[1.0, 2.0], at=0.1, fade_out=0.4, gain=-9)], -12),
    # The plates close over him, and open again.
    'tokmar/curl': (2, [dict(sound='pot_lid/set', pitch=-9, decay=0.3, gain=-4), dict(sound='break/rock', pitch=-2, decay=0.3, gain=-4), dict(sound='whoosh/low', pitch=1, cut=[0.3, 0.9], fade_in=0.1, fade_out=0.3, gain=-7)], -18),
    # He rolls, for as long as it lasts.
    'tokmar/roll': (2, [dict(sound='thunder/roll', pitch=-2, cut=[0.5, 5.5], fade_in=0.15, fade_out=0.3), dict(sound='skateboard/roll', pitch=-12, cut=[0.3, 5.3], fade_in=0.1, fade_out=0.3, gain=-5), dict(sound='step/gravel', pitch=-7, cut=[0, 0.8], fade_out=0.2, gain=-14)], -17),
    'tokmar/leap': (2, [dict(sound='boom/short', pitch=-4), dict(sound='whoosh/heavy', pitch=-4, at=0.04, gain=-3), dict(sound='break/rock', pitch=0, decay=0.3, gain=-9)], -16),
    'tokmar/land': (2, [dict(sound='boom/heavy', pitch=-2, cut=[0, 1.3], decay=0.6), dict(sound='heavy_drop/floor', pitch=-5, gain=-2), dict(sound='break/rock', pitch=-4, at=0.03, gain=-3)], -13),

    # JEODON: stone that breaks, and crystal that rings. scripts/lib/aliens/jeodon_powers.luau knows these.
    # The shell of stone falls off him: he is there.
    'jeodon/enter': (2, [dict(sound='break/rock', pitch=-2, decay=0.7), dict(sound='ice/crack', pitch=-5, at=0.04, gain=-4), dict(sound='note/glass_clink', pitch=-9, at=0.10, decay=0.6, gain=-9)], -17),
    # The stone on him cracks, and what is inside begins to shine.
    'jeodon/crack': (2, [dict(sound='ice/crack', pitch=-8), dict(sound='break/rock', pitch=-6, at=0.05, decay=0.5, gain=-3), dict(sound='swell/gong', pitch=9, cut=[0.9, 2.2], fade_in=0.4, fade_out=0.4, at=0.05, gain=-9), dict(sound='note/wine_glass', pitch=-5, at=0.35, cut=[0, 1.1], fade_in=0.1, fade_out=0.5, gain=-10)], -17),
    # A foot of stone on the ground, and the crystals on him that touch.
    'jeodon/step': (4, [dict(sound='step/stone', pitch=-7, cut=[0, 0.5], fade_out=0.1), dict(sound='step/gravel', pitch=-5, cut=[0, 0.4], decay=0.12, fade_out=0.1, gain=-10), dict(sound='glass/set', pitch=-2, at=0.03, decay=0.10, gain=-15)], -23),
    # Splinters leave the blade, and come down.
    'jeodon/rain': (3, [dict(sound='swish/blade', pitch=-3), dict(sound='shine/glint', pitch=-5, at=0.03, cut=[0, 0.7], fade_out=0.25, gain=-5), dict(sound='swing/heavy', pitch=2, gain=-5)], -18),
    'jeodon/shatter': (3, [dict(sound='glass/break', pitch=3, cut=[0, 0.7], decay=0.3, fade_out=0.15), dict(sound='ice/crack', pitch=2, cut=[0, 0.4], decay=0.2, fade_out=0.1, gain=-5), dict(sound='break/rock', pitch=6, decay=0.15, gain=-10)], -18),
    # The blade goes through the air, and through what it meets.
    'jeodon/swing': (3, [dict(sound='sword/swing', pitch=-5), dict(sound='whoosh/blade', pitch=-4, gain=-4)], -18),
    'jeodon/hit': (3, [dict(sound='sword/cut', pitch=-3), dict(sound='punch/body', pitch=-2, cut=[0.08, 0.6], fade_in=0.004, gain=-4), dict(sound='glass/break', pitch=1, decay=0.2, cut=[0, 0.6], fade_out=0.1, gain=-10)], -15),
    # The axe in the ground.
    'jeodon/chop': (2, [dict(sound='boom/heavy', cut=[0, 1.2], decay=0.5), dict(sound='break/rock', pitch=-4), dict(sound='ice/crack', pitch=-4, at=0.02, gain=-2), dict(sound='glass/break', pitch=-4, at=0.05, decay=0.4, gain=-7)], -13),
    # The sword breaks up and the axe grows, or the other way round.
    'jeodon/change': (2, [dict(sound='glass/break', pitch=0, cut=[0, 0.8], decay=0.35, fade_out=0.2, gain=-3), dict(sound='ice/crack', pitch=-1, at=0.08), dict(sound='sword/draw', pitch=-3, at=0.10, cut=[0, 0.9], fade_out=0.3, gain=-5)], -18),
    # The panes of the shield lock, one after the other; a bullet is sent back; they fall apart.
    'jeodon/shield': (2, [dict(sound='glass/clink', pitch=-4, at=0.06), dict(sound='glass/clink', pitch=-2, at=0.13, gain=-1), dict(sound='glass/clink', pitch=1, at=0.20, gain=-1), dict(sound='note/singing_bowl', pitch=2, at=0.12, cut=[0, 1.1], fade_in=0.05, fade_out=0.7, gain=-9), dict(sound='whoosh/low', pitch=4, cut=[0.3, 0.9], fade_in=0.1, fade_out=0.3, gain=-7)], -19),
    'jeodon/ping': (3, [dict(sound='glass/clink', pitch=3), dict(sound='shine/blade', pitch=-1, cut=[0, 0.7], fade_out=0.3, gain=-3), dict(sound='ice/crack', pitch=5, decay=0.12, cut=[0, 0.3], fade_out=0.1, gain=-5)], -16),
    'jeodon/drop': (2, [dict(sound='glass/break', pitch=-2, cut=[0, 0.9], decay=0.4, fade_out=0.25), dict(sound='glass/clink', pitch=-6, gain=-4)], -20),
    # The wall comes out of the ground; a car runs into it; it falls to pieces.
    'jeodon/wall': (2, [dict(sound='boom/heavy', pitch=-1, cut=[0, 1.5], decay=0.7), dict(sound='break/rock', pitch=-7), dict(sound='ice/crack', pitch=-7, at=0.03), dict(sound='ice/crack', pitch=-3, at=0.14, gain=-3), dict(sound='note/wine_glass', pitch=-8, at=0.12, cut=[0, 1.3], fade_in=0.05, fade_out=0.8, gain=-11)], -13),
    'jeodon/crash': (2, [dict(sound='car_door/slam', pitch=-5), dict(sound='ice/crack', pitch=-3, gain=-1), dict(sound='glass/break', pitch=-5, at=0.03, gain=-3), dict(sound='boom/short', pitch=-3, gain=-3)], -13),
    'jeodon/crumble': (2, [dict(sound='glass/break', pitch=-6), dict(sound='glass/break', pitch=-2, at=0.18, gain=-3), dict(sound='break/rock', pitch=-4, at=0.06, gain=-3), dict(sound='step/gravel', pitch=-4, at=0.30, cut=[0, 0.7], fade_out=0.2, gain=-9)], -17),
    # Three rings of crystal, one after the other.
    'jeodon/ring': (2, [dict(sound='boom/heavy', pitch=-3, cut=[0, 1.7], decay=0.8), dict(sound='break/rock', pitch=-6), dict(sound='ice/crack', pitch=-6, at=0.02), dict(sound='ice/crack', pitch=-4, at=0.11), dict(sound='ice/crack', pitch=-1, at=0.21), dict(sound='glass/break', pitch=-3, at=0.24, gain=-4), dict(sound='note/wine_glass', pitch=-10, at=0.20, cut=[0, 1.4], fade_in=0.05, fade_out=0.9, gain=-9)], -12),

    # CAKIN: air, steel springs and a little spark. scripts/lib/aliens/cakin_powers.luau knows these.
    # The plates fly off him and the fin rattles open: he is there.
    'cakin/enter': (2, [dict(sound='swoosh/out', pitch=2), dict(sound='cloth/flag', pitch=5, at=0.08, cut=[0, 0.8], fade_out=0.25, gain=-3), dict(sound='sword/draw', pitch=4, at=0.04, cut=[0, 0.8], fade_out=0.3, gain=-8), dict(sound='whip/swish', pitch=2, at=0.14, gain=-4)], -18),
    # A steel blade springs off the ground.
    'cakin/step': (4, [dict(sound='step/metal', pitch=5, cut=[0, 0.25], decay=0.09, fade_out=0.05), dict(sound='step/stone', pitch=1, cut=[0, 0.4], decay=0.08, fade_out=0.08, gain=-4), dict(sound='flick/thin', pitch=3, at=0.02, gain=-9)], -24),
    'cakin/splash': (3, [dict(sound='step/puddle', pitch=3, cut=[0, 0.6], fade_out=0.15), dict(sound='splash/small', pitch=4, cut=[0, 0.5], fade_out=0.15, gain=-4)], -21),
    # The wind he makes, for as long as he runs; how he gets away; how he stops.
    'cakin/run': (2, [dict(sound='whoosh/long', pitch=4, cut=[0.2, 2.0], fade_in=0.25, fade_out=0.35), dict(sound='whoosh/long', pitch=2, at=1.35, cut=[0.2, 2.1], fade_in=0.35, fade_out=0.35, gain=-1), dict(sound='whoosh/long', pitch=5, at=2.70, cut=[0.2, 1.9], fade_in=0.35, fade_out=0.30, gain=-1), air(4.2, 1400, -19, decay=0)], -22),
    'cakin/start': (2, [dict(sound='dash/air', pitch=-3), dict(sound='boom/short', pitch=4, gain=-3), dict(sound='whip/crack', pitch=-2, cut=[0, 0.7], decay=0.25, fade_out=0.2, gain=-7), dict(sound='whoosh/pass', pitch=2, cut=[0.2, 1.2], fade_out=0.4, gain=-5)], -16),
    'cakin/skid': (2, [dict(sound='slide/panel', pitch=-2, cut=[0, 0.4], fade_out=0.15), dict(sound='step/gravel', pitch=2, cut=[0, 0.5], fade_out=0.2, gain=-1), dict(sound='sword/draw', pitch=-4, cut=[0, 0.7], fade_in=0.02, fade_out=0.3, gain=-9)], -20),
    # An arm like the edge of a blade; whom it meets, and what.
    'cakin/strike': (3, [dict(sound='whoosh/fast', pitch=2), dict(sound='swish/fast', pitch=4, gain=-3)], -20),
    'cakin/hit': (3, [dict(sound='punch/body', pitch=2, cut=[0.08, 0.6], fade_in=0.004), dict(sound='whip/crack', pitch=0, cut=[0, 0.5], decay=0.12, fade_out=0.1, gain=-5), dict(sound='boom/short', pitch=5, gain=-6)], -15),
    'cakin/clang': (3, [dict(sound='car_door/slam', pitch=1), dict(sound='hit/metal', pitch=-3, cut=[0, 0.6], decay=0.2, fade_out=0.2, gain=-3), dict(sound='boom/short', pitch=2, gain=-3)], -14),
    # Ten metres in a moment.
    'cakin/dash': (3, [dict(sound='dash/air', pitch=3), dict(sound='teleport/out', pitch=2, cut=[0, 0.45], fade_out=0.1, gain=-4), dict(sound='swing/blade', pitch=3, at=0.03, gain=-5)], -17),
    # The world creeps, and goes on.
    'cakin/slow': (2, [dict(sound='whoosh/deep', pitch=-4, cut=[0.1, 1.3], fade_out=0.5), dict(sound='swoosh/out', pitch=-6, gain=-2), dict(sound='bass_drum/orchestral', pitch=-6, at=0.22, cut=[0, 1.0], fade_out=0.4, gain=-3), dict(sound='bicycle/freewheel', pitch=-7, cut=[0.2, 1.0], fade_in=0.05, fade_out=0.5, gain=-14)], -17),
    'cakin/normal': (2, [dict(sound='swoosh/in', pitch=1), dict(sound='rise/reverse', pitch=6, cut=[0.9, 1.5], fade_in=0.15, fade_out=0.03, gain=-3), dict(sound='flick/thin', pitch=2, at=0.45, gain=-6)], -19),
    # The air turns: 6.3 s.
    'cakin/whirl': (2, [dict(sound='whoosh/deep', pitch=1, cut=[0, 1.4], fade_in=0.2, fade_out=0.4)] + [dict(sound='whoosh/rope', pitch=p, at=0.55 + 0.72 * k, cut=[0, 0.75], fade_in=0.08, fade_out=0.15, gain=-3 - (k > 5) * 3) for k, p in enumerate((-5, -3, -4, -2, -3, -4, -6))]
                    + [dict(sound='whoosh/long', pitch=-3, at=0.9 + 1.5 * k, cut=[0.2, 2.1], fade_in=0.4, fade_out=0.5, gain=-1) for k in range(3)] + [air(6.2, 500, -21, decay=0, swell=0.3)], -17),
    # He runs into a wall.
    'cakin/crash': (2, [dict(sound='boom/heavy', pitch=1, cut=[0, 1.2], decay=0.5), dict(sound='break/rock', pitch=0, decay=0.4), dict(sound='step/metal', pitch=-3, cut=[0, 0.25], gain=-2), dict(sound='punch/body', pitch=-4, cut=[0.08, 0.6], fade_in=0.004, gain=-4)], -14),

    # SISVEL: cloth, breath and something that rings far away. scripts/lib/aliens/sisvel_powers.luau knows these.
    # Mist comes up out of the ground, and he with it.
    'sisvel/enter': (2, [dict(sound='swell/gong', pitch=-7, cut=[1.2, 2.9], fade_in=0.35, fade_out=0.8, gain=-2), dict(sound='sigh/person', pitch=-7, cut=[0.1, 1.7], fade_in=0.2, fade_out=0.6, gain=-3),
                         dict(sound='whoosh/low', pitch=-2, cut=[0.2, 1.8], fade_in=0.3, fade_out=0.6, gain=-4), dict(sound='cloth/flag', pitch=-8, at=0.25, cut=[0, 1.0], fade_in=0.1, fade_out=0.35, gain=-5)], -18),
    # The three slits light up, one higher than the other.
    'sisvel/one': (1, [dict(sound='note/glass_clink', pitch=-14, decay=0.5, fade_out=0.3), dict(sound='swell/air', pitch=-6, cut=[0.8, 1.4], fade_in=0.08, fade_out=0.3, gain=-9)], -22),
    'sisvel/two': (1, [dict(sound='note/glass_clink', pitch=-11, decay=0.5, fade_out=0.3), dict(sound='swell/air', pitch=-4, cut=[0.8, 1.4], fade_in=0.08, fade_out=0.3, gain=-9)], -22),
    'sisvel/three': (1, [dict(sound='note/glass_clink', pitch=-6, decay=0.7, fade_out=0.4), dict(sound='swell/air', pitch=-2, cut=[0.8, 1.6], fade_in=0.08, fade_out=0.4, gain=-9)], -21),
    # One beat of his bells: cloth that fills with air. He has no steps, this is what is heard of him.
    'sisvel/glide': (4, [dict(sound='cloth/flag', pitch=-9, cut=[0.05, 0.75], fade_in=0.12, fade_out=0.35), dict(sound='whoosh/airy', pitch=-9, at=0.05, cut=[0, 0.5], fade_in=0.08, fade_out=0.25, gain=-5), dict(sound='cloth/rustle', pitch=-5, at=0.10, cut=[0, 0.6], fade_in=0.1, fade_out=0.3, gain=-6)], -25),
    # Many voices that are one.
    'sisvel/scream': (3, [dict(sound='scream/person', pitch=-7, cut=[0.05, 1.3], fade_in=0.05, fade_out=0.35, gain=-3), dict(sound='scream/person', pitch=5, cut=[0.05, 1.2], at=0.02, fade_in=0.06, fade_out=0.3, gain=-7),
                          dict(sound='cat/hiss', pitch=-9, cut=[0, 1.0], fade_out=0.3, gain=-4), dict(sound='swell/gong', pitch=4, cut=[1.4, 2.7], fade_in=0.05, fade_out=0.7, gain=-5), dict(sound='boom/short', pitch=-3, at=0.06, gain=-3)], -13),
    # Into a wall and out of it; and one that is too thick.
    'sisvel/pass': (2, [dict(sound='whoosh/fast', pitch=-8, fade_out=0.1), dict(sound='whoosh/deep', pitch=-2, cut=[0.1, 0.9], fade_in=0.05, fade_out=0.35, gain=-3), dict(sound='teleport/out', pitch=-9, cut=[0, 0.5], fade_out=0.15, gain=-7)], -19),
    'sisvel/out': (2, [dict(sound='swoosh/out', pitch=-4), dict(sound='cloth/flag', pitch=-5, at=0.05, cut=[0, 0.7], fade_out=0.3, gain=-3), dict(sound='sigh/person', pitch=-3, cut=[0.2, 0.9], fade_in=0.08, fade_out=0.35, gain=-9)], -20),
    'sisvel/bump': (2, [dict(sound='bass_drum/orchestral', pitch=-1, cut=[0, 0.8], decay=0.2, fade_out=0.15), dict(sound='cloth/rustle', pitch=-4, gain=-2), dict(sound='step/stone', pitch=-8, cut=[0, 0.4], decay=0.12, fade_out=0.1, gain=-6)], -21),
    # He goes out like a candle, and is there again.
    'sisvel/hide': (2, [dict(sound='blow/puff', pitch=-6, gain=-3), dict(sound='cymbal/reverse', pitch=-8, cut=[0.9, 1.5], fade_in=0.2, fade_out=0.04, gain=-6), dict(sound='note/glass_clink', pitch=-10, at=0.45, decay=0.5, fade_out=0.3, gain=-9), dict(sound='swoosh/in', pitch=-8)], -22),
    'sisvel/show': (2, [dict(sound='swoosh/out', pitch=-8), dict(sound='swell/air', pitch=-7, cut=[0.6, 1.5], fade_in=0.05, fade_out=0.5, gain=-4), dict(sound='note/glass_clink', pitch=-6, decay=0.5, fade_out=0.3, gain=-9)], -22),
    # Into somebody, who gasps; and out of them.
    'sisvel/seize': (2, [dict(sound='gasp/breath', pitch=-4), dict(sound='bass_drum/orchestral', pitch=-5, cut=[0, 1.1], decay=0.35, fade_out=0.25, gain=-1), dict(sound='swell/gong', pitch=-3, cut=[1.4, 2.6], fade_in=0.04, fade_out=0.7, gain=-5), dict(sound='swoosh/in', pitch=-7, gain=-3)], -17),
    'sisvel/leave': (2, [dict(sound='sigh/person', pitch=-5, cut=[0.1, 1.5], fade_in=0.04, fade_out=0.6), dict(sound='swoosh/out', pitch=-6), dict(sound='cloth/flag', pitch=-6, at=0.10, cut=[0, 0.9], fade_out=0.35, gain=-3), dict(sound='boom/short', pitch=-2, gain=-7)], -18),

    # IZBAR: an animal with stones on its back. scripts/lib/aliens/izbar_powers.luau knows these.
    # He shakes himself: fur, and slabs that knock against each other.
    'izbar/enter': (2, [dict(sound='cloth/flag', pitch=-4, cut=[0.05, 0.85], fade_in=0.05, fade_out=0.2), dict(sound='cloth/rustle', pitch=-2, gain=-2), dict(sound='step/pebbles', pitch=-3, at=0.10, cut=[0, 0.6], gain=-3), dict(sound='step/pebbles', pitch=-6, at=0.42, cut=[0, 0.5], fade_out=0.2, gain=-3),
                        dict(sound='break/rock', pitch=2, at=0.62, cut=[0, 0.4], decay=0.12, gain=-8)], -19),
    # What he says after that, short.
    'izbar/growl': (2, [dict(sound='bear/growl', pitch=-2, cut=[2.7, 3.9], fade_in=0.08, fade_out=0.35), dict(sound='lion/roar', pitch=3, cut=[0.05, 0.9], at=0.05, fade_in=0.03, fade_out=0.35, gain=-5)], -16),
    # A paw on the ground: soft, with claws.
    'izbar/step': (4, [dict(sound='step/leaves', pitch=-7, cut=[0, 0.4], decay=0.10, fade_out=0.1), dict(sound='bass_drum/orchestral', pitch=0, cut=[0, 0.5], decay=0.10, fade_out=0.1, gain=-5), dict(sound='step/pebbles', pitch=2, at=0.01, cut=[0, 0.3], decay=0.06, fade_out=0.05, gain=-12)], -26),
    # Claws in stone.
    'izbar/grip': (3, [dict(sound='step/gravel', pitch=2, cut=[0, 0.4], decay=0.12, fade_out=0.1), dict(sound='break/rock', pitch=6, cut=[0, 0.3], decay=0.07, fade_out=0.05, gain=-6), dict(sound='step/pebbles', pitch=4, at=0.05, cut=[0, 0.4], decay=0.12, fade_out=0.1, gain=-7)], -23),
    # A claw goes through the air, tears, and what it does to metal.
    'izbar/claw': (3, [dict(sound='swing/heavy', pitch=2), dict(sound='swish/blade', pitch=-4, at=0.03, gain=-4), dict(sound='breath/pant', pitch=-7, cut=[1.5, 1.9], fade_in=0.03, fade_out=0.15, gain=-4)], -20),
    'izbar/hit': (3, [dict(sound='punch/body', pitch=-3), dict(sound='cloth/tear', pitch=-2, cut=[0, 0.2], fade_out=0.05, gain=-2), dict(sound='swish/blade', pitch=-1, gain=-7)], -16),
    'izbar/clang': (3, [dict(sound='car_door/slam', pitch=-2, cut=[0, 0.6], decay=0.25, fade_out=0.15), dict(sound='step/metal', pitch=2, cut=[0, 0.25], gain=-3), dict(sound='swish/blade', pitch=3, at=0.02, gain=-6)], -16),
    # He throws himself at somebody, and has them.
    'izbar/pounce': (2, [dict(sound='bear/growl', pitch=3, cut=[2.9, 3.6], fade_in=0.04, fade_out=0.25), dict(sound='whoosh/heavy', pitch=0, gain=-4), dict(sound='land/dirt', pitch=-2, gain=-5)], -17),
    'izbar/maul': (2, [dict(sound='punch/body', pitch=-6), dict(sound='land/dirt', pitch=-5, gain=-2), dict(sound='bear/growl', pitch=2, at=0.06, cut=[2.9, 3.8], fade_in=0.04, fade_out=0.35, gain=-2), dict(sound='cloth/tear', pitch=-3, at=0.12, cut=[0, 0.2], fade_out=0.05, gain=-6)], -15),
    # Off the ground, and on it again.
    'izbar/leap': (2, [dict(sound='whoosh/heavy', pitch=2, gain=-3), dict(sound='breath/pant', pitch=-8, cut=[1.45, 1.95], fade_in=0.02, fade_out=0.15), dict(sound='step/leaves', pitch=-5, cut=[0, 0.4], decay=0.12, fade_out=0.1, gain=-4)], -20),
    'izbar/land': (2, [dict(sound='land/dirt', pitch=-4), dict(sound='bass_drum/orchestral', pitch=-3, cut=[0, 0.8], decay=0.2, fade_out=0.2, gain=-3), dict(sound='step/pebbles', pitch=-4, at=0.05, cut=[0, 0.5], decay=0.2, fade_out=0.1, gain=-6)], -18),
    # He draws the air in, three times; and lets it out.
    'izbar/sniff': (2, [dict(sound='gasp/breath', pitch=5, at=t, cut=[0.08, 0.38], fade_in=0.09, fade_out=0.14, gain=g) for t, g in ((0, -3), (0.22, -2), (0.46, 0))], -21),
    'izbar/lose': (1, [dict(sound='breath/pant', pitch=-7, cut=[0.05, 0.7], fade_in=0.03, fade_out=0.25)], -22),
    # He draws breath for 0.3 s, and then nobody stays.
    'izbar/roar': (2, [dict(sound='gasp/breath', pitch=-7, cut=[0.05, 0.42], fade_in=0.08, fade_out=0.06, gain=-9), dict(sound='lion/roar', pitch=-3, at=0.24, cut=[0, 1.9], fade_out=0.5), dict(sound='bear/growl', pitch=-6, at=0.26, cut=[2.7, 4.4], fade_in=0.05, fade_out=0.6, gain=-1),
                       dict(sound='boom/short', pitch=-4, at=0.28, gain=-4)], -12),
    # Every window at once.
    'izbar/glass': (2, [dict(sound='glass/break', pitch=-2), dict(sound='glass/break', pitch=2, at=0.07, gain=-3), dict(sound='break/glass', pitch=-1, at=0.12, gain=-4)], -16),

    # VELARA: silk, wide soft wings and dust. scripts/lib/aliens/velara_powers.luau knows these.
    # Her wings open out of the cocoon and fold round her.
    'velara/enter': (2, [dict(sound='cloth/tear', pitch=-6, cut=[0, 0.5], fade_out=0.2, gain=-7), dict(sound='wings/flap', pitch=-7, at=0.12, cut=[0, 0.75], fade_out=0.2, gain=0), dict(sound='cloth/flag', pitch=-6, at=0.18, cut=[0.05, 1.0], fade_in=0.05, fade_out=0.4, gain=-1),
                         dict(sound='swell/air', pitch=1, at=0.05, cut=[0.8, 2.0], fade_in=0.2, fade_out=0.7, gain=-8), dict(sound='gem/sparkle', pitch=-9, at=0.35, fade_out=0.4, gain=-15)], -18),
    # A narrow foot with claws.
    'velara/step': (4, [dict(sound='step/lawn', pitch=3, cut=[0, 0.3], decay=0.08, fade_out=0.05), dict(sound='tap/fingertip', pitch=-2, gain=-8), dict(sound='cloth/rustle', pitch=-3, cut=[0, 0.4], fade_in=0.03, fade_out=0.15, gain=-8)], -28),
    # One beat of both wings.
    'velara/flap': (4, [dict(sound='wings/flap', pitch=-10, cut=[0.20, 0.42], fade_in=0.03, fade_out=0.10, gain=0), dict(sound='whoosh/low', pitch=2, cut=[0.35, 0.85], fade_in=0.08, fade_out=0.25, gain=-4), dict(sound='cloth/flag', pitch=-8, cut=[0.05, 0.6], fade_in=0.05, fade_out=0.3, gain=-3)], -21),
    'velara/take': (2, [dict(sound='wings/flap', pitch=-8, cut=[0.05, 0.62], fade_in=0.02, fade_out=0.15, gain=1), dict(sound='whoosh/heavy', pitch=1, gain=-2), dict(sound='cloth/flag', pitch=-6, cut=[0.05, 0.8], fade_out=0.3, gain=-2), dict(sound='jump/soft', pitch=-5, gain=-9)], -18),
    'velara/dive': (2, [dict(sound='pass/flyby', pitch=-4, cut=[0.2, 1.3], fade_in=0.15, fade_out=0.5, gain=-2), dict(sound='whoosh/airy', pitch=-5, cut=[0, 0.8], fade_out=0.3, gain=-3), dict(sound='cloth/flag', pitch=-2, cut=[0.05, 1.0], fade_in=0.1, fade_out=0.4, gain=-7)], -19),
    'velara/land': (2, [dict(sound='land/grass', pitch=-2), dict(sound='cloth/flag', pitch=-6, at=0.04, cut=[0, 0.8], fade_out=0.35, gain=-2), dict(sound='wings/flap', pitch=-6, cut=[0.05, 0.40], fade_out=0.12, gain=-5)], -21),
    # The tail whips, and the ball leaves it.
    'velara/silk': (3, [dict(sound='whip/swish', pitch=-3, gain=-1), dict(sound='pop/mouth', pitch=-4, at=0.14, gain=-6), dict(sound='water/plop', pitch=3, at=0.15, cut=[0, 0.3], decay=0.1, gain=-10)], -19),
    # It sticks.
    'velara/splat': (3, [dict(sound='step/mud', pitch=2, cut=[0, 0.4], decay=0.14, fade_out=0.1), dict(sound='egg/crack', pitch=-7, gain=-7), dict(sound='punch/body', pitch=2, gain=-8), dict(sound='cloth/rustle', pitch=0, cut=[0, 0.3], fade_out=0.1, gain=-7)], -19),
    # Threads run out over the ground and are pulled tight.
    'velara/web': (2, [dict(sound='tape/roll', pitch=-3, cut=[0, 0.7], fade_in=0.03, fade_out=0.2, gain=-3), dict(sound='whip/swish', pitch=-6, gain=-3), dict(sound='step/mud', pitch=-3, at=0.10, cut=[0, 0.5], decay=0.2, gain=-3), dict(sound='bow/shot', pitch=-8, at=0.24, gain=-7)], -18),
    # Both wings at once, and the wind they make.
    'velara/gust': (2, [dict(sound='wings/flap', pitch=-12, at=0.05, cut=[0.20, 0.48], fade_in=0.03, fade_out=0.15, gain=1), dict(sound='whoosh/heavy', pitch=-3, at=0.10), dict(sound='swell/air', pitch=-3, at=0.12, cut=[1.0, 2.4], fade_in=0.05, fade_out=0.9, gain=-2), dict(sound='cloth/flag', pitch=-9, cut=[0.05, 0.9], fade_out=0.3, gain=-3), dict(sound='boom/short', pitch=-6, at=0.12, gain=-6)], -15),
    # Dust falls from them, and everything goes slowly.
    'velara/dust': (2, [dict(sound='wings/flap', pitch=-9, cut=[0, 0.8], fade_out=0.25, gain=-3), dict(sound='gem/sparkle', pitch=-12, at=0.10, fade_out=0.6, gain=-9), dict(sound='swell/air', pitch=-6, at=0.1, cut=[0.6, 2.8], fade_in=0.4, fade_out=1.0, gain=-3), dict(sound='swell/gong', pitch=4, at=0.15, cut=[1.0, 2.8], fade_in=0.3, fade_out=1.1, gain=-10)], -18),
    # DERINGA: water and thick bone.
    # The jaw opens and shuts, and water runs from her plates.
    'deringa/enter': (2, [dict(sound='floor/creak', pitch=-7, cut=[0, 0.7], fade_out=0.2, gain=-4), dict(sound='trap/snap', pitch=-7, at=0.55, cut=[0, 0.5], decay=0.12, gain=-3), dict(sound='splash/plunge', pitch=-6, at=0.02, gain=-2), dict(sound='drink/pour', pitch=-5, at=0.30, cut=[0.4, 2.0], fade_in=0.1, fade_out=0.8, gain=-6)], -18),
    'deringa/step': (4, [dict(sound='step/puddle', pitch=-5, cut=[0, 0.45], fade_out=0.15), dict(sound='punch/body', pitch=-6, gain=-6), dict(sound='pot/clang', pitch=-14, cut=[0, 0.15], decay=0.04, gain=-16)], -24),
    # A jaw as heavy as a trap shuts.
    'deringa/bite': (3, [dict(sound='whoosh/low', pitch=3, cut=[0.35, 0.75], fade_in=0.05, fade_out=0.1, gain=-6), dict(sound='trap/snap', pitch=-5, at=0.13, cut=[0, 0.4], decay=0.10), dict(sound='punch/body', pitch=-5, at=0.13, gain=-2), dict(sound='apple/bite', pitch=-9, at=0.13, cut=[0, 0.4], fade_out=0.1, gain=-4)], -16),
    'deringa/clang': (2, [dict(sound='metal/drop', pitch=-5, cut=[0, 0.7], fade_out=0.3), dict(sound='trap/snap', pitch=-7, cut=[0, 0.4], decay=0.1, gain=-3), dict(sound='punch/body', pitch=-7, gain=-2)], -15),
    # Water under pressure, as long as the jet can last.
    'deringa/jet': (2, [dict(sound='hose/spray', pitch=-3, cut=[0.8, 5.8], fade_in=0.08, fade_out=0.6), dict(sound='whoosh/airy', pitch=-6, cut=[0, 0.6], fade_out=0.2, gain=-3), dict(sound='rocket/launch', pitch=2, cut=[1.6, 6.5], fade_in=0.08, fade_out=0.6, gain=-11)], -19),
    # It rises, rolls and breaks.
    'deringa/wave': (2, [dict(sound='whoosh/heavy', pitch=-6, gain=-2), dict(sound='hose/spray', pitch=-10, cut=[0.8, 3.6], fade_in=0.3, fade_out=1.2, gain=-1), dict(sound='boom/deep', pitch=2, at=0.10, cut=[0, 1.6], fade_out=0.8, gain=-5), dict(sound='splash/plunge', pitch=-9, at=0.18), dict(sound='splash/plunge', pitch=-5, at=0.95, gain=-4)], -15),
    'deringa/crash': (2, [dict(sound='splash/plunge', pitch=-7), dict(sound='punch/body', pitch=-6, gain=-3), dict(sound='step/puddle', pitch=-6, at=0.05, gain=-3)], -17),
    # A sink as large as a lake.
    'deringa/pool': (1, [dict(sound='drain/gurgle', pitch=-9, cut=[0.2, 6.2], fade_in=0.5, fade_out=1.0), dict(sound='hose/spray', pitch=-11, cut=[0.5, 5.9], fade_in=0.8, fade_out=1.2, gain=-3), dict(sound='boom/deep', pitch=0, cut=[0, 1.8], fade_out=0.9, gain=-6)], -18),
    'deringa/burst': (2, [dict(sound='boom/short', pitch=-3, gain=-1), dict(sound='splash/plunge', pitch=-10, gain=2), dict(sound='splash/plunge', pitch=-4, at=0.07), dict(sound='hose/spray', pitch=-6, at=0.03, cut=[0.8, 2.4], fade_in=0.02, fade_out=1.1, gain=-3)], -14),
    'deringa/dive': (3, [dict(sound='splash/plunge', pitch=-7), dict(sound='water/plop', pitch=-7, at=0.05, cut=[0, 0.9], fade_out=0.3, gain=-3), dict(sound='straw/bubbles', pitch=-6, at=0.15, cut=[0, 0.9], fade_out=0.4, gain=-8)], -18),
    'deringa/leap': (2, [dict(sound='splash/plunge', pitch=-5), dict(sound='whoosh/heavy', pitch=1, at=0.03, gain=-3), dict(sound='drink/pour', pitch=-2, at=0.12, cut=[0.5, 1.3], fade_in=0.05, fade_out=0.5, gain=-8)], -17),
    # One stroke of the tail, heard under water.
    'deringa/stroke': (3, [dict(sound='whoosh/low', pitch=-5, cut=[0.3, 0.9], fade_in=0.1, fade_out=0.3), dict(sound='water/plop', pitch=-10, cut=[0, 0.7], fade_in=0.03, fade_out=0.3, gain=-4)], -23),
    # Dry plates grate; and drink again.
    'deringa/dry': (2, [dict(sound='floor/creak', pitch=-3, cut=[0, 0.8], fade_out=0.2), dict(sound='twigs/snap', pitch=-5, cut=[0, 0.6], fade_out=0.2, gain=-6)], -22),
    'deringa/wet': (2, [dict(sound='water/sizzle', pitch=-3, cut=[0, 0.9], fade_out=0.4, gain=-4), dict(sound='water/plop', pitch=-3, cut=[0, 0.8], fade_out=0.3)], -21),
    # MINZU: the workshop of a watchmaker, very small. scripts/lib/aliens/minzu_powers.luau knows these.
    # The crown is wound, and the wheels begin to run.
    'minzu/enter': (2, [dict(sound='bicycle/freewheel', pitch=7, cut=[0.2, 1.2], fade_in=0.03, fade_out=0.15, gain=-4), dict(sound='clock/mechanical', pitch=5, at=0.10, gain=-3), dict(sound='clock/mechanical', pitch=6, at=0.62, gain=-3), dict(sound='clock/mechanical', pitch=5, at=1.14, gain=-3)], -20),
    # A lens turns in its thread and clicks into place.
    'minzu/focus': (3, [dict(sound='ratchet/wrench', pitch=8, cut=[0.1, 0.50], fade_in=0.02, fade_out=0.05, gain=-5), dict(sound='shutter/mirror', pitch=2, at=0.36, gain=0)], -21),
    'minzu/step': (4, [dict(sound='tick/metal', pitch=6, decay=0.05), dict(sound='tick/glass', pitch=3, at=0.035, decay=0.04, gain=-6), dict(sound='tick/metal', pitch=9, at=0.07, decay=0.04, gain=-5)], -32),
    'minzu/leap': (2, [dict(sound='trap/snap', pitch=11, cut=[0, 0.2], decay=0.05, gain=-4), dict(sound='swish/flick', pitch=5, at=0.01, gain=-3)], -25),
    'minzu/land': (2, [dict(sound='tick/metal', pitch=2, decay=0.08), dict(sound='cutlery/plate', pitch=4, cut=[0, 0.2], decay=0.05, gain=-9)], -27),
    # Four chirps on their way to a machine.
    'minzu/signal': (2, [dict(sound='tick/glass', pitch=5 + 2 * k, at=0.055 * k, decay=0.06, gain=-3) for k in range(4)] + [dict(sound='zap/laser', pitch=9, gain=-12), dict(sound='bicycle/freewheel', pitch=10, cut=[0.3, 0.6], fade_in=0.03, fade_out=0.1, gain=-9)], -23),
    # The locks spring up, one after the other.
    'minzu/unlock': (2, [dict(sound='lock/latch', pitch=-2), dict(sound='lock/latch', pitch=0, at=0.09, gain=-2), dict(sound='ratchet/wrench', pitch=2, cut=[0.1, 0.45], at=0.12, fade_out=0.08, gain=-6), dict(sound='car_door/slam', pitch=5, at=0.20, cut=[0, 0.3], decay=0.06, gain=-7), dict(sound='gate/metal', pitch=3, at=0.24, cut=[0, 0.5], fade_in=0.03, fade_out=0.25, gain=-13)], -18),
    'minzu/mend': (1, [dict(sound='ratchet/wrench', pitch=0, cut=[0.1, 1.1], fade_out=0.1, gain=-3), dict(sound='lock/latch', pitch=-3, at=1.0), dict(sound='bell/desk', pitch=7, at=1.08, cut=[0, 0.8], fade_out=0.5, gain=-10)], -19),
    # Springs, screws and wheels fly out of an engine.
    'minzu/smash': (3, [dict(sound='metal/drop', pitch=-1, cut=[0, 0.9], fade_out=0.3), dict(sound='trap/snap', pitch=-2, cut=[0, 0.5], decay=0.12, gain=-1), dict(sound='jump/spring', pitch=-3, at=0.05, gain=-4), dict(sound='coins/floor', pitch=-3, at=0.35, cut=[0, 1.1], fade_out=0.4, gain=-5), dict(sound='truck/reverse', pitch=-6, cut=[0.1, 0.8], fade_in=0.02, fade_out=0.5, gain=-16)], -15),
    # Somebody who cannot help laughing.
    'minzu/laugh': (3, [dict(sound='laugh/person', pitch=1, cut=[0, 2.6], fade_out=0.25)], -17),
    'minzu/tickle': (2, [dict(sound='tick/metal', pitch=7 + k, at=0.03 * k, decay=0.03, gain=-3) for k in range(6)], -29),
    'minzu/drop': (2, [dict(sound='metal/drop', pitch=2, cut=[0, 0.8], fade_out=0.3), dict(sound='gun/reload', pitch=-3, cut=[0, 0.3], fade_out=0.1, gain=-7)], -18),
    # A ring of light runs out, and what it finds.
    'minzu/scan': (1, [dict(sound='bicycle/freewheel', pitch=4, cut=[0.2, 1.4], fade_in=0.05, fade_out=0.3, gain=-6), dict(sound='note/hand_bell', pitch=5, cut=[0, 1.8], fade_out=1.2, gain=-9), dict(sound='swoosh/out', pitch=2, gain=-4)], -20),
    'minzu/found': (2, [dict(sound='tick/glass', pitch=5, decay=0.08), dict(sound='note/hand_bell', pitch=12, cut=[0, 0.25], decay=0.08, gain=-12)], -26),
    'minzu/lose': (1, [dict(sound='bicycle/freewheel', pitch=1, cut=[0.2, 0.7], fade_in=0.02, fade_out=0.3, gain=-4), dict(sound='lock/latch', pitch=2, at=0.30, gain=-3)], -23),
    # TELVAR: hundreds of small squares of copper and strips of foil. scripts/lib/aliens/telvar_powers.luau knows these.
    # Squares pour out of the ground, faster and faster, and lie down one on the other; the lid snaps open.
    'telvar/enter': (2, [dict(sound='coins/floor', pitch=-4, at=0.0, gain=-6), dict(sound='chain/rattle', pitch=2, cut=[0, 1.1], fade_in=0.10, fade_out=0.25, gain=-3), dict(sound='coins/floor', pitch=0, at=0.32, gain=-3), dict(sound='coins/floor', pitch=4, at=0.58, gain=-2), dict(sound='paper/ball', pitch=3, cut=[0.2, 1.2], fade_in=0.10, fade_out=0.2, gain=-7), dict(sound='saucepan/hit', pitch=2, at=0.86, cut=[0, 0.8], fade_out=0.4, gain=-5), dict(sound='trap/snap', pitch=4, at=0.47, cut=[0, 0.3], decay=0.07, gain=-6)], -18),
    'telvar/step': (4, [dict(sound='coins/floor', pitch=-5, cut=[0, 0.30], fade_out=0.12), dict(sound='pot/clang', pitch=-5, decay=0.05, gain=-7), dict(sound='paper/ball', pitch=1, cut=[0.3, 0.5], fade_in=0.02, fade_out=0.08, gain=-9)], -25),
    # A shiver goes through him.
    'telvar/rustle': (2, [dict(sound='paper/ball', pitch=6, cut=[0.2, 1.0], fade_in=0.10, fade_out=0.35, gain=-4), dict(sound='coins/floor', pitch=5, cut=[0, 0.7], fade_in=0.08, fade_out=0.3, gain=-6)], -29),
    'telvar/whip': (3, [dict(sound='whip/swish', pitch=-3), dict(sound='chain/rattle', pitch=6, cut=[0, 0.45], fade_in=0.03, fade_out=0.12, gain=-6), dict(sound='whoosh/pipe', pitch=-2, gain=-5)], -20),
    'telvar/crack': (3, [dict(sound='whip/crack', pitch=-3, cut=[0, 0.8], fade_out=0.3), dict(sound='pot/clang', pitch=1, decay=0.12, gain=-5), dict(sound='coins/floor', pitch=4, at=0.04, cut=[0, 0.5], fade_out=0.25, gain=-9)], -15),
    # Scrap tears itself out of the ground and flies together.
    'telvar/draw': (2, [dict(sound='gate/metal', pitch=5, cut=[0.1, 0.7], fade_in=0.05, fade_out=0.15, gain=-6), dict(sound='whoosh/heavy', pitch=2, gain=-5), dict(sound='metal/drop', pitch=4, at=0.24, cut=[0, 0.4], fade_out=0.15, gain=-5), dict(sound='metal/drop', pitch=0, at=0.33, cut=[0, 0.5], fade_out=0.2, gain=-3), dict(sound='brake_drum/hit', pitch=3, at=0.45, cut=[0, 0.7], fade_out=0.4, gain=-3)], -17),
    'telvar/ping': (3, [dict(sound='brake_drum/hit', pitch=9, cut=[0, 0.6], fade_out=0.4), dict(sound='pot/clang', pitch=7, decay=0.10, gain=-5)], -19),
    'telvar/fling': (2, [dict(sound='whoosh/heavy', pitch=0), dict(sound='chain/rattle', pitch=-2, cut=[0, 0.6], fade_out=0.3, gain=-4), dict(sound='brake_drum/hit', pitch=-3, cut=[0, 0.8], fade_out=0.5, gain=-3)], -16),
    'telvar/drop': (2, [dict(sound='metal/drop', pitch=-2, at=0.16, gain=-2), dict(sound='metal/drop', pitch=3, at=0.28, gain=-4), dict(sound='coins/floor', pitch=-4, at=0.22, gain=-5)], -18),
    # He pours himself into a vehicle, and its engine wakes up.
    'telvar/flow': (2, [dict(sound='coins/floor', pitch=2, gain=-4), dict(sound='coins/floor', pitch=-2, at=0.22, gain=-3), dict(sound='chain/rattle', pitch=1, cut=[0, 0.9], fade_in=0.05, fade_out=0.3, gain=-3), dict(sound='tape/roll', pitch=-5, cut=[0.3, 1.0], fade_in=0.10, fade_out=0.2, gain=-14), dict(sound='car_trunk/slam', pitch=-2, at=0.68, gain=-2), dict(sound='saucepan/hit', pitch=-5, at=0.72, cut=[0, 1.1], fade_out=0.7, gain=-4), dict(sound='power_up/synth', pitch=-7, at=0.55, gain=-13)], -15),
    'telvar/out': (2, [dict(sound='car_trunk/slam', pitch=1, gain=-5), dict(sound='chain/rattle', pitch=3, cut=[0, 0.8], fade_out=0.3, gain=-3), dict(sound='coins/floor', pitch=1, at=0.15, gain=-3), dict(sound='coins/floor', pitch=5, at=0.42, gain=-4), dict(sound='saucepan/hit', pitch=3, at=0.66, cut=[0, 0.6], fade_out=0.35, gain=-7)], -17),
    # The light that comes out of his face; it goes on for as long as it is held.
    'telvar/beam': (2, [dict(sound='drill/electric', pitch=-9, cut=[0.8, 3.4], fade_in=0.05, fade_out=0.2, gain=-9), dict(sound='swell/gong', pitch=7, cut=[1.0, 3.6], fade_in=0.05, fade_out=0.2, gain=-2), dict(sound='brass/low', pitch=-5, cut=[0.2, 2.6], fade_in=0.05, fade_out=0.2, gain=-8), dict(sound='zap/laser', pitch=-8, gain=-7)], -17),
    'telvar/burn': (3, [dict(sound='water/sizzle', pitch=-4, cut=[0, 0.6], fade_out=0.3), dict(sound='pot/clang', pitch=-3, decay=0.14, gain=-3), dict(sound='brake_drum/hit', pitch=-6, cut=[0, 0.5], fade_out=0.3, gain=-5)], -17),
    'telvar/leap': (2, [dict(sound='jump/spring', pitch=-9, gain=-2), dict(sound='whoosh/heavy', pitch=-2, at=0.03, gain=-1), dict(sound='chain/rattle', pitch=-1, cut=[0, 0.5], fade_out=0.25, gain=-6), dict(sound='car_trunk/slam', pitch=-5, gain=-3)], -16),
    'telvar/land': (2, [dict(sound='car_trunk/slam', pitch=-6), dict(sound='brake_drum/hit', pitch=-8, cut=[0, 0.9], fade_out=0.5, gain=-3), dict(sound='chain/rattle', pitch=-3, at=0.04, cut=[0, 0.7], fade_out=0.35, gain=-4)], -14),
    # Four different vehicles.
    'telvar/horn': (4, [dict(sound='car_horn/honk', pitch=0)], -15),
    'telvar/call': (2, [dict(sound='saucepan/hit', pitch=-8, cut=[0, 1.1], fade_out=0.7), dict(sound='gong/hit', pitch=4, cut=[0, 2.4], fade_out=1.6, gain=-5), dict(sound='power_up/synth', pitch=-3, gain=-10)], -15),
}

def make(job):
    name, seed, folder = job
    takes, layers, loud = SOUNDS[name]
    file = name + ('_%d' % (seed + 1) if takes > 1 else '')
    plain = file.replace('/', '_')
    recipe = os.path.join(folder, plain + '.json')
    with open(recipe, 'w') as f:
        json.dump(dict(name=plain, says='astrolabe ' + name, layers=[dict(l) if 'source' in l else dict(l, seed=seed) for l in layers]), f)
    raw = os.path.join(folder, plain + '.wav')
    r = subprocess.run(['earshot', 'make', '--recipe', recipe, '-o', raw, '--lufs', str(loud)], capture_output=True, text=True)
    line = (r.stdout + r.stderr).strip().splitlines()
    if not os.path.exists(raw):
        return file + ': FAILED ' + ' '.join(line)
    # The game's sound code plays these at a place in the world: one channel, 16 bits.
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', raw, '-ac', '1', '-ar', '44100', '-c:a', 'pcm_s16le', '-bitexact', os.path.join(OUT, file + '.wav')], check=True)
    return line[0]


if __name__ == '__main__':
    for name in SOUNDS:
        os.makedirs(os.path.dirname(os.path.join(OUT, name)), exist_ok=True)
    with tempfile.TemporaryDirectory() as folder, ThreadPoolExecutor(8) as pool:
        jobs = [(name, seed, folder) for name in sys.argv[1:] or SOUNDS for seed in range(SOUNDS[name][0])]
        lines = list(pool.map(make, jobs))
    print('\n'.join(lines))
    sys.exit(any('FAILED' in line for line in lines))
