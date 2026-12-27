"""The clips of the transformation: how the player raises the astrolabe, and how each alien shows itself.

    python moves.py            writes ../stream/astrolabe/as_raise.zcd and so on, and ../tests/clips.lua

A clip is made from a few poses, and a pose from places: where the wrists and the soles are, how the back
bends. The elbows and knees follow from that. Every bone is given by where it points in the world (x: along
the bone, y: its front) and is then turned into what the game wants: its turn against the bone it hangs on.
Right is x, ahead is y, up is z, from the middle of the hips. Which bone hangs on which, and which way their
axes point, was read from clips that run in the game.
"""
import math
import os

import numpy as np

import clip

FPS = 30
HERE = os.path.dirname(os.path.abspath(__file__))
# The game turns whoever plays a clip half round; this bone turns them back. All its own clips have it.
MOVER = 0xA81B08BA
ON = {'pelvis': 'root', 'spine_root': 'root', 'spine0': 'spine_root', 'spine1': 'spine0', 'spine2': 'spine1', 'spine3': 'spine2', 'spine4': 'spine3',
      'neck0': 'spine4', 'neck1': 'neck0', 'neck2': 'neck1', 'head': 'neck2'}
for _s in 'lr':
    ON.update({_s + '_clavicle': 'spine4', _s + '_upperarm': _s + '_clavicle', _s + '_forearm': _s + '_upperarm', _s + '_hand': _s + '_forearm',
               _s + '_thigh': 'pelvis', _s + '_calf': _s + '_thigh', _s + '_foot': _s + '_calf'})
# Metres, a body of common size.
LONG = {'spine_root': 0.05, 'spine0': 0.07, 'spine1': 0.08, 'spine2': 0.09, 'spine3': 0.10, 'spine4': 0.10, 'neck0': 0.03, 'neck1': 0.04, 'neck2': 0.04, 'head': 0.19,
        'clavicle': 0.17, 'upperarm': 0.28, 'forearm': 0.26, 'hand': 0.17, 'thigh': 0.43, 'calf': 0.42, 'foot': 0.08}
SPINE = ('pelvis', 'spine_root', 'spine0', 'spine1', 'spine2', 'spine3', 'spine4')
NECK = ('neck0', 'neck1', 'neck2', 'head')
ANKLE = -0.90  # the ankles of somebody who stands, under the middle of the hips

# A pose. back: degrees the hips and the shoulders lean back; head: the same for the head; wrist and
# elbow: of the right hand (right, ahead, up) and which way its elbow points; hand: which way the fingers
# point; low: how far the hips sink; feet: how far apart and how far one is ahead of the other. The left
# side is the mirror of the right one, unless there are wrist_l, elbow_l and hand_l, written as if they were
# the right one's; twist: degrees the shoulders are turned, the right one back.
REST = dict(back=(0, 2), head=0, wrist=(0.25, 0.05, -0.05), elbow=(0.3, -1, 0), hand=(0.0, 0.25, -1), low=0.0, feet=(0.10, 0.02))
TAKE = dict(back=(0, -4), head=-22, wrist=(0.085, 0.27, 0.24), elbow=(1, -0.2, -0.8), hand=(-0.35, 0.6, 0.7), low=0.02, feet=(0.11, 0.03))
HIGH = dict(back=(3, 13), head=30, wrist=(0.085, 0.10, 0.955), elbow=(1, 0.5, 0), hand=(-0.12, 0.05, 1), low=0.01, feet=(0.13, 0.05))
AIM = dict(REST, wrist=(0.24, 0.24, 0.10), elbow=(0.5, -1, -0.3), hand=(-0.1, 1, 0.1))
JET = dict(REST, back=(0, 6), wrist=(0.105, 0.54, 0.33), elbow=(1, -0.2, -0.7), hand=(-0.10, 0.75, 0.65))
DOWN = dict(REST, back=(-30, -70), head=34, wrist=(0.13, 0.62, -0.60), elbow=(1, 0.2, 0.3), hand=(-0.1, 0.3, -1), low=0.40, feet=(0.20, 0.24))
# TOKMAR. The arms count as directions only: his are nearly three times as long, and he leans ahead by himself.
BIG = dict(REST, wrist=(0.30, 0.16, -0.08), elbow=(0.6, -1, 0), hand=(0.0, 0.2, -1), feet=(0.13, 0.03))
OVER = dict(BIG, back=(4, 24), head=6, wrist=(0.17, 0.05, 0.95), elbow=(1, 0.4, 0), hand=(0.0, 0.35, 0.9))
POUND = dict(BIG, back=(-26, -62), head=36, wrist=(0.17, 0.56, -0.62), elbow=(1, 0.3, 0.2), hand=(0, 0.2, -1), low=0.36, feet=(0.21, 0.20))
FLING = dict(BIG, back=(4, 16), head=-8, wrist=(0.24, 0.10, 0.90), elbow=(1, -0.2, 0), hand=(0, 0.1, 1), low=0.20, feet=(0.17, 0.16))
READY = dict(BIG, wrist=(0.27, 0.26, 0.04), elbow=(0.7, -1, -0.3), hand=(-0.1, 1, -0.3))
WIND = dict(READY, back=(0, 5), wrist=(0.36, -0.24, 0.16), elbow=(0.6, -1, 0.2), hand=(0, 1, 0.2), twist=40, wrist_l=(0.22, 0.42, 0.20))
JAB = dict(READY, back=(0, -12), wrist=(0.05, 0.60, 0.36), elbow=(1, -0.4, 0.1), hand=(-0.05, 1, 0), twist=-38, wrist_l=(0.36, -0.14, 0.08))
# JEODON. What his right arm ends in goes on along the forearm for three quarters of a metre.
GUARD = dict(REST, back=(0, 4), wrist=(0.36, -0.10, 0.04), elbow=(0.5, -1, 0), hand=(0.35, 0.0, -1), wrist_l=(0.08, 0.50, 0.33), elbow_l=(1, -0.2, -0.5), hand_l=(-0.2, 0.6, 0.8), twist=14)
SHUT = dict(REST, back=(-12, -38), head=-24, wrist=(0.04, 0.30, 0.10), elbow=(1, -0.1, -0.2), hand=(-0.45, 0.35, 0.3), low=0.17, feet=(0.14, 0.05))
WIDE = dict(REST, back=(4, 22), head=14, wrist=(0.62, 0.12, 0.16), elbow=(0.2, -1, -0.2), hand=(0.95, 0.25, -0.25), wrist_l=(0.42, 0.24, 0.34), elbow_l=(0.8, -0.8, -0.5), hand_l=(0.2, 0.3, 1), feet=(0.18, 0.08))

# Whoever MINZU tickles.
LAUGH = dict(REST, back=(-6, -26), head=10, wrist=(0.10, 0.20, 0.10), elbow=(1, -0.3, 0.3), hand=(-0.8, 0.2, -0.2), twist=30, wrist_l=(0.36, 0.10, 0.30), elbow_l=(1, -0.5, 0.6), hand_l=(-0.5, 0.3, 0.5))
# CAKIN.
SET = dict(REST, back=(-24, -44), head=34, wrist=(0.22, 0.40, -0.52), elbow=(0.7, -0.6, 0.6), hand=(0.05, 0.4, -1), low=0.27, feet=(0.13, 0.22))
FLUNG = dict(REST, back=(4, 24), head=8, wrist=(0.44, -0.34, 0.02), elbow=(0.3, -1, 0.2), hand=(0.6, -0.8, -0.3), feet=(0.13, 0.10))


def other(p):
    """The same pose with left and right changed over."""
    p = whole(p)
    return {**p, 'twist': -p['twist'], **{k: p[k + '_l'] for k in ('wrist', 'elbow', 'hand')}, **{k + '_l': p[k] for k in ('wrist', 'elbow', 'hand')}}


def whole(p):
    """A pose with the left side and the twist filled in."""
    return {**{k + '_l': p[k] for k in ('wrist', 'elbow', 'hand')}, 'twist': 0, **p}


CLIPS = {
    # Takes hold of it on the chest, and up over the head. It is held there until the shell has closed.
    ('astrolabe', 'as_raise'): [(0.00, REST), (0.14, TAKE), (0.45, HIGH), (0.80, dict(HIGH, back=(4, 16), low=0.0)), (1.20, dict(HIGH, back=(3, 14), low=0.02)), (1.50, REST)],
    # KORZAN: the arms fly down and back, the chest with the flame comes forward.
    ('korzan', 'kz_enter'): [(0.00, HIGH), (0.17, dict(back=(-6, -16), head=-14, wrist=(0.50, 0.12, 0.16), elbow=(0.2, -1, 0.3), hand=(0.8, 0.3, -0.5), low=0.09, feet=(0.17, 0.09))),
                             (0.42, dict(back=(4, 20), head=12, wrist=(0.50, -0.20, -0.02), elbow=(0.3, -1, 0.2), hand=(0.55, -0.1, -0.8), low=0.05, feet=(0.17, 0.09))),
                             (0.74, dict(back=(4, 18), head=8, wrist=(0.48, -0.18, -0.03), elbow=(0.3, -1, 0.2), hand=(0.5, 0.0, -0.85), low=0.05, feet=(0.17, 0.09))), (1.10, REST)],
    # Throws a ball of fire with the right hand; the lower half of the body goes on walking.
    ('korzan', 'kz_throw'): [(0.00, AIM), (0.11, dict(AIM, back=(0, 7), wrist=(0.36, -0.16, 0.58), elbow=(0.8, -0.8, -0.2), hand=(0.1, -0.3, 1), twist=34, wrist_l=(0.16, 0.40, 0.36))),
                             (0.22, dict(AIM, back=(0, -13), wrist=(0.10, 0.60, 0.46), elbow=(1, -0.3, -0.5), hand=(-0.1, 1, -0.1), twist=-32, wrist_l=(0.30, -0.10, 0.12), elbow_l=(0.3, -1, 0))),
                             (0.34, dict(AIM, back=(0, -11), wrist=(0.04, 0.52, 0.24), elbow=(1, -0.3, -0.5), hand=(-0.3, 1, -0.5), twist=-26, wrist_l=(0.30, -0.08, 0.10), elbow_l=(0.3, -1, 0))), (0.60, AIM)],
    # Both hands ahead, while the fire comes out of them. lib/aliens/korzan_powers.luau plays the middle again and again.
    ('korzan', 'kz_jet'): [(0.00, AIM), (0.14, JET), (0.60, dict(JET, back=(0, 9), wrist=(0.105, 0.50, 0.31))), (1.05, JET), (1.50, dict(JET, back=(0, 9), wrist=(0.105, 0.50, 0.31))), (1.95, JET), (2.20, AIM)],
    # Draws the fire together before the chest, and flings it out to all sides.
    ('korzan', 'kz_ring'): [(0.00, AIM), (0.24, dict(REST, back=(-4, -24), head=-14, wrist=(-0.06, 0.27, 0.20), elbow=(1, -0.1, -0.3), hand=(-1, 0.3, 0.3), low=0.12, feet=(0.17, 0.06))),
                            (0.36, dict(REST, back=(4, 14), head=8, wrist=(0.66, 0.06, 0.34), elbow=(0.3, -1, -0.3), hand=(1, 0.1, 0.1), low=0.05, feet=(0.19, 0.06))),
                            (0.66, dict(REST, back=(4, 12), head=8, wrist=(0.64, 0.02, 0.28), elbow=(0.3, -1, -0.3), hand=(1, 0.0, -0.1), low=0.05, feet=(0.19, 0.06))), (0.95, REST)],
    # Both fists over the head, and into the ground.
    ('korzan', 'kz_slam'): [(0.00, REST), (0.32, dict(REST, back=(6, 20), head=10, wrist=(0.10, -0.06, 0.92), elbow=(1, 0.4, 0), hand=(-0.3, -0.4, 1), low=0.0, feet=(0.17, 0.12))),
                            (0.40, dict(REST, back=(6, 20), head=8, wrist=(0.10, -0.08, 0.92), elbow=(1, 0.4, 0), hand=(-0.3, -0.4, 1), low=0.02, feet=(0.17, 0.12))),
                            (0.54, DOWN), (0.90, dict(DOWN, back=(-28, -66))), (1.30, REST)],
    # TOKMAR: both fists into the ground, then up to his full height.
    ('tokmar', 'tk_enter'): [(0.00, HIGH), (0.20, dict(OVER, back=(8, 22), wrist=(0.16, -0.10, 0.93))), (0.36, POUND), (0.60, dict(POUND, back=(-24, -58))),
                             (0.80, dict(BIG, back=(4, 20), head=10, wrist=(0.46, 0.06, 0.10), elbow=(0.5, -1, 0), hand=(0.3, 0.3, -0.8), feet=(0.17, 0.09))), (1.00, BIG)],
    # A blow with the right fist, and with the left one.
    ('tokmar', 'tk_punch_r'): [(0.00, READY), (0.09, WIND), (0.17, JAB), (0.27, dict(JAB, wrist=(0.03, 0.58, 0.32))), (0.50, READY)],
    ('tokmar', 'tk_punch_l'): [(0.00, READY), (0.09, other(WIND)), (0.17, other(JAB)), (0.27, other(dict(JAB, wrist=(0.03, 0.58, 0.32)))), (0.50, READY)],
    # Takes hold of a car, and up with it; lib/aliens/tokmar_powers.luau plays the rest again and again.
    ('tokmar', 'tk_lift'): [(0.00, READY), (0.14, dict(READY, back=(-10, -26), wrist=(0.24, 0.52, -0.22), hand=(-0.1, 1, -0.2))), (0.36, dict(OVER, back=(0, 6), wrist=(0.22, 0.42, 0.55), hand=(0, 0.6, 0.8))),
                            (0.60, OVER), (1.25, dict(OVER, back=(4, 21), wrist=(0.17, 0.06, 0.93))), (1.90, OVER), (2.40, OVER)],
    # Throws it.
    ('tokmar', 'tk_hurl'): [(0.00, OVER), (0.12, dict(OVER, back=(8, 34), wrist=(0.17, -0.20, 0.90))), (0.22, dict(OVER, back=(-8, -20), head=16, wrist=(0.16, 0.50, 0.56), hand=(0, 1, 0.3))),
                            (0.38, dict(OVER, back=(-10, -30), head=20, wrist=(0.17, 0.54, 0.05), hand=(0, 1, -0.6))), (0.70, READY)],
    # Both fists from high up into the ground.
    ('tokmar', 'tk_slam'): [(0.00, BIG), (0.30, dict(OVER, back=(8, 26), wrist=(0.16, -0.08, 0.95), feet=(0.18, 0.12))), (0.39, dict(OVER, back=(8, 28), wrist=(0.16, -0.10, 0.95), feet=(0.18, 0.12))),
                            (0.50, POUND), (0.80, dict(POUND, back=(-24, -58))), (1.20, BIG)],
    # Draws in his arms and his head.
    ('tokmar', 'tk_curl'): [(0.00, BIG), (0.12, dict(BIG, back=(0, 8), wrist=(0.46, 0.10, 0.16), low=0.08)), (0.30, dict(BIG, back=(-34, -80), head=-20, wrist=(0.08, 0.34, -0.34), elbow=(1, -0.2, 0), hand=(-0.4, 0, -1), low=0.44, feet=(0.16, 0.05))),
                            (0.60, dict(BIG, back=(-34, -80), head=-20, wrist=(0.08, 0.34, -0.34), elbow=(1, -0.2, 0), hand=(-0.4, 0, -1), low=0.44, feet=(0.16, 0.05)))],
    ('tokmar', 'tk_open'): [(0.00, dict(BIG, back=(0, -40), wrist=(0.10, 0.34, -0.20), elbow=(1, -0.2, 0))), (0.20, dict(BIG, back=(0, 14), head=8, wrist=(0.54, 0.06, 0.20), elbow=(0.3, -1, 0), hand=(0.6, 0.2, -0.5))), (0.60, BIG)],
    # Off the ground with both arms up, and down with both fists.
    ('tokmar', 'tk_leap'): [(0.00, BIG), (0.11, dict(BIG, back=(-10, -34), head=20, wrist=(0.34, -0.26, -0.10), low=0.30, feet=(0.18, 0.10))), (0.24, dict(FLING, back=(4, 10), low=0.0, feet=(0.12, 0.06))),
                            (0.60, FLING), (1.60, dict(FLING, back=(4, 20), wrist=(0.24, 0.02, 0.93))), (2.60, FLING)],
    # JEODON: crouches while the stone cracks, and stands up out of it with the blade to the side.
    ('jeodon', 'jd_enter'): [(0.00, HIGH), (0.18, SHUT), (0.44, dict(SHUT, back=(-13, -41), low=0.19)), (0.58, WIDE), (0.88, dict(WIDE, back=(4, 20), wrist=(0.60, 0.10, 0.12))), (1.15, REST)],
    # Flings splinters up and ahead with the blade.
    ('jeodon', 'jd_rain'): [(0.00, AIM), (0.10, dict(AIM, back=(0, 9), wrist=(0.36, -0.12, 0.76), elbow=(1, -0.4, -0.1), hand=(0.2, -0.1, 1), twist=32, wrist_l=(0.20, 0.34, 0.22))),
                            (0.19, dict(AIM, back=(0, -8), wrist=(0.12, 0.50, 0.66), elbow=(1, -0.2, -0.3), hand=(-0.05, 0.75, 0.75), twist=-28, wrist_l=(0.32, -0.08, 0.10), elbow_l=(0.3, -1, 0))),
                            (0.29, dict(AIM, back=(0, -9), wrist=(0.10, 0.52, 0.56), elbow=(1, -0.2, -0.3), hand=(-0.05, 0.9, 0.5), twist=-28, wrist_l=(0.32, -0.08, 0.10), elbow_l=(0.3, -1, 0))), (0.55, AIM)],
    # A cut from the right to the left, and one back.
    ('jeodon', 'jd_cut_r'): [(0.00, AIM), (0.08, dict(AIM, back=(0, 5), wrist=(0.48, -0.06, 0.54), elbow=(0.7, -1, -0.2), hand=(0.65, -0.1, 0.8), twist=38, wrist_l=(0.18, 0.36, 0.26))),
                             (0.15, dict(AIM, back=(0, -10), wrist=(-0.02, 0.54, 0.22), elbow=(1, -0.2, -0.3), hand=(-0.5, 0.95, -0.1), twist=-30, wrist_l=(0.34, -0.10, 0.12), elbow_l=(0.3, -1, 0))),
                             (0.23, dict(AIM, back=(0, -10), wrist=(-0.24, 0.36, 0.08), elbow=(1, 0.2, -0.3), hand=(-1, 0.25, -0.25), twist=-40, wrist_l=(0.36, -0.12, 0.12), elbow_l=(0.3, -1, 0))), (0.50, AIM)],
    ('jeodon', 'jd_cut_l'): [(0.00, AIM), (0.08, dict(AIM, back=(0, -4), wrist=(-0.24, 0.32, 0.26), elbow=(1, 0.2, -0.3), hand=(-1, 0.25, 0.2), twist=-38, wrist_l=(0.32, -0.06, 0.12), elbow_l=(0.3, -1, 0))),
                             (0.15, dict(AIM, back=(0, -4), wrist=(0.26, 0.56, 0.28), elbow=(1, -0.4, -0.3), hand=(0.35, 1, 0.05), twist=8, wrist_l=(0.28, 0.04, 0.14))),
                             (0.23, dict(AIM, back=(0, 2), wrist=(0.60, 0.18, 0.28), elbow=(0.6, -1, -0.3), hand=(1, 0.15, 0.05), twist=36, wrist_l=(0.22, 0.26, 0.20))), (0.50, AIM)],
    # The axe over the head, and down.
    ('jeodon', 'jd_chop'): [(0.00, AIM), (0.18, dict(AIM, back=(4, 22), head=6, wrist=(0.18, -0.08, 0.92), elbow=(1, 0.3, 0), hand=(0.05, -0.55, 0.85), twist=16, wrist_l=(0.24, 0.34, 0.36))),
                            (0.24, dict(AIM, back=(4, 24), head=4, wrist=(0.18, -0.10, 0.92), elbow=(1, 0.3, 0), hand=(0.05, -0.65, 0.8), twist=18, wrist_l=(0.24, 0.34, 0.36))),
                            (0.31, dict(AIM, back=(-16, -62), head=32, wrist=(0.10, 0.50, -0.32), elbow=(1, -0.2, 0.2), hand=(0, 0.45, -0.9), twist=-10, wrist_l=(0.34, -0.14, 0.10), elbow_l=(0.3, -1, 0))),
                            (0.52, dict(AIM, back=(-15, -60), head=30, wrist=(0.10, 0.50, -0.33), elbow=(1, -0.2, 0.2), hand=(0, 0.45, -0.9), twist=-10, wrist_l=(0.34, -0.14, 0.10), elbow_l=(0.3, -1, 0))), (0.85, AIM)],
    # Holds the arm out to look at it while the blade changes.
    ('jeodon', 'jd_change'): [(0.00, REST), (0.14, dict(REST, back=(0, 5), wrist=(0.50, 0.32, 0.26), elbow=(0.6, -1, -0.5), hand=(0.55, 0.75, 0.35), wrist_l=(0.30, 0.10, 0.02))),
                              (0.34, dict(REST, back=(0, 6), wrist=(0.52, 0.32, 0.30), elbow=(0.6, -1, -0.5), hand=(0.55, 0.75, 0.45), wrist_l=(0.30, 0.10, 0.02))), (0.60, REST)],
    # The left fist ahead, behind the shield; lib/aliens/jeodon_powers.luau plays the middle again and again.
    ('jeodon', 'jd_guard'): [(0.00, REST), (0.15, GUARD), (0.65, dict(GUARD, back=(0, 6), wrist_l=(0.08, 0.48, 0.31))), (1.10, GUARD), (1.55, dict(GUARD, back=(0, 6), wrist_l=(0.08, 0.48, 0.31))), (1.95, GUARD), (2.20, REST)],
    # Pulls the wall out of the ground with the left hand.
    ('jeodon', 'jd_wall'): [(0.00, REST), (0.13, dict(REST, back=(-6, -34), head=16, wrist=(0.40, -0.16, 0.06), wrist_l=(0.20, 0.46, -0.24), elbow_l=(1, -0.3, 0.2), hand_l=(-0.1, 0.8, -0.6), twist=-14)),
                            (0.26, dict(REST, back=(3, 15), head=4, wrist=(0.42, -0.14, 0.02), wrist_l=(0.18, 0.42, 0.78), elbow_l=(1, -0.1, -0.3), hand_l=(0, 0.35, 1), twist=12)),
                            (0.44, dict(REST, back=(3, 13), head=4, wrist=(0.42, -0.14, 0.02), wrist_l=(0.18, 0.40, 0.76), elbow_l=(1, -0.1, -0.3), hand_l=(0, 0.35, 1), twist=12)), (0.75, REST)],
    # The blade with both hands over the head, and into the ground.
    ('jeodon', 'jd_ring'): [(0.00, REST), (0.26, dict(REST, back=(6, 20), head=10, wrist=(0.09, -0.02, 0.92), elbow=(1, 0.4, 0), hand=(-0.05, -0.15, 1), feet=(0.17, 0.10))),
                            (0.34, dict(REST, back=(6, 22), head=8, wrist=(0.09, -0.04, 0.93), elbow=(1, 0.4, 0), hand=(-0.05, -0.15, 1), low=0.01, feet=(0.17, 0.10))),
                            (0.45, dict(DOWN, back=(-22, -52), wrist=(0.10, 0.52, -0.14), hand=(-0.03, 0.18, -1), low=0.36)), (0.88, dict(DOWN, back=(-20, -48), wrist=(0.10, 0.52, -0.14), hand=(-0.03, 0.18, -1), low=0.35)), (1.25, REST)],
    # CAKIN: down like a runner before the start, trembling, and up with his arms flung back. His back leans by itself.
    ('cakin', 'ck_enter'): [(0.00, HIGH), (0.16, SET), (0.30, dict(SET, back=(-26, -46), low=0.29)), (0.42, dict(SET, back=(-24, -40))), (0.55, FLUNG), (0.80, dict(FLUNG, back=(2, 20), wrist=(0.40, -0.26, -0.02))), (1.10, REST)],
    # Lays the time down with a flat hand.
    ('cakin', 'ck_slow'): [(0.00, REST), (0.10, dict(REST, back=(0, 8), wrist=(0.30, 0.34, 0.46), elbow=(1, -0.4, -0.3), hand=(0.0, 0.7, 0.7), twist=-6)), (0.24, dict(REST, back=(0, -4), wrist=(0.34, 0.44, 0.10), elbow=(1, -0.4, 0.2), hand=(0.05, 1, 0.1), twist=-14)),
                           (0.42, dict(REST, back=(0, -4), wrist=(0.35, 0.43, 0.08), elbow=(1, -0.4, 0.2), hand=(0.05, 1, 0.1), twist=-14)), (0.70, REST)],
    # Somebody MINZU tickles: they bend and turn away from him, now to this side and now to that, with their arms at their ribs.
    ('minzu', 'mz_tickled'): [(0.00, REST)] + [(0.16 + 0.21 * k, dict(LAUGH if k % 2 else other(LAUGH), low=0.05 + 0.05 * (k % 3), head=(-16, 14, 4)[k % 3], feet=(0.11 + 0.05 * (k % 2), 0.05 * (k % 3)))) for k in range(12)] + [(2.80, REST)],
    ('tokmar', 'tk_land'): [(0.00, FLING), (0.07, dict(POUND, low=0.42)), (0.30, POUND), (0.60, BIG)],
}


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def frame(along, front):
    """The three axes of a bone that points `along`, with its front as near `front` as can be."""
    x = unit(along)
    y = np.asarray(front, float)
    y = unit(y - x * (x @ y))
    return np.stack([x, y, np.cross(x, y)], 1)


def quat(m):
    q = np.array([1 + m[0, 0] - m[1, 1] - m[2, 2], 1 - m[0, 0] + m[1, 1] - m[2, 2], 1 - m[0, 0] - m[1, 1] + m[2, 2], 1 + np.trace(m)])
    k = int(np.argmax(q))
    x, y, z = m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1]
    a, b, c = m[0, 1] + m[1, 0], m[0, 2] + m[2, 0], m[1, 2] + m[2, 1]
    v = np.array([(q[0], a, b, x), (a, q[1], c, y), (b, c, q[2], z), (x, y, z, q[3])][k])
    return v / np.linalg.norm(v)


def tipped(degrees):
    """Up and ahead of somebody who leans back that far."""
    a = math.radians(degrees)
    return np.array([0, -math.sin(a), math.cos(a)]), np.array([0, math.cos(a), math.sin(a)])


def bend(a, b, one, two, way):
    """The joint between two bones from `a` to `b`, which points `way`; and where the second one ends."""
    d = b - a
    far = min(np.linalg.norm(d), one + two - 1e-4)
    d = unit(d)
    way = np.asarray(way, float)
    way = unit(way - d * (d @ way))
    forth = (one ** 2 - two ** 2 + far ** 2) / (2 * far)
    return a + d * forth + way * math.sqrt(max(0, one ** 2 - forth ** 2)), a + d * far, way


def between(keys, t):
    """The pose at `t`: from one to the next, at rest in each."""
    keys = [(at, whole(p)) for at, p in keys]
    for (t0, a), (t1, b) in zip(keys, keys[1:]):
        if t <= t1:
            k = min(1, max(0, (t - t0) / (t1 - t0)))
            k = k * k * (3 - 2 * k)
            return {name: np.asarray(a[name], float) * (1 - k) + np.asarray(b[name], float) * k for name in a}
    return {name: np.asarray(v, float) for name, v in keys[-1][1].items()}


def joint(on, at, name):
    """Where a bone starts, from where the one it hangs on starts and its axes."""
    p, base = at[on]
    if on == 'root' or on == 'pelvis' and not name.endswith('thigh'):
        return p
    side = 1 if name[0] == 'r' else -1
    if name.endswith('clavicle'):
        return p + base[:, 0] * 0.06 + base[:, 1] * 0.02 - base[:, 2] * 0.03 * side
    if name.endswith('thigh'):
        return p + base[:, 0] * 0.06 + base[:, 2] * 0.09 * side
    return p + base[:, 0] * LONG[on[2:] if on[1] == '_' else on]


def pose(p):
    """{bone: (where it starts, its axes)}, and how far the hips have sunk."""
    root = np.array((0, 0, -float(p['low'])))
    at = {'root': (root, np.eye(3))}

    def put(name, axes):
        at[name] = joint(ON[name], at, name), axes

    lean = lambda k: float(p['back'][0] + (p['back'][1] - p['back'][0]) * k)
    def turned(k):
        """Up and ahead of a part of the back: k is 0 at the hips, 1 at the shoulders."""
        up, front = tipped(lean(k))
        a = -math.radians(float(p['twist'])) * k
        return up, front * math.cos(a) + np.cross(up, front) * math.sin(a)
    for i, name in enumerate(SPINE):
        up, front = turned(i / 6)
        put(name, frame(-up if name == 'pelvis' else up, front))
    for i, name in enumerate(NECK):
        up, front = tipped(lean(1) + float(p['head']) * (i + 1) / 4)
        put(name, frame(up, front))
    up, front = turned(1)
    across = np.cross(front, up)
    for s in 'lr':
        side = np.array((1 if s == 'r' else -1, 1, 1))
        to, bent, points = [p[k + ('_l' if s == 'l' else '')] for k in ('wrist', 'elbow', 'hand')]
        # The shoulders go up with the arms.
        high = np.clip((to[2] - 0.45) / 0.5, 0, 1)
        put(s + '_clavicle', frame(across * 0.95 * side[0] + up * (0.45 * high - 0.05) - front * 0.12, front))
        shoulder = joint(s + '_clavicle', at, s + '_upperarm')
        elbow, wrist, way = bend(shoulder, to * side + (0, 0, root[2] * 0.5), LONG['upperarm'], LONG['forearm'], bent * side)
        for name, a, b in (('upperarm', shoulder, elbow), ('forearm', elbow, wrist)):
            put('%s_%s' % (s, name), frame(b - a, -way))  # an elbow bends to the front, away from where it points
        put(s + '_hand', frame(points * side, np.cross((1, 0, 0), points * side) + (0, 0, 1e-3)))
        hip = joint('pelvis', at, s + '_thigh')
        wide, ahead = p['feet']
        knee, ankle, way = bend(hip, np.array((wide, -ahead if s == 'r' else ahead, ANKLE)) * (side[0], 1, 1), LONG['thigh'], LONG['calf'], (0.12 * side[0], 1, 0))
        put(s + '_thigh', frame(knee - hip, way))
        put(s + '_calf', frame(ankle - knee, way))
        put(s + '_foot', frame((0, -0.05, -1), (side[0] * 0.18, 1, 0)))
    return at, root[2]


def tracks(keys):
    frames = int(round(keys[-1][0] * FPS)) + 1
    rows = [pose(between(keys, f / FPS)) for f in range(frames)]
    out = {(MOVER, clip.TURN): [(0, 0, -1, 0)], (MOVER, clip.PLACE): [(0, 0, 0)],
           (clip.joaat('skel_root'), clip.TURN): [(0, 0, 0, 1)], (clip.joaat('skel_root'), clip.PLACE): [(0, 0, z) for _, z in rows]}
    for name, on in ON.items():
        out[clip.joaat('skel_' + name), clip.TURN] = [quat(at[on][1].T @ at[name][1]) for at, _ in rows]
    return out, frames


def body(data):
    """{bone: (where it starts, its axes)} at each frame of a file, worked out from the file alone, the
    way the game does it."""
    got = list(clip.read(data)['clips'].values())[0]
    t, out = got['tracks'], []
    for f in range(got['frames']):
        at = {'root': (np.array(t[clip.joaat('skel_root'), clip.PLACE][f], float), np.eye(3))}
        for name, on in ON.items():
            x, y, z, r = t[clip.joaat('skel_' + name), clip.TURN][f]
            m = np.array([(1 - 2 * (y * y + z * z), 2 * (x * y - z * r), 2 * (x * z + y * r)), (2 * (x * y + z * r), 1 - 2 * (x * x + z * z), 2 * (y * z - x * r)),
                          (2 * (x * z - y * r), 2 * (y * z + x * r), 1 - 2 * (x * x + y * y))])
            at[name] = joint(on, at, name), at[on][1] @ m
        out.append(at)
    return out


# What the mod asks for, by the game's names: which bone, and how far along it and to its front.
SEEN = {'SKEL_Pelvis': ('pelvis', 0, 0), 'SKEL_Neck1': ('neck1', 0, 0), 'SKEL_Head': ('head', 0, 0)}
for _s in 'lr':
    for _name, _of in (('UpperArm', ('upperarm', 0, 0)), ('Forearm', ('forearm', 0, 0)), ('Hand', ('hand', 0, 0)), ('Finger11', ('hand', 0.10, 0.03)), ('Finger41', ('hand', 0.09, -0.03)),
                       ('Thigh', ('thigh', 0, 0)), ('Calf', ('calf', 0, 0)), ('Foot', ('foot', 0, 0)), ('Toe0', ('foot', 0.05, 0.13))):
        SEEN['SKEL_%s_%s' % (_s.upper(), _name)] = (_s + '_' + _of[0], *_of[1:])


def places(at):
    return {name: at[bone][0] + at[bone][1][:, 0] * x + at[bone][1][:, 1] * y for name, (bone, x, y) in SEEN.items()}


if __name__ == '__main__':
    lines = ['-- Made by model/moves.py: where the bones are in every frame of the clips, read back from the files.', '-- { right, ahead, up } from the middle of the hips, metres.', 'return {']
    for (folder, name), keys in CLIPS.items():
        made, frames = tracks(keys)
        data = clip.write(name, frames, made, FPS)
        os.makedirs(os.path.join(HERE, '..', 'stream', folder), exist_ok=True)
        with open(os.path.join(HERE, '..', 'stream', folder, name + '.zcd'), 'wb') as f:
            f.write(data)
        read = body(data)
        # The file says what was meant: 12 bits for every turn.
        off = max(np.linalg.norm(read[f][b][0] - pose(between(keys, f / FPS))[0][b][0]) for f in range(frames) for b in ON)
        assert off < 0.01, '%s: a bone is %.3f m from where it should be' % (name, off)
        lines.append('    %s = { fps = %d, frames = {' % (name, FPS))
        for at in read:
            lines.append('        { %s },' % ', '.join('%s = { %.3f, %.3f, %.3f }' % (k, *v) for k, v in places(at).items()))
        lines.append('    } },')
        print('%s: %d frames, %.0f KB, %.1f mm off' % (name, frames, len(data) / 1024, off * 1000))
    with open(os.path.join(HERE, '..', 'tests', 'clips.lua'), 'w', newline='\n') as f:
        f.write('\n'.join(lines + ['}', '']))
