# The Warlock (keeper of the Pep Battle Arena) and his stand on the plaza, from the user's
# character sheet: pink tousled hair, pointed ears with crystal earrings, golden eyes, a tall pink
# collar, cream robe with pink and golden-yellow layers, a gold star brooch, chains with pink
# crystals, dark boots with gold caps, a star-and-crescent staff and a floating arcane orb.
# Kid-friendly by the project's theme rules: shirt closed to the collar, no potions or bottles.
#
# Run headless:  blender -b --factory-startup -P tools/blender/warlock_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/WarlockKit.glb (him, rigid single-colour pieces per bone), art/WarlockStandKit.glb
# (the stand), art/WarlockKit.blend and preview renders.
#
# Naming (same as Lunette, see merchant_kit.py): <Bone>_<Colour>. Bones: Hips (root), Torso, Head,
# ArmUL/ArmLL/ArmUR/ArmLR, LegUL/LegLL/LegUR/LegLR, Staff (in his right hand), Orb (over his left
# hand). Head_Shut = closed eyes for blinks. "Pivot_<Bone>" cubes mark joints, "Pivot_Origin" sits
# between his feet. The stand uses Stand_<Colour> for static pieces, Halo_<Colour> (spins),
# Crystal_<Colour> (bobs) and a Pivot_Keeper where he stands, Pivot_Sign for the name board.
# Both face -Y (Roblox LookVector), Z up, 1 unit = 1 stud; his left is +X.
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

W = Kit("WarlockKit")
SIDES = {"L": 1.0, "R": -1.0}


def ring(bm, center, normal, r, rad, n=24, wave=None):
    ax, ay, _ = frame_from(normal)
    c = Vector(center)
    pts = [c + (ax * cos(2 * pi * i / n) + ay * sin(2 * pi * i / n)) * (r + (wave(i / n) if wave else 0)) for i in range(n)]
    tube(bm, pts, rad, segs=6, closed=True)


def star8(bm, center, normal, size, thick=0.03, rot=0.0):
    """The arcane sigil: a long 4-point star over a short one."""
    star4(bm, center, normal, size, thick=thick, rot=rot, inner=0.22)
    star4(bm, Vector(center) + Vector(normal).normalized() * thick * 0.6, normal, size * 0.6, thick=thick, rot=rot + pi / 4, inner=0.3)


def crescent(bm, center, normal, r, thick=0.05, a0=0.35, a1=1.65, rot=0.0):
    ax, ay, _ = frame_from(normal)
    c = Vector(center)
    pts = []
    for i in range(17):
        a = rot + lerp(a0 * pi, a1 * pi, i / 16)
        pts.append(c + (ax * cos(a) + ay * sin(a)) * r)
    tube(bm, pts, r * 0.3, segs=8, radfn=lambda t: 0.2 + 0.8 * sin(pi * t), flat=thick / (r * 0.3))


def drop(bm_chain, bm_gem, top, length, size, links=6):
    """A short gold chain with a pink crystal hanging off it."""
    top = Vector(top)
    tube(bm_chain, [top, top - Vector((0, 0, length))], 0.014, segs=5)
    for k in range(1, links):
        ell(bm_chain, top - Vector((0, 0, length * k / links)), (0.022, 0.022, 0.03), useg=8, vseg=6)
    gem(bm_gem, top - Vector((0, 0, length + size * 0.9)), size * 0.55, size)


# ============================================================== HEAD (pivot: neck 5.3)
HZ = 5.88
HRAD = (0.43, 0.45, 0.56)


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


ell(W("Head_Skin"), (0, 0, HZ), HRAD, useg=30, vseg=20, post=face_taper)
lathe(W("Head_Skin"), [(0.15, 5.18), (0.16, 5.5)], segs=14)  # neck (rides the head so it turns with it)
# nose
ell(W("Head_Skin"), (0, face_y(0, 5.8, -0.05), 5.8), (0.045, 0.05, 0.1), useg=10, vseg=8)
for s in SIDES.values():
    # pointed ears, swept up and back
    ax, ay, az = frame_from((s * 0.55, 0.35, 0.75))
    ell(W("Head_Skin"), (s * 0.43, 0.06, 5.95), (0.05, 0.12, 0.3), axes=(ax, ay, az), useg=12, vseg=10)
    # golden eyes: almond, half-lidded, calm
    ex, ez = s * 0.17, 5.92
    ell(W("Head_Eye"), (ex, face_y(ex, ez, -0.012), ez), (0.095, 0.03, 0.06), useg=16, vseg=8)
    ell(W("Head_Dark"), (ex + s * 0.01, face_y(ex, ez, 0.016), ez - 0.005), (0.04, 0.018, 0.045), useg=10, vseg=8)
    ell(W("Head_White"), (ex - s * 0.025, face_y(ex, ez, 0.03), ez + 0.03), (0.02, 0.01, 0.02), useg=8, vseg=6)
    lid = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.1, 0.11, t)
        z = ez + 0.05 + 0.025 * sin(pi * t) - 0.015 * t
        lid.append((x, face_y(x, z, 0.018), z))
    tube(W("Head_Dark"), lid, 0.018, segs=6, radfn=lambda t: 0.6 + 0.6 * t, flat=0.5)
    # brows (hair colour)
    brow = []
    for k in range(7):
        t = k / 6
        x = ex + s * lerp(-0.1, 0.12, t)
        z = ez + 0.15 + 0.03 * sin(pi * t) - 0.02 * t
        brow.append((x, face_y(x, z, 0.02), z))
    tube(W("Head_Hair"), brow, 0.022, segs=6, flat=0.45)
    # closed eyes for blinks, hidden in game until he blinks
    shut = []
    for k in range(9):
        t = k / 8
        x = ex + s * lerp(-0.1, 0.1, t)
        z = ez - 0.01 - 0.02 * sin(pi * t)
        shut.append((x, face_y(x, z, 0.03), z))
    tube(W("Head_Shut"), shut, 0.02, segs=6, flat=0.5)
# the gold sigil under his right eye
p = Vector((-0.25, face_y(-0.25, 5.76, 0.004), 5.76))
star4(W("Head_Gold"), p, p - Vector((0, 0, p.z)) + Vector((0, -0.6, 0)), 0.06, thick=0.008, inner=0.25)
# a knowing smile
smile = []
for k in range(11):
    t = k / 10
    x = lerp(-0.11, 0.11, t)
    z = 5.6 + 0.025 * (2 * t - 1) ** 2 + 0.012 * t
    smile.append((x, face_y(x, z, 0.004), z))
tube(W("Head_Mouth"), smile, 0.014, segs=6)

# crystal earrings: gold studs, chains and long pink crystals
for s in SIDES.values():
    stud = Vector((s * 0.47, -0.02, 5.72))
    ell(W("Head_Gold"), stud, (0.035, 0.035, 0.035))
    for dx, length, size in ((0.0, 0.28, 0.07), (s * 0.06, 0.16, 0.05)):
        drop(W("Head_Gold"), W("Head_Gem"), stud + Vector((dx, 0, -0.03)), length, size)

# hair: a tousled pink mop with long swept locks
bm = W("Head_Hair")
ell(bm, (0, 0.06, 5.98), (0.49, 0.5, 0.52), useg=28, vseg=16)
LOCKS = [
    # (start, mid, end, radius) in head space; fringe swept to his left, long sides, back locks
    ((-0.05, -0.32, 6.35), (0.18, -0.48, 6.1), (0.36, -0.46, 5.85), 0.12),
    ((0.12, -0.3, 6.4), (0.32, -0.42, 6.15), (0.42, -0.35, 5.95), 0.11),
    ((-0.2, -0.3, 6.35), (-0.22, -0.48, 6.1), (-0.12, -0.5, 5.95), 0.1),
    ((-0.32, -0.25, 6.3), (-0.42, -0.4, 6.0), (-0.36, -0.42, 5.72), 0.1),
    ((0.0, -0.36, 6.42), (0.05, -0.52, 6.2), (0.02, -0.52, 6.0), 0.09),
    ((0.38, -0.15, 6.2), (0.5, -0.3, 5.75), (0.46, -0.26, 5.3), 0.12),
    ((-0.38, -0.15, 6.2), (-0.52, -0.28, 5.7), (-0.47, -0.24, 5.25), 0.12),
    ((0.42, 0.15, 6.15), (0.55, 0.2, 5.6), (0.5, 0.25, 5.05), 0.14),
    ((-0.42, 0.15, 6.15), (-0.56, 0.2, 5.6), (-0.5, 0.25, 5.05), 0.14),
    ((0.2, 0.4, 6.2), (0.28, 0.55, 5.6), (0.22, 0.52, 5.0), 0.16),
    ((-0.2, 0.4, 6.2), (-0.3, 0.55, 5.6), (-0.24, 0.5, 5.0), 0.16),
    ((0.0, 0.45, 6.3), (0.0, 0.62, 5.7), (0.04, 0.58, 5.1), 0.16),
    # crown locks lie back over the scalp (they used to stick up like antennae)
    ((0.12, -0.1, 6.45), (0.3, 0.12, 6.46), (0.44, 0.34, 6.25), 0.11),
    ((-0.12, -0.05, 6.45), (-0.3, 0.18, 6.45), (-0.42, 0.4, 6.22), 0.11),
    ((0.0, 0.05, 6.5), (0.04, 0.35, 6.45), (0.08, 0.62, 6.15), 0.12),
]
for a, b, c, r in LOCKS:
    a, b, c = Vector(a), Vector(b), Vector(c)
    pts = [a.lerp(b, t / 4) if t <= 4 else b.lerp(c, (t - 4) / 4) for t in range(9)]
    tube(bm, pts, r, segs=10, radfn=lambda t: 1.0 - 0.85 * t ** 1.2, flat=0.6)

# ============================================================== TORSO (pivot: waist 3.75)
CHEST = [(0.36, 3.6), (0.34, 3.85), (0.38, 4.15), (0.46, 4.5), (0.5, 4.8), (0.48, 5.0), (0.3, 5.15), (0.16, 5.25)]
YS = 0.66


def chest_r(z):
    for (r0, z0), (r1, z1) in zip(CHEST, CHEST[1:]):
        if z0 <= z <= z1:
            return lerp(r0, r1, (z - z0) / (z1 - z0))
    return CHEST[0][0] if z < CHEST[0][1] else CHEST[-1][0]


def on_chest(x, z, off=0.012):
    r = chest_r(z)
    return (x, -YS * math.sqrt(max(r * r - x * x, 0.0)) - off, z)


lathe(W("Torso_Cream"), CHEST, segs=30, ys=YS)  # cream shirt, closed to the collar
# open cream coat over it: lapels with pink facing and gold edge
for s in SIDES.values():
    lap = []
    for k in range(9):
        z = lerp(3.65, 5.12, k / 8)
        x = s * lerp(0.08, 0.2, smoothstep(4.4, 5.1, z)) + s * 0.08
        lap.append(Vector(on_chest(x, z, 0.03)))
    tube(W("Torso_Pink"), lap, 0.07, segs=8, flat=0.35)
    tube(W("Torso_Gold"), [p + Vector((s * 0.07, -0.01, 0)) for p in lap], 0.018, segs=5)
# gold chains across the chest with a pink pendant
for (z0, sag, w) in ((5.05, 0.28, 0.24), (4.95, 0.5, 0.3)):
    chain = [on_chest(w * lerp(-1, 1, i / 20), z0 - sag * (1 - lerp(-1, 1, i / 20) ** 2), 0.03) for i in range(21)]
    tube(W("Torso_Gold"), chain, 0.016, segs=5)
pc = Vector(on_chest(0, 4.42, 0.06))
gem(W("Torso_Gem"), pc, 0.07, 0.12)
ring(W("Torso_Gold"), pc + Vector((0, 0, 0.03)), (0, -1, 0), 0.09, 0.016, n=16)
star4(W("Torso_Gold"), pc + Vector((0, -0.02, 0.03)), (0, -1, 0), 0.16, thick=0.02)
# the tall stiff collar: pink, gold-trimmed, open at the front, rising behind his head
def collar_pt(u, v, grow=0.0):
    a = lerp(-pi + 0.45, pi - 0.45, u)  # 0 = back
    back = (cos(a) + 1) / 2
    r = 0.3 + 0.22 * v + 0.12 * v * back + grow
    z = 5.05 + v * (0.35 + 0.65 * back ** 1.4)
    return (r * sin(a), 0.03 + r * 0.9 * cos(a), z)


solid_sheet(W("Torso_Pink"), collar_pt, 40, 8, 0.035)
solid_sheet(W("Torso_Blush"), lambda u, v: collar_pt(u, v, -0.035), 40, 8, 0.015)
tube(W("Torso_Gold"), edge_pts(lambda u, v: collar_pt(u, v, 0.02), 60, 1.0), 0.022, segs=6)
for u in (0.25, 0.75):
    p = Vector(collar_pt(u, 0.55, 0.03))
    star8(W("Torso_Gold"), p, p - Vector((0, 0.03, p.z)), 0.12, thick=0.02)


# shoulder mantle: pink with a yellow under-layer, longer behind
def mantle_pt(u, v, shrink=0.0):
    a = -(pi - 0.5) + 2 * (pi - 0.5) * u
    back = max(0.0, cos(a))
    r = 0.38 + (0.55 + 0.1 * back) * v ** 0.8 - shrink
    z = 5.08 - (0.5 + 0.5 * back ** 1.5) * v - 0.08 * v * abs(sin(4 * a))
    return (r * sin(a), 0.04 + r * 0.8 * cos(a), z)


solid_sheet(W("Torso_Pink"), mantle_pt, 40, 10, 0.03)
solid_sheet(W("Torso_Yellow"), lambda u, v: mantle_pt(u, v, 0.035), 40, 10, 0.015)
tube(W("Torso_Gold"), edge_pts(lambda u, v: mantle_pt(u, v, -0.012), 60, 1.0), 0.024, segs=6, flat=0.6)
for u in (0.22, 0.78):
    p = Vector(mantle_pt(u, 0.5, -0.03))
    star8(W("Torso_Gold"), p, p - Vector((0, 0, p.z - 0.3)), 0.13, thick=0.02)
    drop(W("Torso_Gold"), W("Torso_Gem"), p - Vector((0, 0.02, 0.12)), 0.32, 0.07)

# ============================================================== HIPS (root pivot 3.55)
WAIST = 3.62


def robe_pt(u, v, shrink=0.0, hem=0.25, open_front=0.42, points=7.0, depth=0.1, flare=1.0, wave=0.05):
    a = lerp(-pi + open_front, pi - open_front, u)  # a = 0 at the back
    back = (cos(a) + 1) / 2
    h = hem - depth * abs(sin(points * a)) ** 2 - 0.12 * back
    r = 0.4 + (0.6 + 0.25 * back) * flare * v ** 0.8 + wave * v * sin(14 * a) - shrink
    return (r * sin(a), 0.78 * r * cos(a), lerp(WAIST, h, v))


# outer cream coat, open down the front
solid_sheet(W("Hips_Cream"), lambda u, v: robe_pt(u, v, 0.0, 0.22, 0.42, 7, 0.08, 1.0), 96, 12, 0.03)
tube(W("Hips_Gold"), edge_pts(lambda u, v: robe_pt(u, v, -0.015, 0.22, 0.42, 7, 0.08, 1.0), 120, 1.0), 0.026, segs=6, flat=0.6)
for u in (0.0, 1.0):
    tube(W("Hips_Gold"), [robe_pt(u, j / 12, -0.015, 0.22, 0.42, 7, 0.08, 1.0) for j in range(13)], 0.022, segs=5)
# golden-yellow under-layer with pointed hem
solid_sheet(W("Hips_Yellow"), lambda u, v: robe_pt(u, v, 0.05, 0.55, 0.0, 6, 0.35, 0.92, 0.03), 96, 10, 0.02)
# pink under-robe, the longest layer, pointed
solid_sheet(W("Hips_Pink"), lambda u, v: robe_pt(u, v, 0.09, 0.15, 0.0, 5, 0.28, 0.85, 0.03), 96, 10, 0.02)
tube(W("Hips_Gold"), edge_pts(lambda u, v: robe_pt(u, v, 0.075, 0.15, 0.0, 5, 0.28, 0.85, 0.03), 120, 1.0), 0.02, segs=5, flat=0.6)


# two long rune sashes hanging at the front
def sash_pt(s):
    def f(u, v):
        x = s * (0.1 + 0.16 * u) + s * 0.05 * v
        z = lerp(WAIST - 0.05, 0.55 - 0.15 * u, v)
        k = 1 - (x / 0.85) ** 2
        y = -0.42 - 0.35 * v ** 0.8 - 0.02
        return (x, y, z)
    return f


for s in SIDES.values():
    solid_sheet(W("Hips_Rose"), sash_pt(s), 6, 14, 0.02)
    tube(W("Hips_Gold"), edge_pts(sash_pt(s), 8, 1.0), 0.016, segs=5)
    for k in range(4):
        v = 0.25 + 0.17 * k
        p = Vector(sash_pt(s)(0.5, v)) + Vector((0, -0.025, 0))
        # a rune: a short stem topped by a little star or a diamond (no crossbars: those read as crosses)
        tube(W("Hips_Gold"), [p + Vector((0, 0, 0.05)), p - Vector((0, 0, 0.1))], 0.012, segs=5)
        if k % 2:
            star4(W("Hips_Gold"), p + Vector((0, -0.005, 0.09)), (0, -1, 0), 0.06, thick=0.01)
        else:
            gem(W("Hips_Gold"), p + Vector((0, -0.01, 0.1)), 0.035, 0.05, axis=(0, -1, 0))
# wide rose sash belt with the big star brooch
lathe(W("Hips_Rose"), [(0.4, 3.4), (0.43, 3.48), (0.43, 3.72), (0.4, 3.8)], segs=36, ys=0.78)
lathe(W("Hips_Gold"), [(0.44, 3.46), (0.445, 3.48), (0.44, 3.5)], segs=36, ys=0.78)
lathe(W("Hips_Gold"), [(0.44, 3.7), (0.445, 3.72), (0.44, 3.74)], segs=36, ys=0.78)
bc = Vector((0, -0.37, 3.6))
star8(W("Hips_Gold"), bc, (0, -1, 0), 0.32, thick=0.05)
ring(W("Hips_Gold"), bc + Vector((0, -0.04, 0)), (0, -1, 0), 0.13, 0.022, n=20)
ell(W("Hips_Gem"), bc + Vector((0, -0.07, 0)), (0.1, 0.05, 0.1), useg=14, vseg=8)
# chains swagged round the hips with crystal drops
for (z0, sag, w) in ((3.38, 0.35, 0.42), (3.3, 0.55, 0.5)):
    pts = []
    for i in range(21):
        t = lerp(-1, 1, i / 20)
        a = pi + t * 1.1
        z = z0 - sag * (1 - t * t)
        rr = 0.5 + 0.12 * (WAIST - z)
        pts.append((rr * sin(a), 0.78 * rr * cos(a) - 0.03, z))
    tube(W("Hips_Gold"), pts, 0.016, segs=5)
    for t in (0.25, 0.5, 0.75):
        drop(W("Hips_Gold"), W("Hips_Gem"), Vector(pts[int(t * 20)]), 0.14, 0.07, links=3)

# ============================================================== ARMS (wide bell sleeves)
SH = {s: Vector((sv * 0.66, 0.02, 4.92)) for s, sv in SIDES.items()}
EL = {s: Vector((sv * 0.8, 0.02, 4.1)) for s, sv in SIDES.items()}
WR = {s: Vector((sv * 0.84, -0.02, 3.35)) for s, sv in SIDES.items()}
for s, sv in SIDES.items():
    up, lo = "ArmU" + s, "ArmL" + s
    axis = (EL[s] - SH[s]).normalized()
    fx, fy, fz = frame_from(axis)
    ell(W(up + "_Cream"), SH[s].lerp(EL[s], 0.45), (0.25, 0.25, 0.5), axes=(fx, fy, fz), useg=20, vseg=12)
    ring(W(up + "_Gold"), SH[s].lerp(EL[s], 0.15), axis, 0.24, 0.02, n=24)
    # bell sleeve from the elbow, flaring past the wrist: cream outside, pink lining, gold hem
    ax2 = (WR[s] - EL[s]).normalized()
    gx, gy, gz = frame_from(ax2)
    L = (WR[s] - EL[s]).length
    # long hanging wizard sleeve: narrow at the elbow, widening down past the hand
    prof = [(0.19, 0.0), (0.21, 0.3), (0.26, 0.7), (0.33, 1.1), (0.4, 1.55)]
    for key, shrink in ((lo + "_Cream", 0.0), (lo + "_Pink", 0.03)):
        bm = W(key)
        st = len(bm.verts)
        lathe(bm, [(r - shrink, z) for r, z in prof], segs=26, cap=False, wave=lambda a, z: 0.03 * z * sin(5 * a))
        bm.verts.ensure_lookup_table()
        for vtx in bm.verts[st:]:
            co = vtx.co.copy()
            vtx.co = EL[s] + gx * co.x + gy * co.y + gz * (co.z * L)
    ring(W(lo + "_Gold"), EL[s] + ax2 * (1.55 * L), ax2, 0.4, 0.03, n=36)
    for k in range(3):
        a = 2 * pi * k / 3 + 0.4
        p = EL[s] + ax2 * (1.1 * L) + (gx * cos(a) + gy * sin(a)) * 0.34
        star4(W(lo + "_Gold"), p, p - (EL[s] + ax2 * (1.1 * L)), 0.07, thick=0.012)
    tube(W(lo + "_Skin"), [EL[s] + ax2 * 0.6 * L, WR[s]], 0.08, segs=12)
    hand = WR[s] + Vector((sv * 0.005, -0.01, -0.14))
    ell(W(lo + "_Skin"), hand, (0.055, 0.1, 0.14), useg=14, vseg=10)
    ell(W(lo + "_Skin"), hand + Vector((-sv * 0.035, -0.09, 0.05)), (0.03, 0.03, 0.07), axes=frame_from((0, -0.5, -1)), useg=10, vseg=6)
    ring(W(lo + "_Gold"), WR[s] + ax2 * 0.02, ax2, 0.09, 0.016, n=16)

# the staff, held upright in his right hand
HANDR = WR["R"] + Vector((-0.005, -0.01, -0.14))
SB, ST = 0.12, 7.35  # bottom and top of the shaft (absolute z with his arm at rest)
sx, sy = HANDR.x, HANDR.y - 0.02
lathe(W("Staff_Wood"), [(0.05, SB + 0.35), (0.06, 1.5), (0.06, 5.6), (0.065, ST - 0.65)], segs=12, cx=sx, cy=sy)
lathe(W("Staff_Gold"), [(0.015, SB), (0.06, SB + 0.2), (0.075, SB + 0.33), (0.06, SB + 0.4)], segs=12, cx=sx, cy=sy)
for z in (1.2, 2.4, HANDR.z + 0.25, HANDR.z - 0.25, 5.2):
    lathe(W("Staff_Gold"), [(0.07, z - 0.04), (0.085, z), (0.07, z + 0.04)], segs=12, cx=sx, cy=sy)
gem(W("Staff_Gem"), (sx, sy, 1.8), 0.07, 0.1)
# head: a gold collar, two crescent arcs, the big star with a pink crystal heart
H = Vector((sx, sy, ST))
lathe(W("Staff_Gold"), [(0.065, ST - 0.7), (0.12, ST - 0.55), (0.09, ST - 0.4), (0.05, ST - 0.3)], segs=14, cx=sx, cy=sy)
crescent(W("Staff_Gold"), H + Vector((0, 0, 0.15)), (0, -1, 0), 0.55, thick=0.07, a0=-0.15, a1=1.15, rot=0)
crescent(W("Staff_Gold"), H + Vector((0, 0.02, 0.15)), (0, -1, 0), 0.42, thick=0.06, a0=-0.1, a1=1.1, rot=0)
star8(W("Staff_Gold"), H + Vector((0, -0.03, 0.2)), (0, -1, 0), 0.5, thick=0.06)
gem(W("Staff_Gem"), H + Vector((0, -0.08, 0.2)), 0.11, 0.18)
star4(W("Staff_Gold"), H + Vector((0, 0, 0.95)), (0, -1, 0), 0.18, thick=0.03)
for dx, length in ((-0.32, 0.4), (0.0, 0.62), (0.32, 0.45)):
    drop(W("Staff_Gold"), W("Staff_Gem"), H + Vector((dx, -0.02, -0.2)), length, 0.08, links=4)
# pink ribbons fluttering from the collar
for k, (dx, swing) in enumerate(((0.06, 0.5), (-0.06, -0.4))):
    pts = []
    for i in range(12):
        t = i / 11
        pts.append((sx + dx + swing * t + 0.08 * sin(t * 7 + k), sy + 0.05 * sin(t * 5), ST - 0.55 - 1.6 * t))
    tube(W("Staff_Pink"), pts, 0.07, segs=8, flat=0.18, radfn=lambda t: 1 - 0.3 * t)

# the arcane orb, floating over his left palm (the game bobs and spins it)
HANDL = WR["L"] + Vector((0.005, -0.01, -0.14))
OC = HANDL + Vector((0.02, -0.12, 0.55))
ell(W("Orb_Gem"), OC, (0.24, 0.24, 0.24), useg=24, vseg=14)
for tilt in (0.5, -0.7):
    R = Matrix.Rotation(tilt, 3, "X") @ Matrix.Rotation(0.3, 3, "Y")
    tube(W("Orb_Gold"), [OC + R @ Vector((0.34 * cos(2 * pi * i / 40), 0.34 * sin(2 * pi * i / 40), 0)) for i in range(40)], 0.02, segs=6, closed=True)
star4(W("Orb_Gold"), OC + Vector((0, -0.25, 0)), (0, -1, 0), 0.12, thick=0.02)

# ============================================================== LEGS (dark trousers, tall boots)
for s, sv in SIDES.items():
    cx = sv * 0.22
    lathe(W("LegU" + s + "_Pants"), [(0.17, 3.45), (0.2, 3.2), (0.18, 2.6), (0.15, 2.1), (0.14, 1.9)], segs=16, cx=cx)
    BOOT = [(0.15, 1.98), (0.155, 1.6), (0.14, 1.1), (0.12, 0.6), (0.125, 0.35), (0.13, 0.2)]
    lathe(W("LegL" + s + "_Boot"), BOOT, segs=20, cx=cx)
    ell(W("LegL" + s + "_Boot"), (cx, -0.12, 0.15), (0.13, 0.3, 0.15), useg=18, vseg=10, post=lambda co: (co.x, co.y, max(co.z, 0.03)))
    # pointed gold toe cap, knee guard with a pink gem, gold heel and cuff
    ell(W("LegL" + s + "_Gold"), (cx, -0.33, 0.12), (0.11, 0.14, 0.09), useg=14, vseg=8, post=lambda co: (co.x, co.y, max(co.z, 0.03)))
    gem(W("LegL" + s + "_Gold"), (cx, -0.43, 0.1), 0.06, 0.09, axis=(0, -1, 0))
    lathe(W("LegL" + s + "_Gold"), [(0.155, 1.86), (0.175, 1.92), (0.16, 2.0)], segs=20, cx=cx)
    kc = Vector((cx, -0.17, 1.6))
    star4(W("LegL" + s + "_Gold"), kc, (0, -1, 0.1), 0.2, thick=0.04)
    gem(W("LegL" + s + "_Gem"), kc + Vector((0, -0.04, 0)), 0.045, 0.06, axis=(0, -1, 0))
    lathe(W("LegL" + s + "_Gold"), [(0.08, 0.0), (0.075, 0.18)], segs=12, cx=cx, cy=0.1)

# pivots
for name, p in {
    "Origin": (0, 0, 0), "Hips": (0, 0, 3.55), "Torso": (0, 0, 3.75), "Head": (0, 0, 5.3),
    "ArmUL": tuple(SH["L"]), "ArmLL": tuple(EL["L"]), "ArmUR": tuple(SH["R"]), "ArmLR": tuple(EL["R"]),
    "LegUL": (0.22, 0, 3.4), "LegLL": (0.22, 0, 1.95), "LegUR": (-0.22, 0, 3.4), "LegLR": (-0.22, 0, 1.95),
    "Staff": tuple(HANDR), "Orb": tuple(OC),
}.items():
    W.pivot(name, p)

# ============================================================== THE STAND (plaza)
S = Kit("WarlockStandKit")
DAIS = 0.6
# round dais with two steps, pink marble ring, gold rings and the sigil inlay
lathe(S("Stand_Cream"), [(0.02, 0.0), (5.2, 0.0), (5.2, 0.28), (4.6, 0.3), (4.6, DAIS), (0.02, DAIS)], segs=72)
lathe(S("Stand_Pink"), [(3.7, DAIS + 0.005), (4.4, DAIS + 0.005), (4.4, DAIS + 0.02), (3.7, DAIS + 0.02)], segs=72)
for r in (1.6, 3.7, 4.42):
    lathe(S("Stand_Gold"), [(r - 0.05, DAIS), (r - 0.05, DAIS + 0.035), (r + 0.05, DAIS + 0.035), (r + 0.05, DAIS)], segs=72)
lathe(S("Stand_Gold"), [(5.1, 0.28), (5.22, 0.29), (5.22, 0.32), (5.1, 0.32)], segs=72)
star8(S("Stand_Gold"), (0, 0, DAIS + 0.01), (0, 0, 1), 3.3, thick=0.04)
for k in range(16):  # glowing runes round the inner ring
    a = 2 * pi * k / 16
    p = Vector((2.65 * cos(a), 2.65 * sin(a), DAIS + 0.02))
    t = Vector((-sin(a), cos(a), 0))
    tube(S("Stand_Glow"), [p - t * 0.14, p + t * 0.14], 0.035, segs=5, flat=0.3)
    tube(S("Stand_Glow"), [p, p + Vector((cos(a), sin(a), 0)) * 0.18], 0.03, segs=5, flat=0.3)
# crystal pedestals either side
for s in (1, -1):
    pc = Vector((s * 3.7, 0.9, DAIS))
    box(S("Stand_Cream"), pc + Vector((0, 0, 1.4)), (1.4, 1.4, 2.8), bevel=0.08)
    box(S("Stand_Pink"), pc + Vector((0, -0.71, 1.35)), (0.9, 0.04, 1.9), bevel=0.02)
    star4(S("Stand_Gold"), pc + Vector((0, -0.75, 1.55)), (0, -1, 0), 0.32, thick=0.03)
    for dz in (0.1, 2.7):
        box(S("Stand_Gold"), pc + Vector((0, 0, dz)), (1.55, 1.55, 0.16), bevel=0.04)
    # gold crown cup
    cup = []
    for i in range(10):
        cup.append((0.5 + 0.25 * i / 9, 2.85 + 0.45 * i / 9))
    lathe(S("Stand_Gold"), [(0.3, 2.8)] + cup, segs=8, cx=pc.x, cy=pc.y)
    for k in range(8):
        a = 2 * pi * k / 8 + pi / 8
        tip = pc + Vector((0.78 * cos(a), 0.78 * sin(a), 3.55))
        lathe(S("Stand_Gold"), [(0.12, 0.0), (0.01, 0.35)], segs=6, cx=tip.x, cy=tip.y)
        bmv = S("Stand_Gold")
        st = len(bmv.verts)
    # the crystal cluster
    for (dx, dy, h, r, tilt) in ((0, 0, 2.2, 0.38, 0), (0.32, 0.1, 1.3, 0.22, 0.35), (-0.3, -0.12, 1.5, 0.24, -0.3), (0.05, 0.3, 1.1, 0.2, 0.2)):
        d = Vector((sin(tilt), 0, cos(tilt)))
        gem(S("Stand_Crystal"), pc + Vector((dx, dy, 3.3)) + d * h * 0.42, r, h * 0.45, axis=tuple(d))
# the back arch: two columns, a gold arch, the winged star on top, a floating halo and crystal
AY = 2.6
for s in (1, -1):
    cx = s * 2.6
    lathe(S("Stand_Cream"), [(0.42, DAIS), (0.42, DAIS + 0.3), (0.3, DAIS + 0.4), (0.27, 5.4), (0.36, 5.55), (0.36, 5.75)], segs=20, cx=cx, cy=AY)
    for z in (DAIS + 0.42, 2.6, 4.2, 5.45):
        lathe(S("Stand_Gold"), [(0.3, z - 0.05), (0.33, z), (0.3, z + 0.05)], segs=20, cx=cx, cy=AY)
    lathe(S("Stand_Gold"), [(0.38, 5.75), (0.25, 5.95), (0.05, 6.35), (0.01, 6.5)], segs=12, cx=cx, cy=AY)
    # pennant banner on the column
    bc_ = Vector((cx, AY - 0.32, 3.7))
    box(S("Stand_Pink"), bc_, (0.75, 0.05, 2.0), bevel=0.02)
    vb = S("Stand_Pink")
    tri = [vb.verts.new(bc_ + Vector((-0.375, 0, -1.0))), vb.verts.new(bc_ + Vector((0.375, 0, -1.0))), vb.verts.new(bc_ + Vector((0, 0, -1.4)))]
    vb.faces.new(tri)
    star4(S("Stand_Gold"), bc_ + Vector((0, -0.04, 0.3)), (0, -1, 0), 0.25, thick=0.02)
    tube(S("Stand_Gold"), [bc_ + Vector((-0.4, -0.03, 1.0)), bc_ + Vector((0.4, -0.03, 1.0))], 0.035, segs=6)
arch = [Vector((2.6 * cos(a), AY, 5.75 + 1.6 * sin(a))) for a in [pi * i / 32 for i in range(33)]]
tube(S("Stand_Gold"), arch, 0.13, segs=10)
tube(S("Stand_Gold"), [p * 0.86 + Vector((0, AY * 0.14, 5.75 * 0.14)) for p in arch], 0.06, segs=8)
SC = Vector((0, AY - 0.1, 7.85))
star8(S("Stand_Gold"), SC, (0, -1, 0), 1.25, thick=0.09)
gem(S("Stand_Crystal"), SC + Vector((0, -0.12, 0)), 0.22, 0.32)
for s in (1, -1):  # wings of gold feathers
    for k in range(6):
        a = math.radians(10 + 15 * k)
        L = 1.6 - 0.12 * k
        d = Vector((s * cos(a), 0, sin(a) * 0.9))
        c = SC + Vector((s * 0.5, 0.05, -0.2)) + d * L * 0.55
        ax_ = d.normalized()
        ell(S("Stand_Gold" if k % 2 == 0 else "Stand_Cream"), c, (L * 0.5, 0.05, 0.13), axes=(ax_, Vector((0, 1, 0)), ax_.cross(Vector((0, 1, 0))).normalized() * -1), useg=14, vseg=6)
# sign board under the arch (text is drawn by the game on Pivot_Sign)
box(S("Stand_Cream"), (0, AY + 0.05, 6.15), (3.1, 0.12, 0.75), bevel=0.05)
tube(S("Stand_Gold"), [Vector(p) for p in [(-1.55, AY - 0.02, 5.78), (1.55, AY - 0.02, 5.78), (1.55, AY - 0.02, 6.52), (-1.55, AY - 0.02, 6.52)]], 0.04, segs=6, closed=True)
# a halo ring and a floating crystal above the star (the game spins / bobs them)
HC = SC + Vector((0, 0, 1.35))
tube(S("Halo_Gold"), [HC + Vector((1.0 * cos(2 * pi * i / 48), 1.0 * sin(2 * pi * i / 48), 0)) for i in range(48)], 0.05, segs=6, closed=True)
for k in range(8):
    a = 2 * pi * k / 8
    ell(S("Halo_Glow"), HC + Vector((1.0 * cos(a), 1.0 * sin(a), 0)), (0.07, 0.07, 0.07), useg=8, vseg=6)
CC = SC + Vector((0, 0, 2.2))
gem(S("Crystal_Crystal"), CC, 0.28, 0.55)
# lanterns at the front of the dais
for s in (1, -1):
    lc = Vector((s * 4.9, -1.9, 0.3))
    lathe(S("Stand_Gold"), [(0.18, 0.3), (0.06, 0.45), (0.06, 1.6), (0.18, 1.7)], segs=10, cx=lc.x, cy=lc.y)
    box(S("Stand_Glow"), lc + Vector((0, 0, 2.0)), (0.36, 0.36, 0.5), bevel=0.05)
    lathe(S("Stand_Gold"), [(0.3, 2.25), (0.02, 2.65)], segs=4, cx=lc.x, cy=lc.y)
    box(S("Stand_Gold"), lc + Vector((0, 0, 1.73)), (0.42, 0.42, 0.06), bevel=0.01)
# pink flowers round the base
for k in range(28):
    a = 2 * pi * k / 28
    if sin(a) < -0.8:
        continue  # leave the front open (the dais faces -Y)
    p = Vector((5.35 * cos(a), 5.35 * sin(a), 0.2))
    ell(S("Stand_Leaf"), p, (0.32, 0.32, 0.22), useg=10, vseg=6)
    for j in range(3):
        b = a + (j - 1) * 0.06
        ell(S("Stand_Flower" if (k + j) % 3 else "Stand_Blush"), Vector((5.35 * cos(b), 5.35 * sin(b), 0.42 + 0.06 * j)), (0.11, 0.11, 0.08), useg=8, vseg=6)

S.pivot("Origin", (0, 0, 0))
S.pivot("Keeper", (0, 0.4, DAIS))
S.pivot("Sign", (0, AY - 0.02, 6.15))
S.pivot("Halo", tuple(HC))
S.pivot("Crystal", tuple(CC))

# ============================================================== build, export, preview
W.build(flat_suffixes=("_Gem",))
S.build(flat_suffixes=("_Crystal",))
W.export(os.path.join(ART, "WarlockKit.glb"))
S.export(os.path.join(ART, "WarlockStandKit.glb"))

PAL = {
    "Skin": (255, 222, 206), "Hair": (246, 138, 182), "Eye": (255, 196, 70), "Dark": (60, 34, 44), "White": (255, 255, 255),
    "Mouth": (190, 80, 100), "Shut": (60, 34, 44), "Gold": (240, 190, 70), "Gem": (255, 100, 182), "Pink": (232, 104, 156),
    "Rose": (205, 74, 128), "Blush": (255, 186, 214), "Cream": (255, 246, 232), "Yellow": (255, 214, 104), "Pants": (66, 48, 66),
    "Boot": (58, 42, 56), "Wood": (96, 58, 54), "Glow": (255, 214, 120), "Crystal": (255, 120, 200), "Leaf": (120, 196, 120),
    "Flower": (255, 140, 190),
}
W.paint(PAL, emissive=("Eye", "Gem"))
S.paint(PAL, emissive=("Glow", "Crystal"))
shoot = render_rig(3.4)
wobjs = [o for n, o in W.objs.items() if not n.endswith("_Shut")]
sobjs = list(S.objs.values())
shoot((0.12, -1, 0.1), (0, 0, 3.7), 8.2, os.path.join(PREVIEW, "warlock_front.png"), res=(512, 720), show=wobjs)
shoot((1, -0.1, 0.08), (0, 0, 3.7), 8.2, os.path.join(PREVIEW, "warlock_side.png"), res=(512, 720), show=wobjs)
shoot((-0.3, 1, 0.1), (0, 0, 3.7), 8.2, os.path.join(PREVIEW, "warlock_back.png"), res=(512, 720), show=wobjs)
shoot((0.2, -1, 0.05), (0, 0, 5.85), 1.9, os.path.join(PREVIEW, "warlock_face.png"), res=(512, 512), show=wobjs)
for o in wobjs:
    o.location = (0, 0.4, DAIS)
shoot((0.45, -1, 0.35), (0, 0.5, 4.5), 14.5, os.path.join(PREVIEW, "warlock_stand.png"), res=(800, 760), show=wobjs + sobjs)
for o in wobjs:
    o.location = (0, 0, 0)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "WarlockKit.blend"))
print("ALL_DONE")
