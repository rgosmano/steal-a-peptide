# Lirien Astrabel, the Traveling Merchant, and her caravan, from the user's "Traveling Merchant &
# Caravan" character sheet: a warm, cheerful young woman with long caramel hair and a side braid,
# golden eyes, a wide cream sun hat with pink roses and long ribbons; a cream blouse, a brown laced
# corset with a gold star brooch, a pink hooded capelet and a long pink cloak with gold star trim and
# tassels; a layered cream skirt with a pink star tabard; a leather trade satchel and belt pouches;
# brown lace-up boots; a gold star staff topped with a pink crystal. (The sheet's "vial charm" and
# "essence vials" are left out: no vials in this game. Crystal charms instead.)
# Her caravan: a gold-trimmed wagon with a striped pink/yellow barrel roof, a crystal finial, star-spoke
# wheels, a shop window full of goods under a side awning, crystal lanterns and pennants, pulled by
# two cream ponies in pink-and-gold harness with feather plumes.
#
# Run headless:  blender -b --factory-startup -P tools/blender/lirien_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/TraderKit.glb (her: rigid pieces per bone), art/CaravanKit.glb, art/LirienKit.blend and previews.
#
# Naming: <Bone>_<Colour>. Trader bones: Hips (root), Torso, Head, ArmUL/ArmLL/ArmUR/ArmLR, Staff (in her
# left hand), LegUL/LegLL/LegUR/LegLR. Head_Shut = closed happy eyes.
# Caravan: Wagon_<Colour> static; WheelFL/FR/BL/BR_<Colour> spin about Pivot_Wheel*; ponies: PonyA/PonyB
# bodies, LegA1..A4 / LegB1..B4 swing about Pivot_LegA1.. (hips/shoulders), TailA/TailB sway about
# Pivot_TailA/B, HeadA/HeadB nod about Pivot_HeadA/B. Pivot_Driver = the driver's seat, Pivot_Front = the
# ponies' noses. Faces -Y (Roblox LookVector), Z up, 1 unit = 1 stud; her left is +X.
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

T = Kit("TraderKit")
SIDES = {"L": 1.0, "R": -1.0}


def ring(bm, center, normal, r, rad, n=24, segs=6, wave=None):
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


def rose(bm_petal, bm_leaf, center, normal, r):
    """A little cabbage rose: three rings of cupped petals and two leaves."""
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    for ringi, (n, rr, tilt) in enumerate(((5, 0.75, 0.45), (4, 0.45, 0.65), (3, 0.2, 0.85))):
        for k in range(n):
            a = 2 * pi * k / n + ringi * 0.6
            d = ax * cos(a) + ay * sin(a)
            p = c + d * r * rr + az * r * (0.1 + 0.25 * ringi)
            ell(bm_petal, p, (r * 0.42, r * 0.3, r * 0.18), axes=(d, d.cross(az), (az * tilt + d * (1 - tilt)).normalized()), useg=8, vseg=5)
    for k in (0, 1):
        d = ax * cos(k * 2.4 + 0.7) + ay * sin(k * 2.4 + 0.7)
        ell(bm_leaf, c + d * r * 1.05 - az * r * 0.05, (r * 0.55, r * 0.22, r * 0.05), axes=(d, d.cross(az), az), useg=8, vseg=4)


def tassel(bm_cord, bm_tuft, top, length=0.32, r=0.05):
    t = Vector(top)
    ell(bm_cord, t, (r * 0.7, r * 0.7, r * 0.7), useg=8, vseg=5)
    tube(bm_tuft, [t - Vector((0, 0, r * 0.4)), t - Vector((0, 0, length))], r, segs=8, radfn=lambda u: 0.5 + 0.9 * u)


def star_ring(bm_gold, bm_gem, center, normal, r):
    """Gold ring with four star points and a crystal in the middle (her staff head, the compass)."""
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    ring(bm_gold, c, normal, r, r * 0.09, n=28, segs=6)
    for k in range(4):
        a = pi / 2 * k + pi / 4
        d = ax * cos(a) + ay * sin(a)
        tube(bm_gold, [c + d * r * 0.95, c + d * r * 1.55], r * 0.12, segs=6, radfn=lambda u: 1 - 0.95 * u)
    for k in range(4):
        a = pi / 2 * k
        d = ax * cos(a) + ay * sin(a)
        tube(bm_gold, [c + d * r * 0.95, c + d * r * 1.3], r * 0.08, segs=6, radfn=lambda u: 1 - 0.9 * u)
    star4(bm_gold, c, normal, r * 0.75, thick=r * 0.06, inner=0.28)
    gem(bm_gem, c, r * 0.32, r * 0.55, axis=tuple(ay))


# ============================================================== HEAD (pivot: neck 5.3)
HZ = 5.88
HRAD = (0.41, 0.43, 0.53)


def face_taper(co):
    k = max(0.0, (HZ - co.z) / HRAD[2])
    s = 1.0 - 0.33 * k ** 1.5
    return (co.x * s, co.y * (1.0 - 0.12 * k ** 1.5), co.z)


def face_y(x, z, off=0.0):
    k = max(0.0, (HZ - z) / HRAD[2])
    sx = 1.0 - 0.33 * k ** 1.5
    sy = 1.0 - 0.12 * k ** 1.5
    q = 1 - (x / (HRAD[0] * sx)) ** 2 - ((z - HZ) / HRAD[2]) ** 2
    return -HRAD[1] * sy * math.sqrt(max(q, 0.0)) - off


ell(T("Head_Skin"), (0, 0, HZ), HRAD, useg=30, vseg=20, post=face_taper)
lathe(T("Head_Skin"), [(0.14, 5.16), (0.15, 5.5)], segs=14)  # neck
ell(T("Head_Skin"), (0, face_y(0, 5.79, -0.035), 5.79), (0.035, 0.045, 0.08), useg=10, vseg=8)  # nose
for s in SIDES.values():
    ell(T("Head_Skin"), (s * 0.41, 0.02, 5.86), (0.045, 0.075, 0.12), useg=10, vseg=8)
    ex, ez = s * 0.165, 5.91
    ell(T("Head_Eye"), (ex, face_y(ex, ez, -0.012), ez), (0.1, 0.03, 0.08), useg=16, vseg=8)
    ell(T("Head_Dark"), (ex + s * 0.004, face_y(ex, ez, 0.016), ez - 0.006), (0.048, 0.018, 0.06), useg=10, vseg=8)
    ell(T("Head_White"), (ex - s * 0.03, face_y(ex, ez, 0.03), ez + 0.035), (0.022, 0.01, 0.022), useg=8, vseg=6)
    ell(T("Head_White"), (ex + s * 0.025, face_y(ex, ez, 0.03), ez - 0.035), (0.012, 0.008, 0.012), useg=6, vseg=4)
    lid = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.105, 0.12, t)
        z = ez + 0.07 + 0.024 * sin(pi * t)
        lid.append((x, face_y(x, z, 0.018), z))
    tube(T("Head_Dark"), lid, 0.02, segs=6, radfn=lambda t: 0.6 + 0.7 * t, flat=0.5)
    # three upswept lashes at the outer corner
    oc = Vector(lid[-1])
    for k in range(3):
        tube(T("Head_Dark"), [oc + Vector((-s * 0.01 * k, 0, -0.012 * k)), oc + Vector((s * (0.06 - 0.01 * k), -0.01, 0.03 - 0.015 * k))], 0.009, segs=4, radfn=lambda u: 1 - 0.8 * u)
    brow = []
    for k in range(7):
        t = k / 6
        x = ex + s * lerp(-0.08, 0.12, t)
        z = ez + 0.19 + 0.025 * sin(pi * t)
        brow.append((x, face_y(x, z, 0.02), z))
    tube(T("Head_Hair"), brow, 0.016, segs=6, flat=0.45)
    shut = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.1, 0.1, t)
        z = ez - 0.005 + 0.032 * sin(pi * t)
        shut.append((x, face_y(x, z, 0.03), z))
    tube(T("Head_Shut"), shut, 0.02, segs=6, flat=0.5)
    ell(T("Head_Blush"), (s * 0.24, face_y(s * 0.24, 5.74, -0.005), 5.74), (0.08, 0.012, 0.045), useg=10, vseg=6)
# a bright open smile
smile_pts = []
for k in range(11):
    t = k / 10
    x = lerp(-0.12, 0.12, t)
    z = 5.61 + 0.035 * (2 * t - 1) ** 2
    smile_pts.append(Vector((x, face_y(x, z, 0.004), z)))
tube(T("Head_Mouth"), smile_pts, 0.017, segs=6)
mouth = T("Head_Mouth")
lv = [mouth.verts.new(Vector((lerp(-0.1, 0.1, k / 8), face_y(lerp(-0.1, 0.1, k / 8), 5.61 - 0.07 * sin(pi * k / 8), 0.006), 5.61 - 0.07 * sin(pi * k / 8)))) for k in range(9)]
for k in range(8):
    xm = lerp(-0.1, 0.1, (k + 0.5) / 8)
    tv = mouth.verts.new(Vector((xm, face_y(xm, 5.615, 0.006), 5.615)))
    mouth.faces.new((lv[k], lv[k + 1], tv))
tube(T("Head_Teeth"), [Vector((lerp(-0.07, 0.07, k / 6), face_y(lerp(-0.07, 0.07, k / 6), 5.59, 0.01), 5.59)) for k in range(7)], 0.015, segs=6, flat=0.5)
ell(T("Head_Tongue"), (0, face_y(0, 5.56, 0.004), 5.555), (0.05, 0.012, 0.022), useg=8, vseg=5)
# gold star earrings with a pink crystal drop
for s in SIDES.values():
    stud = Vector((s * 0.43, -0.01, 5.74))
    star4(T("Head_Gold"), stud, (s, -0.3, 0), 0.05, thick=0.01)
    tube(T("Head_Gold"), [stud, stud - Vector((0, 0, 0.1))], 0.007, segs=4)
    gem(T("Head_Gem"), stud - Vector((0, 0, 0.16)), 0.03, 0.05)

# long wavy caramel hair: a cap, side-swept bangs, long locks down her back, a braid over her right shoulder
bm = T("Head_Hair")
ell(bm, (0, 0.05, 5.98), (0.47, 0.48, 0.49), useg=28, vseg=16)
BANGS = [
    ((0.02, -0.33, 6.36), (-0.1, -0.5, 6.15), (-0.22, -0.48, 6.0), 0.12),
    ((0.18, -0.3, 6.35), (0.1, -0.49, 6.12), (0.02, -0.47, 6.02), 0.1),
    ((-0.2, -0.3, 6.34), (-0.34, -0.44, 6.06), (-0.4, -0.38, 5.86), 0.11),
    ((0.32, -0.24, 6.3), (0.44, -0.34, 6.0), (0.42, -0.28, 5.7), 0.1),
]
for a, b, c, r in BANGS:
    a, b, c = Vector(a), Vector(b), Vector(c)
    pts = [a.lerp(b, t / 4) if t <= 4 else b.lerp(c, (t - 4) / 4) for t in range(9)]
    tube(bm, pts, r, segs=10, radfn=lambda t: 1.0 - 0.85 * t ** 1.2, flat=0.6)
# long locks falling behind the shoulders to the waist, gently waving
for k in range(15):
    a = lerp(-2.4, 2.4, k / 14)
    x0, y0 = 0.38 * sin(a), 0.1 + 0.36 * cos(a) * 0.9
    pts = []
    for i in range(13):
        t = i / 12
        out = 0.12 + 0.14 * t
        pts.append(Vector((x0 * (1 + out) + 0.04 * sin(t * 8 + k * 0.7), y0 + 0.12 * t + abs(x0) * 0.1, 6.05 - (2.3 - 0.15 * abs(sin(a))) * t)))
    tube(bm, pts, 0.19, segs=10, radfn=lambda u: 1.0 - 0.55 * u ** 1.5, flat=0.4)
# the braid over her right shoulder, tied with a pink ribbon bow
start = Vector((-0.38, -0.08, 5.7))
plaits = [start + Vector((-0.05 * sin(t * pi), -0.24 * t, -1.35 * t)) for t in [k / 15 for k in range(16)]]
for k, p in enumerate(plaits[:-1]):
    nxt = plaits[k + 1]
    side = Vector((0.04 if k % 2 else -0.04, 0, 0))
    ell(T("Head_Hair"), p.lerp(nxt, 0.5) + side, (0.075 - 0.002 * k, 0.07, 0.09), useg=10, vseg=6)
bow = plaits[-2]
ring(T("Head_Ribbon"), bow, (0, -0.2, 1), 0.06, 0.025, n=12)
for d in (1, -1):
    ell(T("Head_Ribbon"), bow + Vector((d * 0.1, -0.05, 0.02)), (0.09, 0.03, 0.06), useg=8, vseg=5)
    tube(T("Head_Ribbon"), [bow, bow + Vector((d * 0.07, -0.06, -0.32))], 0.03, segs=5, flat=0.3)
tube(T("Head_Hair"), [plaits[-2], plaits[-1] + Vector((0, -0.03, -0.2))], 0.065, segs=8, radfn=lambda t: 1 - 0.8 * t)

# the wide sun hat: cream brim with a slight wave, a pink band, pink roses, long trailing ribbons
HB = 6.28


def brim_pt(u, v, under=0.0):
    a = 2 * pi * u
    r = 0.5 + 0.62 * v
    droop = 0.12 * v ** 1.5 - 0.05 * v * cos(a + pi / 2) + 0.04 * v * sin(5 * a)
    return (r * cos(a), r * sin(a) + 0.04, HB - droop - under)


solid_sheet(T("Head_Hat"), brim_pt, 56, 6, 0.03, closed_u=True)
solid_sheet(T("Head_Yellow"), lambda u, v: brim_pt(u, v, 0.035), 56, 6, 0.012, closed_u=True)
tube(T("Head_Ribbon"), edge_pts(lambda u, v: brim_pt(u, v, -0.005), 80, 1.0, closed=True), 0.022, segs=6, closed=True)
lathe(T("Head_Hat"), [(0.5, HB - 0.02), (0.52, HB + 0.14), (0.49, HB + 0.34), (0.38, HB + 0.5), (0.18, HB + 0.57), (0.02, HB + 0.59)], segs=32, cy=0.04,
      wave=lambda a, z: 0.015 * sin(4 * a))
lathe(T("Head_Ribbon"), [(0.53, HB + 0.03), (0.545, HB + 0.08), (0.545, HB + 0.2), (0.53, HB + 0.24)], segs=32, cy=0.04)
hd = Vector((0.36, -0.3, HB + 0.16))
for off, rr in (((0.0, 0.0, 0.0), 0.16), ((0.17, 0.1, -0.02), 0.13), ((-0.12, -0.08, 0.06), 0.11), ((0.08, -0.14, -0.08), 0.1)):
    rose(T("Head_Flower"), T("Head_Leaf"), hd + Vector(off), (0.6, -0.8, 0.3), rr)
for k, (sw, ln) in enumerate(((0.2, 1.7), (0.35, 1.4), (0.05, 1.9))):  # long ribbons trailing down her back
    base = Vector((0.3 + 0.05 * k, 0.35, HB + 0.1))
    pts = [base + Vector((sw * t, 0.25 * t, -ln * t)) + Vector((0.08 * sin(t * 5 + k), 0.04 * sin(t * 4), 0)) for t in [i / 12 for i in range(13)]]
    tube(T("Head_Ribbon"), pts, 0.07, segs=6, flat=0.2, radfn=lambda u: 1 - 0.25 * u)

# ============================================================== TORSO (pivot: waist 3.75)
CHEST = [(0.33, 3.6), (0.31, 3.85), (0.34, 4.15), (0.42, 4.5), (0.46, 4.78), (0.44, 5.0), (0.28, 5.15), (0.15, 5.25)]
YS = 0.7


def chest_r(z):
    for (r0, z0), (r1, z1) in zip(CHEST, CHEST[1:]):
        if z0 <= z <= z1:
            return lerp(r0, r1, (z - z0) / (z1 - z0))
    return CHEST[0][0] if z < CHEST[0][1] else CHEST[-1][0]


def on_chest(x, z, off=0.012):
    r = chest_r(z)
    return (x, -YS * math.sqrt(max(r * r - x * x, 0.0)) - off, z)


lathe(T("Torso_Cream"), CHEST, segs=30, ys=YS)  # cream blouse
# a frilled collar and a pink crystal pendant on a gold chain
for k in range(24):
    a = lerp(-pi * 0.85, pi * 0.85, k / 23)
    p = Vector((0.2 * sin(a), -0.15 * cos(a) + 0.02, 5.12))
    ell(T("Torso_White"), p, (0.06, 0.06, 0.035), useg=8, vseg=4)
chain = [on_chest(0.14 * lerp(-1, 1, i / 16), 5.05 - 0.25 * (1 - lerp(-1, 1, i / 16) ** 2), 0.02) for i in range(17)]
tube(T("Torso_Gold"), chain, 0.011, segs=4)
gem(T("Torso_Gem"), Vector(chain[8]) + Vector((0, -0.02, -0.07)), 0.04, 0.07)


# brown corset from the waist to under the bust, gold lacing up the front, a gold star brooch
def corset_pt(u, v, grow=0.0):
    a = lerp(-pi, pi, u)
    z = lerp(3.6, 4.45, v) + (0.06 * cos(a) * v if v > 0.9 else 0)
    r = chest_r(z) + 0.035 + grow
    return (r * sin(a), -YS * r * cos(a), z)


solid_sheet(T("Torso_Leather"), corset_pt, 36, 6, 0.03, closed_u=True)
for k in range(6):
    z0 = 3.7 + 0.12 * k
    tube(T("Torso_Gold"), [on_chest(-0.06, z0, 0.05), on_chest(0.06, z0 + 0.1, 0.05)], 0.01, segs=4)
    tube(T("Torso_Gold"), [on_chest(0.06, z0, 0.05), on_chest(-0.06, z0 + 0.1, 0.05)], 0.01, segs=4)
br = Vector(on_chest(0.0, 4.55, 0.06))
star_ring(T("Torso_Gold"), T("Torso_Gem"), br, (0, -1, 0), 0.09)


# the pink hooded capelet over her shoulders (hood down behind), gold trim and stars, star clasp
def capelet_pt(u, v, grow=0.0):
    a = lerp(-pi + 0.35, pi - 0.35, u)
    back = (cos(a) + 1) / 2
    r = 0.34 + (0.5 + 0.06 * back) * v ** 0.8 + grow
    z = 5.14 - (0.7 + 0.25 * back) * v - 0.05 * v * abs(sin(5 * a))
    return (r * sin(a), 0.04 + r * 0.82 * cos(a), z)


solid_sheet(T("Torso_Pink"), capelet_pt, 48, 8, 0.03)
tube(T("Torso_Gold"), edge_pts(lambda u, v: capelet_pt(u, v, 0.01), 70, 1.0), 0.02, segs=5)
for u in (0.0, 1.0):
    tube(T("Torso_Gold"), [capelet_pt(u, j / 8, 0.012) for j in range(9)], 0.018, segs=5)
for k in range(5):  # little gold stars scattered on the capelet
    u = 0.2 + 0.15 * k
    p = Vector(capelet_pt(u, 0.6, 0.03))
    n = (p - Vector((0, 0.04, p.z))).normalized()
    star4(T("Torso_Gold"), p, tuple(n), 0.06, thick=0.012)
# the hood, folded down behind her neck
hood = [Vector((0.3 * sin(a), 0.32 + 0.12 * cos(a), 5.15 + 0.12 * cos(a))) for a in [lerp(-pi * 0.8, pi * 0.8, i / 16) for i in range(17)]]
tube(T("Torso_Pink"), hood, 0.13, segs=10, flat=0.55)
tube(T("Torso_Gold"), [h + Vector((0, 0.04, 0.08)) for h in hood], 0.02, segs=5)
clasp = Vector((0, -0.2, 5.06))
star_ring(T("Torso_Gold"), T("Torso_Gem"), clasp, (0, -1, 0.15), 0.07)
for d in (1, -1):
    tube(T("Torso_Gold"), [clasp + Vector((d * 0.05, 0, 0)), clasp + Vector((d * 0.22, 0.04, 0.05))], 0.012, segs=4)


# the long cloak from her shoulders to her calves: pink outside, yellow lining, gold star border, tassels
def cloak_pt(u, v, inner=0.0):
    a = lerp(-pi + 0.9, pi - 0.9, u)
    back = (cos(a) + 1) / 2
    r = 0.44 + (0.35 + 0.35 * back) * v ** 0.9 - inner
    z = lerp(5.0, 1.1 + 0.15 * (1 - back), v) + 0.05 * v * sin(8 * a)
    return (r * sin(a), 0.1 + 0.78 * r * cos(a), z)


solid_sheet(T("Torso_Pink"), cloak_pt, 64, 14, 0.03)
solid_sheet(T("Torso_Yellow"), lambda u, v: cloak_pt(u, v, 0.035), 64, 14, 0.012)
tube(T("Torso_Gold"), edge_pts(lambda u, v: cloak_pt(u, v, -0.012), 90, 1.0), 0.03, segs=5)
for k in range(7):  # the gold star border just above the hem
    u = 0.1 + 0.8 * k / 6
    p = Vector(cloak_pt(u, 0.9, -0.03))
    n = (p - Vector((0, 0.1, p.z))).normalized()
    star4(T("Torso_Gold"), p, tuple(n), 0.12, thick=0.015)
for u in (0.0, 0.25, 0.5, 0.75, 1.0):
    tassel(T("Torso_Gold"), T("Torso_Yellow"), Vector(cloak_pt(u, 1.0, -0.02)), 0.36, 0.055)

# ============================================================== HIPS (root pivot 3.55)
WAIST = 3.62
# brown belt with a big gold buckle, pouches and a crystal charm on her left hip
lathe(T("Hips_Leather"), [(0.34, 3.4), (0.36, 3.43), (0.36, 3.56), (0.34, 3.59)], segs=36, ys=0.8)
box(T("Hips_Gold"), (0, -0.3, 3.5), (0.16, 0.04, 0.14), bevel=0.02)
star4(T("Hips_Gem"), Vector((0, -0.325, 3.5)), (0, -1, 0), 0.05, thick=0.01)
for s, dy in ((-1, -0.12), (1, -0.1)):
    pc = Vector((s * 0.36, dy, 3.3))
    box(T("Hips_Brown"), pc, (0.14, 0.18, 0.22), bevel=0.03)
    box(T("Hips_Leather"), pc + Vector((0, -0.01, 0.08)), (0.16, 0.2, 0.08), bevel=0.02)
    ell(T("Hips_Gold"), pc + Vector((s * 0.0, -0.1, 0.05)), (0.025, 0.012, 0.025), useg=6, vseg=4)
charm = Vector((0.26, -0.25, 3.36))
tube(T("Hips_Gold"), [charm, charm - Vector((0, 0, 0.15))], 0.008, segs=4)
gem(T("Hips_Gem"), charm - Vector((0, 0, 0.24)), 0.04, 0.07)
tassel(T("Hips_Gold"), T("Hips_Pink"), charm - Vector((0.06, 0, 0.05)), 0.3, 0.04)


# layered skirt: cream underskirt with ruffled tiers to mid-calf
def skirt_pt(u, v, base_r, top, hem, flare):
    a = 2 * pi * u
    r = base_r + flare * v ** 1.1
    z = lerp(top, hem, v) + 0.035 * v * sin(12 * a)
    return (r * sin(a), 0.82 * r * cos(a) + 0.02, z)


solid_sheet(T("Hips_Cream"), lambda u, v: skirt_pt(u, v, 0.35, WAIST, 1.15, 0.55), 64, 10, 0.03, closed_u=True)
for k, (z, r) in enumerate(((2.3, 0.62), (1.7, 0.78), (1.18, 0.9))):  # ruffle tiers
    pts = [Vector((r * sin(a), 0.82 * r * cos(a) + 0.02, z + 0.03 * sin(14 * a))) for a in [2 * pi * i / 72 for i in range(72)]]
    tube(T("Hips_White"), pts, 0.05, segs=6, closed=True, flat=0.6)
# pink overskirt open at the front, gathered up at the sides
solid_sheet(T("Hips_Pink"), lambda u, v: skirt_pt(lerp(0.62, 1.38, u), v, 0.37, WAIST - 0.02, 1.7 - 0.4 * abs(u - 0.5), 0.5), 48, 8, 0.03)
tube(T("Hips_Gold"), edge_pts(lambda u, v: skirt_pt(lerp(0.62, 1.38, u), v, 0.38, WAIST - 0.02, 1.7 - 0.4 * abs(u - 0.5), 0.5), 60, 1.0), 0.02, segs=5)


# the pink star tabard hanging down the front, gold border, a big gold star, a tassel
def tabard_pt(u, v):
    x = lerp(-0.2, 0.2, u) * (1 + 0.25 * v)
    z = lerp(3.42, 1.55, v) - (0.12 * (1 - abs(u - 0.5) * 2) if v > 0.98 else 0)
    r = 0.37 + 0.35 * v
    y = -math.sqrt(max(r * r - x * x, 0.0)) * 0.82 - 0.05
    return (x, y, z)


solid_sheet(T("Hips_Rose"), tabard_pt, 8, 10, 0.025)
tube(T("Hips_Gold"), [tabard_pt(0, j / 10) for j in range(11)] + [tabard_pt(i / 8, 1.0) for i in range(1, 9)] + [tabard_pt(1, 1 - j / 10) for j in range(1, 11)], 0.02, segs=5)
sp = Vector(tabard_pt(0.5, 0.45)) + Vector((0, -0.03, 0))
star4(T("Hips_Gold"), sp, (0, -1, 0), 0.22, thick=0.02, inner=0.26)
gem(T("Hips_Gem"), sp + Vector((0, -0.03, 0)), 0.04, 0.06, axis=(0, -1, 0))
tassel(T("Hips_Gold"), T("Hips_Yellow"), Vector(tabard_pt(0.5, 1.0)) + Vector((0, 0, -0.1)), 0.32, 0.05)

# the leather trade satchel on her right hip on a strap across her body
SC = Vector((-0.5, -0.12, 3.2))
box(T("Hips_Brown"), SC, (0.2, 0.5, 0.4), bevel=0.05)
box(T("Hips_Leather"), SC + Vector((-0.02, -0.0, 0.12)), (0.23, 0.52, 0.2), bevel=0.04)
star4(T("Hips_Gold"), SC + Vector((-0.125, 0, 0.08)), (-1, 0, 0), 0.08, thick=0.012)
tube(T("Torso_Leather"), [Vector(on_chest(0.3, 5.0, 0.04)), Vector(on_chest(0.0, 4.5, 0.08)), Vector(on_chest(-0.3, 3.95, 0.05)), SC + Vector((0, 0, 0.2))], 0.03, segs=5, flat=0.35)

# ============================================================== ARMS (puffed cream sleeves, pink cuffs)
SH = {s: Vector((sv * 0.56, 0.02, 4.9)) for s, sv in SIDES.items()}
EL = {s: Vector((sv * 0.67, 0.02, 4.14)) for s, sv in SIDES.items()}
WR = {s: Vector((sv * 0.7, -0.02, 3.42)) for s, sv in SIDES.items()}
for s, sv in SIDES.items():
    up, lo = "ArmU" + s, "ArmL" + s
    axis = (EL[s] - SH[s]).normalized()
    fx, fy, fz = frame_from(axis)
    ell(T(up + "_Cream"), SH[s].lerp(EL[s], 0.45), (0.21, 0.21, 0.46), axes=(fx, fy, fz), useg=18, vseg=12)
    ell(T(up + "_Pink"), SH[s] + Vector((0, 0, 0.02)), (0.2, 0.2, 0.16), useg=14, vseg=8)
    ax2 = (WR[s] - EL[s]).normalized()
    L = (WR[s] - EL[s]).length
    gx, gy, gz = frame_from(ax2)
    ell(T(lo + "_Cream"), EL[s] + ax2 * 0.42 * L, (0.22, 0.22, 0.4), axes=(gx, gy, gz), useg=18, vseg=12)
    ring(T(lo + "_Pink"), EL[s] + ax2 * 0.8 * L, ax2, 0.11, 0.05, n=18, segs=6)
    ring(T(lo + "_Gold"), EL[s] + ax2 * 0.88 * L, ax2, 0.1, 0.018, n=18, segs=4)
    tube(T(lo + "_Skin"), [EL[s] + ax2 * 0.85 * L, WR[s]], 0.065, segs=12)
    hand = WR[s] + Vector((sv * 0.005, -0.01, -0.12))
    ell(T(lo + "_Skin"), hand, (0.05, 0.085, 0.1), useg=14, vseg=10)
    for k in range(4):
        ell(T(lo + "_Skin"), hand + Vector((-sv * 0.01, -0.05 + 0.033 * k, -0.11)), (0.022, 0.018, 0.048), useg=8, vseg=6)
    ell(T(lo + "_Skin"), hand + Vector((-sv * 0.04, -0.075, 0.02)), (0.025, 0.025, 0.055), axes=frame_from((0, -0.5, -1)), useg=8, vseg=6)
    ring(T(lo + "_Gold"), WR[s] + ax2 * 0.02, ax2, 0.075, 0.016, n=16, segs=4)

# her star staff, held upright in her left hand
HANDL = WR["L"] + Vector((0.005, -0.01, -0.12))
sx, sy = HANDL.x, HANDL.y - 0.02
SB, ST = 0.05, 6.6
lathe(T("Staff_Gold"), [(0.05, SB), (0.06, SB + 0.1), (0.05, SB + 0.3), (0.045, ST - 0.6), (0.06, ST - 0.45)], segs=12, cx=sx, cy=sy)
for z in (1.2, 2.4, HANDL.z - 0.2, HANDL.z + 0.25, 5.4):
    lathe(T("Staff_Gold"), [(0.05, z - 0.05), (0.07, z), (0.05, z + 0.05)], segs=12, cx=sx, cy=sy)
lathe(T("Staff_Wood"), [(0.052, HANDL.z - 0.18), (0.055, HANDL.z), (0.052, HANDL.z + 0.23)], segs=12, cx=sx, cy=sy)  # leather grip
head = Vector((sx, sy, ST))
star_ring(T("Staff_Gold"), T("Staff_Gem"), head, (0, -1, 0), 0.36)
gem(T("Staff_Gem"), head + Vector((0, 0, 0.02)), 0.16, 0.28)
for k in range(3):  # little crystals hanging under the ring
    a = (k - 1) * 0.5
    pt = head + Vector((0.3 * sin(a), 0, -0.36 * cos(a)))
    tube(T("Staff_Gold"), [pt, pt - Vector((0, 0, 0.12))], 0.008, segs=4)
    gem(T("Staff_Gem"), pt - Vector((0, 0, 0.2)), 0.035, 0.06)
for d in (1, -1):  # pink ribbons tied under the head
    pts = [head + Vector((d * 0.08 * t, -0.04 * t, -0.55 - 1.4 * t)) + Vector((0.06 * sin(t * 6), 0, 0)) for t in [i / 10 for i in range(11)]]
    tube(T("Staff_Ribbon"), pts, 0.055, segs=6, flat=0.22)

# ============================================================== LEGS (stockings, lace-up boots)
for s, sv in SIDES.items():
    cx = sv * 0.2
    lathe(T("LegU" + s + "_Cream"), [(0.17, 3.0), (0.2, 2.6), (0.17, 2.0), (0.15, 1.9)], segs=16, cx=cx)
    lathe(T("LegL" + s + "_Cream"), [(0.14, 1.95), (0.13, 1.5), (0.12, 1.3)], segs=16, cx=cx)
    # brown lace-up boots to mid-calf: cream folded cuff, gold buckle, pink star, chunky heel
    lathe(T("LegL" + s + "_Leather"), [(0.15, 1.4), (0.14, 1.0), (0.13, 0.55), (0.14, 0.25), (0.15, 0.15)], segs=18, cx=cx)
    lathe(T("LegL" + s + "_Cream"), [(0.155, 1.3), (0.18, 1.38), (0.18, 1.48), (0.15, 1.5)], segs=18, cx=cx)
    ell(T("LegL" + s + "_Leather"), (cx, -0.12, 0.16), (0.14, 0.28, 0.14), useg=16, vseg=10, post=lambda co: (co.x, co.y, max(co.z, 0.1)))
    box(T("LegL" + s + "_Brown"), (cx, -0.1, 0.05), (0.27, 0.6, 0.1), bevel=0.03)
    box(T("LegL" + s + "_Brown"), (cx, 0.1, 0.1), (0.2, 0.16, 0.2), bevel=0.02)
    for k in range(5):
        z = 0.45 + 0.17 * k
        tube(T("LegL" + s + "_Gold"), [(cx - 0.05, -0.13, z), (cx + 0.05, -0.13, z + 0.06)], 0.008, segs=4)
    box(T("LegL" + s + "_Gold"), (cx + sv * 0.13, -0.05, 0.4), (0.03, 0.09, 0.08), bevel=0.01)
    star4(T("LegL" + s + "_Pink"), Vector((cx, -0.155, 1.18)), (0, -1, 0), 0.06, thick=0.012)

for name, p in {
    "Origin": (0, 0, 0), "Hips": (0, 0, 3.55), "Torso": (0, 0, 3.75), "Head": (0, 0, 5.3),
    "ArmUL": tuple(SH["L"]), "ArmLL": tuple(EL["L"]), "ArmUR": tuple(SH["R"]), "ArmLR": tuple(EL["R"]),
    "LegUL": (0.2, 0, 3.0), "LegLL": (0.2, 0, 1.92), "LegUR": (-0.2, 0, 3.0), "LegLR": (-0.2, 0, 1.92),
    "Staff": tuple(HANDL),
}.items():
    T.pivot(name, p)

# ============================================================== THE CARAVAN
V = Kit("CaravanKit")
FL, BL = -2.2, 4.6   # wagon floor from y=FL (front) to y=BL (back)
WW = 2.1             # half width of the wagon body
FZ = 1.75            # floor top
RZ = 4.3             # top of the walls / start of the roof
WF = {"FL": (WW + 0.28, FL + 1.0, 1.2), "FR": (-(WW + 0.28), FL + 1.0, 1.2), "BL": (WW + 0.3, BL - 1.1, 1.5), "BR": (-(WW + 0.3), BL - 1.1, 1.5)}


def wheel(tag, center, r):
    c = Vector(center)
    n = (1, 0, 0)
    ring(V(f"Wheel{tag}_Wood"), c, n, r - 0.08, 0.12, n=32, segs=8)
    ring(V(f"Wheel{tag}_Gold"), c, n, r, 0.06, n=32, segs=6)
    disc(V(f"Wheel{tag}_Gold"), c, n, r * 0.22, 0.34, n=16)
    star4(V(f"Wheel{tag}_Gem"), c + Vector((0.18 if c.x > 0 else -0.18, 0, 0)), (1 if c.x > 0 else -1, 0, 0), r * 0.2, thick=0.03)
    for k in range(8):
        a = 2 * pi * k / 8
        d = Vector((0, cos(a), sin(a)))
        tube(V(f"Wheel{tag}_Gold"), [c + d * r * 0.2, c + d * (r - 0.12)], 0.05, segs=6, radfn=lambda u: 1.3 - 0.5 * u)
    V.pivot("Wheel" + tag, tuple(c))


for tag, (x, y, r) in WF.items():
    wheel(tag, (x, y, r), r)
# axles and the undercarriage
for y, z in ((FL + 1.0, 1.2), (BL - 1.1, 1.5)):
    tube(V("Wagon_Dark"), [(-(WW + 0.3), y, z), (WW + 0.3, y, z)], 0.09, segs=8)
box(V("Wagon_Dark"), (0, (FL + BL) / 2, FZ - 0.35), (WW * 1.6, BL - FL - 0.4, 0.3), bevel=0.04)
# the floor and a gold-trimmed skirt board
box(V("Wagon_Wood"), (0, (FL + BL) / 2, FZ - 0.1), (WW * 2 + 0.2, BL - FL, 0.2), bevel=0.03)
for x in (WW + 0.11, -(WW + 0.11)):
    box(V("Wagon_Pink"), (x, (FL + BL) / 2, FZ - 0.35), (0.06, BL - FL, 0.3), bevel=0.01)
    tube(V("Wagon_Gold"), [(x * 1.02, FL, FZ - 0.2), (x * 1.02, BL, FZ - 0.2)], 0.03, segs=5)
    for k in range(5):
        star4(V("Wagon_Gold"), Vector((x * 1.03, lerp(FL + 0.6, BL - 0.6, k / 4), FZ - 0.35)), (1 if x > 0 else -1, 0, 0), 0.12, thick=0.015)
# walls: cream panels framed in gold, pink trim; the left side (+X) opens as a shop window
WALL_Y0, WALL_Y1 = FL + 0.9, BL
for side in (-1, 1):
    x = side * WW
    if side < 0:  # closed side: a panel with an arched window and a star banner
        box(V("Wagon_Cream"), (x, (WALL_Y0 + WALL_Y1) / 2, (FZ + RZ) / 2), (0.12, WALL_Y1 - WALL_Y0, RZ - FZ), bevel=0.02)
        ring(V("Wagon_Gold"), (x - 0.07, 1.6, 3.15), (1, 0, 0), 0.55, 0.04, n=24, segs=4)
        disc(V("Wagon_Glass"), (x - 0.07, 1.6, 3.15), (1, 0, 0), 0.53, 0.03, n=24)
        bn = V("Wagon_Rose")
        box(bn, (x - 0.09, -0.4, 3.0), (0.03, 0.8, 1.5), bevel=0.0)
        star4(V("Wagon_Gold"), Vector((x - 0.12, -0.4, 3.2)), (-1, 0, 0), 0.28, thick=0.02)
    else:  # shop side: a low counter, open above, with shelves of goods behind
        box(V("Wagon_Cream"), (x, (WALL_Y0 + WALL_Y1) / 2, FZ + 0.45), (0.12, WALL_Y1 - WALL_Y0, 0.9), bevel=0.02)
        box(V("Wagon_Wood"), (x + 0.15, (WALL_Y0 + WALL_Y1) / 2, FZ + 0.92), (0.4, WALL_Y1 - WALL_Y0 - 0.2, 0.08), bevel=0.02)
        for y in (WALL_Y0, WALL_Y1):
            box(V("Wagon_Cream"), (x, y, (FZ + RZ) / 2), (0.14, 0.3, RZ - FZ), bevel=0.02)
        tube(V("Wagon_Gold"), [(x + 0.07, WALL_Y0 + 0.15, RZ - 0.1), (x + 0.07, WALL_Y1 - 0.15, RZ - 0.1)], 0.04, segs=5)
        for k in range(3):  # gold arch frames between the shop openings
            y = lerp(WALL_Y0, WALL_Y1, (k + 1) / 4)
            tube(V("Wagon_Gold"), [(x + 0.08, y, FZ + 0.9), (x + 0.08, y, RZ - 0.1)], 0.04, segs=5)
    # pink trim boards and gold rails along both walls
    tube(V("Wagon_Pink"), [(x * 1.03, WALL_Y0, RZ), (x * 1.03, WALL_Y1, RZ)], 0.07, segs=6)
    tube(V("Wagon_Gold"), [(x * 1.04, WALL_Y0, FZ + 0.05), (x * 1.04, WALL_Y1, FZ + 0.05)], 0.035, segs=5)
# front and back walls with a door at the back and a little ladder
box(V("Wagon_Cream"), (0, WALL_Y0, (FZ + RZ) / 2), (WW * 2, 0.12, RZ - FZ), bevel=0.02)
box(V("Wagon_Cream"), (0, WALL_Y1, (FZ + RZ) / 2), (WW * 2, 0.12, RZ - FZ), bevel=0.02)
box(V("Wagon_Rose"), (0, WALL_Y1 + 0.07, FZ + 0.95), (1.1, 0.06, 1.8), bevel=0.02)
ring(V("Wagon_Gold"), (0.35, WALL_Y1 + 0.12, FZ + 0.95), (0, 1, 0), 0.06, 0.02, n=10, segs=4)
for k in range(3):
    z = FZ - 0.35 - 0.38 * k
    box(V("Wagon_Wood"), (0, WALL_Y1 + 0.35 + 0.12 * k, z), (0.9, 0.18, 0.06), bevel=0.01)
for x in (-0.48, 0.48):
    tube(V("Wagon_Wood"), [(x, WALL_Y1 + 0.2, FZ), (x, WALL_Y1 + 0.65, FZ - 1.2)], 0.04, segs=5)
# shelves of goods behind the shop window: crystal crates, books, coin pouches, scrolls, flowers
for sh, z in enumerate((FZ + 1.1, FZ + 1.75, FZ + 2.35)):
    box(V("Wagon_Wood"), (WW - 0.45, (WALL_Y0 + WALL_Y1) / 2, z), (0.5, WALL_Y1 - WALL_Y0 - 0.4, 0.06), bevel=0.01)
    for k in range(7):
        y = lerp(WALL_Y0 + 0.5, WALL_Y1 - 0.5, k / 6)
        kind = (k + sh) % 5
        p = Vector((WW - 0.45, y, z + 0.03))
        if kind == 0:
            for j in range(3):
                gem(V("Goods_Gem"), p + Vector((0.05 * j - 0.05, 0.05 * (j % 2), 0.2)), 0.05, 0.12)
        elif kind == 1:
            box(V("Goods_Rose"), p + Vector((0, 0, 0.16)), (0.3, 0.08, 0.3), bevel=0.01)
            box(V("Goods_Cream"), p + Vector((0, 0.09, 0.15)), (0.28, 0.08, 0.28), bevel=0.01)
        elif kind == 2:
            ell(V("Goods_Leather"), p + Vector((0, 0, 0.12)), (0.12, 0.12, 0.13), useg=10, vseg=6)
            ell(V("Goods_Gold"), p + Vector((0, 0, 0.26)), (0.05, 0.05, 0.03), useg=8, vseg=4)
        elif kind == 3:
            tube(V("Goods_Cream"), [p + Vector((-0.1, -0.1, 0.07)), p + Vector((-0.1, 0.12, 0.07))], 0.06, segs=8)
            tube(V("Goods_Rose"), [p + Vector((-0.1, -0.02, 0.07)), p + Vector((-0.1, 0.02, 0.07))], 0.065, segs=8)
        else:
            lathe(V("Goods_Rose"), [(0.08, p.z), (0.1, p.z + 0.12), (0.09, p.z + 0.16)], segs=10, cx=p.x, cy=p.y)  # flower pot
            for j in range(4):
                a = j * 1.6
                ell(V("Goods_Flower"), p + Vector((0.07 * cos(a), 0.07 * sin(a), 0.22)), (0.05, 0.05, 0.04), useg=8, vseg=4)
            ell(V("Goods_Leaf"), p + Vector((0, 0, 0.2)), (0.1, 0.1, 0.05), useg=8, vseg=4)
# cream gables under the roof arch at the front and back, each with a gold star
for gy in (WALL_Y0, WALL_Y1):
    gb = V("Wagon_Cream")
    n = 20
    for off, flip in ((-0.03, False), (0.03, True)):  # two layers (MeshParts are one-sided)
        ctr = gb.verts.new(Vector((0, gy + off, RZ)))
        rim = [gb.verts.new(Vector(((WW + 0.2) * sin(a), gy + off, RZ + 1.45 * cos(a) - 0.05))) for a in [lerp(-pi / 2, pi / 2, i / n) for i in range(n + 1)]]
        for i in range(n):
            gb.faces.new((ctr, rim[i + 1], rim[i]) if flip else (ctr, rim[i], rim[i + 1]))
    star4(V("Wagon_Gold"), Vector((0, gy - 0.06 if gy == WALL_Y0 else gy + 0.06, RZ + 0.6)), (0, -1 if gy == WALL_Y0 else 1, 0), 0.35, thick=0.02)
# a cushioned bench inside, by the closed side, for passengers
box(V("Wagon_Wood"), (-WW + 0.45, 1.6, FZ + 0.25), (0.6, 2.4, 0.5), bevel=0.03)
box(V("Wagon_Plush"), (-WW + 0.45, 1.6, FZ + 0.56), (0.62, 2.3, 0.14), bevel=0.06)
box(V("Wagon_Plush"), (-WW + 0.2, 1.6, FZ + 0.95), (0.14, 2.3, 0.7), bevel=0.06)


# the barrel roof: striped pink/yellow canvas over gold ribs, scalloped valances, a crystal finial
RY0, RY1 = WALL_Y0 - 0.35, WALL_Y1 + 0.35
RH = 1.5


def roof_pt(u, v, grow=0.0):
    a = lerp(-pi / 2 - 0.25, pi / 2 + 0.25, u)
    y = lerp(RY0, RY1, v)
    return ((WW + 0.25 + grow) * sin(a), y, RZ + (RH + grow) * cos(a) - 0.05)


STR = 8
for k in range(STR):
    col = "Wagon_Pink" if k % 2 == 0 else "Wagon_Yellow"
    solid_sheet(V(col), lambda u, v, k=k: roof_pt(u, lerp(k / STR, (k + 1) / STR, v)), 24, 2, 0.04)
for k in range(STR + 1):  # gold ribs at every stripe seam
    tube(V("Wagon_Gold"), edge_pts(lambda u, v: roof_pt(u, v, 0.03), 30, k / STR), 0.045, segs=6)
for v in (0.0, 1.0):  # scalloped valance at the front and back ends
    for k in range(9):
        u = (k + 0.5) / 9
        p = Vector(roof_pt(u, v, 0.02))
        ell(V("Wagon_Yellow" if k % 2 else "Wagon_Pink"), p + Vector((0, -0.02 if v == 0 else 0.02, -0.12)), (0.24, 0.05, 0.16), useg=10, vseg=6)
for side in (-1, 1):  # scallops along the eaves too
    for k in range(12):
        y = lerp(RY0 + 0.2, RY1 - 0.2, k / 11)
        p = Vector(roof_pt(0.0 if side < 0 else 1.0, (y - RY0) / (RY1 - RY0), 0.02))
        ell(V("Wagon_Yellow" if k % 2 else "Wagon_Pink"), p + Vector((side * 0.04, 0, -0.14)), (0.04, 0.22, 0.15), useg=8, vseg=6)
top = Vector((0, (RY0 + RY1) / 2, RZ + RH))
lathe(V("Wagon_Gold"), [(0.35, top.z - 0.05), (0.3, top.z + 0.15), (0.12, top.z + 0.3), (0.16, top.z + 0.45), (0.1, top.z + 0.55)], segs=16, cx=top.x, cy=top.y)
star_ring(V("Wagon_Gold"), V("Wagon_Gem"), top + Vector((0, 0, 1.15)), (0, -1, 0), 0.32)
gem(V("Wagon_Gem"), top + Vector((0, 0, 1.2)), 0.22, 0.5)
for k in range(4):
    a = pi / 2 * k + pi / 4
    gem(V("Wagon_Gem"), top + Vector((0.28 * cos(a), 0.28 * sin(a), 0.65)), 0.06, 0.16)
# pennants on poles at the four roof corners
for x, y in ((WW * 0.85, RY0 + 0.2), (-WW * 0.85, RY0 + 0.2), (WW * 0.85, RY1 - 0.2), (-WW * 0.85, RY1 - 0.2)):
    base = Vector(roof_pt(0.15 if x < 0 else 0.85, (y - RY0) / (RY1 - RY0), 0.0))
    tube(V("Wagon_Gold"), [base, base + Vector((0, 0, 1.2))], 0.03, segs=5)
    ell(V("Wagon_Gold"), base + Vector((0, 0, 1.22)), (0.05, 0.05, 0.05), useg=6, vseg=4)
    pf = V("Wagon_Pink")
    a = pf.verts.new(base + Vector((0, 0, 1.15)))
    b = pf.verts.new(base + Vector((0, 0, 0.75)))
    c = pf.verts.new(base + Vector((0.02, 0.85, 0.98)))
    pf.faces.new((a, b, c))
    a2 = pf.verts.new(base + Vector((-0.01, 0, 1.15)))
    b2 = pf.verts.new(base + Vector((-0.01, 0, 0.75)))
    c2 = pf.verts.new(base + Vector((0.01, 0.85, 0.98)))
    pf.faces.new((a2, c2, b2))
# the striped side awning over the shop window, on gold poles, with a scalloped edge
AW0, AW1 = WALL_Y0 + 0.2, WALL_Y1 - 0.2


def awn_pt(u, v):
    return (WW + 0.15 + 1.4 * u, lerp(AW0, AW1, v), RZ - 0.1 - 0.6 * u ** 1.2)


for k in range(6):
    solid_sheet(V("Wagon_Pink" if k % 2 == 0 else "Wagon_Yellow"), lambda u, v, k=k: awn_pt(u, lerp(k / 6, (k + 1) / 6, v)), 6, 2, 0.03)
for k in range(10):
    p = Vector(awn_pt(1.0, (k + 0.5) / 10))
    ell(V("Wagon_Pink" if k % 2 else "Wagon_Yellow"), p + Vector((0.02, 0, -0.14)), (0.04, 0.2, 0.15), useg=8, vseg=6)
for y in (AW0 + 0.1, AW1 - 0.1):
    tube(V("Wagon_Gold"), [Vector(awn_pt(1.0, (y - AW0) / (AW1 - AW0))), Vector((WW + 1.55, y, FZ - 0.3))], 0.035, segs=5)


# crystal lanterns hanging at the roof corners and under the awning
def lantern(bm_gold, bm_gem, bm_glow, top_, size=1.0):
    t = Vector(top_)
    tube(bm_gold, [t, t - Vector((0, 0, 0.15 * size))], 0.012 * size, segs=4)
    c = t - Vector((0, 0, 0.42 * size))
    lathe(bm_gold, [(0.02, c.z + 0.28 * size), (0.13 * size, c.z + 0.18 * size), (0.15 * size, c.z + 0.14 * size)], segs=8, cx=c.x, cy=c.y)
    lathe(bm_gold, [(0.15 * size, c.z - 0.2 * size), (0.12 * size, c.z - 0.24 * size), (0.02, c.z - 0.3 * size)], segs=8, cx=c.x, cy=c.y)
    for k in range(4):
        a = pi / 2 * k + pi / 4
        tube(bm_gold, [c + Vector((0.14 * size * cos(a), 0.14 * size * sin(a), 0.14 * size)), c + Vector((0.14 * size * cos(a), 0.14 * size * sin(a), -0.2 * size))], 0.012 * size, segs=4)
    gem(bm_gem, c, 0.08 * size, 0.12 * size)
    ell(bm_glow, c, (0.05 * size, 0.05 * size, 0.07 * size), useg=8, vseg=6)


for p in ((WW + 0.25, RY0 + 0.15, RZ - 0.1), (-(WW + 0.25), RY0 + 0.15, RZ - 0.1), (WW + 0.25, RY1 - 0.15, RZ - 0.1), (-(WW + 0.25), RY1 - 0.15, RZ - 0.1),
          (WW + 1.2, (AW0 + AW1) / 2, RZ - 0.62)):
    lantern(V("Wagon_Gold"), V("Wagon_Gem"), V("Wagon_Glow"), p)
# storage chests strapped on the back step and on the roof rack
for c, sz in (((0.0, WALL_Y1 + 0.55, FZ - 0.05), (1.4, 0.5, 0.55)),):
    box(V("Wagon_Brown"), c, sz, bevel=0.04)
    box(V("Wagon_Leather"), Vector(c) + Vector((0, 0, sz[2] / 2 - 0.05)), (sz[0] + 0.04, sz[1] + 0.04, 0.12), bevel=0.03)
    for x in (-0.4, 0.4):
        box(V("Wagon_Gold"), Vector(c) + Vector((x, 0, 0)), (0.06, sz[1] + 0.06, sz[2] + 0.04), bevel=0.01)
# the driver's bench at the front with a pink cushion, a footboard and a little crystal lamp post
DB = Vector((0, FL + 0.35, FZ + 0.55))
box(V("Wagon_Wood"), DB, (2.6, 0.7, 0.12), bevel=0.03)
box(V("Wagon_Plush"), DB + Vector((0, 0, 0.12)), (2.4, 0.62, 0.14), bevel=0.06)
box(V("Wagon_Wood"), DB + Vector((0, 0.32, 0.45)), (2.6, 0.1, 0.8), bevel=0.03)
box(V("Wagon_Wood"), (0, FL - 0.3, FZ - 0.05), (2.4, 0.5, 0.08), bevel=0.02)
for x in (-1.3, 1.3):
    tube(V("Wagon_Gold"), [DB + Vector((x, 0.3, -0.5)), DB + Vector((x, 0.3, 0.9))], 0.035, segs=5)
    tube(V("Wagon_Gold"), [DB + Vector((x, -0.3, 0.0)), DB + Vector((x, -0.3, 0.4)), DB + Vector((x, 0.3, 0.6))], 0.03, segs=5)
lantern(V("Wagon_Gold"), V("Wagon_Gem"), V("Wagon_Glow"), DB + Vector((1.35, -0.3, 1.5)), 1.1)
tube(V("Wagon_Gold"), [DB + Vector((1.3, 0.3, 0.9)), DB + Vector((1.35, -0.3, 1.5))], 0.025, segs=4)
V.pivot("Driver", tuple(DB + Vector((0, 0, 0.2))))
# shafts from the wagon to the ponies' harness, with a gold-tipped yoke
for x in (-1.55, 1.55):
    tube(V("Wagon_Wood"), [(x, FL + 0.2, FZ - 0.45), (x * 0.95, -4.6, 2.45)], 0.07, segs=8)
    ell(V("Wagon_Gold"), (x * 0.95, -4.62, 2.45), (0.09, 0.09, 0.09), useg=8, vseg=6)
tube(V("Wagon_Wood"), [(-1.5, -3.6, 2.35), (1.5, -3.6, 2.35)], 0.06, segs=8)

# ============================================================== THE PONIES
PONY = {"A": 0.95, "B": -0.95}
PY = -4.55  # pony body centre (along y)


def pony(tag, x):
    b = f"Pony{tag}"
    body = Vector((x, PY, 2.35))
    ell(V(b + "_Coat"), body, (0.62, 1.2, 0.7), useg=22, vseg=14)
    # neck (head is its own bone so it can nod)
    nb = body + Vector((0, -0.85, 0.35))
    nt = body + Vector((0, -1.2, 1.4))
    tube(V(b + "_Coat"), [nb, nb.lerp(nt, 0.5) + Vector((0, 0.05, 0)), nt], 0.42, segs=14, radfn=lambda u: 1.0 - 0.28 * u)
    # flowing cream-gold mane down the neck
    for k in range(7):
        t = k / 6
        p = nb.lerp(nt, t) + Vector((0, 0.24, 0.12))
        tube(V(b + "_Mane"), [p, p + Vector((0.12 * (1 if k % 2 else -1), 0.28, -0.45))], 0.12, segs=8, radfn=lambda u: 1 - 0.8 * u, flat=0.6)
    # head
    hb = f"Head{tag}"
    hc = nt + Vector((0, -0.35, 0.1))
    ell(V(hb + "_Coat"), hc, (0.36, 0.58, 0.38), axes=(Vector((1, 0, 0)), Vector((0, 0.97, -0.24)), Vector((0, 0.24, 0.97))), useg=18, vseg=12)
    ell(V(hb + "_Muzzle"), hc + Vector((0, -0.5, -0.14)), (0.27, 0.26, 0.23), useg=14, vseg=10)
    for s in (1, -1):
        ell(V(hb + "_Dark"), hc + Vector((s * 0.25, -0.12, 0.1)), (0.05, 0.09, 0.1), useg=10, vseg=8)
        ell(V(hb + "_White"), hc + Vector((s * 0.29, -0.15, 0.14)), (0.02, 0.03, 0.03), useg=6, vseg=4)
        ell(V(hb + "_Dark"), hc + Vector((s * 0.08, -0.7, -0.08)), (0.03, 0.02, 0.025), useg=6, vseg=4)
        ell(V(hb + "_Coat"), hc + Vector((s * 0.16, 0.2, 0.38)), (0.07, 0.06, 0.18), useg=10, vseg=6)  # ears
        ell(V(hb + "_Blush"), hc + Vector((s * 0.22, -0.32, -0.08)), (0.05, 0.08, 0.04), useg=8, vseg=4)
    for k in range(4):  # forelock
        tube(V(hb + "_Mane"), [hc + Vector((0.05 * k - 0.07, 0.15, 0.3)), hc + Vector((0.08 * k - 0.12, -0.25, 0.18))], 0.07, segs=6, radfn=lambda u: 1 - 0.7 * u, flat=0.6)
    # pink feather plume in a gold cup on the brow band
    pc = hc + Vector((0, 0.1, 0.42))
    lathe(V(hb + "_Gold"), [(0.04, pc.z - 0.05), (0.08, pc.z + 0.05), (0.07, pc.z + 0.1)], segs=10, cx=pc.x, cy=pc.y)
    for k in range(5):
        a = (k - 2) * 0.25
        tube(V(hb + "_Pink"), [pc + Vector((0, 0, 0.05)), pc + Vector((0.15 * sin(a), 0.25, 0.55 + 0.1 * cos(a))), pc + Vector((0.25 * sin(a), 0.6, 0.6))], 0.06, segs=6, radfn=lambda u: 0.5 + sin(pi * u) * 0.9, flat=0.4)
    # bridle: pink straps, gold studs, a star on the cheek
    ring(V(hb + "_Pink"), hc + Vector((0, -0.38, -0.05)), (0, 0.97, -0.24), 0.25, 0.025, n=16, segs=4)
    ring(V(hb + "_Pink"), hc + Vector((0, 0.05, 0.05)), (0, 0.5, 0.86), 0.32, 0.025, n=16, segs=4)
    for s in (1, -1):
        star4(V(hb + "_Gold"), hc + Vector((s * 0.31, -0.2, -0.05)), (s, 0, 0), 0.08, thick=0.012)
    V.pivot("Head" + tag, tuple(nt))
    # harness blanket on the back: pink with a gold border, a gold star, tassels; a gold collar
    def blanket(u, v):
        a = lerp(-1.2, 1.2, u)
        y = lerp(PY - 0.55, PY + 0.45, v)
        return (x + 0.66 * sin(a), y, 2.35 + 0.74 * cos(a))
    solid_sheet(V(b + "_Pink"), blanket, 14, 4, 0.03)
    tube(V(b + "_Gold"), edge_pts(blanket, 20, 0.0), 0.025, segs=5)
    tube(V(b + "_Gold"), edge_pts(blanket, 20, 1.0), 0.025, segs=5)
    for s in (1, -1):
        star4(V(b + "_Gold"), Vector((x + s * 0.65, PY - 0.05, 2.25)), (s, 0, 0), 0.2, thick=0.02)
        for k in range(3):
            tassel(V(b + "_Gold"), V(b + "_Yellow"), Vector((x + s * 0.66, PY - 0.4 + 0.4 * k, 1.75)), 0.25, 0.045)
    ring(V(b + "_Gold"), nb + Vector((0, 0.05, 0.05)), (0, -0.7, 0.7), 0.42, 0.06, n=20, segs=6)
    for k in range(5):
        a = pi * (0.3 + 0.1 * k)
        gem(V(b + "_Gem"), nb + Vector((0.43 * cos(a + pi / 2) * 0, -0.25, -0.25)) + Vector((0.42 * cos(a), 0, -0.1 * sin(a))), 0.035, 0.06, axis=(0, -1, 0))
    # tail (its own bone so it can swish)
    tb = f"Tail{tag}"
    tr = body + Vector((0, 1.1, 0.25))
    for k in range(5):
        tube(V(tb + "_Mane"), [tr, tr + Vector((0.08 * (k - 2), 0.4, -0.3)), tr + Vector((0.12 * (k - 2), 0.55, -1.2))], 0.11, segs=8, radfn=lambda u: 1 - 0.6 * u, flat=0.7)
    ring(V(tb + "_Pink"), tr + Vector((0, 0.15, -0.05)), (0, 1, -0.4), 0.1, 0.035, n=12, segs=4)
    V.pivot("Tail" + tag, tuple(tr))
    # legs: upper + lower + a gold hoof, a pink feathered fetlock tuft; pivots at shoulder / hip
    for i, (dx, dy) in enumerate(((0.3, -0.75), (-0.3, -0.75), (0.3, 0.75), (-0.3, 0.75))):
        lb = f"Leg{tag}{i + 1}"
        hip = Vector((x + dx * 1.05, PY + dy, 2.1))
        knee = hip + Vector((0, 0.02 if i < 2 else -0.05, -0.85))
        foot = Vector((hip.x, hip.y, 0.22))
        tube(V(lb + "_Coat"), [hip + Vector((0, 0, 0.25)), knee], 0.26, segs=12, radfn=lambda u: 1 - 0.3 * u)
        tube(V(lb + "_Coat"), [knee, foot + Vector((0, 0, 0.2))], 0.16, segs=10)
        ell(V(lb + "_Mane"), foot + Vector((0, 0, 0.28)), (0.19, 0.19, 0.14), useg=10, vseg=6)
        lathe(V(lb + "_Gold"), [(0.18, 0.0), (0.19, 0.1), (0.16, 0.24)], segs=14, cx=foot.x, cy=foot.y)
        V.pivot(lb, tuple(hip))


for tag, x in PONY.items():
    pony(tag, x)
# reins from the driver's seat to the bridles
for tag, x in PONY.items():
    hc = Vector((x, PY, 2.35)) + Vector((0, -1.2, 1.4)) + Vector((0, -0.35, 0.1))
    tube(V("Wagon_Pink"), [hc + Vector((0, -0.3, -0.08)), Vector((x * 0.6, -2.6, 3.4)), DB + Vector((x * 0.3, -0.3, 0.5))], 0.02, segs=4)
V.pivot("Front", (0, PY - 2.6, 1.0))
V.pivot("Origin", (0, 0, 0))
V.pivot("Step", (0, WALL_Y1 + 1.3, 0))  # where a passenger hops out (the back step)

# ============================================================== build, export, preview
T.build(flat_suffixes=("_Gem",))
V.build(flat_suffixes=("_Gem",))
T.export(os.path.join(ART, "TraderKit.glb"))
V.export(os.path.join(ART, "CaravanKit.glb"))

PAL = {
    "Skin": (255, 224, 208), "Hair": (196, 140, 98), "Eye": (236, 176, 70), "Dark": (70, 40, 46), "White": (255, 255, 255),
    "Mouth": (190, 80, 100), "Teeth": (255, 255, 255), "Tongue": (240, 120, 140), "Shut": (70, 40, 46), "Blush": (255, 170, 185),
    "Gold": (238, 188, 78), "Gem": (255, 120, 200), "Hat": (255, 240, 214), "Yellow": (255, 214, 104), "Ribbon": (240, 120, 170),
    "Flower": (255, 140, 180), "Leaf": (126, 186, 110), "Cream": (255, 246, 232), "Pink": (238, 118, 168), "Rose": (226, 92, 150),
    "Leather": (126, 80, 60), "Brown": (160, 104, 76), "Wood": (178, 122, 86), "Dark": (90, 60, 50), "Glass": (220, 240, 255),
    "Glow": (255, 224, 150), "Plush": (255, 196, 216), "Coat": (255, 246, 236), "Mane": (255, 226, 170), "Muzzle": (255, 220, 214),
}
T.paint(PAL, emissive=("Eye", "Gem"), glass=("Glass",))
V.paint(PAL, emissive=("Gem", "Glow"), glass=("Glass",))
shoot = render_rig(3.6)
tobjs = [o for n, o in T.objs.items() if not n.endswith("_Shut")]
vobjs = list(V.objs.values())
shoot((0.12, -1, 0.1), (0, 0, 3.6), 8.8, os.path.join(PREVIEW, "lirien_front.png"), res=(560, 760), show=tobjs)
shoot((-0.3, 1, 0.1), (0, 0, 3.6), 8.8, os.path.join(PREVIEW, "lirien_back.png"), res=(560, 760), show=tobjs)
shoot((0.2, -1, 0.05), (0, 0, 6.0), 2.4, os.path.join(PREVIEW, "lirien_face.png"), res=(512, 512), show=tobjs)
shoot((1, -0.8, 0.4), (0, -0.5, 2.8), 15.0, os.path.join(PREVIEW, "caravan_side.png"), res=(900, 640), show=vobjs)
shoot((-0.9, -1, 0.35), (0, -0.5, 2.8), 15.0, os.path.join(PREVIEW, "caravan_front.png"), res=(900, 640), show=vobjs)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "LirienKit.blend"))
print("ALL_DONE")
