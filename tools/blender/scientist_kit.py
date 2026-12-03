# Professor Posy (the Capsule Scientist), her Capsule Lab stand and the gacha capsule, from the
# user's character sheet: pink hair with yellow streaks in a messy bun, gold goggles with pink lenses
# pushed up on her head, round gold glasses, golden eyes, an atom-and-flower hair ornament, a brown
# choker, a yellow blouse with a ruffled jabot bow, a pink corset with brown harness straps, cream
# shorts, a long cream lab coat with pink lining and stripes, gold hexagon pattern and an atom on
# the back, pink gloves, cream lace-up boots with pink laces and soles, and a pink research notebook.
# Kid-friendly by the project's theme rules: NO flasks, vials, test tubes or beakers. Her belt holds
# little capsule pods, her earrings are crystals, and she holds a glowing resonance crystal.
#
# Run headless:  blender -b --factory-startup -P tools/blender/scientist_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/ScientistKit.glb (her: rigid single-colour pieces per bone), art/CapsuleLabKit.glb (the
# stand with the Capsule Reactor), art/CapsuleKit.glb (the two capsule halves), the .blend and previews.
#
# Naming (same as the Warlock, see warlock_kit.py): <Bone>_<Colour>. Bones: Hips (root), Torso, Head,
# ArmUL/ArmLL/ArmUR/ArmLR, LegUL/LegLL/LegUR/LegLR, Book (left hand), Crystal (over her right palm).
# Head_Shut = closed eyes. The stand: Stand_<Colour> static, Rings_<Colour> (armillary rings, spin),
# Balls_<Colour> (capsules inside the globe, jiggle), Crank_<Colour> (turns), HelixL_/HelixR_ (spin),
# Atom_<Colour> (the emblem's orbits, spin). Pivots: Keeper, Sign, Rings, Balls, Crank, HelixL, HelixR,
# Atom, Chute (where a capsule drops out), Tray (where it lands).
# The capsule: Top_<Colour> and Bot_<Colour>, radius 1, centred on Pivot_Origin; the seam is z = 0.
# All face -Y (Roblox LookVector), Z up, 1 unit = 1 stud; her left is +X.
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix
from math import sin, cos, pi

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kitlib import *  # noqa: F401,F403

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = argv[0] if argv else os.getcwd()
PREVIEW = argv[1] if len(argv) > 1 else os.path.join(ROOT, "art")
ART = os.path.join(ROOT, "art")
os.makedirs(PREVIEW, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

P = Kit("ScientistKit")
SIDES = {"L": 1.0, "R": -1.0}


def ring(bm, center, normal, r, rad, n=24, wave=None, segs=6):
    ax, ay, _ = frame_from(normal)
    c = Vector(center)
    pts = [c + (ax * cos(2 * pi * i / n) + ay * sin(2 * pi * i / n)) * (r + (wave(i / n) if wave else 0)) for i in range(n)]
    tube(bm, pts, rad, segs=segs, closed=True)


def disc(bm, center, normal, r, thick, n=24):
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    top = [bm.verts.new(c + (ax * cos(2 * pi * i / n) + ay * sin(2 * pi * i / n)) * r + az * thick / 2) for i in range(n)]
    bot = [bm.verts.new(c + (ax * cos(2 * pi * i / n) + ay * sin(2 * pi * i / n)) * r - az * thick / 2) for i in range(n)]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot[i], bot[j], top[j], top[i]))


def hexagon(bm, center, normal, r, rad, rot=0.0):
    ax, ay, _ = frame_from(normal)
    c = Vector(center)
    pts = [c + (ax * cos(rot + pi / 3 * i) + ay * sin(rot + pi / 3 * i)) * r for i in range(6)]
    tube(bm, pts, rad, segs=4, closed=True)


def atom(bm, center, normal, r, rad, nucleus_bm=None):
    """Three tilted elliptical orbits round a nucleus: the lab's emblem."""
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    for k in range(3):
        a = pi / 3 * k
        u = ax * cos(a) + ay * sin(a)
        v = (-ax * sin(a) + ay * cos(a))
        tube(bm, [c + u * (r * cos(2 * pi * i / 32)) + v * (r * 0.38 * sin(2 * pi * i / 32)) for i in range(32)], rad, segs=5, closed=True)
    if nucleus_bm is not None:
        ell(nucleus_bm, c, (r * 0.2, r * 0.2, r * 0.2), useg=12, vseg=8)


def flower(bm_petal, bm_heart, center, normal, r, n=5):
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    for k in range(n):
        a = 2 * pi * k / n
        d = ax * cos(a) + ay * sin(a)
        ell(bm_petal, c + d * r * 0.62, (r * 0.55, r * 0.36, r * 0.12), axes=(d, d.cross(az), az), useg=10, vseg=6)
    ell(bm_heart, c + az * r * 0.08, (r * 0.28, r * 0.28, r * 0.16), useg=10, vseg=6)


def crystal_drop(bm_gold, bm_gem, top, length, size):
    top = Vector(top)
    tube(bm_gold, [top, top - Vector((0, 0, length))], 0.012, segs=5)
    gem(bm_gem, top - Vector((0, 0, length + size * 0.9)), size * 0.5, size)


# ============================================================== HEAD (pivot: neck 5.3)
HZ = 5.88
HRAD = (0.41, 0.43, 0.53)


def face_taper(co):
    k = max(0.0, (HZ - co.z) / HRAD[2])
    s = 1.0 - 0.32 * k ** 1.5
    return (co.x * s, co.y * (1.0 - 0.12 * k ** 1.5), co.z)


def face_y(x, z, off=0.0):
    k = max(0.0, (HZ - z) / HRAD[2])
    sx = 1.0 - 0.32 * k ** 1.5
    sy = 1.0 - 0.12 * k ** 1.5
    q = 1 - (x / (HRAD[0] * sx)) ** 2 - ((z - HZ) / HRAD[2]) ** 2
    return -HRAD[1] * sy * math.sqrt(max(q, 0.0)) - off


ell(P("Head_Skin"), (0, 0, HZ), HRAD, useg=30, vseg=20, post=face_taper)
lathe(P("Head_Skin"), [(0.13, 5.16), (0.14, 5.5)], segs=14)  # neck
ell(P("Head_Skin"), (0, face_y(0, 5.79, -0.04), 5.79), (0.038, 0.045, 0.085), useg=10, vseg=8)  # nose
for s in SIDES.values():
    ell(P("Head_Skin"), (s * 0.41, 0.02, 5.86), (0.05, 0.08, 0.13), useg=10, vseg=8)  # ears
    # big golden eyes with a light catch, lashes
    ex, ez = s * 0.165, 5.9
    ell(P("Head_Eye"), (ex, face_y(ex, ez, -0.012), ez), (0.1, 0.03, 0.075), useg=16, vseg=8)
    ell(P("Head_Dark"), (ex + s * 0.005, face_y(ex, ez, 0.016), ez - 0.005), (0.048, 0.018, 0.058), useg=10, vseg=8)
    ell(P("Head_White"), (ex - s * 0.03, face_y(ex, ez, 0.03), ez + 0.03), (0.022, 0.01, 0.022), useg=8, vseg=6)
    lid = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.1, 0.12, t)
        z = ez + 0.065 + 0.025 * sin(pi * t) - 0.01 * t
        lid.append((x, face_y(x, z, 0.018), z))
    tube(P("Head_Dark"), lid, 0.02, segs=6, radfn=lambda t: 0.5 + 0.8 * t, flat=0.5)
    flick = Vector(lid[-1])
    tube(P("Head_Dark"), [flick, flick + Vector((s * 0.05, -0.01, 0.03))], 0.012, segs=5, radfn=lambda t: 1 - 0.8 * t)
    brow = []
    for k in range(7):
        t = k / 6
        x = ex + s * lerp(-0.09, 0.11, t)
        z = ez + 0.18 + 0.025 * sin(pi * t)
        brow.append((x, face_y(x, z, 0.02), z))
    tube(P("Head_Hair"), brow, 0.018, segs=6, flat=0.45)
    shut = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.1, 0.1, t)
        z = ez - 0.005 + 0.025 * sin(pi * t)  # happy closed-eye arcs
        shut.append((x, face_y(x, z, 0.03), z))
    tube(P("Head_Shut"), shut, 0.02, segs=6, flat=0.5)
    # rosy cheeks
    ell(P("Head_Blush"), (s * 0.24, face_y(s * 0.24, 5.74, -0.005), 5.74), (0.07, 0.012, 0.04), useg=10, vseg=6)
    # round gold glasses
    lc = Vector((ex, face_y(ex, ez, 0.07), ez))
    ring(P("Head_Gold"), lc, (0, -1, 0), 0.12, 0.012, n=28, segs=5)
    disc(P("Head_Lens"), lc + Vector((0, 0.005, 0)), (0, -1, 0), 0.115, 0.006)
    tube(P("Head_Gold"), [lc + Vector((s * 0.12, 0, 0)), Vector((s * 0.4, -0.12, ez + 0.02)), Vector((s * 0.42, 0.15, ez - 0.02))], 0.01, segs=5)
tube(P("Head_Gold"), [Vector((0.045, face_y(0.045, 5.92, 0.08), 5.92)), Vector((0, face_y(0, 5.94, 0.09), 5.94)), Vector((-0.045, face_y(-0.045, 5.92, 0.08), 5.92))], 0.01, segs=5)
# a bright smile
smile = []
for k in range(11):
    t = k / 10
    x = lerp(-0.1, 0.1, t)
    z = 5.6 + 0.03 * (2 * t - 1) ** 2
    smile.append((x, face_y(x, z, 0.004), z))
tube(P("Head_Mouth"), smile, 0.014, segs=6)
# brown leather choker with a gold heart-gem
lathe(P("Head_Leather"), [(0.145, 5.3), (0.15, 5.33), (0.15, 5.41), (0.145, 5.44)], segs=20)
gem(P("Head_Gem"), (0, -0.16, 5.33), 0.03, 0.05)
ell(P("Head_Gold"), (0, -0.155, 5.39), (0.03, 0.02, 0.03), useg=8, vseg=6)
# crystal earrings (her sheet has little vials: crystals instead)
for s in SIDES.values():
    stud = Vector((s * 0.43, -0.01, 5.74))
    ell(P("Head_Gold"), stud, (0.03, 0.03, 0.03))
    crystal_drop(P("Head_Gold"), P("Head_Gem"), stud + Vector((0, 0, -0.03)), 0.1, 0.07)

# hair: soft pink waves framing the face, yellow streaks, a messy bun on top
bm = P("Head_Hair")
ell(bm, (0, 0.05, 5.97), (0.47, 0.48, 0.5), useg=28, vseg=16)
LOCKS = [
    # (start, mid, end, radius, colour); fringe parted to her right, wavy side locks to the jaw
    ((0.05, -0.3, 6.38), (0.24, -0.47, 6.15), (0.38, -0.44, 5.95), 0.12, "Hair"),
    ((-0.08, -0.32, 6.38), (-0.25, -0.47, 6.18), (-0.33, -0.45, 5.98), 0.11, "Hair"),
    ((0.0, -0.36, 6.42), (0.06, -0.5, 6.25), (0.12, -0.5, 6.08), 0.09, "Yellow"),
    ((0.36, -0.2, 6.25), (0.5, -0.3, 5.85), (0.44, -0.28, 5.45), 0.12, "Hair"),
    ((-0.36, -0.2, 6.25), (-0.5, -0.3, 5.85), (-0.45, -0.28, 5.45), 0.12, "Hair"),
    ((0.42, -0.05, 6.1), (0.53, -0.12, 5.6), (0.47, -0.08, 5.15), 0.11, "Yellow"),
    ((-0.42, -0.05, 6.1), (-0.54, -0.12, 5.6), (-0.48, -0.06, 5.18), 0.11, "Hair"),
    ((0.42, 0.18, 6.1), (0.55, 0.22, 5.55), (0.46, 0.28, 5.1), 0.14, "Hair"),
    ((-0.42, 0.18, 6.1), (-0.55, 0.22, 5.55), (-0.46, 0.28, 5.1), 0.14, "Hair"),
    ((0.18, 0.42, 6.1), (0.25, 0.55, 5.55), (0.2, 0.48, 5.12), 0.14, "Hair"),
    ((-0.18, 0.42, 6.1), (-0.25, 0.55, 5.55), (-0.2, 0.48, 5.12), 0.14, "Yellow"),
    ((0.0, 0.46, 6.15), (0.0, 0.58, 5.6), (0.03, 0.5, 5.15), 0.15, "Hair"),
]
for a, b, c, r, col in LOCKS:
    a, b, c = Vector(a), Vector(b), Vector(c)
    pts = [a.lerp(b, t / 4) if t <= 4 else b.lerp(c, (t - 4) / 4) for t in range(9)]
    # a little wave along each lock
    pts = [p + Vector((0.018 * sin(i * 0.9), 0, 0)) for i, p in enumerate(pts)]
    tube(P("Head_" + col), pts, r, segs=10, radfn=lambda t: 1.0 - 0.85 * t ** 1.2, flat=0.6)
# messy bun: a cluster of puffs on the crown, a few loose loops
BUN = Vector((0, 0.18, 6.5))
for (dx, dy, dz, rr) in ((0, 0, 0, 0.26), (0.17, -0.05, 0.06, 0.18), (-0.18, 0.02, 0.05, 0.18), (0.05, 0.15, 0.1, 0.17), (-0.06, -0.12, 0.14, 0.15), (0.1, 0.05, 0.2, 0.14)):
    ell(P("Head_Hair"), BUN + Vector((dx, dy, dz)), (rr, rr, rr * 0.85), useg=14, vseg=10)
for k in range(5):
    a = 2 * pi * k / 5 + 0.3
    base_ = BUN + Vector((0.2 * cos(a), 0.2 * sin(a), 0.05))
    tip = base_ + Vector((0.18 * cos(a), 0.18 * sin(a), 0.12 + 0.05 * (k % 2)))
    tube(P("Head_Yellow" if k == 2 else "Head_Hair"), [base_, base_.lerp(tip, 0.5) + Vector((0, 0, 0.08)), tip], 0.05, segs=8, radfn=lambda t: 1 - 0.8 * t)
# goggles pushed up on her head: gold rims, pink lenses, brown strap round the head
for s in SIDES.values():
    gc = Vector((s * 0.2, -0.3, 6.3))
    nrm = Vector((s * 0.25, -0.75, 0.6)).normalized()
    lathe_bm = P("Head_Gold")
    ring(lathe_bm, gc, nrm, 0.15, 0.035, n=28, segs=8)
    ring(lathe_bm, gc - nrm * 0.06, nrm, 0.14, 0.03, n=28, segs=6)
    disc(P("Head_Lens"), gc + nrm * 0.01, nrm, 0.13, 0.02)
    for k in range(6):  # rivets
        ax_, ay_, _ = frame_from(nrm)
        a = 2 * pi * k / 6
        ell(P("Head_Gold"), gc + (ax_ * cos(a) + ay_ * sin(a)) * 0.17 + nrm * 0.02, (0.02, 0.02, 0.02), useg=6, vseg=4)
tube(P("Head_Gold"), [Vector((0.06, -0.33, 6.33)), Vector((0, -0.35, 6.35)), Vector((-0.06, -0.33, 6.33))], 0.025, segs=6)
strap = [Vector((0.48 * cos(a), 0.5 * sin(a) + 0.02, 6.18 + 0.1 * cos(a) ** 2)) for a in [-0.3 - (pi + 0.0) * i / 20 for i in range(21)]]
strap = [Vector((-p.x, p.y, p.z)) for p in strap]
tube(P("Head_Leather"), [Vector((0.33, -0.27, 6.27))] + [Vector((0.49 * cos(a), 0.5 * sin(a) + 0.03, 6.2)) for a in [-0.6 + (pi + 1.2) * i / 20 for i in range(21)]] + [Vector((-0.33, -0.27, 6.27))], 0.03, segs=6, flat=0.4)
# hair ornament: a pink flower with a gold atom, on the bun's left side, and a ribbon
HO = BUN + Vector((0.3, -0.12, 0.05))
flower(P("Head_Flower"), P("Head_Gold"), HO, (0.6, -0.8, 0.2), 0.16)
atom(P("Head_Gold"), HO + Vector((0.08, 0.06, 0.18)), (0.4, -0.8, 0.3), 0.14, 0.008, P("Head_Gem"))
for k, sw in enumerate((0.12, -0.05)):
    pts = [HO + Vector((0.02 + sw * t, 0.08 * t, -0.05 - 0.45 * t)) for t in [i / 8 for i in range(9)]]
    tube(P("Head_Flower"), pts, 0.04, segs=6, flat=0.25, radfn=lambda t: 1 - 0.3 * t)

# ============================================================== TORSO (pivot: waist 3.75)
CHEST = [(0.32, 3.58), (0.3, 3.8), (0.33, 4.1), (0.4, 4.45), (0.43, 4.75), (0.42, 4.95), (0.27, 5.12), (0.14, 5.22)]
YS = 0.68


def chest_r(z):
    for (r0, z0), (r1, z1) in zip(CHEST, CHEST[1:]):
        if z0 <= z <= z1:
            return lerp(r0, r1, (z - z0) / (z1 - z0))
    return CHEST[0][0] if z < CHEST[0][1] else CHEST[-1][0]


def on_chest(x, z, off=0.012):
    r = chest_r(z)
    return (x, -YS * math.sqrt(max(r * r - x * x, 0.0)) - off, z)


lathe(P("Torso_Yellow"), CHEST, segs=30, ys=YS)  # yellow blouse
# pink corset over the middle, with laced front and brown harness straps
CORSET = [(0.335, 3.56), (0.325, 3.8), (0.35, 4.1), (0.41, 4.42), (0.43, 4.52)]
lathe(P("Torso_Pink"), CORSET, segs=30, ys=YS, cap=False)
for z in (3.62, 4.47):
    lathe(P("Torso_Rose"), [(chest_r(z) + 0.035, z - 0.03), (chest_r(z) + 0.045, z), (chest_r(z) + 0.035, z + 0.03)], segs=30, ys=YS)
for k in range(5):  # front lacing
    z = lerp(3.68, 4.38, k / 4)
    a, b = Vector(on_chest(0.06, z, 0.035)), Vector(on_chest(-0.06, z + 0.09, 0.035))
    tube(P("Torso_Gold"), [a, b], 0.01, segs=4)
    tube(P("Torso_Gold"), [Vector(on_chest(-0.06, z, 0.035)), Vector(on_chest(0.06, z + 0.09, 0.035))], 0.01, segs=4)
for z in (3.92, 4.25):  # harness bands with gold buckles
    lathe(P("Torso_Leather"), [(chest_r(z) + 0.045, z - 0.045), (chest_r(z) + 0.055, z), (chest_r(z) + 0.045, z + 0.045)], segs=30, ys=YS)
    for s in SIDES.values():
        bp = Vector(on_chest(s * 0.2, z, 0.06))
        box(P("Torso_Gold"), bp, (0.08, 0.025, 0.1), bevel=0.01)
for s in SIDES.values():  # shoulder straps
    pts = [Vector(on_chest(s * lerp(0.2, 0.17, t), lerp(4.25, 5.0, t), 0.05)) for t in [i / 6 for i in range(7)]]
    pts += [Vector((s * 0.17, 0.05, 5.12)), Vector((s * 0.2, 0.28, 4.9)), Vector((s * 0.22, 0.3, 4.25))]
    tube(P("Torso_Leather"), pts, 0.025, segs=5, flat=0.35)
# the ruffled jabot and a big yellow bow at the collar
for k in range(4):
    z = 5.02 - 0.12 * k
    w = 0.09 + 0.03 * k
    p = Vector(on_chest(0, z, 0.06))
    for s in (-1, 1):
        ell(P("Torso_Yellow"), p + Vector((s * w * 0.5, -0.02, 0)), (w * 0.7, 0.05, 0.07), axes=frame_from((s * 0.3, -1, 0.5)), useg=12, vseg=6,
            post=lambda co, z=z: (co.x, co.y, co.z + 0.012 * sin(co.x * 60)))
BW = Vector(on_chest(0, 5.08, 0.1))
for s in (-1, 1):
    ell(P("Torso_Yellow"), BW + Vector((s * 0.12, 0, 0.02)), (0.13, 0.05, 0.08), axes=frame_from((s * 0.2, -1, 0.2)), useg=12, vseg=8)
ell(P("Torso_Gold"), BW + Vector((0, -0.03, 0)), (0.05, 0.04, 0.05), useg=10, vseg=6)
gem(P("Torso_Gem"), BW + Vector((0, -0.07, 0)), 0.03, 0.04, axis=(0, -1, 0))


# lab coat over the shoulders, open down the front
def coat_pt(u, v, grow=0.0):
    a = lerp(-pi + 0.62, pi - 0.62, u)  # a = 0 at the back
    z = lerp(5.12, 3.55, v)
    r = chest_r(z) + 0.055 + grow + 0.05 * v
    sh = smoothstep(4.55, 5.1, z) * 0.12 * abs(sin(a))  # broad at the shoulders
    return ((r + sh) * sin(a), YS * (r + sh) * cos(a) * 1.05 + 0.02, z)


solid_sheet(P("Torso_Cream"), coat_pt, 40, 10, 0.03)
solid_sheet(P("Torso_Pink"), lambda u, v: coat_pt(u, v, -0.035), 40, 10, 0.01)
for u in (0.0, 1.0):  # pink lapels with a gold edge
    tube(P("Torso_Pink"), [coat_pt(u, j / 10, 0.02) for j in range(11)], 0.05, segs=6, flat=0.35)
    tube(P("Torso_Gold"), [coat_pt(u, j / 10, 0.045) for j in range(11)], 0.014, segs=5)
# turned-down collar
def collar_pt(u, v):
    a = lerp(-pi + 0.7, pi - 0.7, u)
    r = 0.24 + 0.2 * v
    return (r * sin(a), YS * r * cos(a) * 1.1 + 0.03, 5.2 + 0.08 * (1 - v) - 0.18 * v * (1 - abs(cos(a))))


solid_sheet(P("Torso_Cream"), collar_pt, 30, 4, 0.025)
tube(P("Torso_Gold"), edge_pts(collar_pt, 40, 1.0), 0.012, segs=5)
# ID badge on a gold clip, left chest
badge = Vector(coat_pt(0.82, 0.35, 0.03))
box(P("Torso_White"), badge + Vector((0, -0.01, 0)), (0.13, 0.015, 0.17), bevel=0.01)
box(P("Torso_Pink"), badge + Vector((0, -0.02, 0.04)), (0.11, 0.01, 0.05), bevel=0.0)
box(P("Torso_Gold"), badge + Vector((0, -0.01, 0.1)), (0.05, 0.02, 0.04), bevel=0.005)
# gold atom on the coat's back
atom(P("Torso_Gold"), (0, 0.42, 4.45), (0, 1, 0), 0.22, 0.014, P("Torso_Gem"))
# pink stripes down the coat's sides
for u in (0.2, 0.8):
    tube(P("Torso_Pink"), [coat_pt(u, j / 10, 0.012) for j in range(11)], 0.035, segs=5, flat=0.25)

# ============================================================== HIPS (root pivot 3.55)
WAIST = 3.6
# cream shorts (with a gentle flare) and the brown utility belt with capsule pods and pouches
lathe(P("Hips_Ivory"), [(0.335, WAIST + 0.02), (0.36, 3.35), (0.4, 3.05), (0.41, 2.9), (0.15, 2.88)], segs=30, ys=0.78)
for s in SIDES.values():
    lathe(P("Hips_Ivory"), [(0.19, 2.92), (0.2, 2.75), (0.19, 2.68)], segs=16, cx=s * 0.2)
lathe(P("Hips_Leather"), [(0.36, 3.42), (0.38, 3.45), (0.38, 3.55), (0.36, 3.58)], segs=36, ys=0.78)
box(P("Hips_Gold"), (0, -0.31, 3.5), (0.16, 0.04, 0.13), bevel=0.02)
box(P("Hips_Leather"), (0, -0.335, 3.5), (0.08, 0.02, 0.07), bevel=0.0)
for k, (a, col) in enumerate(((0.55, "Pink"), (0.85, "Yellow"), (1.15, "Pink"), (-0.55, "Yellow"), (-0.85, "Pink"))):
    # little capsule pods clipped to the belt
    p = Vector((0.39 * sin(a + pi), 0.78 * 0.39 * cos(a + pi) - 0.02, 3.4))
    d = Vector((sin(a + pi), 0.78 * cos(a + pi), 0)).normalized()
    ell(P("Hips_" + col), p + d * 0.05 + Vector((0, 0, -0.02)), (0.05, 0.05, 0.1), useg=12, vseg=8, post=lambda co: (co.x, co.y, co.z))
    ell(P("Hips_White"), p + d * 0.05 + Vector((0, 0, 0.06)), (0.051, 0.051, 0.05), useg=12, vseg=6)
    ring(P("Hips_Gold"), p + d * 0.05 + Vector((0, 0, 0.03)), (0, 0, 1), 0.052, 0.01, n=14, segs=4)
for s in SIDES.values():  # pouches on the hips
    pc = Vector((s * 0.36, -0.05, 3.3))
    box(P("Hips_Pink"), pc, (0.1, 0.22, 0.2), bevel=0.03)
    box(P("Hips_Rose"), pc + Vector((s * 0.02, 0, 0.08)), (0.09, 0.23, 0.07), bevel=0.02)
    ell(P("Hips_Gold"), pc + Vector((s * 0.055, -0.02, 0.05)), (0.02, 0.025, 0.025), useg=6, vseg=4)


# the long lab coat skirt: open front, pink lining, gold edge, pink stripes, gold hex pattern
def skirt_pt(u, v, shrink=0.0, hem=0.85):
    a = lerp(-pi + 0.55, pi - 0.55, u)  # a = 0 at the back
    back = (cos(a) + 1) / 2
    r = 0.44 + (0.42 + 0.18 * back) * v ** 0.9 - shrink
    z = lerp(WAIST, hem - 0.15 * back, v)
    return (r * sin(a), 0.82 * r * cos(a) + 0.03, z + 0.03 * v * sin(9 * a))


solid_sheet(P("Hips_Cream"), skirt_pt, 80, 14, 0.03)
solid_sheet(P("Hips_Pink"), lambda u, v: skirt_pt(u, v, 0.035, 0.85), 80, 14, 0.012)
tube(P("Hips_Gold"), edge_pts(lambda u, v: skirt_pt(u, v, -0.014), 100, 1.0), 0.022, segs=6, flat=0.6)
for u in (0.0, 1.0):
    tube(P("Hips_Pink"), [skirt_pt(u, j / 14, -0.02) for j in range(15)], 0.05, segs=6, flat=0.35)
    tube(P("Hips_Gold"), [skirt_pt(u, j / 14, -0.04) for j in range(15)], 0.014, segs=5)
for u in (0.18, 0.5, 0.82):
    tube(P("Hips_Pink"), [skirt_pt(u, j / 14, -0.012) for j in range(15)], 0.04, segs=5, flat=0.25)
# hexagon pattern near the hem (a honeycomb patch on each front panel and the back)
for u0 in (0.08, 0.92, 0.42, 0.58):
    for (du, dv) in ((0, 0), (0.035, 0.07), (-0.035, 0.07), (0, 0.14), (0.07, 0.0)):
        u, v = u0 + du * (1 if u0 < 0.5 else -1), 0.68 + dv
        c = Vector(skirt_pt(u, v, -0.02))
        nrm = Vector((c.x, c.y / 0.82, 0)).normalized()
        hexagon(P("Hips_Gold"), c, nrm, 0.085, 0.009, rot=pi / 6)
        if (du + dv) == 0.07:
            disc(P("Hips_Blush"), c - nrm * 0.004, nrm, 0.07, 0.006, n=6)
# two pink ribbons hanging at the back
for s in (1, -1):
    pts = [Vector((s * 0.12 + s * 0.05 * t, 0.42 + 0.12 * t, WAIST - 0.1 - 1.7 * t)) + Vector((0.03 * sin(t * 8), 0, 0)) for t in [i / 12 for i in range(13)]]
    tube(P("Hips_Rose"), pts, 0.07, segs=8, flat=0.2, radfn=lambda t: 1 - 0.25 * t)

# ============================================================== ARMS (coat sleeves, pink gloves)
SH = {s: Vector((sv * 0.56, 0.03, 4.9)) for s, sv in SIDES.items()}
EL = {s: Vector((sv * 0.66, 0.03, 4.12)) for s, sv in SIDES.items()}
WR = {s: Vector((sv * 0.7, -0.01, 3.4)) for s, sv in SIDES.items()}
for s, sv in SIDES.items():
    up, lo = "ArmU" + s, "ArmL" + s
    axis = (EL[s] - SH[s]).normalized()
    fx, fy, fz = frame_from(axis)
    ell(P(up + "_Cream"), SH[s].lerp(EL[s], 0.45), (0.17, 0.17, 0.5), axes=(fx, fy, fz), useg=20, vseg=12)
    ell(P(up + "_Cream"), SH[s] + Vector((0, 0, 0.02)), (0.2, 0.19, 0.17), useg=16, vseg=10)  # shoulder puff
    tube(P(up + "_Pink"), [SH[s].lerp(EL[s], t) + fx * 0.165 * (1 if sv > 0 else -1) for t in (0.1, 0.9)], 0.03, segs=5, flat=0.35)
    # strap with a buckle round the upper arm
    ring(P(up + "_Leather"), SH[s].lerp(EL[s], 0.55), axis, 0.17, 0.025, n=20, segs=5)
    box(P(up + "_Gold"), SH[s].lerp(EL[s], 0.55) + Vector((sv * 0.17, -0.02, 0)), (0.03, 0.07, 0.07), bevel=0.01)
    # rolled sleeve: cream forearm sleeve to mid-forearm with a pink-and-gold cuff
    ax2 = (WR[s] - EL[s]).normalized()
    L = (WR[s] - EL[s]).length
    gx, gy, gz = frame_from(ax2)
    bm = P(lo + "_Cream")
    st = len(bm.verts)
    lathe(bm, [(0.15, -0.05), (0.15, 0.2), (0.17, 0.45)], segs=20, cap=False)
    bm.verts.ensure_lookup_table()
    for vtx in bm.verts[st:]:
        co = vtx.co.copy()
        vtx.co = EL[s] + gx * co.x + gy * co.y + gz * (co.z * L)
    ring(P(lo + "_Pink"), EL[s] + ax2 * 0.46 * L, ax2, 0.18, 0.045, n=24, segs=6)
    ring(P(lo + "_Gold"), EL[s] + ax2 * 0.52 * L, ax2, 0.17, 0.015, n=24, segs=5)
    # pink glove from mid-forearm, cuffed, and the hand
    tube(P(lo + "_Glove"), [EL[s] + ax2 * 0.45 * L, WR[s]], 0.075, segs=12, radfn=lambda t: 1.0 - 0.1 * t)
    ring(P(lo + "_Glove"), EL[s] + ax2 * 0.62 * L, ax2, 0.09, 0.03, n=18, segs=6)
    hand = WR[s] + Vector((sv * 0.005, -0.01, -0.13))
    ell(P(lo + "_Glove"), hand, (0.05, 0.09, 0.13), useg=14, vseg=10)
    ell(P(lo + "_Glove"), hand + Vector((-sv * 0.035, -0.08, 0.05)), (0.028, 0.028, 0.065), axes=frame_from((0, -0.5, -1)), useg=10, vseg=6)
    ring(P(lo + "_Gold"), WR[s] + ax2 * 0.02, ax2, 0.08, 0.012, n=16, segs=4)

# the research notebook in her left hand: pink cover, gold corners and atom, cream pages
HANDL = WR["L"] + Vector((0.005, -0.01, -0.13))
BK = HANDL + Vector((0.03, -0.12, 0.1))
BR = Matrix.Rotation(-0.35, 3, "Z") @ Matrix.Rotation(0.25, 3, "X")
bx, by, bz = BR @ Vector((1, 0, 0)), BR @ Vector((0, 1, 0)), BR @ Vector((0, 0, 1))


def bbox(bm, c, sx, sy, sz, bev=0.01):
    st = len(bm.verts)
    box(bm, (0, 0, 0), (sx, sy, sz), bevel=bev)
    bm.verts.ensure_lookup_table()
    for v in bm.verts[st:]:
        co = v.co.copy()
        v.co = c + bx * co.x + by * co.y + bz * co.z


bbox(P("Book_Pink"), BK, 0.08, 0.5, 0.66, 0.02)
bbox(P("Book_Cream"), BK + bx * 0.004 - by * 0.01, 0.07, 0.47, 0.62, 0.0)
for dy in (-0.23, 0.23):
    for dz in (-0.31, 0.31):
        bbox(P("Book_Gold"), BK + by * dy + bz * dz + bx * 0.0, 0.09, 0.06, 0.06, 0.01)
atom(P("Book_Gold"), BK + bx * 0.045, bx, 0.15, 0.01, P("Book_Gem"))
tube(P("Book_Gold"), [BK + bx * 0.045 + by * 0.2 + bz * 0.27, BK + bx * 0.045 - by * 0.2 + bz * 0.27], 0.008, segs=4)
tube(P("Book_Gold"), [BK + bx * 0.045 + by * 0.2 - bz * 0.27, BK + bx * 0.045 - by * 0.2 - bz * 0.27], 0.008, segs=4)
# a ribbon bookmark
tube(P("Book_Rose"), [BK + by * 0.1 + bz * 0.33, BK + by * 0.12 + bz * 0.38 - bx * 0.02, BK + by * 0.16 + bz * 0.25 - bx * 0.05, BK + by * 0.15 + bz * 0.12 - bx * 0.06], 0.02, segs=5, flat=0.3)

# the resonance crystal floating over her right palm (the game bobs and spins it)
HANDR = WR["R"] + Vector((-0.005, -0.01, -0.13))
CC = HANDR + Vector((-0.02, -0.14, 0.5))
gem(P("Crystal_Gem"), CC, 0.13, 0.22)
for (dx, dy, h, r, tilt) in ((0.1, 0.03, 0.18, 0.06, 0.5), (-0.09, -0.02, 0.16, 0.055, -0.45), (0.0, 0.08, 0.14, 0.05, 0.2)):
    d = Vector((sin(tilt), 0, cos(tilt)))
    gem(P("Crystal_Gem"), CC + Vector((dx, dy, -0.12)) + d * h * 0.4, r, h * 0.5, axis=tuple(d))
for tilt in (0.4, -0.6):
    R = Matrix.Rotation(tilt, 3, "X") @ Matrix.Rotation(0.4, 3, "Y")
    tube(P("Crystal_Gold"), [CC + R @ Vector((0.27 * cos(2 * pi * i / 36), 0.27 * sin(2 * pi * i / 36), 0)) for i in range(36)], 0.012, segs=5, closed=True)

# ============================================================== LEGS (cream lace-up boots)
for s, sv in SIDES.items():
    cx = sv * 0.2
    lathe(P("LegU" + s + "_Skin"), [(0.15, 2.95), (0.16, 2.6), (0.14, 2.2), (0.12, 1.9)], segs=16, cx=cx)
    BOOT = [(0.135, 1.75), (0.135, 1.45), (0.12, 1.0), (0.105, 0.6), (0.11, 0.3), (0.12, 0.2)]
    lathe(P("LegL" + s + "_Skin"), [(0.12, 1.96), (0.125, 1.7)], segs=16, cx=cx)
    lathe(P("LegL" + s + "_Cream"), BOOT, segs=20, cx=cx)
    lathe(P("LegL" + s + "_Cream"), [(0.16, 1.62), (0.175, 1.72), (0.17, 1.82), (0.14, 1.84)], segs=20, cx=cx)  # folded cuff
    ell(P("LegL" + s + "_Cream"), (cx, -0.1, 0.17), (0.12, 0.26, 0.13), useg=18, vseg=10, post=lambda co: (co.x, co.y, max(co.z, 0.1)))
    # chunky pink sole and heel
    ell(P("LegL" + s + "_Pink"), (cx, -0.08, 0.06), (0.135, 0.29, 0.07), useg=18, vseg=8, post=lambda co: (co.x, co.y, min(max(co.z, 0.0), 0.11)))
    box(P("LegL" + s + "_Pink"), (cx, 0.09, 0.08), (0.2, 0.18, 0.16), bevel=0.03)
    # pink laces criss-crossing up the front, gold eyelets
    for k in range(7):
        z = lerp(0.35, 1.55, k / 6)
        r = 0.115 if z < 1.0 else 0.13
        a1, a2 = Vector((cx + 0.05, -r - 0.012, z)), Vector((cx - 0.05, -r - 0.012, z + 0.17))
        if k < 6:
            tube(P("LegL" + s + "_Lace"), [a1, a2], 0.013, segs=4)
            tube(P("LegL" + s + "_Lace"), [Vector((cx - 0.05, -r - 0.012, z)), Vector((cx + 0.05, -r - 0.012, z + 0.17))], 0.013, segs=4)
        for dx in (-0.055, 0.055):
            ell(P("LegL" + s + "_Gold"), (cx + dx, -r - 0.008, z), (0.016, 0.012, 0.016), useg=6, vseg=4)
    # a bow at the top of the laces
    tp = Vector((cx, -0.15, 1.6))
    for d in (-1, 1):
        ell(P("LegL" + s + "_Lace"), tp + Vector((d * 0.06, -0.01, 0.02)), (0.06, 0.02, 0.035), useg=8, vseg=6)
    # gold buckle strap at the ankle
    lathe(P("LegL" + s + "_Leather"), [(0.115, 0.42), (0.125, 0.45), (0.125, 0.5), (0.115, 0.53)], segs=20, cx=cx)
    box(P("LegL" + s + "_Gold"), (cx + sv * 0.12, -0.03, 0.475), (0.03, 0.08, 0.08), bevel=0.01)

for name, p in {
    "Origin": (0, 0, 0), "Hips": (0, 0, 3.55), "Torso": (0, 0, 3.75), "Head": (0, 0, 5.3),
    "ArmUL": tuple(SH["L"]), "ArmLL": tuple(EL["L"]), "ArmUR": tuple(SH["R"]), "ArmLR": tuple(EL["R"]),
    "LegUL": (0.2, 0, 2.95), "LegLL": (0.2, 0, 1.9), "LegUR": (-0.2, 0, 2.95), "LegLR": (-0.2, 0, 1.9),
    "Book": tuple(BK), "Crystal": tuple(CC),
}.items():
    P.pivot(name, p)

# ============================================================== THE CAPSULE LAB (stand)
S = Kit("CapsuleLabKit")
DAIS = 0.6
# hexagonal dais: cream with a pink band, gold trims, honeycomb inlay
lathe(S("Stand_Cream"), [(0.02, 0.0), (6.0, 0.0), (6.0, 0.3), (5.4, 0.32), (5.4, DAIS), (0.02, DAIS)], segs=6)
lathe(S("Stand_Pink"), [(5.98, 0.08), (6.04, 0.1), (6.04, 0.22), (5.98, 0.24)], segs=6)
lathe(S("Stand_Gold"), [(5.38, DAIS), (5.38, DAIS + 0.035), (5.46, DAIS + 0.035), (5.46, DAIS)], segs=6)
for r in (1.0, 1.9):
    hexagon(S("Stand_Gold"), (0, -0.6, DAIS + 0.01), (0, 0, 1), r, 0.03, rot=0)
for q in range(-3, 4):
    for rr in range(-3, 4):
        x = 0.9 * 1.5 * q
        y = 0.9 * math.sqrt(3) * (rr + q / 2) - 0.6
        if math.hypot(x, y + 0.6) > 4.3 or math.hypot(x, y + 0.6) < 2.1:
            continue
        hexagon(S("Stand_Gold"), (x, y, DAIS + 0.01), (0, 0, 1), 0.82, 0.02, rot=0)
        if (q + rr) % 3 == 0:
            disc(S("Stand_Blush"), (x, y, DAIS + 0.004), (0, 0, 1), 0.7, 0.01, n=6)
# the back panel: an arched board with a hex grid and the big atom emblem (its orbits spin)
BY = 3.2
box(S("Stand_Cream"), (0, BY, DAIS + 2.7), (6.6, 0.35, 5.4), bevel=0.1)
arch = [Vector((3.3 * cos(a), BY, DAIS + 5.4 + 1.1 * sin(a))) for a in [pi * i / 24 for i in range(25)]]
fan = S("Stand_Cream")
c0 = fan.verts.new(Vector((0, BY - 0.17, DAIS + 5.4)))
c1 = fan.verts.new(Vector((0, BY + 0.17, DAIS + 5.4)))
front = [fan.verts.new(p + Vector((0, -0.17, 0))) for p in arch]
back = [fan.verts.new(p + Vector((0, 0.17, 0))) for p in arch]
for i in range(24):
    fan.faces.new((c0, front[i + 1], front[i]))
    fan.faces.new((c1, back[i], back[i + 1]))
    fan.faces.new((front[i], front[i + 1], back[i + 1], back[i]))
tube(S("Stand_Gold"), [p + Vector((0, -0.2, 0)) for p in arch], 0.07, segs=8)
tube(S("Stand_Pink"), [Vector((-3.3, BY - 0.2, DAIS + 0.1)), Vector((-3.3, BY - 0.2, DAIS + 5.4))], 0.09, segs=8)
tube(S("Stand_Pink"), [Vector((3.3, BY - 0.2, DAIS + 0.1)), Vector((3.3, BY - 0.2, DAIS + 5.4))], 0.09, segs=8)
for q in range(-3, 4):
    for rr in range(0, 5):
        x = 0.55 * 1.5 * q
        z = DAIS + 0.6 + 0.55 * math.sqrt(3) * (rr + (q % 2) / 2)
        if abs(x) > 2.9 or z > DAIS + 5.0 or (abs(x) < 1.6 and z > DAIS + 2.6):
            continue
        hexagon(S("Stand_Gold"), (x, BY - 0.19, z), (0, -1, 0), 0.5, 0.018, rot=0)
        if (q + rr) % 4 == 1:
            disc(S("Stand_Blush"), (x, BY - 0.185, z), (0, -1, 0), 0.43, 0.01, n=6)
AT = Vector((0, BY - 0.35, DAIS + 4.2))
atom(S("Atom_Gold"), AT, (0, -1, 0), 1.25, 0.06)
ell(S("Atom_Glow"), AT, (0.28, 0.28, 0.28), useg=16, vseg=10)
for k in range(3):
    a = 2 * pi * k / 3 + 0.4
    ell(S("Atom_Gem"), AT + Vector((1.25 * cos(a) * (1 if k != 1 else 0.4), -0.05, 1.25 * 0.38 * sin(a))), (0.11, 0.11, 0.11), useg=10, vseg=6)
# sign board on top of the arch (text drawn by the game on Pivot_Sign)
SG = Vector((0, BY - 0.25, DAIS + 6.15))
box(S("Stand_Pink"), SG, (3.6, 0.16, 0.8), bevel=0.08)
tube(S("Stand_Gold"), [Vector(p) for p in [(-1.8, SG.y - 0.09, SG.z - 0.4), (1.8, SG.y - 0.09, SG.z - 0.4), (1.8, SG.y - 0.09, SG.z + 0.4), (-1.8, SG.y - 0.09, SG.z + 0.4)]], 0.04, segs=6, closed=True)
flower(S("Stand_Flower"), S("Stand_Gold"), SG + Vector((-1.95, -0.1, 0.25)), (0, -1, 0), 0.3)
flower(S("Stand_Flower"), S("Stand_Gold"), SG + Vector((1.95, -0.1, 0.25)), (0, -1, 0), 0.3)


# DNA helix columns either side of the board (the game spins them)
def helix(prefix, cx, cy, z0, z1, r=0.42, turns=2.2):
    n = 56
    for strand, col in ((0.0, "Pink"), (pi, "Yellow")):
        pts = [Vector((cx + r * cos(2 * pi * turns * i / n + strand), cy + r * sin(2 * pi * turns * i / n + strand), lerp(z0, z1, i / n))) for i in range(n + 1)]
        tube(S(prefix + "_" + col), pts, 0.09, segs=8)
    for k in range(13):
        t = k / 12
        a = 2 * pi * turns * t
        z = lerp(z0, z1, t)
        p1 = Vector((cx + r * cos(a), cy + r * sin(a), z))
        p2 = Vector((cx - r * cos(a), cy - r * sin(a), z))
        tube(S(prefix + "_Gold"), [p1, p2], 0.035, segs=5)
        ell(S(prefix + "_White"), p1.lerp(p2, 0.5), (0.07, 0.07, 0.07), useg=8, vseg=6)
    S.pivot(prefix, (cx, cy, z0))


for s, nm in ((1, "HelixL"), (-1, "HelixR")):
    cx = s * 4.3
    lathe(S("Stand_Pink"), [(0.6, DAIS), (0.6, DAIS + 0.35), (0.45, DAIS + 0.5), (0.45, DAIS + 0.7)], segs=6, cx=cx, cy=BY - 0.3)
    lathe(S("Stand_Gold"), [(0.62, DAIS + 0.33), (0.64, DAIS + 0.37), (0.62, DAIS + 0.41)], segs=6, cx=cx, cy=BY - 0.3)
    tube(S("Stand_Gold"), [Vector((cx, BY - 0.3, DAIS + 0.7)), Vector((cx, BY - 0.3, DAIS + 5.7))], 0.05, segs=8)
    helix(nm, cx, BY - 0.3, DAIS + 0.9, DAIS + 5.5)
    lathe(S("Stand_Gold"), [(0.3, DAIS + 5.6), (0.42, DAIS + 5.75), (0.2, DAIS + 5.95), (0.02, DAIS + 6.1)], segs=6, cx=cx, cy=BY - 0.3)
    gem(S("Stand_Crystal"), (cx, BY - 0.3, DAIS + 6.45), 0.18, 0.3)

# ---------------------------------------------------------------- the Capsule Reactor (her left, +X)
MX, MY = 2.35, -0.55
# pedestal: hexagonal pink body with a cream top, gold bands, the capsule chute and tray at the front
lathe(S("Stand_Pink"), [(0.02, DAIS), (1.35, DAIS), (1.35, DAIS + 0.25), (1.15, DAIS + 0.4), (1.05, DAIS + 2.2), (1.25, DAIS + 2.35), (1.25, DAIS + 2.55), (0.02, DAIS + 2.55)], segs=6, cx=MX, cy=MY)
for z in (DAIS + 0.22, DAIS + 2.38):
    lathe(S("Stand_Gold"), [(1.36 if z < 1 else 1.26, z - 0.04), (1.4 if z < 1 else 1.3, z), (1.36 if z < 1 else 1.26, z + 0.04)], segs=6, cx=MX, cy=MY)
lathe(S("Stand_Cream"), [(1.2, DAIS + 2.55), (1.15, DAIS + 2.7), (0.02, DAIS + 2.72)], segs=24, cx=MX, cy=MY)
# hex window plates on the body with glowing honeycomb
for k in range(6):
    a = pi / 3 * k + pi / 6
    if abs(a - 3 * pi / 2) < 0.6:
        continue  # the front carries the chute
    n_ = Vector((cos(a), sin(a), 0))
    hexagon(S("Stand_Gold"), Vector((MX, MY, DAIS + 1.3)) + n_ * 0.98, n_, 0.36, 0.025, rot=0)
    disc(S("Stand_Glow"), Vector((MX, MY, DAIS + 1.3)) + n_ * 0.97, n_, 0.3, 0.02, n=6)
CH = Vector((MX, MY - 1.02, DAIS + 1.45))
box(S("Stand_Gold"), CH + Vector((0, -0.05, 0)), (0.9, 0.18, 0.85), bevel=0.08)
box(S("Stand_Dark"), CH + Vector((0, -0.12, 0.02)), (0.66, 0.06, 0.62), bevel=0.05)
star4(S("Stand_Gold"), CH + Vector((0, -0.16, 0.55)), (0, -1, 0), 0.22, thick=0.03)
TRAY = Vector((MX, MY - 1.5, DAIS + 0.75))
lathe(S("Stand_Gold"), [(0.02, TRAY.z - 0.12), (0.5, TRAY.z - 0.12), (0.55, TRAY.z + 0.05), (0.5, TRAY.z + 0.08), (0.42, TRAY.z - 0.04), (0.02, TRAY.z - 0.04)], segs=24, cx=TRAY.x, cy=TRAY.y)
box(S("Stand_Pink"), (MX, MY - 1.2, DAIS + 0.4), (0.5, 0.5, 0.8), bevel=0.05)
# the crank on its right side (the -X face, toward her), a gold wheel and a pink knob
CRK = Vector((MX - 1.12, MY, DAIS + 1.6))
ell(S("Stand_Gold"), CRK, (0.12, 0.16, 0.16), useg=12, vseg=8)
tube(S("Crank_Gold"), [CRK, CRK + Vector((-0.2, 0, 0))], 0.05, segs=8)
ring(S("Crank_Gold"), CRK + Vector((-0.22, 0, 0)), (1, 0, 0), 0.32, 0.04, n=24, segs=6)
for k in range(4):
    a = pi / 2 * k
    tube(S("Crank_Gold"), [CRK + Vector((-0.22, 0, 0)), CRK + Vector((-0.22, 0.32 * cos(a), 0.32 * sin(a)))], 0.025, segs=5)
tube(S("Crank_Gold"), [CRK + Vector((-0.22, 0, 0.32)), CRK + Vector((-0.42, 0, 0.32))], 0.03, segs=6)
ell(S("Crank_Pink"), CRK + Vector((-0.5, 0, 0.32)), (0.1, 0.1, 0.1), useg=12, vseg=8)
# the glass globe full of capsules
GC = Vector((MX, MY, DAIS + 3.85))
ell(S("Stand_Glass"), GC, (1.2, 1.2, 1.2), useg=32, vseg=20)
lathe(S("Stand_Gold"), [(0.75, DAIS + 2.7), (0.9, DAIS + 2.78), (0.92, DAIS + 2.86), (0.8, DAIS + 2.92)], segs=24, cx=MX, cy=MY)
import random
random.seed(7)
placed = []
BALL_COLS = ["Pink", "Yellow", "Mint", "Lilac", "Sky", "Pink", "Yellow"]
tries = 0
while len(placed) < 26 and tries < 4000:
    tries += 1
    p = Vector((random.uniform(-0.85, 0.85), random.uniform(-0.85, 0.85), random.uniform(-0.95, 0.35)))
    if p.length > 0.88 or any((p - q).length < 0.36 for q in placed):
        continue
    placed.append(p)
    col = BALL_COLS[len(placed) % len(BALL_COLS)]
    c = GC + p
    tilt = Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-1, 1))).normalized()
    ax_, ay_, az_ = frame_from(tilt)
    # two-tone capsule: coloured half, white half
    ell(S("Balls_" + col), c, (0.17, 0.17, 0.17), axes=(ax_, ay_, az_), useg=12, vseg=8, post=lambda co, c=c, az_=az_: co if (co - c).dot(az_) >= -0.005 else c + (co - c) - az_ * ((co - c).dot(az_) + 0.005))
    ell(S("Balls_White"), c - az_ * 0.005, (0.168, 0.168, 0.168), axes=(ax_, ay_, az_), useg=12, vseg=8, post=lambda co, c=c, az_=az_: co if (co - c).dot(az_) <= 0.0 else c + (co - c) - az_ * (co - c).dot(az_))
# armillary rings round the globe (the game spins them) with little stars
for k, (tilt, r) in enumerate(((0.0, 1.45), (1.1, 1.38), (-1.1, 1.38))):
    R = Matrix.Rotation(tilt, 3, "X") @ Matrix.Rotation(0.5 * k, 3, "Z")
    pts = [GC + R @ Vector((r * cos(2 * pi * i / 64), r * sin(2 * pi * i / 64), 0)) for i in range(64)]
    tube(S("Rings_Gold"), pts, 0.045, segs=6, closed=True)
    for j in range(4):
        q = GC + R @ Vector((r * cos(pi / 2 * j + 0.3), r * sin(pi / 2 * j + 0.3), 0))
        ell(S("Rings_Glow"), q, (0.07, 0.07, 0.07), useg=8, vseg=6)
# a gold frame holding the rings: two hoops on posts
for s in (1, -1):
    tube(S("Stand_Gold"), [Vector((MX + s * 1.25, MY, DAIS + 2.7)), Vector((MX + s * 1.62, MY, DAIS + 3.85))], 0.05, segs=8)
ring(S("Stand_Gold"), GC, (0, 1, 0), 1.62, 0.06, n=48, segs=8)
# crown cap with an atom finial and a glowing crystal
lathe(S("Stand_Gold"), [(0.55, GC.z + 1.12), (0.62, GC.z + 1.2), (0.45, GC.z + 1.4), (0.18, GC.z + 1.55), (0.02, GC.z + 1.6)], segs=24, cx=MX, cy=MY)
for k in range(6):
    a = pi / 3 * k
    tip = Vector((MX + 0.55 * cos(a), MY + 0.55 * sin(a), GC.z + 1.25))
    lathe(S("Stand_Gold"), [(0.07, 0.0 + tip.z), (0.01, tip.z + 0.28)], segs=6, cx=tip.x, cy=tip.y)
gem(S("Stand_Crystal"), (MX, MY, GC.z + 1.95), 0.2, 0.32)
# label plaque on the pedestal front
box(S("Stand_Cream"), (MX, MY - 1.1, DAIS + 2.05), (1.1, 0.06, 0.3), bevel=0.03)
for s in (-1, 1):
    star4(S("Stand_Gold"), (MX + s * 0.42, MY - 1.14, DAIS + 2.05), (0, -1, 0), 0.1, thick=0.015)

# ---------------------------------------------------------------- the lab bench (her right, -X)
TX, TY = -2.6, 0.3
box(S("Stand_Cream"), (TX, TY, DAIS + 1.75), (2.6, 1.3, 0.14), bevel=0.04)
box(S("Stand_Pink"), (TX, TY - 0.6, DAIS + 1.55), (2.6, 0.08, 0.32), bevel=0.02)
for s in (-1, 1):
    for t in (-1, 1):
        lathe(S("Stand_Gold"), [(0.06, DAIS), (0.06, DAIS + 1.68)], segs=8, cx=TX + s * 1.15, cy=TY + t * 0.5)
box(S("Stand_Gold"), (TX, TY, DAIS + 0.5), (2.4, 1.1, 0.06), bevel=0.01)
TOP = DAIS + 1.82
# microscope: pink and gold
mx_, my_ = TX - 0.75, TY + 0.15
box(S("Stand_Pink"), (mx_, my_, TOP + 0.06), (0.45, 0.55, 0.12), bevel=0.04)
tube(S("Stand_Pink"), [Vector((mx_, my_ + 0.18, TOP + 0.1)), Vector((mx_, my_ + 0.2, TOP + 0.55)), Vector((mx_, my_ + 0.05, TOP + 0.85))], 0.08, segs=10)
box(S("Stand_Cream"), (mx_, my_ - 0.05, TOP + 0.42), (0.36, 0.36, 0.04), bevel=0.01)
tube(S("Stand_Gold"), [Vector((mx_, my_ - 0.02, TOP + 0.95)), Vector((mx_, my_ - 0.12, TOP + 0.55))], 0.06, segs=10)
tube(S("Stand_Gold"), [Vector((mx_, my_ + 0.0, TOP + 0.98)), Vector((mx_, my_ + 0.1, TOP + 1.2))], 0.05, segs=10)
ell(S("Stand_Gold"), (mx_ + 0.12, my_ + 0.2, TOP + 0.45), (0.06, 0.08, 0.08), useg=10, vseg=6)
# molecular model: coloured spheres on gold sticks
MM = Vector((TX + 0.05, TY + 0.15, TOP + 0.55))
tube(S("Stand_Gold"), [MM - Vector((0, 0, 0.53)), MM], 0.025, segs=5)
lathe(S("Stand_Gold"), [(0.18, TOP), (0.18, TOP + 0.04), (0.05, TOP + 0.06)], segs=12, cx=MM.x, cy=MM.y)
nodes = [MM, MM + Vector((0.3, 0.05, 0.12)), MM + Vector((-0.28, -0.05, 0.15)), MM + Vector((0.05, -0.12, 0.35)), MM + Vector((0.45, 0.0, 0.4)), MM + Vector((-0.4, 0.05, -0.15))]
for a_, b_ in ((0, 1), (0, 2), (0, 3), (1, 4), (2, 5)):
    tube(S("Stand_Gold"), [nodes[a_], nodes[b_]], 0.022, segs=5)
for k, n_ in enumerate(nodes):
    ell(S(("Stand_Pink", "Stand_Yellow", "Stand_White")[k % 3]), n_, (0.1, 0.1, 0.1), useg=12, vseg=8)
# specimen dome: a glass bell over a little pink flower on a gold base
SD = Vector((TX + 0.85, TY + 0.1, TOP))
lathe(S("Stand_Gold"), [(0.3, SD.z), (0.32, SD.z + 0.1), (0.28, SD.z + 0.14)], segs=20, cx=SD.x, cy=SD.y)
lathe(S("Stand_Glass"), [(0.26, SD.z + 0.14), (0.26, SD.z + 0.6), (0.2, SD.z + 0.78), (0.02, SD.z + 0.84)], segs=20, cx=SD.x, cy=SD.y)
ell(S("Stand_Gold"), (SD.x, SD.y, SD.z + 0.88), (0.05, 0.05, 0.05), useg=8, vseg=6)
tube(S("Stand_Leaf"), [SD + Vector((0, 0, 0.14)), SD + Vector((0.02, 0, 0.45))], 0.02, segs=5)
flower(S("Stand_Flower"), S("Stand_Yellow"), SD + Vector((0.02, 0, 0.5)), (0, -0.4, 1), 0.12)
# resonance crystal cluster at the bench's back corner
for (dx, dy, h, r, tilt) in ((0, 0, 0.9, 0.18, 0), (0.15, 0.05, 0.55, 0.11, 0.4), (-0.15, -0.05, 0.6, 0.12, -0.35)):
    d = Vector((sin(tilt), 0, cos(tilt)))
    gem(S("Stand_Crystal"), Vector((TX + 0.35 + dx, TY + 0.45 + dy, TOP)) + d * h * 0.4, r, h * 0.45, axis=tuple(d))
# open notebook and a data tablet showing a DNA helix
box(S("Stand_Pink"), (TX - 0.1, TY - 0.3, TOP + 0.02), (0.5, 0.36, 0.03), bevel=0.01)
box(S("Stand_Cream"), (TX - 0.1, TY - 0.3, TOP + 0.045), (0.46, 0.33, 0.02), bevel=0.0)
TB = Vector((TX + 0.65, TY - 0.35, TOP + 0.04))
box(S("Stand_Pink"), TB, (0.5, 0.36, 0.04), bevel=0.02)
box(S("Stand_Glow"), TB + Vector((0, 0, 0.025)), (0.42, 0.28, 0.01), bevel=0.0)
# field lab case on the floor under the bench
box(S("Stand_Pink"), (TX, TY + 0.1, DAIS + 0.3), (1.2, 0.6, 0.6), bevel=0.06)
box(S("Stand_Gold"), (TX, TY - 0.21, DAIS + 0.3), (1.25, 0.04, 0.06), bevel=0.01)
atom(S("Stand_Gold"), (TX, TY - 0.22, DAIS + 0.32), (0, -1, 0), 0.18, 0.012)

# ---------------------------------------------------------------- lanterns and flowers
for s in (1, -1):
    lc = Vector((s * 5.0, -3.0, 0.3))
    lathe(S("Stand_Gold"), [(0.2, 0.3), (0.07, 0.45), (0.07, 1.8), (0.2, 1.9)], segs=6, cx=lc.x, cy=lc.y)
    lathe(S("Stand_Glow"), [(0.02, 1.95), (0.3, 2.0), (0.3, 2.45), (0.02, 2.5)], segs=6, cx=lc.x, cy=lc.y)
    for k in range(6):
        a = pi / 3 * k
        tube(S("Stand_Gold"), [lc + Vector((0.32 * cos(a), 0.32 * sin(a), 1.95)), lc + Vector((0.32 * cos(a), 0.32 * sin(a), 2.5))], 0.02, segs=4)
    lathe(S("Stand_Gold"), [(0.38, 2.5), (0.02, 2.85)], segs=6, cx=lc.x, cy=lc.y)
for k in range(34):
    a = 2 * pi * k / 34
    if sin(a) < -0.75:
        continue  # the front stays open (the stand faces -Y)
    rr = 6.25
    p = Vector((rr * cos(a), rr * sin(a), 0.2))
    ell(S("Stand_Leaf"), p, (0.34, 0.34, 0.22), useg=10, vseg=6)
    for j in range(3):
        b = a + (j - 1) * 0.05
        ell(S("Stand_Flower" if (k + j) % 3 else "Stand_Yellow"), Vector((rr * cos(b), rr * sin(b), 0.42 + 0.06 * j)), (0.11, 0.11, 0.08), useg=8, vseg=6)

S.pivot("Origin", (0, 0, 0))
S.pivot("Keeper", (0, 0.9, DAIS))
S.pivot("Sign", tuple(SG + Vector((0, -0.09, 0))))
S.pivot("Rings", tuple(GC))
S.pivot("Balls", tuple(GC))
S.pivot("Crank", tuple(CRK))
S.pivot("Atom", tuple(AT))
S.pivot("Chute", tuple(CH + Vector((0, -0.2, 0))))
S.pivot("Tray", tuple(TRAY + Vector((0, 0, 0.1))))

# ============================================================== THE CAPSULE (two halves)
K = Kit("CapsuleKit")


def half(bm, sign, r=1.0, cut=0.0):
    prof = []
    for i in range(13):
        t = i / 12  # 0 at the seam, 1 at the pole
        a = t * pi / 2
        prof.append((max(r * cos(a), 0.01), sign * (cut + r * sin(a))))
    if sign < 0:
        prof = list(reversed(prof))
    lathe(bm, prof, segs=36)


# a gacha-toy capsule: clear tinted dome on top (the game makes it glass), solid coloured cup below
half(K("Top_Glass"), 1, 1.0, 0.02)
half(K("Bot_Shell"), -1, 1.0, 0.02)
# one wide gold collar on the cup's rim, ringed with little star studs
lathe(K("Bot_Gold"), [(0.99, -0.2), (1.05, -0.17), (1.05, -0.03), (1.0, 0.0)], segs=36)
for k in range(8):
    a = 2 * pi * k / 8
    n_ = Vector((cos(a), sin(a), 0))
    star4(K("Bot_White"), n_ * 1.055 + Vector((0, 0, -0.1)), n_, 0.075, thick=0.015)
# ribbed bottom with a gold foot ring
for z in (-0.45, -0.7):
    rr = math.sqrt(1 - z * z)
    lathe(K("Bot_White"), [(rr - 0.01, z - 0.025), (rr + 0.02, z), (rr - 0.01, z + 0.025)], segs=36)
lathe(K("Bot_Gold"), [(0.02, -1.03), (0.3, -1.03), (0.33, -0.95), (0.3, -0.93)], segs=24)
# a gold atom emblem crowning the dome
lathe(K("Top_Gold"), [(0.2, 0.98), (0.22, 1.03), (0.08, 1.12), (0.05, 1.2)], segs=20)
atom(K("Top_Gold"), (0, 0, 1.42), (0, -1, 0), 0.3, 0.028, K("Top_White"))
K.pivot("Origin", (0, 0, 0))

# ============================================================== build, export, preview
P.build(flat_suffixes=("_Gem",))
S.build(flat_suffixes=("_Crystal",))
K.build(flat_suffixes=())
P.export(os.path.join(ART, "ScientistKit.glb"))
S.export(os.path.join(ART, "CapsuleLabKit.glb"))
K.export(os.path.join(ART, "CapsuleKit.glb"))

PAL = {
    "Skin": (255, 224, 210), "Hair": (248, 150, 190), "Yellow": (255, 214, 96), "Eye": (236, 170, 60), "Dark": (70, 40, 50),
    "White": (255, 255, 255), "Mouth": (200, 80, 100), "Shut": (70, 40, 50), "Blush": (255, 180, 200), "Gold": (232, 186, 84),
    "Lens": (255, 160, 210), "Leather": (130, 84, 70), "Gem": (255, 110, 190), "Flower": (255, 150, 196), "Pink": (238, 120, 170),
    "Rose": (210, 84, 136), "Cream": (255, 247, 236), "Ivory": (246, 234, 214), "Glove": (214, 86, 132), "Lace": (236, 96, 150),
    "Glow": (255, 220, 140), "Crystal": (255, 130, 210), "Glass": (220, 240, 255), "Leaf": (120, 196, 120), "Mint": (140, 230, 190),
    "Lilac": (196, 160, 255), "Sky": (130, 200, 255), "Shell": (255, 120, 180),
}
P.paint(PAL, emissive=("Eye", "Gem"), glass=("Lens",))
S.paint(PAL, emissive=("Glow", "Crystal"), glass=("Glass",))
K.paint(PAL)
shoot = render_rig(3.3)
pobjs = [o for n, o in P.objs.items() if not n.endswith("_Shut")]
sobjs = list(S.objs.values())
kobjs = list(K.objs.values())
shoot((0.12, -1, 0.1), (0, 0, 3.55), 7.8, os.path.join(PREVIEW, "scientist_front.png"), res=(512, 760), show=pobjs)
shoot((1, -0.15, 0.08), (0, 0, 3.55), 7.8, os.path.join(PREVIEW, "scientist_side.png"), res=(512, 760), show=pobjs)
shoot((-0.3, 1, 0.1), (0, 0, 3.55), 7.8, os.path.join(PREVIEW, "scientist_back.png"), res=(512, 760), show=pobjs)
shoot((0.2, -1, 0.08), (0, 0, 5.95), 1.9, os.path.join(PREVIEW, "scientist_face.png"), res=(512, 512), show=pobjs)
for o in pobjs:
    o.location = (0, 0.9, DAIS)
shoot((0.4, -1, 0.35), (0, 0.5, 3.6), 15.5, os.path.join(PREVIEW, "scientist_stand.png"), res=(900, 800), show=pobjs + sobjs)
for o in pobjs:
    o.location = (0, 0, 0)
shoot((0.5, -1, 0.5), (0, 0.0, 0.2), 3.3, os.path.join(PREVIEW, "capsule.png"), res=(400, 400), show=kobjs)

# UI icons: one capsule per tier, tinted like the game tints them (art/ui/capsule_<tier>.png)
UI = os.path.join(ART, "ui")
os.makedirs(UI, exist_ok=True)
TIERS = {"bubble": (110, 196, 255), "star": (255, 196, 70), "nova": (176, 116, 255), "prism": (255, 104, 186)}
shell = bpy.data.materials["K_Shell"]
glassm = bpy.data.materials["K_Glass"]
for tier, rgb in TIERS.items():
    col = tuple((c / 255.0) ** 2.2 for c in rgb) + (1.0,)
    shell.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = col
    g = glassm.node_tree.nodes["Principled BSDF"]
    g.inputs["Base Color"].default_value = tuple(0.55 + 0.45 * c for c in col[:3]) + (1.0,)
    g.inputs["Alpha"].default_value = 0.6
    shoot((0.45, -1, 0.45), (0, 0.0, 0.2), 3.3, os.path.join(UI, f"capsule_{tier}.png"), res=(256, 256), show=kobjs)

# ---------------------------------------------------------------- opening FX textures (white + alpha)
import numpy as np


def save_tex(name, alpha, rgb=(1.0, 1.0, 1.0)):
    h, w = alpha.shape
    px = np.zeros((h, w, 4), dtype=np.float32)
    px[..., 0], px[..., 1], px[..., 2] = rgb
    px[..., 3] = np.clip(alpha, 0, 1)
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(px[::-1].ravel().astype(np.float32))
    img.filepath_raw = os.path.join(ART, "fx", name + ".png")
    img.file_format = "PNG"
    img.save()
    print("FX", img.filepath_raw)


N = 512
yy, xx = np.mgrid[0:N, 0:N]
X = (xx + 0.5) / N * 2 - 1
Y = (yy + 0.5) / N * 2 - 1
R = np.sqrt(X * X + Y * Y)
A = np.arctan2(Y, X)
# god rays: 16 long + 16 short soft beams, fading out from the middle
beams = np.maximum(np.clip((np.cos(A * 8) - 0.55) / 0.45, 0, 1) ** 1.5 * np.clip(1 - R, 0, 1) ** 1.2,
                   np.clip((np.cos(A * 8 + np.pi) - 0.75) / 0.25, 0, 1) ** 1.5 * np.clip(1 - R / 0.7, 0, 1) ** 1.4 * 0.8)
core = np.exp(-(R / 0.16) ** 2)
save_tex("fx_gacharays", np.maximum(beams, core) * np.clip(R / 0.02, 0, 1) ** 0.1)
# shockwave ring: crisp bright band with a soft glow either side
ringa = np.exp(-((R - 0.82) / 0.035) ** 2) + 0.45 * np.exp(-((R - 0.8) / 0.12) ** 2)
save_tex("fx_gacharing", ringa)
# hexagon outline (the lab's motif) for the hex burst
hexd = np.max(np.stack([np.abs(X * np.cos(t) + Y * np.sin(t)) for t in (np.pi / 6, np.pi / 2, 5 * np.pi / 6)]), axis=0)
hexa = np.exp(-((hexd - 0.72) / 0.04) ** 2) + 0.35 * np.exp(-((hexd - 0.7) / 0.13) ** 2)
save_tex("fx_gachahex", hexa * (hexd < 0.95))
# lens flare: a 4-point star with a hot core
flare = np.exp(-(np.abs(X) / 0.035)) * np.exp(-(np.abs(Y) / 0.55)) + np.exp(-(np.abs(Y) / 0.035)) * np.exp(-(np.abs(X) / 0.55))
flare += 0.5 * (np.exp(-(np.abs(X + Y) / 0.05)) + np.exp(-(np.abs(X - Y) / 0.05))) * np.exp(-(R / 0.3))
flare += np.exp(-(R / 0.12) ** 2)
save_tex("fx_gachaflare", np.clip(flare, 0, 1))

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "ScientistKit.blend"))
print("ALL_DONE")
