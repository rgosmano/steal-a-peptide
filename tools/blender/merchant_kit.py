# Lunette the Trinket Merchant and her market stall (from the user's character sheet).
# Run headless:  blender -b --factory-startup -P tools/blender/merchant_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/MerchantKit.glb (her, rigid pieces per bone), art/StallKit.glb (the stand),
# art/MerchantKit.blend and preview renders.
#
# Naming: every mesh is ONE colour, <Group>_<Colour>. On her the group is the bone it rides
# (Head, Torso, Hips, ArmUL/LL/UR/LR, LegUL/LL/UR/LR, Gem). "Pivot_<Bone>" cubes mark joints;
# "Pivot_Origin" sits between her feet. Head_Shut is her closed (happy) eyes, hidden until she
# blinks or smiles. The stall uses Stall_<Colour> for static pieces, plus OrreryA/OrreryB rings
# and LanternL/LanternR (the game spins and sways those around their Pivot_ markers).
# Both face -Y (Roblox LookVector), Z up, 1 unit = 1 stud; her left is +X.
# Kid-friendly by the project's theme rules: no potions or bottles anywhere — she sells gems,
# trinkets, plushies, books and charms. Modest outfit.
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix
from math import sin, cos, pi

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kitlib import *  # noqa: F401,F403
import kitlib

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = argv[0] if argv else os.getcwd()
PREVIEW = argv[1] if len(argv) > 1 else os.path.join(ROOT, "art")
ART = os.path.join(ROOT, "art")
os.makedirs(PREVIEW, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

M = Kit("MerchantKit")
SIDES = {"L": 1.0, "R": -1.0}


def crescent(bm, center, normal, r, thick=0.05, up=(0, 0, 1)):
    """A fat crescent moon, lying on the surface with the given normal."""
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    pts = []
    for i in range(17):
        a = lerp(0.35 * pi, 1.65 * pi, i / 16)
        pts.append(c + (ax * cos(a) + ay * sin(a)) * r)
    tube(bm, pts, r * 0.32, segs=8, radfn=lambda t: 0.25 + 0.75 * sin(pi * t), flat=thick / (r * 0.32))


def bow(bm_loops, bm_knot, center, normal, size, tails=0.0, bm_tails=None, loop_rad=0.06):
    az = Vector(normal).normalized()
    up = Vector((0, 0, 1))
    ay = up - az * up.dot(az)
    if ay.length < 0.2:
        ay = Vector((0, 1, 0)) - az * az.y
    ay.normalize()
    ax = ay.cross(az)
    c = Vector(center)
    for s in (1, -1):
        loop = []
        for i in range(22):
            t = 2 * pi * i / 22
            x, y = size * (1 - cos(t)), size * 0.55 * sin(t)
            loop.append(c + ax * (s * x) + ay * (y + 0.25 * x) + az * 0.02)
        tube(bm_loops, loop, loop_rad, segs=8, closed=True, flat=0.5)
        if tails > 0:
            tail = [c + ax * (s * size * 0.35 * t) - ay * (tails * t) + az * 0.01 for t in (0, 0.33, 0.66, 1.0)]
            tube(bm_tails or bm_loops, tail, loop_rad * 0.9, segs=6, flat=0.35, radfn=lambda t: 1 - 0.2 * t)
    ell(bm_knot, c + az * 0.02, (size * 0.3, size * 0.3, size * 0.22), axes=(ax, ay, az), useg=12, vseg=8)


# ============================================================== HEAD (pivot: neck)
HZ = 5.55
HRAD = (0.5, 0.48, 0.58)


def face_taper(co):
    k = max(0.0, (HZ - co.z) / HRAD[2])
    s = 1.0 - 0.22 * k ** 1.6
    return (co.x * s, co.y * s, co.z)


def face_y(x, z, off=0.0):
    k = max(0.0, (HZ - z) / HRAD[2])
    s = 1.0 - 0.22 * k ** 1.6
    q = 1 - (x / (HRAD[0] * s)) ** 2 - ((z - HZ) / HRAD[2]) ** 2
    return -HRAD[1] * s * math.sqrt(max(q, 0.0)) - off


ell(M("Head_Skin"), (0, 0, HZ), HRAD, useg=28, vseg=18, post=face_taper)
for s in SIDES.values():
    ell(M("Head_Skin"), (s * 0.48, 0.02, 5.5), (0.06, 0.1, 0.13))
    ex, ez = s * 0.19, 5.6
    ell(M("Head_Eye"), (ex, face_y(ex, ez, -0.012), ez), (0.105, 0.035, 0.12), useg=16, vseg=10)
    ell(M("Head_Dark"), (ex + s * 0.005, face_y(ex, ez, 0.018), ez - 0.012), (0.055, 0.02, 0.072), useg=12, vseg=8)
    ell(M("Head_White"), (ex - s * 0.035, face_y(ex, ez, 0.04), ez + 0.05), (0.032, 0.012, 0.032), useg=10, vseg=6)
    ell(M("Head_White"), (ex + s * 0.03, face_y(ex, ez, 0.035), ez - 0.05), (0.016, 0.01, 0.016), useg=8, vseg=6)
    lash = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.11, 0.12, t)
        z = ez + 0.085 + 0.045 * sin(pi * min(1.0, t * 1.1)) - 0.02 * t
        lash.append((x, face_y(x, z, 0.02), z))
    tube(M("Head_Dark"), lash, 0.022, segs=6, radfn=lambda t: 0.5 + 0.7 * t, flat=0.5)
    tube(M("Head_Dark"), [lash[-1], (lash[-1][0] + s * 0.05, lash[-1][1] + 0.02, lash[-1][2] + 0.03)], 0.02, segs=6, radfn=lambda t: 1 - 0.7 * t)
    # closed happy eyes (^ ^), hidden until she blinks or beams
    shut = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.1, 0.1, t)
        z = ez - 0.02 + 0.07 * sin(pi * t)
        shut.append((x, face_y(x, z, 0.03), z))
    tube(M("Head_Shut"), shut, 0.025, segs=6, radfn=lambda t: 0.6 + 0.4 * sin(pi * t), flat=0.5)
    # blush
    ell(M("Head_Blush"), (s * 0.29, face_y(s * 0.29, 5.42, -0.01), 5.42), (0.085, 0.02, 0.045), useg=12, vseg=6)
# open smile
smile = [(x, face_y(x, 5.27 - 0.06 * (1 - (x / 0.1) ** 2), 0.005), 5.27 - 0.06 * (1 - (x / 0.1) ** 2)) for x in [lerp(-0.1, 0.1, i / 10) for i in range(11)]]
tube(M("Head_Mouth"), smile, 0.017, segs=6)
ell(M("Head_Mouth"), (0, face_y(0, 5.235, -0.006), 5.235), (0.06, 0.02, 0.035), useg=12, vseg=6)


# hood: a soft kerchief hood (pink), yellow roll around her face, gold piping and stars
HC = Vector((0, 0.07, 5.62))
HOOD = (0.67, 0.69, 0.72)


def hood_pmax(a):
    return lerp(2.5, 1.05, smoothstep(0.55 * pi, 0.93 * pi, abs(a)))


def hood_pt(u, v, grow=0.0):
    a = -pi + 2 * pi * u
    p = 0.04 + (hood_pmax(a) - 0.04) * v
    flare = 1 + 0.24 * smoothstep(1.5, 2.5, p)
    return ((HOOD[0] + grow) * sin(p) * sin(a) * flare, HC.y + (HOOD[1] + grow) * sin(p) * cos(a) * flare, HC.z + (HOOD[2] + grow) * cos(p) + 0.05 * sin(p) ** 8)


solid_sheet(M("Head_Pink"), hood_pt, 48, 16, 0.04, closed_u=True)
tube(M("Head_Yellow"), edge_pts(lambda u, v: hood_pt(u, v, -0.02), 64, 1.0, closed=True), 0.075, segs=10, closed=True, flat=0.7)
tube(M("Head_Gold"), edge_pts(lambda u, v: hood_pt(u, v, 0.03), 64, 0.985, closed=True), 0.026, segs=6, closed=True)
for (u, v, sz, rot) in [(0.25, 0.55, 0.15, 0), (0.62, 0.5, 0.12, pi / 4), (0.5, 0.3, 0.11, 0), (0.38, 0.62, 0.09, pi / 4), (0.12, 0.7, 0.1, 0)]:
    p = Vector(hood_pt(u, v, 0.012))
    star4(M("Head_Gold"), p, p - HC, sz, rot=rot)
p = Vector(hood_pt(0.75, 0.72, 0.012))
crescent(M("Head_Gold"), p, p - HC, 0.1, thick=0.02)
# the big hood bow on her left (pink loops, yellow loops behind, gem knot in a gold frame)
bc = Vector(hood_pt(0.86, 0.36, 0.08))
bn = Vector((0.45, -0.85, 0.3)).normalized()
bow(M("Head_Yellow"), M("Head_Yellow"), bc + bn * -0.01, bn, 0.27, loop_rad=0.07)
bow(M("Head_Pink"), M("Head_Pink"), bc + bn * 0.04, bn, 0.22, tails=0.42, loop_rad=0.065)
gem(M("Head_Gem"), bc + bn * 0.12, 0.07, 0.07, axis=tuple(bn))
ax, ay, _ = frame_from(bn)
tube(M("Head_Gold"), [bc + bn * 0.1 + (ax * cos(2 * pi * i / 14) + ay * sin(2 * pi * i / 14)) * 0.09 for i in range(14)], 0.016, segs=5, closed=True)

# hair: cap, side-swept fringe, cheek locks, the long braid on her right, long hair down her back
bm = M("Head_Hair")
ell(bm, (0, 0.05, 5.62), (0.54, 0.54, 0.62), useg=28, vseg=16)


def fringe_pt(u, v, grow=0.0):
    x = lerp(-0.5, 0.5, u)
    lock = abs(sin(4.0 * pi * (u + 0.1 * u * u)))
    zb = 5.66 + 0.16 * smoothstep(-0.5, 0.5, x) - 0.12 * lock ** 0.7 + 0.06 * abs(x)
    z = lerp(6.08, zb, v)
    k2 = 1 - (x / 0.57) ** 2 - ((z - 5.62) / 0.65) ** 2
    return (x * (1 + 0.04 * v) + 0.05 * v * (0.5 - u), 0.04 - 0.57 * math.sqrt(max(k2, 0.0)) - 0.035 * v, z)


solid_sheet(bm, fringe_pt, 54, 6, 0.05)
for s in SIDES.values():
    tube(bm, [(s * 0.42, -0.3, 5.85), (s * 0.5, -0.33, 5.45), (s * 0.52, -0.3, 5.0), (s * 0.5, -0.32, 4.6)], 0.12, segs=10, radfn=lambda t: 1 - 0.8 * t, flat=0.55)
br0 = Vector((-0.52, -0.12, 5.3))
for k in range(13):
    t = k / 12
    c = br0 + Vector((0.12 * t, -0.24 * t, -1.6 * t)) + Vector((0.035 * (1 if k % 2 else -1), 0, 0))
    ell(bm, c, (0.11 - 0.03 * t, 0.1 - 0.025 * t, 0.095), useg=12, vseg=8)
tube(bm, [(-0.4, -0.38, 3.66), (-0.39, -0.4, 3.45), (-0.42, -0.38, 3.3)], 0.08, segs=8, radfn=lambda t: 1 - 0.8 * t)
bow(M("Head_Pink"), M("Head_Pink"), Vector((-0.4, -0.4, 3.72)), Vector((0, -1, 0)), 0.1, tails=0.18, loop_rad=0.03)
tube(bm, [(0.45, 0.25, 5.4), (0.72, 0.38, 4.9), (0.8, 0.48, 4.25), (0.72, 0.55, 3.6)], 0.17, segs=10, radfn=lambda t: 1 - 0.8 * t, flat=0.6)


def curtain_pt(u, v):
    a = lerp(-1.25, 1.25, u)
    r = 0.5 + 0.2 * v
    z = 5.45 - 2.0 * v - 0.18 * v * abs(sin(4 * pi * u)) ** 0.6
    return (r * sin(a) * 1.05, 0.08 + r * cos(a), z)


solid_sheet(bm, curtain_pt, 40, 12, 0.08)
for s in SIDES.values():
    tube(M("Head_Gold"), [(s * 0.5, -0.02 + 0.03 * cos(2 * pi * i / 10), 5.36 + 0.03 * sin(2 * pi * i / 10)) for i in range(10)], 0.009, segs=5, closed=True)
    gem(M("Head_Gem"), (s * 0.5, -0.02, 5.22), 0.04, 0.06)

# ============================================================== TORSO (pivot: waist)
BLOUSE = [(0.33, 3.45), (0.31, 3.65), (0.34, 3.9), (0.4, 4.15), (0.43, 4.4), (0.42, 4.62), (0.3, 4.82), (0.15, 4.95), (0.13, 5.1)]
YS = 0.72


def blouse_r(z):
    for (r0, z0), (r1, z1) in zip(BLOUSE, BLOUSE[1:]):
        if z0 <= z <= z1:
            return lerp(r0, r1, (z - z0) / (z1 - z0))
    return BLOUSE[0][0] if z < BLOUSE[0][1] else BLOUSE[-1][0]


def on_chest(x, z, off=0.012):
    r = blouse_r(z)
    return (x, -YS * math.sqrt(max(r * r - x * x, 0.0)) - off, z)


lathe(M("Torso_Blouse"), BLOUSE, segs=28, ys=YS)
lathe(M("Torso_Skin"), [(0.12, 4.85), (0.12, 5.25)], segs=14)
# ruffled collar
tube(M("Torso_Blouse"), [(0.17 * cos(2 * pi * i / 40) * (1 + 0.12 * sin(12 * 2 * pi * i / 40)), 0.15 * sin(2 * pi * i / 40) - 0.01, 4.93) for i in range(40)], 0.05, segs=6, closed=True)
# brown corset with gold lacing
CORSET = [(0.355, 3.36), (0.335, 3.6), (0.36, 3.85), (0.405, 4.1), (0.415, 4.22)]
lathe(M("Torso_Brown"), CORSET, segs=28, ys=0.74)
lace = []
for k in range(11):
    z = lerp(3.45, 4.15, k / 10)
    r = 0.36 + 0.15 * max(0.0, z - 3.85)
    lace.append(((0.06 if k % 2 else -0.06), -r * 0.74 - 0.02, z))
tube(M("Torso_Gold"), lace, 0.014, segs=5)
for z in (3.5, 3.8, 4.1):
    for s in (1, -1):
        r = 0.36 + 0.15 * max(0.0, z - 3.85)
        ell(M("Torso_Gold"), (s * 0.065, -r * 0.74 - 0.02, z), (0.022, 0.012, 0.022), useg=8, vseg=6)
# necklace with a big pink pendant
chain = []
for i in range(21):
    t = lerp(-1, 1, i / 20)
    z = 4.86 - 0.3 * (1 - t * t)
    chain.append(on_chest(0.2 * t, z, 0.02))
tube(M("Torso_Gold"), chain, 0.015, segs=5)
pc = Vector(on_chest(0, 4.5, 0.04))
gem(M("Torso_Gem"), pc, 0.07, 0.09, axis=(0, 0, 1))
tube(M("Torso_Gold"), [pc + Vector((0.08 * cos(2 * pi * i / 14), 0.0, 0.1 * sin(2 * pi * i / 14))) for i in range(14)], 0.014, segs=5, closed=True)
for t in (-0.55, 0.55):
    p = Vector(on_chest(0.2 * t, 4.86 - 0.3 * (1 - t * t) - 0.05, 0.03))
    gem(M("Torso_Gem"), p, 0.03, 0.04, axis=(0, 0, 1))


# shoulder drape from the hood: pink, yellow lining, longer down the back, gold hem
def drape_pt(u, v, shrink=0.0):
    a = -(pi - 0.55) + 2 * (pi - 0.55) * u
    back = max(0.0, cos(a))
    r = 0.33 + (0.52 + 0.12 * back) * v ** 0.85 - shrink
    z = 5.02 - (0.55 + 0.85 * back ** 1.5) * v - 0.1 * v * abs(sin(5 * a))
    return (r * sin(a), 0.05 + r * 0.82 * cos(a), z)


solid_sheet(M("Torso_Pink"), drape_pt, 40, 10, 0.03)
solid_sheet(M("Torso_Yellow"), lambda u, v: drape_pt(u, v, 0.035), 40, 10, 0.015)
tube(M("Torso_Gold"), edge_pts(lambda u, v: drape_pt(u, v, -0.012), 60, 1.0), 0.024, segs=6, flat=0.6)
p = Vector(drape_pt(0.5, 0.62, -0.03))
crescent(M("Torso_Gold"), p, Vector((0, 1, 0)), 0.16, thick=0.025)
for u in (0.3, 0.7):
    p = Vector(drape_pt(u, 0.55, -0.03))
    star4(M("Torso_Gold"), p, p - Vector((0, 0, p.z)), 0.08)

# ============================================================== HIPS (root pivot)
WAIST = 3.38


def skirt_pt(u, v, shrink=0.0, hem_base=1.05, points=4.0, depth=0.3, wave=0.04, ruffle=16):
    a = -pi + 2 * pi * u
    hem = hem_base - depth * abs(sin(points * a)) ** 3
    r = 0.38 + 0.66 * v ** 0.75 + wave * v * sin(ruffle * a) - shrink
    return (r * sin(a), 0.8 * r * cos(a), lerp(WAIST, hem, v))


solid_sheet(M("Hips_Cream"), lambda u, v: skirt_pt(u, v, 0.07, 0.95, 9, 0.05, 0.05, 30), 96, 10, 0.02, closed_u=True)
solid_sheet(M("Hips_Yellow"), lambda u, v: skirt_pt(u, v, 0.035, 1.05, 4, 0.12, 0.04, 16), 80, 10, 0.02, closed_u=True)
solid_sheet(M("Hips_Magenta"), lambda u, v: skirt_pt(u, v, 0.0, 1.22, 4, 0.32, 0.045, 16), 96, 10, 0.025, closed_u=True)
tube(M("Hips_Gold"), edge_pts(lambda u, v: skirt_pt(u, v, -0.012, 1.22, 4, 0.32, 0.045, 16), 128, 1.0, closed=True), 0.024, segs=6, closed=True, flat=0.6)
tube(M("Hips_Cream"), edge_pts(lambda u, v: skirt_pt(u, v, 0.05, 0.95, 9, 0.05, 0.05, 30), 120, 1.0, closed=True), 0.04, segs=6, closed=True)
for k in range(8):
    a = (k + 0.5) * pi / 4
    u = (a + pi) / (2 * pi)
    tip = Vector(skirt_pt(u, 1.0, -0.01, 1.22, 4, 0.32, 0.045, 16))
    # a gold tassel on every hem point
    tube(M("Hips_Gold"), [tip, tip - Vector((0, 0, 0.12))], 0.012, segs=5)
    lathe(M("Hips_Gold"), [(0.02, tip.z - 0.12), (0.05, tip.z - 0.17), (0.04, tip.z - 0.32), (0.015, tip.z - 0.34)], segs=10, cx=tip.x, cy=tip.y)
for k in range(8):
    a = (k + 0.5) * pi / 4
    u = (a + pi) / (2 * pi)
    p = Vector(skirt_pt(u, 0.62, -0.03, 1.22, 4, 0.32, 0.045, 16))
    if k % 2:
        star4(M("Hips_Gold"), p, p - Vector((0, 0, p.z)), 0.11)
    else:
        crescent(M("Hips_Gold"), p, p - Vector((0, 0, p.z)), 0.09, thick=0.02)


# apron: cream panel over the front of the skirt, ruffled hem, gold trim and a crescent moon
def outer_r(a, z):
    hem = 1.22 - 0.32 * abs(sin(4 * a)) ** 3
    v = max(0.0, min(1.0, (WAIST - z) / (WAIST - hem)))
    return 0.38 + 0.66 * v ** 0.75 + 0.045 * v * sin(16 * a)


def apron_pt(u, v, grow=0.035):
    a = pi + (u - 0.5) * 1.05
    z = lerp(WAIST - 0.02, 1.6 + 0.05 * sin(pi * u), v)
    r = outer_r(a, z) + grow + 0.04 * v
    return (r * sin(a), 0.8 * r * cos(a), z)


solid_sheet(M("Hips_Cream"), apron_pt, 20, 12, 0.02)
tube(M("Hips_Cream"), [Vector(apron_pt(i / 40, 1.0, 0.05)) + Vector((0, 0, 0.02 * sin(i * 1.6))) for i in range(41)], 0.05, segs=6)
tube(M("Hips_Gold"), edge_pts(lambda u, v: apron_pt(u, v, 0.05), 30, 0.86), 0.016, segs=5)
for u in (0.0, 1.0):
    tube(M("Hips_Gold"), [apron_pt(u, j / 12, 0.05) for j in range(11)], 0.015, segs=5)
p = Vector(apron_pt(0.5, 0.55, 0.06))
crescent(M("Hips_Gold"), p, Vector((0, -1, 0)), 0.15, thick=0.025)
star4(M("Hips_Gold"), p + Vector((0.12, -0.005, 0.12)), Vector((0, -1, 0)), 0.05)
# sash and the big yellow bow on her left hip
lathe(M("Hips_Pink"), [(0.37, 3.28), (0.39, 3.33), (0.39, 3.45), (0.37, 3.5)], segs=32, ys=0.8)
bow(M("Hips_Yellow"), M("Hips_Yellow"), Vector((0.36, 0.2, 3.38)), Vector((0.85, 0.55, 0)), 0.36, tails=1.6, loop_rad=0.08)
# low leather belt with pouches on her right and a yellow heart purse on her left
tilt = Matrix.Rotation(math.radians(-8), 3, "Y")
belt = [tilt @ Vector((0.46 * cos(2 * pi * i / 40), 0.4 * sin(2 * pi * i / 40), 0)) + Vector((0, 0, 3.15)) for i in range(40)]
tube(M("Hips_Brown"), belt, 0.06, segs=6, closed=True, flat=0.35)
buckle_c = tilt @ Vector((-0.12, -0.42, 0)) + Vector((0, 0, 3.15))
tube(M("Hips_Gold"), [buckle_c + Vector(d) for d in [(-0.08, 0, -0.07), (0.08, 0, -0.07), (0.08, 0, 0.07), (-0.08, 0, 0.07)]], 0.018, segs=5, closed=True)
for (cx, cy, cz) in [(-0.52, -0.05, 2.95), (-0.45, 0.25, 2.95)]:
    box(M("Hips_Brown"), (cx, cy, cz), (0.18, 0.3, 0.3), bevel=0.04)
    box(M("Hips_Brown"), (cx - 0.08, cy, cz + 0.08), (0.04, 0.32, 0.16), bevel=0.015)
    ell(M("Hips_Gold"), (cx - 0.11, cy, cz + 0.02), (0.02, 0.05, 0.04))
purse = Vector((0.42, -0.42, 2.78))
ell(M("Hips_Yellow"), purse, (0.18, 0.13, 0.16), useg=18, vseg=10)
tube(M("Hips_Yellow"), [purse + Vector((0.13 * cos(2 * pi * i / 28) * (1 + 0.15 * sin(7 * 2 * pi * i / 28)), 0.1 * sin(2 * pi * i / 28), 0.17)) for i in range(28)], 0.04, segs=6, closed=True)
tube(M("Hips_Gold"), [purse + Vector((0, 0, 0.2)), Vector((0.42, -0.42, 3.1))], 0.012, segs=5)
hc = purse + Vector((0, -0.135, 0.0))
gem(M("Hips_Gem"), hc, 0.06, 0.06, axis=(0, -1, 0))
tube(M("Hips_Gold"), [hc + Vector((0.075 * cos(2 * pi * i / 14), 0.0, 0.075 * sin(2 * pi * i / 14))) for i in range(14)], 0.013, segs=5, closed=True)
# gold chains swagged across the skirt with little gem drops
for (x0, x1, z0, sag) in [(0.36, -0.3, 3.05, 0.4), (0.3, -0.2, 2.9, 0.3)]:
    pts = []
    for i in range(17):
        t = i / 16
        x = lerp(x0, x1, t)
        z = lerp(z0, z0 - 0.05, t) - sag * sin(pi * t)
        a = pi + math.asin(max(-1.0, min(1.0, x / outer_r(pi, z))))
        r = outer_r(a, z) + 0.09
        pts.append((x, 0.8 * r * cos(a), z))
    tube(M("Hips_Gold"), pts, 0.016, segs=5)
    for t in (0.3, 0.5, 0.7):
        p = Vector(pts[int(t * 16)])
        gem(M("Hips_Gem"), p - Vector((0, 0.01, 0.08)), 0.03, 0.045)

# ============================================================== ARMS
SH = {s: Vector((sv * 0.58, 0, 4.62)) for s, sv in SIDES.items()}
EL = {s: Vector((sv * 0.68, 0, 3.85)) for s, sv in SIDES.items()}
WR = {s: Vector((sv * 0.7, -0.02, 3.15)) for s, sv in SIDES.items()}
for s, sv in SIDES.items():
    up, lo = "ArmU" + s, "ArmL" + s
    axis = (EL[s] - SH[s]).normalized()
    fx, fy, fz = frame_from(axis)
    ell(M(up + "_Blouse"), SH[s].lerp(EL[s], 0.48), (0.26, 0.26, 0.42), axes=(fx, fy, fz), useg=20, vseg=12)
    cuffc = SH[s].lerp(EL[s], 0.92)
    tube(M(up + "_Blouse"), [cuffc + (fx * cos(2 * pi * i / 40) + fy * sin(2 * pi * i / 40)) * (0.19 + 0.03 * sin(10 * 2 * pi * i / 40)) for i in range(40)], 0.05, segs=6, closed=True)
    tube(M(up + "_Pink"), [SH[s].lerp(EL[s], 0.82) + (fx * cos(2 * pi * i / 24) + fy * sin(2 * pi * i / 24)) * 0.2 for i in range(24)], 0.03, segs=6, closed=True, flat=0.5)
    bow(M(up + "_Pink"), M(up + "_Pink"), SH[s].lerp(EL[s], 0.82) + Vector((sv * 0.2, -0.02, 0)), Vector((sv, -0.3, 0)), 0.09, tails=0.16, loop_rad=0.025)
    tube(M(lo + "_Skin"), [EL[s] + Vector((0, 0, 0.05)), EL[s].lerp(WR[s], 0.5), WR[s]], 0.085, segs=14, radfn=lambda t: 1 - 0.2 * t)
    ax2 = (WR[s] - EL[s]).normalized()
    gx, gy, gz = frame_from(ax2)
    for t in (0.72, 0.82, 0.92):
        c = EL[s].lerp(WR[s], t)
        tube(M(lo + "_Gold"), [c + (gx * cos(2 * pi * i / 20) + gy * sin(2 * pi * i / 20)) * (0.088 + 0.01 * (t > 0.8)) for i in range(20)], 0.013, segs=5, closed=True)
    hand = WR[s] + Vector((sv * 0.005, -0.01, -0.13))
    ell(M(lo + "_Skin"), hand, (0.055, 0.095, 0.13), useg=14, vseg=10)
    ell(M(lo + "_Skin"), hand + Vector((-sv * 0.03, -0.09, 0.05)), (0.03, 0.03, 0.065), axes=frame_from((0, -0.5, -1)), useg=10, vseg=6)
# the gem she shows off (in her right hand)
GEMC = Vector((-0.72, -0.14, 2.97))
gem(M("Gem_Gem"), GEMC, 0.09, 0.1, axis=(0, 0, 1))
tube(M("Gem_Gold"), [GEMC + Vector((0.095 * cos(2 * pi * i / 14), 0.095 * sin(2 * pi * i / 14), 0.0)) for i in range(14)], 0.016, segs=5, closed=True)
ell(M("Gem_Gold"), GEMC + Vector((0, 0, 0.11)), (0.03, 0.03, 0.03))

# ============================================================== LEGS (boots below the skirt)
for s, sv in SIDES.items():
    cx = sv * 0.2
    lathe(M("LegU" + s + "_Cream"), [(0.16, 3.2), (0.19, 3.0), (0.18, 2.6), (0.155, 2.2), (0.135, 1.95), (0.125, 1.8)], segs=16, cx=cx)
    BOOT = [(0.135, 1.85), (0.135, 1.45), (0.125, 1.0), (0.11, 0.55), (0.115, 0.35), (0.12, 0.2)]
    lathe(M("LegL" + s + "_Boot"), BOOT, segs=20, cx=cx)

    def boot_r(z):
        for (r0, z0), (r1, z1) in zip(BOOT[1:], BOOT):
            if z0 <= z <= z1:
                return lerp(r0, r1, (z - z0) / (z1 - z0))
        return 0.12

    ell(M("LegL" + s + "_Boot"), (cx, -0.1, 0.16), (0.125, 0.27, 0.15), useg=18, vseg=10, post=lambda co: (co.x, co.y, max(co.z, 0.04)))
    lathe(M("LegL" + s + "_Boot"), [(0.075, 0.0), (0.07, 0.2)], segs=12, cx=cx, cy=0.1)
    # frilly sock cuff peeking above the boot
    lathe(M("LegL" + s + "_Cream"), [(0.13, 0.98), (0.19, 1.04), (0.205, 1.16), (0.15, 1.2)], segs=24, cx=cx, wave=lambda a, z: 0.02 * sin(10 * a))
    # pink criss-cross ribbon laces and a bow on top
    lace = []
    for k in range(9):
        z = lerp(0.42, 0.95, k / 8)
        lace.append((cx + (0.05 if k % 2 else -0.05), -(boot_r(z) + 0.01), z))
    tube(M("LegL" + s + "_Pink"), lace, 0.018, segs=5)
    bow(M("LegL" + s + "_Pink"), M("LegL" + s + "_Pink"), Vector((cx, -boot_r(0.95) - 0.03, 0.97)), Vector((0, -1, 0)), 0.09, tails=0.2, loop_rad=0.025)
    ell(M("LegL" + s + "_Gold"), (cx, -0.08, 0.035), (0.13, 0.28, 0.03), useg=18, vseg=6)

# pivots
for name, p in {
    "Origin": (0, 0, 0), "Hips": (0, 0, 3.3), "Torso": (0, 0, 3.55), "Head": (0, 0, 5.0),
    "ArmUL": tuple(SH["L"]), "ArmLL": tuple(EL["L"]), "ArmUR": tuple(SH["R"]), "ArmLR": tuple(EL["R"]),
    "LegUL": (0.21, 0, 3.15), "LegLL": (0.2, 0, 1.85), "LegUR": (-0.21, 0, 3.15), "LegLR": (-0.2, 0, 1.85),
    "Gem": tuple(GEMC),
}.items():
    M.pivot(name, p)

# ============================================================== THE STALL
S = Kit("StallKit")


def crystal(bm, base, axis, h, r):
    ax, ay, az = frame_from(axis)
    c = Vector(base)
    lo = [bm.verts.new(c + (ax * cos(2 * pi * i / 6) + ay * sin(2 * pi * i / 6)) * r) for i in range(6)]
    hi = [bm.verts.new(c + az * (h * 0.72) + (ax * cos(2 * pi * i / 6) + ay * sin(2 * pi * i / 6)) * r * 1.05) for i in range(6)]
    tip = bm.verts.new(c + az * h)
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
        bm.faces.new((hi[i], hi[j], tip))
    bm.faces.new(list(reversed(lo)))


def cluster(at, scale, colours=("Gem", "Amethyst", "Aqua")):
    at = Vector(at)
    spec = [(0, 0, 1.0, 0.0), (0.12, 0.05, 0.7, 0.35), (-0.11, 0.03, 0.75, -0.4), (0.03, -0.1, 0.55, 0.3), (-0.05, 0.11, 0.6, -0.25)]
    for k, (dx, dy, hh, lean) in enumerate(spec):
        ax_ = Vector((dx * 2.5, dy * 2.5 + lean * 0.3, 1.0)).normalized()
        crystal(S("Stall_" + colours[k % len(colours)]), at + Vector((dx, dy, 0)) * scale, ax_, 0.55 * hh * scale, 0.09 * scale)


TOP = 2.3  # counter top height
# deck and rug
box(S("Stall_Wood"), (0, 0.45, 0.15), (9.0, 4.9, 0.3), bevel=0.08)
tube(S("Stall_Gold"), [(-4.5, -2.0, 0.3), (4.5, -2.0, 0.3), (4.5, 2.9, 0.3), (-4.5, 2.9, 0.3)], 0.045, segs=6, closed=True)
ell(S("Stall_Pink"), (0, -0.3, 0.31), (1.7, 1.15, 0.02), useg=32, vseg=6)
tube(S("Stall_Cream"), [(1.62 * cos(2 * pi * i / 48), -0.3 + 1.08 * sin(2 * pi * i / 48), 0.33) for i in range(48)], 0.05, segs=6, closed=True)
# back wall with a moon-and-star panel behind her and shelves either side
box(S("Stall_WoodDark"), (0, 2.6, 3.85), (8.6, 0.3, 7.1), bevel=0.06)
box(S("Stall_Cream"), (0, 2.43, 4.55), (2.8, 0.06, 3.2), bevel=0.02)
tube(S("Stall_Gold"), [(-1.42, 2.39, 2.93), (1.42, 2.39, 2.93), (1.42, 2.39, 6.17), (-1.42, 2.39, 6.17)], 0.05, segs=6, closed=True)
crescent(S("Stall_Gold"), (0.0, 2.39, 5.1), (0, -1, 0), 0.6, thick=0.05)
star4(S("Stall_Gold"), (0.5, 2.38, 5.6), (0, -1, 0), 0.24, thick=0.03)
star4(S("Stall_Gold"), (-0.65, 2.38, 3.6), (0, -1, 0), 0.16, thick=0.03)
star4(S("Stall_Pink"), (0.7, 2.39, 3.85), (0, -1, 0), 0.13, thick=0.03, rot=pi / 4)
for sx in (1, -1):
    for z in (2.5, 3.75):
        box(S("Stall_Wood"), (sx * 3.0, 2.2, z), (2.4, 0.7, 0.1), bevel=0.02)
        tube(S("Stall_Gold"), [(sx * 1.8, 1.86, z + 0.05), (sx * 4.2, 1.86, z + 0.05)], 0.02, segs=5)
# shelf goodies: crystal clusters, books, a little treasure of coins
cluster((3.6, 2.2, 2.55), 1.0)
cluster((2.4, 2.25, 2.55), 0.8, ("Aqua", "Gem", "Amethyst"))
cluster((-3.6, 2.2, 3.8), 0.9, ("Amethyst", "Aqua", "Gem"))
for k, (col, w, h) in enumerate([("Purple", 0.14, 0.6), ("Pink", 0.12, 0.55), ("Purple", 0.16, 0.66), ("Aqua", 0.12, 0.5), ("Pink", 0.14, 0.58)]):
    box(S("Stall_" + col), (-3.4 + k * 0.18, 2.2, 2.55 + h / 2), (w, 0.45, h), bevel=0.015)
    box(S("Stall_Gold"), (-3.4 + k * 0.18, 1.97, 2.55 + h * 0.75), (w * 0.8, 0.01, 0.05), bevel=0)
for k in range(5):
    lathe(S("Stall_Gold"), [(0.12, 3.8 + k * 0.045), (0.13, 3.82 + k * 0.045), (0.12, 3.84 + k * 0.045)], segs=16, cx=2.6, cy=2.15)
    lathe(S("Stall_Gold"), [(0.12, 3.8 + k * 0.045), (0.13, 3.82 + k * 0.045), (0.12, 3.84 + k * 0.045)], segs=16, cx=3.0 + 0.02 * k, cy=2.2)
cluster((3.7, 2.2, 3.8), 0.7, ("Gem",))

# side counters (cream cloth with a scalloped drape, pink front panels, gold emblems)
for sx in (1, -1):
    cxx = sx * 3.0
    box(S("Stall_Wood"), (cxx, 0.45, 1.15), (2.2, 2.7, 1.7), bevel=0.06)
    box(S("Stall_Pink"), (cxx, -0.92, 1.15), (1.8, 0.06, 1.2), bevel=0.02)
    tube(S("Stall_Gold"), [(cxx - 0.9, -0.96, 0.55), (cxx + 0.9, -0.96, 0.55), (cxx + 0.9, -0.96, 1.75), (cxx - 0.9, -0.96, 1.75)], 0.03, segs=5, closed=True)
    if sx > 0:
        star4(S("Stall_Gold"), (cxx, -0.96, 1.2), (0, -1, 0), 0.32, thick=0.03)
    else:
        crescent(S("Stall_Gold"), (cxx, -0.96, 1.2), (0, -1, 0), 0.28, thick=0.04)
    box(S("Stall_Cream"), (cxx, 0.45, TOP - 0.25), (2.4, 2.9, 0.1), bevel=0.02)

    def drape(u, v, cx_=cxx):
        x = cx_ - 1.2 + 2.4 * u
        sc = abs(sin(pi * 5 * u))
        return (x, -1.0 - 0.02 * v, TOP - 0.2 - (0.32 + 0.16 * sc) * v)

    solid_sheet(S("Stall_Cream"), drape, 60, 4, 0.03)
    tube(S("Stall_Gold"), [drape(i / 60, 1.0) for i in range(61)], 0.022, segs=5)
    for k in range(5):
        p = Vector(drape((k + 0.5) / 5, 1.0))
        lathe(S("Stall_Gold"), [(0.02, p.z - 0.02), (0.05, p.z - 0.07), (0.04, p.z - 0.2), (0.012, p.z - 0.22)], segs=10, cx=p.x, cy=p.y)

# posts: cream with a gold spiral and ball finials
for (px, py) in [(-4.25, -1.65), (4.25, -1.65), (-4.25, 2.6), (4.25, 2.6)]:
    lathe(S("Stall_Cream"), [(0.17, 0.3), (0.17, 7.85)], segs=16, cx=px, cy=py)
    tube(S("Stall_Gold"), [(px + 0.19 * cos(a), py + 0.19 * sin(a), 0.4 + 7.3 * a / (2 * pi * 7)) for a in [i * 2 * pi * 7 / 210 for i in range(211)]], 0.04, segs=6)
    ell(S("Stall_Gold"), (px, py, 7.9), (0.2, 0.2, 0.2))


# striped awning sloping down to the front, scalloped valance with tassels
def roof(u, v):
    x = lerp(-4.6, 4.6, u)
    y = lerp(2.8, -1.95, v)
    z = lerp(8.55, 7.65, v) + 0.35 * sin(pi * v) - 0.08 * (x / 4.6) ** 2
    return (x, y, z)


N = 10
for k in range(N):
    col = "Pink" if k % 2 == 0 else "Cream"
    u0, u1 = k / N, (k + 1) / N
    solid_sheet(S("Stall_" + col), lambda u, v, a=u0, b=u1: roof(lerp(a, b, u), v), 4, 12, 0.06)

    def val(u, v, a=u0, b=u1):
        x, y, z = roof(lerp(a, b, u), 1.0)
        return (x, y - 0.03, z - (0.3 + 0.25 * sin(pi * u)) * v)

    solid_sheet(S("Stall_" + ("Cream" if k % 2 == 0 else "Pink")), val, 8, 4, 0.04)
    x, y, z = val(0.5, 1.0)
    lathe(S("Stall_Gold"), [(0.025, z), (0.06, z - 0.06), (0.05, z - 0.24), (0.015, z - 0.27)], segs=10, cx=x, cy=y)
tube(S("Stall_Gold"), [roof(i / 40, 1.0) for i in range(41)], 0.045, segs=6)
tube(S("Stall_Gold"), [roof(i / 40, 0.0) for i in range(41)], 0.045, segs=6)

# sign board on the front of the awning (the game writes the shop name on it)
SIGN = Vector((0, -2.02, 8.65))
box(S("Stall_Wood"), (SIGN.x, SIGN.y + 0.1, SIGN.z), (4.2, 0.16, 0.95), bevel=0.06)
tube(S("Stall_Gold"), [(-2.05, SIGN.y, SIGN.z - 0.42), (2.05, SIGN.y, SIGN.z - 0.42), (2.05, SIGN.y, SIGN.z + 0.42), (-2.05, SIGN.y, SIGN.z + 0.42)], 0.045, segs=6, closed=True)
star4(S("Stall_Gold"), (0, SIGN.y + 0.1, SIGN.z + 0.75), (0, -1, 0), 0.32, thick=0.06)
gem(S("Stall_Gem"), (0, SIGN.y + 0.02, SIGN.z + 0.75), 0.08, 0.08, axis=(0, -1, 0))
for sx in (1, -1):
    gem(S("Stall_Gem"), (sx * 2.25, SIGN.y + 0.05, SIGN.z), 0.09, 0.12)
    star4(S("Stall_Gold"), (sx * 1.75, SIGN.y - 0.01, SIGN.z), (0, -1, 0), 0.12, thick=0.02)

# hanging lanterns at the front corners (they sway in game)
for tag, sx in (("L", 1), ("R", -1)):
    hook = Vector((sx * 3.85, -1.8, 7.6))
    g, glow = S("Lantern" + tag + "_Gold"), S("Lantern" + tag + "_Glow")
    tube(g, [hook, hook - Vector((0, 0, 0.45))], 0.02, segs=5)
    c = hook - Vector((0, 0, 0.85))
    ell(g, c + Vector((0, 0, 0.3)), (0.2, 0.2, 0.08))
    ell(g, c - Vector((0, 0, 0.27)), (0.18, 0.18, 0.06))
    for i in range(4):
        a = pi / 4 + i * pi / 2
        tube(g, [c + Vector((0.17 * cos(a), 0.17 * sin(a), 0.27)), c + Vector((0.2 * cos(a), 0.2 * sin(a), 0.0)), c + Vector((0.16 * cos(a), 0.16 * sin(a), -0.25))], 0.02, segs=5)
    ell(g, c + Vector((0, 0, 0.4)), (0.05, 0.05, 0.08))
    ell(glow, c, (0.15, 0.15, 0.22), useg=16, vseg=10)
    S.pivot("Lantern" + tag, tuple(hook))

# ---- counter goodies (left: treasure chest, coins, butterfly dome; right: orrery, book, bunny)
T = TOP - 0.2
# treasure chest overflowing with crystals
ch = Vector((3.35, 0.75, T))
box(S("Stall_Brown"), ch + Vector((0, 0, 0.24)), (1.0, 0.6, 0.48), bevel=0.04)
for dx in (-0.35, 0.35):
    box(S("Stall_Gold"), ch + Vector((dx, 0, 0.24)), (0.08, 0.63, 0.5), bevel=0.01)
box(S("Stall_Brown"), ch + Vector((0, 0.36, 0.72)), (1.0, 0.12, 0.5), bevel=0.04)
box(S("Stall_Gold"), ch + Vector((0, 0.29, 0.98)), (1.02, 0.1, 0.06), bevel=0.01)
box(S("Stall_Gold"), ch + Vector((0, -0.31, 0.38)), (0.12, 0.03, 0.14), bevel=0.01)
cluster(ch + Vector((-0.2, 0.0, 0.45)), 0.9)
cluster(ch + Vector((0.22, 0.05, 0.45)), 0.75, ("Amethyst", "Gem"))
for k in range(9):  # coins spilled in front of the chest
    a = k * 2.4
    lathe(S("Stall_Gold"), [(0.1, T), (0.11, T + 0.02), (0.1, T + 0.04)], segs=14, cx=ch.x + 0.38 * cos(a) * (0.6 + 0.4 * (k % 3) / 2), cy=ch.y - 0.45 + 0.15 * sin(a))
# coin stacks
for (cx, cy, n) in [(2.3, -0.45, 6), (2.6, -0.3, 4), (2.15, -0.15, 3)]:
    for k in range(n):
        lathe(S("Stall_Gold"), [(0.12, T + k * 0.05), (0.13, T + 0.025 + k * 0.05), (0.12, T + 0.05 + k * 0.05)], segs=16, cx=cx + 0.01 * ((k * 7) % 3 - 1), cy=cy)
# glass dome with a butterfly inside
dm = Vector((2.35, 0.75, T))
lathe(S("Stall_Gold"), [(0.32, dm.z), (0.34, dm.z + 0.06), (0.3, dm.z + 0.14), (0.27, dm.z + 0.15)], segs=24, cx=dm.x, cy=dm.y)
dome = [(0.26 * cos(t * pi / 2) + 0.005, dm.z + 0.15 + 0.5 * sin(t * pi / 2)) for t in [i / 10 for i in range(11)]]
lathe(S("Stall_Glass"), dome, segs=24, cx=dm.x, cy=dm.y)
for s in (1, -1):
    for (dz, rr) in ((0.06, 0.12), (-0.05, 0.08)):
        ell(S("Stall_Gem"), dm + Vector((s * rr * 0.9, 0, 0.42 + dz)), (rr, 0.015, rr * 0.75), axes=frame_from((0, -1, 0)), useg=12, vseg=6)
ell(S("Stall_Purple"), dm + Vector((0, 0, 0.42)), (0.02, 0.02, 0.09))
cluster(dm + Vector((0, 0, 0.15)), 0.35, ("Aqua",))

# orrery (rings spin in game)
orb = Vector((-3.35, 0.7, T))
lathe(S("Stall_Gold"), [(0.3, orb.z), (0.3, orb.z + 0.08), (0.12, orb.z + 0.14), (0.05, orb.z + 0.2), (0.04, orb.z + 0.65), (0.07, orb.z + 0.7)], segs=20, cx=orb.x, cy=orb.y)
OC = orb + Vector((0, 0, 0.98))
gem(S("Stall_Gem"), OC, 0.13, 0.13)
star4(S("Stall_Gem"), OC + Vector((0, -0.02, 0)), (0, -1, 0), 0.2, thick=0.03)
for tag, rr, tilt_ in (("A", 0.42, 0.45), ("B", 0.32, -1.0)):
    R = Matrix.Rotation(tilt_, 3, "X")
    tube(S("Orrery" + tag + "_Gold"), [OC + R @ Vector((rr * cos(2 * pi * i / 40), rr * sin(2 * pi * i / 40), 0)) for i in range(40)], 0.025, segs=6, closed=True)
    ell(S("Orrery" + tag + "_Gold"), OC + R @ Vector((rr, 0, 0)), (0.06, 0.06, 0.06))
    S.pivot("Orrery" + tag, tuple(OC))
# book with a scroll on it
bk = Vector((-2.45, -0.35, T))
box(S("Stall_Purple"), bk + Vector((0, 0, 0.09)), (0.8, 0.56, 0.18), bevel=0.03)
box(S("Stall_Cream"), bk + Vector((0.03, 0, 0.09)), (0.76, 0.5, 0.13), bevel=0.01)
for dx in (-0.36, 0.36):
    for dy in (-0.24, 0.24):
        box(S("Stall_Gold"), bk + Vector((dx, dy, 0.19)), (0.1, 0.1, 0.02), bevel=0.005)
gem(S("Stall_Gem"), bk + Vector((0, -0.29, 0.09)), 0.05, 0.05, axis=(0, -1, 0))
tube(S("Stall_Cream"), [bk + Vector((-0.3, 0.05, 0.27)), bk + Vector((0.3, 0.1, 0.27))], 0.07, segs=12)
tube(S("Stall_Pink"), [bk + Vector((0.0, 0.075 + 0.078 * cos(a), 0.27 + 0.078 * sin(a))) for a in [2 * pi * i / 16 for i in range(16)]], 0.015, segs=5, closed=True)
# plush bunny
bn_ = Vector((-2.35, 0.75, T))
ell(S("Stall_Plush"), bn_ + Vector((0, 0, 0.3)), (0.28, 0.24, 0.3))
ell(S("Stall_Plush"), bn_ + Vector((0, -0.02, 0.78)), (0.26, 0.23, 0.24))
for s in (1, -1):
    ear = Matrix.Rotation(s * 0.25, 3, "Y")
    ell(S("Stall_Plush"), bn_ + Vector((s * 0.12, 0.02, 1.12)), (0.075, 0.05, 0.25), axes=(ear @ Vector((1, 0, 0)), ear @ Vector((0, 1, 0)), ear @ Vector((0, 0, 1))))
    ell(S("Stall_Pink"), bn_ + Vector((s * 0.12, -0.02, 1.12)), (0.04, 0.02, 0.17), axes=(ear @ Vector((1, 0, 0)), ear @ Vector((0, 1, 0)), ear @ Vector((0, 0, 1))))
    ell(S("Stall_Plush"), bn_ + Vector((s * 0.14, -0.2, 0.08)), (0.09, 0.12, 0.08))
    ell(S("Stall_Dark"), bn_ + Vector((s * 0.09, -0.235, 0.8)), (0.035, 0.015, 0.045))
    ell(S("Stall_Pink"), bn_ + Vector((s * 0.16, -0.21, 0.72)), (0.045, 0.012, 0.025))
ell(S("Stall_Pink"), bn_ + Vector((0, -0.245, 0.74)), (0.025, 0.012, 0.018))
bow(S("Stall_Pink"), S("Stall_Pink"), bn_ + Vector((0, -0.2, 0.55)), Vector((0, -1, 0)), 0.1, tails=0.12, loop_rad=0.025)

S.pivot("Origin", (0, 0, 0))
S.pivot("Sign", tuple(SIGN))
S.pivot("Keeper", (0, -0.35, 0.3))

# ============================================================== build, export, preview
M.build(flat_suffixes=("_Gem",))
S.build(flat_suffixes=("_Gem", "_Amethyst", "_Aqua"))
M.export(os.path.join(ART, "MerchantKit.glb"))
S.export(os.path.join(ART, "StallKit.glb"))

PAL = {
    "Skin": (255, 220, 202), "Hair": (250, 150, 186), "Pink": (232, 84, 145), "Magenta": (205, 56, 122),
    "Blouse": (255, 247, 240), "Cream": (255, 244, 232), "Yellow": (255, 212, 96), "Gold": (240, 188, 70),
    "Brown": (112, 64, 52), "Boot": (110, 58, 50), "Gem": (255, 92, 172), "Eye": (236, 150, 52), "Dark": (70, 36, 44),
    "White": (255, 255, 255), "Blush": (255, 160, 182), "Mouth": (196, 64, 88),
    "Wood": (226, 172, 122), "WoodDark": (168, 108, 82), "Amethyst": (186, 120, 255), "Aqua": (120, 212, 255),
    "Purple": (150, 74, 156), "Glow": (255, 226, 150), "Glass": (225, 240, 255), "Plush": (255, 224, 234),
}
M.paint(PAL, emissive=("Eye", "Gem"))
S.paint(PAL, emissive=("Glow", "Gem", "Amethyst", "Aqua"), glass=("Glass",))
shoot = render_rig(3.3)
mobjs = list(M.objs.values())
sobjs = list(S.objs.values())
shoot((0.15, -1, 0.12), (0, 0, 3.35), 7.2, os.path.join(PREVIEW, "lunette_front.png"), show=mobjs)
shoot((1, -0.15, 0.1), (0, 0, 3.35), 7.2, os.path.join(PREVIEW, "lunette_side.png"), show=mobjs)
shoot((-0.3, 1, 0.12), (0, 0, 3.35), 7.2, os.path.join(PREVIEW, "lunette_back.png"), show=mobjs)
shoot((0.2, -1, 0.05), (0, 0, 5.3), 2.2, os.path.join(PREVIEW, "lunette_face.png"), res=(512, 512), show=mobjs)
# her standing at the stall
for o in mobjs:
    o.location = (0, -0.35, 0.3)
shoot((0.45, -1, 0.3), (0, 0.4, 4.4), 12.0, os.path.join(PREVIEW, "stall.png"), res=(800, 720), show=mobjs + sobjs)
for o in mobjs:
    o.location = (0, 0, 0)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "MerchantKit.blend"))
print("ALL_DONE")
