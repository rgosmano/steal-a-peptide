# The Pinktide Fisherman and his Bait & Tackle stand, from the user's character sheet: a cheerful young
# fisherman with messy pink hair and a side braid, golden eyes, freckles and a big grin; a frilly
# cream-and-yellow sun hat with a pink band, a hibiscus, a scallop shell, an anchor charm and ribbons;
# anchor earrings; a cream open-collar shirt with billowing sleeves and a gold chain; a cropped pink
# jacket with a yellow ruffled capelet and a gold fish brooch; brown suspenders; a pink belt with a big
# yellow sash; a leather tackle pouch full of lures, a glass float in a net and an anchor charm; long
# pink coat tails with a white wave pattern and yellow scalloped hem; cream balloon trousers with pink
# waves; tall buckled pink boots; fingerless gloves; his pinktide rod resting on his shoulder.
#
# Run headless:  blender -b --factory-startup -P tools/blender/fisher_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/FisherKit.glb (him: rigid pieces per bone), art/FisherStandKit.glb (the stand),
# art/FisherKit.blend and previews.
#
# Naming (as the Warlock, see warlock_kit.py): <Bone>_<Colour>. Bones: Hips (root), Torso, Head,
# ArmUL/ArmLL/ArmUR/ArmLR, LegUL/LegLL/LegUR/LegLR, Rod (in his right hand). Head_Shut = closed eyes.
# Stand: Stand_<Colour> static, Chime_<Colour> (a fish wind-chime that sways), Pivot_Keeper,
# Pivot_Sign, Pivot_Rack1..4 (where the game hangs the four rods for sale), Pivot_Chime.
# Faces -Y (Roblox LookVector), Z up, 1 unit = 1 stud; his left is +X.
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

F = Kit("FisherKit")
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


def anchor(bm, top, size, normal=(0, -1, 0)):
    """A little gold anchor hanging from `top`: ring, shank, stock, curved arms with flukes."""
    t = Vector(top)
    ax, ay, _ = frame_from(normal)
    ring(bm, t, normal, size * 0.18, size * 0.05, n=12, segs=4)
    tube(bm, [t - ay * size * 0.18, t - ay * size * 1.0], size * 0.07, segs=6)
    tube(bm, [t - ay * size * 0.42 - ax * size * 0.32, t - ay * size * 0.42 + ax * size * 0.32], size * 0.06, segs=6)
    arc = [t - ay * size * 0.62 + (ax * sin(a) - ay * cos(a)) * size * 0.45 for a in [pi * (i / 12 - 0.5) for i in range(13)]]
    tube(bm, arc, size * 0.06, segs=6)
    for p in (arc[0], arc[-1]):
        gem(bm, p + ay * size * 0.05, size * 0.09, size * 0.12, axis=tuple(ay))


def hibiscus(bm_petal, bm_heart, center, normal, r):
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    for k in range(5):
        a = 2 * pi * k / 5
        d = ax * cos(a) + ay * sin(a)
        ell(bm_petal, c + d * r * 0.6 + az * r * 0.12, (r * 0.62, r * 0.45, r * 0.1), axes=(d, d.cross(az), az), useg=12, vseg=6)
    tube(bm_heart, [c, c + az * r * 0.9 + ax * r * 0.2], r * 0.06, segs=5)
    for k in range(5):
        ell(bm_heart, c + az * r * 0.9 + ax * r * 0.2 + (ax * cos(k) + ay * sin(k)) * r * 0.08, (r * 0.05, r * 0.05, r * 0.05), useg=6, vseg=4)


def shell(bm, center, normal, r):
    """A scallop shell: a fan of ridged lobes."""
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    for k in range(7):
        a = pi * (0.15 + 0.7 * k / 6)
        d = ax * cos(a) + ay * sin(a)
        tube(bm, [c, c + d * r], r * 0.16, segs=6, radfn=lambda u: 0.4 + 0.6 * u, flat=0.45)
    ell(bm, c - ay * r * 0.08, (r * 0.22, r * 0.12, r * 0.08), axes=(ax, ay, az), useg=8, vseg=4)


def lure(bm_body, bm_belly, bm_metal, top, size, col_fin=None):
    """A little fish lure hanging from `top` with a hook."""
    t = Vector(top)
    tube(bm_metal, [t, t - Vector((0, 0, size * 0.25))], size * 0.03, segs=4)
    c = t - Vector((0, 0, size * 0.75))
    ell(bm_body, c, (size * 0.18, size * 0.14, size * 0.5), useg=10, vseg=8)
    ell(bm_belly, c + Vector((0, -size * 0.05, -size * 0.05)), (size * 0.12, size * 0.1, size * 0.32), useg=8, vseg=6)
    hk = c - Vector((0, 0, size * 0.55))
    tube(bm_metal, [hk + Vector((0, 0, size * 0.1)), hk - Vector((0, 0, size * 0.12)), hk + Vector((size * 0.1, 0, -size * 0.18)), hk + Vector((size * 0.12, 0, -size * 0.05))], size * 0.03, segs=4)


# ============================================================== HEAD (pivot: neck 5.3)
HZ = 5.88
HRAD = (0.42, 0.44, 0.54)


def face_taper(co):
    k = max(0.0, (HZ - co.z) / HRAD[2])
    s = 1.0 - 0.3 * k ** 1.5
    return (co.x * s, co.y * (1.0 - 0.12 * k ** 1.5), co.z)


def face_y(x, z, off=0.0):
    k = max(0.0, (HZ - z) / HRAD[2])
    sx = 1.0 - 0.3 * k ** 1.5
    sy = 1.0 - 0.12 * k ** 1.5
    q = 1 - (x / (HRAD[0] * sx)) ** 2 - ((z - HZ) / HRAD[2]) ** 2
    return -HRAD[1] * sy * math.sqrt(max(q, 0.0)) - off


ell(F("Head_Skin"), (0, 0, HZ), HRAD, useg=30, vseg=20, post=face_taper)
lathe(F("Head_Skin"), [(0.15, 5.16), (0.16, 5.5)], segs=14)  # neck
ell(F("Head_Skin"), (0, face_y(0, 5.79, -0.04), 5.79), (0.04, 0.05, 0.09), useg=10, vseg=8)
for s in SIDES.values():
    ell(F("Head_Skin"), (s * 0.42, 0.02, 5.86), (0.05, 0.08, 0.13), useg=10, vseg=8)
    ex, ez = s * 0.165, 5.9
    ell(F("Head_Eye"), (ex, face_y(ex, ez, -0.012), ez), (0.095, 0.03, 0.07), useg=16, vseg=8)
    ell(F("Head_Dark"), (ex + s * 0.005, face_y(ex, ez, 0.016), ez - 0.005), (0.045, 0.018, 0.055), useg=10, vseg=8)
    ell(F("Head_White"), (ex - s * 0.03, face_y(ex, ez, 0.03), ez + 0.03), (0.02, 0.01, 0.02), useg=8, vseg=6)
    lid = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.1, 0.11, t)
        z = ez + 0.06 + 0.022 * sin(pi * t)
        lid.append((x, face_y(x, z, 0.018), z))
    tube(F("Head_Dark"), lid, 0.017, segs=6, radfn=lambda t: 0.6 + 0.6 * t, flat=0.5)
    brow = []
    for k in range(7):
        t = k / 6
        x = ex + s * lerp(-0.08, 0.12, t)
        z = ez + 0.17 + 0.03 * sin(pi * t)
        brow.append((x, face_y(x, z, 0.02), z))
    tube(F("Head_Hair"), brow, 0.022, segs=6, flat=0.45)
    shut = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.1, 0.1, t)
        z = ez - 0.005 + 0.03 * sin(pi * t)  # happy closed-eye arcs (the "laughing" face)
        shut.append((x, face_y(x, z, 0.03), z))
    tube(F("Head_Shut"), shut, 0.02, segs=6, flat=0.5)
    # rosy cheeks and freckles
    ell(F("Head_Blush"), (s * 0.24, face_y(s * 0.24, 5.74, -0.005), 5.74), (0.075, 0.012, 0.042), useg=10, vseg=6)
    for k in range(4):
        fx_ = s * (0.14 + 0.045 * k)
        fz = 5.79 - 0.018 * (k % 2)
        ell(F("Head_Freckle"), (fx_, face_y(fx_, fz, 0.002), fz), (0.012, 0.006, 0.012), useg=6, vseg=4)
# the big grin: an open smile with a row of teeth
smile_pts = []
for k in range(13):
    t = k / 12
    x = lerp(-0.14, 0.14, t)
    z = 5.6 + 0.04 * (2 * t - 1) ** 2
    smile_pts.append(Vector((x, face_y(x, z, 0.004), z)))
tube(F("Head_Mouth"), smile_pts, 0.02, segs=6)
mouth = F("Head_Mouth")
low = [Vector((lerp(-0.12, 0.12, k / 10), 0, 5.6 - 0.06 * sin(pi * k / 10))) for k in range(11)]
lv = [mouth.verts.new(Vector((p.x, face_y(p.x, p.z, 0.006), p.z))) for p in low]
for k in range(10):
    top_ = mouth.verts.new(Vector((lerp(-0.12, 0.12, (k + 0.5) / 10), face_y(lerp(-0.12, 0.12, (k + 0.5) / 10), 5.61, 0.006), 5.61)))
    mouth.faces.new((lv[k], lv[k + 1], top_))
tube(F("Head_Teeth"), [Vector((lerp(-0.09, 0.09, k / 6), face_y(lerp(-0.09, 0.09, k / 6), 5.58, 0.01), 5.58)) for k in range(7)], 0.018, segs=6, flat=0.5)
# anchor earrings
for s in SIDES.values():
    stud = Vector((s * 0.44, -0.01, 5.74))
    ell(F("Head_Gold"), stud, (0.028, 0.028, 0.028))
    anchor(F("Head_Gold"), stud - Vector((0, 0, 0.04)), 0.16, (s * 0.2, -1, 0))

# messy pink hair, a braid over his right shoulder
bm = F("Head_Hair")
ell(bm, (0, 0.05, 5.98), (0.48, 0.49, 0.5), useg=28, vseg=16)
LOCKS = [
    ((0.0, -0.34, 6.36), (0.12, -0.5, 6.12), (0.22, -0.5, 5.97), 0.12),
    ((-0.16, -0.32, 6.36), (-0.26, -0.5, 6.12), (-0.3, -0.47, 5.96), 0.11),
    ((0.18, -0.3, 6.34), (0.36, -0.45, 6.1), (0.42, -0.4, 5.9), 0.11),
    ((-0.32, -0.24, 6.28), (-0.46, -0.36, 6.0), (-0.44, -0.33, 5.75), 0.1),
    ((0.34, -0.22, 6.26), (0.48, -0.32, 5.98), (0.46, -0.27, 5.72), 0.1),
    ((0.42, 0.1, 6.15), (0.54, 0.16, 5.7), (0.48, 0.2, 5.35), 0.13),
    ((-0.42, 0.12, 6.15), (-0.54, 0.16, 5.72), (-0.48, 0.22, 5.38), 0.13),
    ((0.2, 0.42, 6.15), (0.28, 0.54, 5.68), (0.22, 0.48, 5.32), 0.15),
    ((-0.2, 0.42, 6.15), (-0.28, 0.54, 5.68), (-0.22, 0.48, 5.32), 0.15),
    ((0.0, 0.46, 6.2), (0.02, 0.58, 5.7), (0.02, 0.5, 5.3), 0.15),
    ((0.1, -0.08, 6.48), (0.26, 0.1, 6.5), (0.4, 0.3, 6.3), 0.12),
    ((-0.12, -0.04, 6.48), (-0.28, 0.16, 6.48), (-0.4, 0.34, 6.28), 0.12),
]
for a, b, c, r in LOCKS:
    a, b, c = Vector(a), Vector(b), Vector(c)
    pts = [a.lerp(b, t / 4) if t <= 4 else b.lerp(c, (t - 4) / 4) for t in range(9)]
    pts = [p + Vector((0.02 * sin(i * 1.1), 0, 0)) for i, p in enumerate(pts)]
    tube(bm, pts, r, segs=10, radfn=lambda t: 1.0 - 0.85 * t ** 1.2, flat=0.6)
# the braid: alternating plaits from behind his right ear down onto his chest, tied with a pink band
start = Vector((-0.4, -0.05, 5.7))
plaits = []
for k in range(14):
    t = k / 13
    p = start + Vector((-0.06 * sin(t * pi), -0.25 * t, -1.0 * t))
    plaits.append(p)
for k, p in enumerate(plaits[:-1]):
    nxt = plaits[k + 1]
    side = Vector((0.04 if k % 2 else -0.04, 0, 0))
    ell(F("Head_Hair"), p.lerp(nxt, 0.5) + side, (0.075 - 0.002 * k, 0.07, 0.085), useg=10, vseg=6)
ring(F("Head_Ribbon"), plaits[-2], (0, -0.2, 1), 0.06, 0.025, n=12)
tube(F("Head_Hair"), [plaits[-2], plaits[-1] + Vector((0, -0.03, -0.18))], 0.06, segs=8, radfn=lambda t: 1 - 0.8 * t)
for d in (1, -1):
    tube(F("Head_Ribbon"), [plaits[-2], plaits[-2] + Vector((d * 0.08, -0.05, -0.3))], 0.03, segs=5, flat=0.3)

# the sun hat: a wavy frilly brim (cream outside, yellow under), a soft crown, a pink band
HB = 6.28  # brim height


def brim_pt(u, v, under=0.0):
    a = 2 * pi * u
    r = 0.5 + 0.55 * v
    droop = 0.18 * v ** 1.5 + 0.06 * v * sin(7 * a)
    return (r * cos(a), r * sin(a) + 0.04, HB - droop - under)


solid_sheet(F("Head_Hat"), brim_pt, 56, 6, 0.03, closed_u=True)
solid_sheet(F("Head_Yellow"), lambda u, v: brim_pt(u, v, 0.035), 56, 6, 0.012, closed_u=True)
tube(F("Head_Yellow"), edge_pts(lambda u, v: brim_pt(u, v, -0.01), 80, 1.0, closed=True), 0.03, segs=6, closed=True)
lathe(F("Head_Hat"), [(0.5, HB - 0.02), (0.52, HB + 0.12), (0.5, HB + 0.32), (0.4, HB + 0.48), (0.2, HB + 0.56), (0.02, HB + 0.58)], segs=32, cy=0.04,
      wave=lambda a, z: 0.02 * sin(5 * a))
lathe(F("Head_Ribbon"), [(0.53, HB + 0.03), (0.545, HB + 0.08), (0.545, HB + 0.2), (0.53, HB + 0.24)], segs=32, cy=0.04)
lathe(F("Head_Gold"), [(0.548, HB + 0.07), (0.552, HB + 0.09), (0.548, HB + 0.11)], segs=32, cy=0.04)
# decorations on his left side of the band: hibiscus, scallop shell, anchor charm, a lure, ribbons
hd = Vector((0.4, -0.3, HB + 0.18))
hibiscus(F("Head_Flower"), F("Head_Yellow"), hd, (0.6, -0.8, 0.2), 0.22)
shell(F("Head_Shell"), hd + Vector((0.16, 0.12, 0.12)), (0.7, -0.6, 0.4), 0.17)
anchor(F("Head_Gold"), hd + Vector((0.02, -0.08, -0.08)), 0.2, (0.6, -1, 0))
for k, (sw, ln) in enumerate(((0.15, 1.0), (0.3, 0.8), (-0.05, 0.9))):
    pts = [hd + Vector((0.06 + sw * t, 0.12 * t, -0.08 - ln * t)) + Vector((0.05 * sin(t * 6 + k), 0, 0)) for t in [i / 10 for i in range(11)]]
    tube(F("Head_Ribbon"), pts, 0.055, segs=6, flat=0.25, radfn=lambda u: 1 - 0.3 * u)

# ============================================================== TORSO (pivot: waist 3.75)
CHEST = [(0.36, 3.6), (0.35, 3.85), (0.39, 4.15), (0.46, 4.5), (0.5, 4.8), (0.48, 5.0), (0.3, 5.15), (0.16, 5.25)]
YS = 0.68


def chest_r(z):
    for (r0, z0), (r1, z1) in zip(CHEST, CHEST[1:]):
        if z0 <= z <= z1:
            return lerp(r0, r1, (z - z0) / (z1 - z0))
    return CHEST[0][0] if z < CHEST[0][1] else CHEST[-1][0]


def on_chest(x, z, off=0.012):
    r = chest_r(z)
    return (x, -YS * math.sqrt(max(r * r - x * x, 0.0)) - off, z)


lathe(F("Torso_Cream"), CHEST, segs=30, ys=YS)  # loose cream shirt
# open V collar showing a little skin and a gold chain
vb = F("Torso_Skin")
v0 = vb.verts.new(Vector(on_chest(0, 4.72, -0.01)))
v1 = vb.verts.new(Vector(on_chest(-0.16, 5.08, -0.01)))
v2 = vb.verts.new(Vector(on_chest(0.16, 5.08, -0.01)))
vb.faces.new((v0, v2, v1))
chain = [on_chest(0.15 * lerp(-1, 1, i / 16), 5.05 - 0.22 * (1 - lerp(-1, 1, i / 16) ** 2), 0.02) for i in range(17)]
tube(F("Torso_Gold"), chain, 0.012, segs=4)
gem(F("Torso_Gem"), Vector(chain[8]) + Vector((0, -0.01, -0.06)), 0.03, 0.05)
for s in SIDES.values():  # collar points
    cp = [on_chest(s * lerp(0.06, 0.22, t), lerp(4.78, 5.12, t), 0.03) for t in [i / 6 for i in range(7)]]
    tube(F("Torso_Cream"), cp, 0.05, segs=6, flat=0.3)


# cropped pink jacket: open front, gold-trimmed edges
def jacket_pt(u, v, grow=0.0):
    a = lerp(-pi + 0.55, pi - 0.55, u)
    z = lerp(5.1, 4.15, v)
    r = chest_r(z) + 0.05 + grow
    sh = smoothstep(4.5, 5.05, z) * 0.12 * abs(sin(a))
    return ((r + sh) * sin(a), YS * (r + sh) * cos(a) * 1.05 + 0.02, z - 0.05 * v * abs(sin(3 * a)))


solid_sheet(F("Torso_Pink"), jacket_pt, 40, 8, 0.03)
tube(F("Torso_Gold"), edge_pts(lambda u, v: jacket_pt(u, v, 0.012), 50, 1.0), 0.018, segs=5)
for u in (0.0, 1.0):
    tube(F("Torso_Gold"), [jacket_pt(u, j / 8, 0.015) for j in range(9)], 0.018, segs=5)


# the yellow ruffled capelet over his shoulders, two layers with scalloped hems
def cape_pt(u, v, grow=0.0, length=0.55):
    a = lerp(-pi + 0.5, pi - 0.5, u)
    back = (cos(a) + 1) / 2
    r = 0.36 + (0.45 + 0.08 * back) * v ** 0.85 + grow
    z = 5.12 - (length + 0.15 * back) * v - 0.07 * v * abs(sin(6 * a))
    return (r * sin(a), 0.03 + r * 0.82 * cos(a), z)


solid_sheet(F("Torso_Yellow"), lambda u, v: cape_pt(u, v, 0.0, 0.62), 48, 8, 0.025)
solid_sheet(F("Torso_Pink"), lambda u, v: cape_pt(u, v, 0.04, 0.4), 48, 8, 0.025)
tube(F("Torso_Gold"), edge_pts(lambda u, v: cape_pt(u, v, 0.05, 0.4), 70, 1.0), 0.015, segs=5)
# brown leather suspenders over the shoulders, gold buckles
for s in SIDES.values():
    pts = [Vector(on_chest(s * 0.2, lerp(3.75, 4.95, t), 0.05)) for t in [i / 6 for i in range(7)]]
    pts += [Vector((s * 0.2, 0.08, 5.1)), Vector((s * 0.2, 0.33, 4.85)), Vector((s * 0.18, 0.36, 3.8))]
    tube(F("Torso_Leather"), pts, 0.03, segs=5, flat=0.35)
    box(F("Torso_Gold"), Vector(on_chest(s * 0.2, 4.2, 0.07)), (0.09, 0.025, 0.1), bevel=0.01)
# gold fish brooch with a pink gem and a tassel on his left chest
br = Vector(on_chest(0.27, 4.5, 0.09))
ell(F("Torso_Gold"), br, (0.11, 0.04, 0.065), useg=12, vseg=6)
tri = F("Torso_Gold")
f0 = tri.verts.new(br + Vector((-0.1, -0.01, 0)))
f1 = tri.verts.new(br + Vector((-0.2, -0.01, 0.07)))
f2 = tri.verts.new(br + Vector((-0.2, -0.01, -0.07)))
tri.faces.new((f0, f1, f2))
gem(F("Torso_Gem"), br + Vector((0.03, -0.04, 0)), 0.03, 0.04, axis=(0, -1, 0))
tube(F("Torso_Ribbon"), [br + Vector((0, -0.02, -0.05)), br + Vector((0.02, -0.03, -0.32))], 0.025, segs=6, radfn=lambda u: 0.6 + 0.8 * u)

# ============================================================== HIPS (root pivot 3.55)
WAIST = 3.62
# balloon trousers top
lathe(F("Hips_Cream"), [(0.36, WAIST + 0.02), (0.42, 3.3), (0.5, 2.95), (0.52, 2.8), (0.15, 2.75)], segs=32, ys=0.8)
# pink belt with a big gold buckle
lathe(F("Hips_Pink"), [(0.37, 3.4), (0.39, 3.43), (0.39, 3.58), (0.37, 3.61)], segs=36, ys=0.8)
box(F("Hips_Gold"), (0, -0.33, 3.5), (0.2, 0.04, 0.16), bevel=0.02)
box(F("Hips_Pink"), (0, -0.355, 3.5), (0.12, 0.02, 0.09), bevel=0.0)
# the big yellow sash tied on his left hip, long tails to the knee
lathe(F("Hips_Yellow"), [(0.38, 3.28), (0.41, 3.32), (0.41, 3.42), (0.38, 3.46)], segs=36, ys=0.8)
knot = Vector((0.36, -0.12, 3.36))
ell(F("Hips_Yellow"), knot, (0.1, 0.09, 0.1), useg=12, vseg=8)
for s, (dx, ln) in enumerate(((0.12, 1.6), (0.0, 1.3), (-0.05, 1.45))):
    pts = [knot + Vector((dx * t + 0.05, -0.04 - 0.1 * t, -1.0 * ln * t)) + Vector((0.06 * sin(t * 5 + s), 0, 0)) for t in [i / 12 for i in range(13)]]
    tube(F("Hips_Yellow"), pts, 0.11, segs=8, flat=0.18, radfn=lambda u: 1 - 0.3 * u)
    tube(F("Hips_Gold"), [pts[-1], pts[-1] + Vector((0, 0, -0.18))], 0.03, segs=6, radfn=lambda u: 1 + 1.4 * u)
# the leather tackle pouch on his right hip: a box with a flap, gold clasp, fish emblem, lures peeking
TP = Vector((-0.42, -0.18, 3.05))
box(F("Hips_Leather"), TP, (0.2, 0.4, 0.38), bevel=0.04)
box(F("Hips_Brown"), TP + Vector((-0.02, -0.01, 0.14)), (0.22, 0.42, 0.14), bevel=0.03)
box(F("Hips_Gold"), TP + Vector((-0.11, -0.0, 0.07)), (0.02, 0.08, 0.08), bevel=0.01)
ell(F("Hips_Pink"), TP + Vector((-0.11, 0.0, -0.06)), (0.015, 0.1, 0.05), useg=10, vseg=6)
for k, (dy, col) in enumerate(((-0.12, "Pink"), (0.0, "Yellow"), (0.12, "Pink"))):
    lure(F("Hips_" + col), F("Hips_White"), F("Hips_Gold"), TP + Vector((0, dy, 0.42)), 0.28)
# glass float in a rope net and an anchor charm hanging off the belt
GF = Vector((-0.34, 0.12, 2.75))
tube(F("Hips_Rope"), [Vector((-0.38, 0.1, 3.4)), GF + Vector((0, 0, 0.18))], 0.015, segs=4)
ell(F("Hips_Glass"), GF, (0.17, 0.17, 0.17), useg=16, vseg=10)
for k in range(4):
    a = pi / 2 * k
    tube(F("Hips_Rope"), [GF + Vector((0.17 * cos(a), 0.17 * sin(a), 0)) * 1.02 + Vector((0, 0, 0)) - Vector((0, 0, 0)), GF + Vector((0, 0, 0.18))], 0.008, segs=3)
ring(F("Hips_Rope"), GF, (0, 0, 1), 0.172, 0.008, n=16, segs=3)
anchor(F("Hips_Gold"), Vector((0.2, -0.36, 3.35)), 0.34)
tube(F("Hips_Gold"), [Vector((0.2, -0.36, 3.42)), Vector((0.2, -0.36, 3.36))], 0.012, segs=4)
for x in (-0.12, 0.3):  # pink tassels
    t0 = Vector((x, -0.36, 3.38))
    tube(F("Hips_Pink"), [t0, t0 + Vector((0, -0.02, -0.4))], 0.03, segs=6, radfn=lambda u: 0.5 + 1.2 * u)
    ell(F("Hips_Gold"), t0, (0.03, 0.03, 0.03), useg=6, vseg=4)


# long pink coat tails behind and at the sides, open at the front; yellow scalloped hem; white waves
def tail_pt(u, v, shrink=0.0, hem=1.2):
    a = lerp(-pi + 0.75, pi - 0.75, u)
    back = (cos(a) + 1) / 2
    r = 0.42 + (0.45 + 0.25 * back) * v ** 0.85 - shrink
    z = lerp(WAIST - 0.05, hem - 0.25 * back, v) + 0.04 * v * sin(10 * a)
    return (r * sin(a), 0.8 * r * cos(a) + 0.03, z)


solid_sheet(F("Hips_Pink"), tail_pt, 80, 14, 0.03)
solid_sheet(F("Hips_Yellow"), lambda u, v: tail_pt(u, v, -0.005, 1.05), 80, 3, 0.02)
for k in range(9):  # yellow scalloped hem lobes
    u = (k + 0.5) / 9
    p = Vector(tail_pt(u, 1.0, -0.02))
    ell(F("Hips_Yellow"), p, (0.12, 0.05, 0.08), useg=10, vseg=6)
for row, v in enumerate((0.55, 0.75)):  # white wave pattern across the back of the tails
    pts = []
    for i in range(41):
        u = lerp(0.15, 0.85, i / 40)
        q = Vector(tail_pt(u, v + 0.03 * sin(i * 0.9 + row), -0.035))
        pts.append(q)
    tube(F("Hips_White"), pts, 0.03, segs=5, flat=0.4)
# a white fish motif on the back panel
fb = Vector(tail_pt(0.5, 0.36, -0.035))
ell(F("Hips_White"), fb, (0.22, 0.03, 0.08), useg=12, vseg=6)
t1 = F("Hips_White")
q0 = t1.verts.new(fb + Vector((0.2, 0.0, 0)))
q1 = t1.verts.new(fb + Vector((0.34, 0.0, 0.1)))
q2 = t1.verts.new(fb + Vector((0.34, 0.0, -0.1)))
t1.faces.new((q0, q1, q2))

# ============================================================== ARMS (billowing cream sleeves)
SH = {s: Vector((sv * 0.62, 0.02, 4.9)) for s, sv in SIDES.items()}
EL = {s: Vector((sv * 0.74, 0.02, 4.12)) for s, sv in SIDES.items()}
WR = {s: Vector((sv * 0.77, -0.02, 3.38)) for s, sv in SIDES.items()}
for s, sv in SIDES.items():
    up, lo = "ArmU" + s, "ArmL" + s
    axis = (EL[s] - SH[s]).normalized()
    fx, fy, fz = frame_from(axis)
    ell(F(up + "_Cream"), SH[s].lerp(EL[s], 0.5), (0.23, 0.23, 0.5), axes=(fx, fy, fz), useg=20, vseg=12)
    ell(F(up + "_Pink"), SH[s] + Vector((0, 0, 0.02)), (0.22, 0.22, 0.18), useg=16, vseg=10)  # jacket shoulder
    # the billowing lower sleeve, gathered into a pink cuff with a gold band
    ax2 = (WR[s] - EL[s]).normalized()
    L = (WR[s] - EL[s]).length
    gx, gy, gz = frame_from(ax2)
    ell(F(lo + "_Cream"), EL[s] + ax2 * 0.45 * L, (0.26, 0.26, 0.42), axes=(gx, gy, gz), useg=20, vseg=12, post=lambda co: co)
    ring(F(lo + "_Pink"), EL[s] + ax2 * 0.82 * L, ax2, 0.12, 0.05, n=20, segs=6)
    ring(F(lo + "_Gold"), EL[s] + ax2 * 0.9 * L, ax2, 0.11, 0.02, n=20, segs=4)
    # fingerless brown gloves + a gold bracelet
    tube(F(lo + "_Glove"), [EL[s] + ax2 * 0.85 * L, WR[s]], 0.08, segs=12)
    hand = WR[s] + Vector((sv * 0.005, -0.01, -0.13))
    ell(F(lo + "_Glove"), hand, (0.055, 0.095, 0.11), useg=14, vseg=10)
    for k in range(4):
        ell(F(lo + "_Skin"), hand + Vector((-sv * 0.01, -0.05 + 0.035 * k, -0.12)), (0.025, 0.02, 0.05), useg=8, vseg=6)
    ell(F(lo + "_Skin"), hand + Vector((-sv * 0.04, -0.08, 0.02)), (0.028, 0.028, 0.06), axes=frame_from((0, -0.5, -1)), useg=8, vseg=6)
    ring(F(lo + "_Gold"), WR[s] + ax2 * 0.02, ax2, 0.085, 0.018, n=16, segs=4)

# his pinktide rod, held upright in his right hand (the game rests it on his shoulder)
HANDR = WR["R"] + Vector((-0.005, -0.01, -0.13))
rx, ry = HANDR.x, HANDR.y - 0.02
RB, RT = HANDR.z - 0.9, HANDR.z + 5.6
lathe(F("Rod_Pink"), [(0.07, RB), (0.08, RB + 0.6), (0.06, RB + 1.6), (0.04, RT - 1.0), (0.022, RT)], segs=12, cx=rx, cy=ry)
lathe(F("Rod_Cream"), [(0.095, RB + 0.15), (0.1, RB + 0.5), (0.1, RB + 1.1), (0.095, RB + 1.2)], segs=12, cx=rx, cy=ry)
for z in (RB + 0.05, RB + 0.15, RB + 1.2, RB + 2.4, RB + 3.4, RB + 4.3, RB + 5.0):
    lathe(F("Rod_Gold"), [(0.07, z - 0.04), (0.085, z), (0.07, z + 0.04)], segs=12, cx=rx, cy=ry)
for z in (RB + 2.4, RB + 3.4, RB + 4.3, RB + 5.0, RB + 5.9):  # guides
    ring(F("Rod_Gold"), Vector((rx, ry - 0.14, z)), (0, 0, 1), 0.06, 0.012, n=12, segs=3)
rc = Vector((rx, ry - 0.3, RB + 1.45))
for s in (1, -1):
    disc(F("Rod_Gold"), rc + Vector((s * 0.12, 0, 0)), (1, 0, 0), 0.18, 0.04, n=20)
ell(F("Rod_Pink"), rc, (0.11, 0.13, 0.13), useg=12, vseg=8)
tube(F("Rod_Gold"), [rc + Vector((0.16, 0, 0)), rc + Vector((0.2, 0, -0.2))], 0.02, segs=5)
ell(F("Rod_Pink"), rc + Vector((0.26, 0, -0.2)), (0.06, 0.05, 0.05), useg=8, vseg=6)
tube(F("Rod_Gold"), [Vector((rx, ry, RB + 1.25)), rc + Vector((0, 0.08, 0))], 0.03, segs=5)
lure(F("Rod_Pink"), F("Rod_Cream"), F("Rod_Gold"), Vector((rx, ry - 0.04, RT)), 0.6)
for d in (1, -1):  # pink ribbons tied at the grip
    pts = [Vector((rx, ry - 0.08, RB + 1.25)) + Vector((d * 0.1 * t, -0.05 * t, -0.9 * t)) + Vector((0.04 * sin(t * 7), 0, 0)) for t in [i / 8 for i in range(9)]]
    tube(F("Rod_Ribbon"), pts, 0.05, segs=6, flat=0.25)

# ============================================================== LEGS (balloon trousers, tall boots)
for s, sv in SIDES.items():
    cx = sv * 0.23
    lathe(F("LegU" + s + "_Cream"), [(0.2, 3.0), (0.27, 2.7), (0.28, 2.3), (0.24, 2.0), (0.2, 1.88)], segs=18, cx=cx)
    # the gathered, billowing lower trouser with a pink wave border
    lathe(F("LegL" + s + "_Cream"), [(0.2, 1.95), (0.26, 1.8), (0.27, 1.55), (0.2, 1.4)], segs=18, cx=cx)
    wave = [Vector((cx + 0.265 * cos(a), 0.265 * sin(a), 1.62 + 0.05 * sin(5 * a))) for a in [2 * pi * i / 40 for i in range(40)]]
    tube(F("LegL" + s + "_Pink"), wave, 0.035, segs=5, closed=True)
    # tall pink-and-cream boots: cream cuff, pink shaft, chunky cream toe, pink sole, gold buckles
    lathe(F("LegL" + s + "_Pink"), [(0.17, 1.42), (0.165, 1.1), (0.15, 0.6), (0.15, 0.3), (0.16, 0.18)], segs=20, cx=cx)
    lathe(F("LegL" + s + "_White"), [(0.18, 1.32), (0.2, 1.42), (0.2, 1.52), (0.17, 1.55)], segs=20, cx=cx)
    ell(F("LegL" + s + "_White"), (cx, -0.12, 0.18), (0.16, 0.3, 0.16), useg=18, vseg=10, post=lambda co: (co.x, co.y, max(co.z, 0.11)))
    ell(F("LegL" + s + "_Pink"), (cx, -0.1, 0.06), (0.17, 0.33, 0.08), useg=18, vseg=8, post=lambda co: (co.x, co.y, min(max(co.z, 0.0), 0.12)))
    box(F("LegL" + s + "_Pink"), (cx, 0.1, 0.09), (0.26, 0.2, 0.18), bevel=0.03)
    for z in (0.45, 0.95):
        lathe(F("LegL" + s + "_Brown"), [(0.155, z - 0.05), (0.168, z - 0.03), (0.168, z + 0.03), (0.155, z + 0.05)], segs=20, cx=cx)
        box(F("LegL" + s + "_Gold"), (cx + sv * 0.15, -0.06, z), (0.035, 0.1, 0.1), bevel=0.01)

for name, p in {
    "Origin": (0, 0, 0), "Hips": (0, 0, 3.55), "Torso": (0, 0, 3.75), "Head": (0, 0, 5.3),
    "ArmUL": tuple(SH["L"]), "ArmLL": tuple(EL["L"]), "ArmUR": tuple(SH["R"]), "ArmLR": tuple(EL["R"]),
    "LegUL": (0.23, 0, 3.0), "LegLL": (0.23, 0, 1.92), "LegUR": (-0.23, 0, 3.0), "LegLR": (-0.23, 0, 1.92),
    "Rod": tuple(HANDR),
}.items():
    F.pivot(name, p)

# ============================================================== THE BAIT & TACKLE STAND
S = Kit("FisherStandKit")
DECK = 0.6
# a plank dock: boards with gaps, a frame, posts with rope wraps and tassels
for i in range(12):
    x = -5.0 + i * 0.83 + 0.415
    box(S("Stand_Wood" if i % 2 else "Stand_Plank"), (x, 0.3, DECK - 0.1), (0.78, 8.6, 0.2), bevel=0.03)
box(S("Stand_Dark"), (0, 0.3, DECK - 0.35), (10.2, 8.8, 0.3), bevel=0.04)
for x in (-5.1, 5.1):
    for y in (-3.9, 4.5):
        lathe(S("Stand_Wood"), [(0.2, 0.0), (0.2, DECK + 1.3), (0.22, DECK + 1.35), (0.16, DECK + 1.45)], segs=10, cx=x, cy=y)
        for k in range(4):
            lathe(S("Stand_Rope"), [(0.215, DECK + 0.7 + 0.08 * k), (0.225, DECK + 0.74 + 0.08 * k), (0.215, DECK + 0.78 + 0.08 * k)], segs=10, cx=x, cy=y)
# rope rails along the sides
for x in (-5.1, 5.1):
    tube(S("Stand_Rope"), [Vector((x, -3.9 + 8.4 * t, DECK + 1.1 - 0.25 * sin(pi * t))) for t in [i / 16 for i in range(17)]], 0.05, segs=6)
# the hut: back wall of planks, two pillars, a scalloped pink & yellow canopy
BY = 3.9
box(S("Stand_Wood"), (0, BY, DECK + 2.9), (8.0, 0.3, 5.8), bevel=0.05)
for i in range(9):
    box(S("Stand_Plank"), (-3.6 + 0.9 * i, BY - 0.16, DECK + 2.9), (0.08, 0.04, 5.7), bevel=0.0)
for x in (-3.9, 3.9):
    lathe(S("Stand_Wood"), [(0.22, DECK), (0.2, DECK + 6.3), (0.26, DECK + 6.4)], segs=10, cx=x, cy=0.2)
CZ = DECK + 6.3


def canopy_pt(u, v):
    x = lerp(-4.6, 4.6, u)
    y = lerp(BY + 0.3, -1.4, v)
    z = CZ + 0.9 * (1 - v) - 0.15 * v
    return (x, y, z)


solid_sheet(S("Stand_Pink"), canopy_pt, 16, 4, 0.05)
for i in range(8):  # yellow stripes
    x0 = lerp(-4.6, 4.6, (2 * i + 0.5) / 16)
    solid_sheet(S("Stand_Yellow"), lambda u, v, x0=x0: (x0 + 0.55 * u - 0.275 + 0.0, lerp(BY + 0.3, -1.4, v), CZ + 0.9 * (1 - v) - 0.15 * v + 0.09), 2, 4, 0.03)
for i in range(12):  # scalloped valance
    x = lerp(-4.4, 4.4, i / 11)
    ell(S("Stand_Yellow" if i % 2 else "Stand_Pink"), (x, -1.45, CZ - 0.32), (0.4, 0.05, 0.32), useg=12, vseg=6, post=lambda co: (co.x, co.y, min(co.z, CZ - 0.15)))
tube(S("Stand_Gold"), [Vector((-4.6, -1.48, CZ - 0.15)), Vector((4.6, -1.48, CZ - 0.15))], 0.05, segs=6)
# the counter: a rowboat cut in half, pink and white striped, with a plank top
CT = Vector((0, -1.0, DECK))
for k in range(5):
    z = CT.z + 0.25 + 0.3 * k
    w = 3.4 + 0.25 * k
    pts = [Vector((w * cos(a) * 0.5 * 2 / 2, CT.y + 0.8 * sin(a) - 0.2, z)) for a in [pi + pi * i / 20 for i in range(21)]]
    tube(S("Stand_Pink" if k % 2 == 0 else "Stand_White"), pts, 0.16, segs=8)
box(S("Stand_Plank"), (0, -0.95, CT.z + 1.65), (4.2, 1.3, 0.14), bevel=0.04)
# fish emblem on the counter front
fe = Vector((0, -2.05, CT.z + 0.95))
ell(S("Stand_Gold"), fe, (0.5, 0.06, 0.22), useg=14, vseg=8)
t2 = S("Stand_Gold")
w0 = t2.verts.new(fe + Vector((0.45, 0, 0)))
w1 = t2.verts.new(fe + Vector((0.75, 0, 0.22)))
w2 = t2.verts.new(fe + Vector((0.75, 0, -0.22)))
t2.faces.new((w0, w1, w2))
# the sign board above the counter (text by the game on Pivot_Sign), with a gold fish on top
SG = Vector((0, BY - 0.25, DECK + 4.7))
box(S("Stand_Pink"), SG, (4.4, 0.18, 0.9), bevel=0.1)
tube(S("Stand_Gold"), [SG + Vector(p) for p in ((-2.2, -0.11, -0.45), (2.2, -0.11, -0.45), (2.2, -0.11, 0.45), (-2.2, -0.11, 0.45))], 0.05, segs=6, closed=True)
ell(S("Stand_Gold"), SG + Vector((0, 0, 0.75)), (0.6, 0.1, 0.25), useg=14, vseg=8)
# the rod rack on the right of the back wall: two pegs per rod
RK = []
for i in range(4):
    x = 1.1 + 0.75 * i
    for z in (DECK + 0.9, DECK + 2.6):
        tube(S("Stand_Gold"), [Vector((x, BY - 0.15, z)), Vector((x, BY - 0.45, z))], 0.04, segs=6)
        tube(S("Stand_Gold"), [Vector((x - 0.1, BY - 0.45, z)), Vector((x + 0.1, BY - 0.45, z))], 0.03, segs=5)
    RK.append(Vector((x, BY - 0.42, DECK + 0.25)))
# the landing net leaning on the left wall and the pink fish bucket
nb = Vector((-3.3, BY - 0.6, DECK))
tube(S("Stand_Wood"), [nb, nb + Vector((0.2, -0.1, 3.0))], 0.05, segs=6)
NC = nb + Vector((0.32, -0.16, 3.55))
ring(S("Stand_Gold"), NC, (0.2, -1, 0.4), 0.55, 0.04, n=28, segs=6)
for k in range(8):
    a = 2 * pi * k / 8
    ax_, ay_, az_ = frame_from((0.2, -1, 0.4))
    p = NC + (ax_ * cos(a) + ay_ * sin(a)) * 0.55
    tube(S("Stand_White"), [p, NC + az_ * 0.25 + Vector((0, 0.3, -0.35))], 0.012, segs=3)
BK = Vector((-2.4, -1.8, DECK))
lathe(S("Stand_Pink"), [(0.02, BK.z), (0.42, BK.z), (0.48, BK.z + 0.65), (0.52, BK.z + 0.7), (0.46, BK.z + 0.66), (0.02, BK.z + 0.55)], segs=24, cx=BK.x, cy=BK.y)
lathe(S("Stand_Gold"), [(0.5, BK.z + 0.66), (0.54, BK.z + 0.7), (0.5, BK.z + 0.74)], segs=24, cx=BK.x, cy=BK.y)
lathe(S("Stand_Water"), [(0.02, BK.z + 0.56), (0.46, BK.z + 0.56), (0.46, BK.z + 0.58), (0.02, BK.z + 0.58)], segs=24, cx=BK.x, cy=BK.y)
arc_ = [BK + Vector((0.5 * cos(a), 0, 0.7 + 0.45 * sin(a))) for a in [pi * i / 16 for i in range(17)]]
tube(S("Stand_Gold"), arc_, 0.025, segs=5)
ell(S("Stand_White"), BK + Vector((0, -0.45, 0.35)), (0.22, 0.04, 0.09), useg=10, vseg=6)  # bucket fish emblem
# crates of fish and a barrel
for (cx_, cy_, h) in ((3.6, -2.0, 0.0), (3.6, -2.0, 0.7), (4.5, -1.4, 0.0)):
    box(S("Stand_Wood"), (cx_, cy_, DECK + h + 0.35), (0.8, 0.8, 0.7), bevel=0.05)
    for k in range(3):
        ell(S(("Stand_Pink", "Stand_Yellow", "Stand_Sky")[k]), (cx_ - 0.2 + 0.2 * k, cy_, DECK + h + 0.72), (0.08, 0.28, 0.07), useg=10, vseg=6)
lathe(S("Stand_Wood"), [(0.02, DECK), (0.45, DECK), (0.52, DECK + 0.6), (0.45, DECK + 1.2), (0.02, DECK + 1.2)], segs=20, cx=-4.3, cy=-1.6)
for z in (DECK + 0.25, DECK + 0.95):
    lathe(S("Stand_Dark"), [(0.49, z - 0.04), (0.51, z), (0.49, z + 0.04)], segs=20, cx=-4.3, cy=-1.6)
# a pink-and-white life ring on the left pillar, and hexagonal brass lanterns on the front posts
LR_ = Vector((-3.9, 0.0, DECK + 2.6))
for k in range(8):
    a0 = 2 * pi * k / 8
    pts = [LR_ + Vector((0, 0.5 * cos(a0 + pi / 4 * t), 0.5 * sin(a0 + pi / 4 * t))) for t in [i / 6 for i in range(7)]]
    tube(S("Stand_Pink" if k % 2 else "Stand_White"), pts, 0.16, segs=10)
for x in (-5.1, 5.1):
    lc = Vector((x, -3.9, DECK + 1.45))
    lathe(S("Stand_Gold"), [(0.02, lc.z), (0.22, lc.z), (0.22, lc.z + 0.05), (0.02, lc.z + 0.06)], segs=6, cx=x, cy=-3.9)
    lathe(S("Stand_Glow"), [(0.02, lc.z + 0.06), (0.18, lc.z + 0.1), (0.18, lc.z + 0.5), (0.02, lc.z + 0.55)], segs=6, cx=x, cy=-3.9)
    for k in range(6):
        a = pi / 3 * k
        tube(S("Stand_Gold"), [Vector((x + 0.2 * cos(a), -3.9 + 0.2 * sin(a), lc.z + 0.05)), Vector((x + 0.2 * cos(a), -3.9 + 0.2 * sin(a), lc.z + 0.58))], 0.018, segs=4)
    lathe(S("Stand_Gold"), [(0.26, lc.z + 0.58), (0.02, lc.z + 0.85)], segs=6, cx=x, cy=-3.9)
# a fish wind-chime hanging from the canopy (the game sways it)
CHC = Vector((-1.8, -1.2, CZ - 0.3))
ring(S("Chime_Gold"), CHC, (0, 0, 1), 0.3, 0.025, n=16, segs=4)
for k in range(5):
    a = 2 * pi * k / 5
    p = CHC + Vector((0.3 * cos(a), 0.3 * sin(a), 0))
    tube(S("Chime_Gold"), [p, p - Vector((0, 0, 0.35 + 0.1 * (k % 2)))], 0.008, segs=3)
    ell(S("Chime_" + ("Pink" if k % 2 else "Yellow")), p - Vector((0, 0, 0.55 + 0.1 * (k % 2))), (0.06, 0.04, 0.16), useg=10, vseg=6)
# flowers, starfish and shells around the dock edge
for k in range(16):
    a = 2 * pi * k / 16
    if sin(a) < -0.7:
        continue
    p = Vector((5.9 * cos(a), 0.3 + 5.0 * sin(a), 0.2))
    ell(S("Stand_Leaf"), p, (0.36, 0.36, 0.24), useg=10, vseg=6)
    hibiscus(S("Stand_Flower"), S("Stand_Yellow"), p + Vector((0, 0, 0.3)), (0, 0, 1), 0.22)
for (x, y) in ((-1.5, -4.2), (1.6, -4.4)):
    star4(S("Stand_Yellow"), (x, y, 0.06), (0, 0, 1), 0.35, thick=0.08)
    shell(S("Stand_Shell"), Vector((x + 0.6, y + 0.1, 0.1)), (0, 0, 1), 0.22)

S.pivot("Origin", (0, 0, 0))
S.pivot("Keeper", (0, 1.3, DECK))
S.pivot("Sign", tuple(SG + Vector((0, -0.1, 0))))
S.pivot("Chime", tuple(CHC))
for i, p in enumerate(RK):
    S.pivot(f"Rack{i + 1}", tuple(p))

# ============================================================== build, export, preview
F.build(flat_suffixes=("_Gem",))
S.build(flat_suffixes=())
F.export(os.path.join(ART, "FisherKit.glb"))
S.export(os.path.join(ART, "FisherStandKit.glb"))

PAL = {
    "Skin": (255, 222, 205), "Hair": (248, 140, 172), "Eye": (240, 186, 70), "Dark": (70, 40, 50), "White": (255, 255, 255),
    "Mouth": (180, 70, 90), "Teeth": (255, 255, 255), "Shut": (70, 40, 50), "Blush": (255, 170, 180), "Freckle": (210, 120, 110),
    "Gold": (238, 188, 78), "Gem": (255, 120, 190), "Hat": (255, 244, 220), "Yellow": (255, 210, 90), "Ribbon": (245, 120, 170),
    "Flower": (255, 120, 160), "Shell": (255, 236, 220), "Cream": (255, 246, 232), "Pink": (238, 116, 168), "Leather": (130, 82, 64),
    "Brown": (160, 100, 74), "Rope": (220, 200, 160), "Glass": (220, 240, 255), "Glove": (120, 76, 60), "Plank": (196, 150, 110),
    "Wood": (170, 120, 86), "Water": (130, 210, 230), "Glow": (255, 220, 140), "Sky": (130, 200, 255), "Leaf": (120, 190, 110),
}
F.paint(PAL, emissive=("Eye", "Gem"), glass=("Glass",))
S.paint(PAL, emissive=("Glow",))
shoot = render_rig(3.6)
fobjs = [o for n, o in F.objs.items() if not n.endswith("_Shut")]
sobjs = list(S.objs.values())
shoot((0.12, -1, 0.1), (0, 0, 3.7), 8.6, os.path.join(PREVIEW, "fisher_front.png"), res=(512, 760), show=fobjs)
shoot((-0.3, 1, 0.1), (0, 0, 3.7), 8.6, os.path.join(PREVIEW, "fisher_back.png"), res=(512, 760), show=fobjs)
shoot((0.2, -1, 0.05), (0, 0, 6.0), 2.2, os.path.join(PREVIEW, "fisher_face.png"), res=(512, 512), show=fobjs)
for o in fobjs:
    o.location = (0, 1.3, DECK)
shoot((0.45, -1, 0.35), (0, 0.5, 3.2), 14.0, os.path.join(PREVIEW, "fisher_stand.png"), res=(860, 760), show=fobjs + sobjs)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "FisherKit.blend"))
print("ALL_DONE")
