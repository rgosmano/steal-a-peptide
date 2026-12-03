# The Pep Battle Arena, from the user's reference painting: a round marble floor with a giant gold
# compass star and rune rings, pink crystal pillars in gold crowns, lantern posts on cream
# balustrades with pink flower boxes, a grand gate with a winged star and floating halos, pink
# balconies with curtains, star banners, a carpeted entrance, floating islands with waterfalls,
# and the whole arena floating on a rock in the sky. Two battle podiums face each other on the star.
#
# Run headless:  blender -b --factory-startup -P tools/blender/arena_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/ArenaKit.glb (a prop library: every piece <Kind>_<Colour>, one Pivot_<Kind> per kind,
# all kinds modelled around the origin), art/ArenaKit.blend and an assembled preview render.
# ArenaService places the props with the same LAYOUT as below (front = -Y here = -Z in Roblox).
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

A = Kit("ArenaKit")
R_FLOOR = 34.0


def P(kind, colour):
    return A(kind + "_" + colour)


def star8(bm, center, normal, size, thick=0.05, rot=0.0):
    star4(bm, center, normal, size, thick=thick, rot=rot, inner=0.2)
    star4(bm, Vector(center) + Vector(normal).normalized() * thick * 0.5, normal, size * 0.55, thick=thick, rot=rot + pi / 4, inner=0.3)


def annulus(bm, r0, r1, z0, z1, segs=160, a0=0.0, a1=2 * pi):
    """A flat ring (or ring sector) slab from radius r0 to r1, z0..z1."""
    full = abs(a1 - a0 - 2 * pi) < 1e-6
    n = segs if full else max(4, int(segs * (a1 - a0) / (2 * pi)))
    rings = []
    for (r, z) in ((r0, z0), (r1, z0), (r1, z1), (r0, z1)):
        ring = []
        for i in range(n if full else n + 1):
            a = a0 + (a1 - a0) * i / n
            ring.append(bm.verts.new((r * cos(a), r * sin(a), z)))
        rings.append(ring)
    m = len(rings[0])
    for j in range(4):
        r_a, r_b = rings[j], rings[(j + 1) % 4]
        for i in range(m if full else m - 1):
            k = (i + 1) % m
            bm.faces.new((r_a[i], r_a[k], r_b[k], r_b[i]))
    if not full:
        bm.faces.new([rings[j][0] for j in range(4)])
        bm.faces.new([rings[j][-1] for j in reversed(range(4))])


def disc(bm, r, z0, z1, segs=160, cx=0.0, cy=0.0):
    lathe(bm, [(0.01, z0), (r, z0), (r, z1), (0.01, z1)], segs=segs, cx=cx, cy=cy)


def crystal_cluster(bm, base, scale=1.0, n=5, seed=0):
    parts = [(0, 0, 1.0, 0.0), (0.32, 0.12, 0.62, 0.32), (-0.3, -0.15, 0.7, -0.3), (0.05, 0.34, 0.5, 0.22), (-0.12, -0.36, 0.45, -0.2)]
    for (dx, dy, h, tilt) in parts[:n]:
        d = Vector((sin(tilt), 0.3 * sin(tilt + seed), cos(tilt))).normalized()
        gem(bm, Vector(base) + Vector((dx, dy, 0)) * scale + d * h * scale * 1.1, 0.42 * scale * (0.6 + 0.4 * h), h * scale * 1.15, axis=tuple(d))


def crown_cup(bm, center, r, h):
    c = Vector(center)
    lathe(bm, [(r * 0.55, 0.0), (r * 0.8, h * 0.3), (r, h * 0.55), (r * 1.05, h * 0.6), (r * 0.98, h * 0.62)], segs=8, cx=c.x, cy=c.y)
    bm.verts.ensure_lookup_table()
    for k in range(8):
        a = 2 * pi * k / 8 + pi / 8
        lathe(bm, [(r * 0.2, c.z + h * 0.55), (0.01, c.z + h * 1.25)], segs=6, cx=c.x + r * cos(a), cy=c.y + r * sin(a))


def flowers(bm_leaf, bm_a, bm_b, center, rx, ry, n=10, seed=0, z=0.0):
    c = Vector(center)
    for k in range(n):
        u = ((k * 0.618 + seed) % 1.0) * 2 - 1
        v = ((k * 0.381 + seed * 0.7) % 1.0) * 2 - 1
        p = c + Vector((u * rx, v * ry, z))
        ell(bm_leaf, p, (0.42, 0.42, 0.3), useg=10, vseg=6)
        for j in range(3):
            q = p + Vector((0.22 * cos(j * 2.1 + k), 0.22 * sin(j * 2.1 + k), 0.28 + 0.06 * j))
            ell(bm_a if (k + j) % 3 else bm_b, q, (0.16, 0.16, 0.12), useg=8, vseg=6)


# ============================================================== Floor (the compass star)
F = "Floor"
disc(P(F, "Marble"), R_FLOOR, -1.0, 0.0, segs=192)
disc(P(F, "Pink"), 7.6, 0.0, 0.02, segs=96)
for k in range(8):  # pink marble sectors between the star rays
    a = 2 * pi * k / 8 + pi / 8
    annulus(P(F, "Pink"), 12.6, 19.0, 0.0, 0.02, segs=192, a0=a - 0.28, a1=a + 0.28)
annulus(P(F, "Pink"), 24.8, 28.6, 0.0, 0.02, segs=192)
for r in (7.6, 12.6, 19.0, 24.8, 28.6, 33.6):
    annulus(P(F, "Gold"), r - 0.18, r + 0.18, 0.0, 0.07, segs=192)
star8(P(F, "Gold"), (0, 0, 0.02), (0, 0, 1), 16.5, thick=0.1)
star8(P(F, "Glow"), (0, 0, 0.13), (0, 0, 1), 4.2, thick=0.05, rot=0.0)
gem(P(F, "Crystal"), (0, 0, 0.35), 0.9, 0.35)
for k in range(4):  # diamond markers on the cardinal lines
    a = pi / 2 * k + pi / 4
    c = Vector((22.0 * cos(a), 22.0 * sin(a), 0.03))
    d = Vector((cos(a), sin(a), 0))
    t = Vector((-sin(a), cos(a), 0))
    bm = P(F, "Gold")
    vs = [bm.verts.new(c + d * 2.6), bm.verts.new(c + t * 1.1), bm.verts.new(c - d * 2.6), bm.verts.new(c - t * 1.1)]
    top = [bm.verts.new(v.co + Vector((0, 0, 0.08))) for v in vs]
    bm.faces.new(list(reversed(vs)))
    bm.faces.new(top)
    for i in range(4):
        bm.faces.new((vs[i], vs[(i + 1) % 4], top[(i + 1) % 4], top[i]))
    gem(P(F, "Crystal"), c + Vector((0, 0, 0.2)), 0.45, 0.2)
for k in range(48):  # glowing runes in the cream ring
    a = 2 * pi * k / 48
    c = Vector((21.9 * cos(a), 21.9 * sin(a), 0.03))
    if any(abs(((a - (pi / 2 * j + pi / 4)) + pi) % (2 * pi) - pi) < 0.14 for j in range(4)):
        continue
    d = Vector((cos(a), sin(a), 0))
    t = Vector((-sin(a), cos(a), 0))
    g = k % 4
    if g == 0:
        tube(P(F, "Glow"), [c - d * 0.5, c + d * 0.5], 0.09, segs=5, flat=0.3)
        tube(P(F, "Glow"), [c + d * 0.1 - t * 0.35, c + d * 0.5 + t * 0.2], 0.08, segs=5, flat=0.3)
    elif g == 1:
        star4(P(F, "Glow"), c, (0, 0, 1), 0.45, thick=0.02)
    elif g == 2:
        tube(P(F, "Glow"), [c - d * 0.5 - t * 0.2, c, c - d * 0.5 + t * 0.2], 0.08, segs=5, flat=0.3)
        tube(P(F, "Glow"), [c, c + d * 0.5], 0.08, segs=5, flat=0.3)
    else:
        tube(P(F, "Glow"), [c + (d * cos(2 * pi * i / 12) + t * sin(2 * pi * i / 12)) * 0.32 for i in range(12)], 0.07, segs=5, closed=True, flat=0.3)
A.pivot(F, (0, 0, 0))

# ============================================================== Underside: the floating rock
U = "Underside"
prof = [(R_FLOOR + 14.5, -1.0), (R_FLOOR + 12, -6), (R_FLOOR + 4, -16), (24, -28), (12, -40), (4, -50), (0.5, -56)]
lathe(P(U, "Rock"), prof, segs=40, wave=lambda a, z: 1.6 * sin(5 * a + z * 0.3) + 1.0 * sin(11 * a))
for k in range(9):  # dangling crystals under the rock
    a = 2 * pi * k / 9 + 0.3
    r = 20 + 6 * sin(k * 1.7)
    gem(P(U, "Crystal"), (r * cos(a), r * sin(a), -30 - 4 * cos(k)), 1.6, 3.5, axis=(0, 0, -1))
A.pivot(U, (0, 0, 0))

# ============================================================== Terrace: the cream ring around the floor
T = "Terrace"
annulus(P(T, "Marble"), R_FLOOR - 0.05, R_FLOOR + 14.0, -1.0, 0.0, segs=160)
annulus(P(T, "Gold"), R_FLOOR + 13.6, R_FLOOR + 14.05, 0.0, 0.12, segs=160)
annulus(P(T, "Pink"), R_FLOOR + 2.0, R_FLOOR + 2.8, 0.0, 0.02, segs=160)
A.pivot(T, (0, 0, 0))

# ============================================================== Rail: balustrade segment (8 long, along X)
RL = "Rail"
box(P(RL, "Marble"), (0, 0, 0.3), (8.0, 0.9, 0.6), bevel=0.06)
box(P(RL, "Marble"), (0, 0, 2.85), (8.0, 0.8, 0.35), bevel=0.06)
box(P(RL, "Gold"), (0, -0.41, 2.85), (8.0, 0.04, 0.12), bevel=0.0)
for k in range(9):
    x = -3.5 + k * 0.875
    lathe(P(RL, "Marble"), [(0.18, 0.6), (0.22, 0.75), (0.12, 1.05), (0.24, 1.6), (0.12, 2.25), (0.2, 2.55), (0.2, 2.7)], segs=10, cx=x)
A.pivot(RL, (0, 0, 0))

# ============================================================== Planter: flower box (sits on a rail or the floor)
PL = "Planter"
box(P(PL, "Rose"), (0, 0, 0.45), (3.4, 1.3, 0.9), bevel=0.08)
box(P(PL, "Gold"), (0, 0, 0.92), (3.55, 1.45, 0.1), bevel=0.02)
star4(P(PL, "Gold"), (0, -0.66, 0.45), (0, -1, 0), 0.32, thick=0.02)
flowers(P(PL, "Leaf"), P(PL, "Flower"), P(PL, "Blush"), (0, 0, 1.0), 1.4, 0.4, n=9, seed=0.3)
for k in range(5):  # trailing ivy
    x = -1.4 + 0.7 * k
    tube(P(PL, "Leaf"), [(x, -0.68, 0.95), (x + 0.1, -0.75, 0.4), (x - 0.05, -0.72, -0.2)], 0.08, segs=6, radfn=lambda t: 1 - 0.6 * t)
A.pivot(PL, (0, 0, 0))

# ============================================================== Lantern: post with a glowing gold lantern
LN = "Lantern"
box(P(LN, "Marble"), (0, 0, 1.6), (1.1, 1.1, 3.2), bevel=0.08)
box(P(LN, "Gold"), (0, 0, 3.25), (1.25, 1.25, 0.15), bevel=0.03)
box(P(LN, "Rose"), (0, -0.56, 1.6), (0.6, 0.04, 1.8), bevel=0.01)
star4(P(LN, "Gold"), (0, -0.6, 1.8), (0, -1, 0), 0.25, thick=0.02)
lathe(P(LN, "Gold"), [(0.35, 3.3), (0.12, 3.5), (0.45, 3.65), (0.45, 3.75)], segs=4)
gem(P(LN, "Glow"), (0, 0, 4.35), 0.45, 0.6)
for k in range(4):
    a = pi / 2 * k + pi / 4
    tube(P(LN, "Gold"), [(0.48 * cos(a), 0.48 * sin(a), 3.75), (0.5 * cos(a), 0.5 * sin(a), 4.35), (0.1 * cos(a), 0.1 * sin(a), 5.05)], 0.05, segs=5)
lathe(P(LN, "Gold"), [(0.15, 5.0), (0.02, 5.55)], segs=6)
A.pivot(LN, (0, 0, 0))

# ============================================================== Pillar: crystal pillar in a gold crown
PI_ = "Pillar"
box(P(PI_, "Marble"), (0, 0, 3.4), (3.6, 3.6, 6.8), bevel=0.15)
for z in (0.25, 6.6):
    box(P(PI_, "Gold"), (0, 0, z), (3.9, 3.9, 0.4), bevel=0.06)
for s in range(4):  # a pink banner with a gold star on each face
    a = pi / 2 * s
    n = Vector((sin(a), -cos(a), 0))
    c = n * 1.82 + Vector((0, 0, 3.6))
    t = Vector((cos(a), sin(a), 0))
    bm = P(PI_, "Rose")
    pts = [c + t * 0.9 + Vector((0, 0, 2.2)), c - t * 0.9 + Vector((0, 0, 2.2)), c - t * 0.9 - Vector((0, 0, 1.6)), c - Vector((0, 0, 2.3)), c + t * 0.9 - Vector((0, 0, 1.6))]
    front = [bm.verts.new(p + n * 0.04) for p in pts]
    back = [bm.verts.new(p) for p in pts]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for i in range(5):
        bm.faces.new((front[i], back[i], back[(i + 1) % 5], front[(i + 1) % 5]))
    star8(P(PI_, "Gold"), c + n * 0.08 + Vector((0, 0, 0.3)), n, 0.75, thick=0.03)
    tube(P(PI_, "Gold"), [c + t * 0.95 + Vector((0, 0, 2.25)) + n * 0.05, c - t * 0.95 + Vector((0, 0, 2.25)) + n * 0.05], 0.06, segs=6)
crown_cup(P(PI_, "Gold"), (0, 0, 6.8), 1.5, 1.4)
crystal_cluster(P(PI_, "Crystal"), (0, 0, 7.4), scale=2.6, n=5)
flowers(P(PI_, "Leaf"), P(PI_, "Flower"), P(PI_, "Blush"), (0, 0, 0.0), 2.3, 2.3, n=8, seed=0.6)
A.pivot(PI_, (0, 0, 0))
A.pivot(PI_ + "Glow", (0, 0, 9.5))

# ============================================================== Podium: a battle podium (player stands on it)
PD = "Podium"
lathe(P(PD, "Marble"), [(0.01, 0.0), (3.2, 0.0), (3.2, 0.5), (2.8, 0.55), (2.8, 1.2), (0.01, 1.2)], segs=48)
lathe(P(PD, "Gold"), [(2.78, 1.2), (2.95, 1.22), (2.95, 1.32), (2.7, 1.32)], segs=48)
lathe(P(PD, "Gold"), [(3.15, 0.45), (3.3, 0.48), (3.3, 0.6), (3.1, 0.6)], segs=48)
disc(P(PD, "Pink"), 2.5, 1.2, 1.24, segs=48)
star8(P(PD, "Gold"), (0, 0, 1.24), (0, 0, 1), 2.0, thick=0.05)
for k in range(6):  # small crystals round the rim
    a = 2 * pi * k / 6
    gem(P(PD, "Crystal"), (3.0 * cos(a), 3.0 * sin(a), 0.95), 0.2, 0.45)
A.pivot(PD, (0, 0, 0))
A.pivot(PD + "Stand", (0, 0, 1.25))

# ============================================================== Carpet: the entrance runner (lies on the floor)
CP = "Carpet"
box(P(CP, "Rose"), (0, 0, 0.04), (6.0, 16.0, 0.08), bevel=0.0)
for s in (1, -1):
    box(P(CP, "Gold"), (s * 2.75, 0, 0.09), (0.18, 16.0, 0.04), bevel=0.0)
star8(P(CP, "Gold"), (0, -2.0, 0.1), (0, 0, 1), 1.8, thick=0.03)
for s in (1, -1):  # a laurel round the star
    for k in range(7):
        a = pi / 2 + s * (0.6 + 0.32 * k)
        c = Vector((0, -2.0, 0.1)) + Vector((2.0 * cos(a), 2.0 * sin(a), 0))
        ax_ = Vector((-sin(a), cos(a), 0)) * s
        ell(P(CP, "Gold"), c, (0.32, 0.12, 0.03), axes=(ax_, Vector((0, 0, 1)).cross(ax_), Vector((0, 0, 1))), useg=10, vseg=4)
A.pivot(CP, (0, 0, 0))

# ============================================================== Banner: tall wall banner on a gold rod
BN = "Banner"
bm = P(BN, "Rose")
w, h = 3.4, 8.0
pts = [(-w / 2, 0, 0), (w / 2, 0, 0), (w / 2, 0, -h), (0, 0, -h - 1.4), (-w / 2, 0, -h)]
front = [bm.verts.new(Vector(p) + Vector((0, -0.06, 0))) for p in pts]
back = [bm.verts.new(Vector(p)) for p in pts]
bm.faces.new(front)
bm.faces.new(list(reversed(back)))
for i in range(5):
    bm.faces.new((front[i], back[i], back[(i + 1) % 5], front[(i + 1) % 5]))
tube(P(BN, "Gold"), [(-w / 2 - 0.35, -0.05, 0.1), (w / 2 + 0.35, -0.05, 0.1)], 0.1, segs=8)
for s in (1, -1):
    ell(P(BN, "Gold"), (s * (w / 2 + 0.45), -0.05, 0.1), (0.18, 0.18, 0.18))
    tube(P(BN, "Gold"), [(s * w / 2 * 0.92, -0.08, -0.1), (s * w / 2 * 0.92, -0.08, -h + 0.1)], 0.04, segs=5)
star8(P(BN, "Gold"), (0, -0.1, -3.4), (0, -1, 0), 1.2, thick=0.03)
for s in (1, -1):
    for k in range(6):
        a = -pi / 2 + s * (0.5 + 0.35 * k)
        c = Vector((1.25 * cos(a), -0.1, -3.4 - 1.25 * sin(a) * -1))
        ell(P(BN, "Gold"), c, (0.22, 0.03, 0.09), axes=(Vector((cos(a + pi / 2), 0, sin(a + pi / 2))), Vector((0, 1, 0)), Vector((cos(a), 0, sin(a)))), useg=8, vseg=4)
tube(P(BN, "Gold"), [(0, -0.1, -h - 1.35), (0, -0.1, -h - 1.8)], 0.05, segs=5)
lathe(P(BN, "Gold"), [(0.05, -h - 1.8), (0.2, -h - 1.95), (0.12, -h - 2.5), (0.02, -h - 2.6)], segs=8, cy=-0.1)
A.pivot(BN, (0, 0, 0))

# ============================================================== Gate: the grand gate at the back
G = "Gate"
GW = 9.0  # half the distance between the tower centres
for s in (1, -1):
    tx = s * GW
    box(P(G, "Marble"), (tx, 0, 9.0), (5.0, 5.0, 18.0), bevel=0.2)
    for z in (0.3, 6.0, 12.0, 17.8):
        box(P(G, "Gold"), (tx, 0, z), (5.3, 5.3, 0.45), bevel=0.06)
    for z in (3.0, 9.0, 15.0):  # arched windows with pink glass
        box(P(G, "Glass"), (tx, -2.52, z), (1.6, 0.06, 2.8), bevel=0.05)
        tube(P(G, "Gold"), [(tx + 0.85 * cos(a), -2.56, z + 1.0 + 0.5 * sin(a)) for a in [pi * i / 12 for i in range(13)]], 0.08, segs=6)
    crown_cup(P(G, "Gold"), (tx, 0, 18.0), 2.0, 1.8)
    crystal_cluster(P(G, "Crystal"), (tx, 0, 18.8), scale=3.0, n=4)
# the archway and its pink glass doors
AW, AH = 5.4, 13.0
arch = [Vector((AW * cos(a), -1.0, AH + 3.2 * sin(a))) for a in [pi * i / 40 for i in range(41)]]
tube(P(G, "Gold"), arch, 0.45, segs=12)
tube(P(G, "Gold"), [Vector((AW, -1.0, 0.0)), Vector((AW, -1.0, AH))], 0.45, segs=12)
tube(P(G, "Gold"), [Vector((-AW, -1.0, 0.0)), Vector((-AW, -1.0, AH))], 0.45, segs=12)
box(P(G, "Marble"), (0, 0.2, 9.0), (2 * GW - 5.0, 2.4, 18.0), bevel=0.1)
bm = P(G, "Glass")
door = [Vector((AW * 0.92 * cos(a), -1.05, AH + 3.0 * sin(a))) for a in [pi * i / 24 for i in range(25)]]
door = [Vector((AW * 0.92, -1.05, 0.2))] + door + [Vector((-AW * 0.92, -1.05, 0.2))]
fv = [bm.verts.new(p) for p in door]
bv = [bm.verts.new(p + Vector((0, 0.1, 0))) for p in door]
bm.faces.new(fv)
bm.faces.new(list(reversed(bv)))
for x in (-AW * 0.46, 0.0, AW * 0.46):  # gold door frames
    tube(P(G, "Gold"), [(x, -1.15, 0.2), (x, -1.15, AH + (3.0 if x == 0 else 2.4))], 0.12, segs=6)
for z in (4.0, 8.5):
    tube(P(G, "Gold"), [(-AW * 0.92, -1.15, z), (AW * 0.92, -1.15, z)], 0.1, segs=6)
star8(P(G, "Gold"), (0, -1.2, 6.2), (0, -1, 0), 1.6, thick=0.05)
gem(P(G, "Crystal"), (0, -1.4, 6.2), 0.5, 0.8, axis=(0, -1, 0))
# the winged star above the arch
SC = Vector((0, -1.5, AH + 6.0))
star8(P(G, "Gold"), SC, (0, -1, 0), 4.2, thick=0.25)
gem(P(G, "Crystal"), SC + Vector((0, -0.35, 0)), 0.8, 1.2, axis=(0, -1, 0))
for s in (1, -1):
    for k in range(7):
        a = math.radians(8 + 13 * k)
        L = 6.0 - 0.45 * k
        d = Vector((s * cos(a), 0, sin(a) * 0.85)).normalized()
        c = SC + Vector((s * 1.6, 0.3, -0.6)) + d * L * 0.5
        ax_ = d
        ell(P(G, "Gold" if k % 2 == 0 else "Cream"), c, (L * 0.5, 0.18, 0.5), axes=(ax_, Vector((0, 1, 0)), ax_.cross(Vector((0, 1, 0))).normalized() * -1), useg=16, vseg=8)
# crystal finials on the wall between the towers
for x in (-2.0, 2.0):
    crystal_cluster(P(G, "Crystal"), (x, 0.2, 18.2), scale=1.4, n=3)
A.pivot(G, (0, 0, 0))
A.pivot(G + "Halo", tuple(SC + Vector((0, 0, 6.0))))

# ============================================================== Halo: a floating gold ring with glowing beads (spins)
HL = "Halo"
tube(P(HL, "Gold"), [(4.0 * cos(2 * pi * i / 72), 4.0 * sin(2 * pi * i / 72), 0) for i in range(72)], 0.16, segs=8, closed=True)
tube(P(HL, "Glow"), [(3.4 * cos(2 * pi * i / 72), 3.4 * sin(2 * pi * i / 72), 0) for i in range(72)], 0.06, segs=6, closed=True)
for k in range(12):
    a = 2 * pi * k / 12
    ell(P(HL, "Glow"), (4.0 * cos(a), 4.0 * sin(a), 0), (0.28, 0.28, 0.28), useg=10, vseg=6)
A.pivot(HL, (0, 0, 0))

# ============================================================== Balcony: a pink-curtained balcony box for spectators
BC = "Balcony"
BW, BD, BH = 18.0, 7.0, 7.0
box(P(BC, "Marble"), (0, 0, BH / 2), (BW, BD, BH), bevel=0.15)
box(P(BC, "Gold"), (0, 0, 0.2), (BW + 0.4, BD + 0.4, 0.4), bevel=0.05)
# front arches with pink drapes behind
for k in range(3):
    x = -BW / 3 + k * BW / 3
    box(P(BC, "Shadow"), (x, -BD / 2 + 0.05, BH * 0.5), (4.4, 0.1, 4.6), bevel=0.0)
    tube(P(BC, "Gold"), [(x + 2.3 * cos(a), -BD / 2 - 0.08, 4.8 + 1.2 * sin(a)) for a in [pi * i / 16 for i in range(17)]], 0.14, segs=6)
    for s in (1, -1):
        tube(P(BC, "Gold"), [(x + s * 2.3, -BD / 2 - 0.08, 0.6), (x + s * 2.3, -BD / 2 - 0.08, 4.8)], 0.14, segs=6)
        # tied-back curtain
        pts = [(x + s * 2.0, -BD / 2 - 0.25, 5.6), (x + s * 1.5, -BD / 2 - 0.3, 4.0), (x + s * 1.9, -BD / 2 - 0.3, 2.6), (x + s * 2.0, -BD / 2 - 0.25, 0.8)]
        tube(P(BC, "Pink"), pts, 0.45, segs=10, flat=0.45, radfn=lambda t: 0.8 + 0.5 * sin(pi * t))
        ell(P(BC, "Gold"), (x + s * 1.6, -BD / 2 - 0.55, 2.9), (0.2, 0.2, 0.2))
    # a pink swag across the top of each arch
    tube(P(BC, "Pink"), [(x - 2.3, -BD / 2 - 0.35, 6.2), (x, -BD / 2 - 0.5, 5.3), (x + 2.3, -BD / 2 - 0.35, 6.2)], 0.35, segs=10, flat=0.5)
# a little rail on the roof with crystals at the corners and a pink awning
box(P(BC, "Marble"), (0, 0, BH + 0.1), (BW + 0.3, BD + 0.3, 0.2), bevel=0.04)
for s in (1, -1):
    box(P(BC, "Gold"), (0, s * (BD + 0.3) / 2, BH + 0.25), (BW + 0.4, 0.15, 0.15), bevel=0.02)
    box(P(BC, "Gold"), (s * (BW + 0.3) / 2, 0, BH + 0.25), (0.15, BD + 0.4, 0.15), bevel=0.02)
for s in (1, -1):
    crown_cup(P(BC, "Gold"), (s * (BW / 2 - 0.8), -BD / 2 + 0.8, BH + 0.2), 0.8, 0.7)
    crystal_cluster(P(BC, "Crystal"), (s * (BW / 2 - 0.8), -BD / 2 + 0.8, BH + 0.6), scale=1.1, n=3)
for k in range(9):  # scalloped awning
    x = -BW / 2 + 1.0 + k * (BW - 2.0) / 8
    ell(P(BC, "Pink"), (x, -BD / 2 - 0.6, BH - 0.2), (1.1, 0.8, 0.55), useg=12, vseg=8)
flowers(P(BC, "Leaf"), P(BC, "Flower"), P(BC, "Blush"), (0, -BD / 2 - 0.4, 0.6), BW / 2 - 0.5, 0.3, n=14, seed=0.2)
A.pivot(BC, (0, 0, 0))

# ============================================================== Island: a floating island with a waterfall
IS = "Island"
lathe(P(IS, "Rock"), [(0.5, -16), (4, -12), (9, -6), (12.5, -2.0), (13.0, 0.0), (0.5, 0.0)], segs=28, wave=lambda a, z: 0.9 * sin(4 * a + z * 0.4) + 0.6 * sin(9 * a))
lathe(P(IS, "Grass"), [(0.5, 0.0), (13.2, 0.0), (13.4, 0.5), (12.6, 0.9), (0.5, 0.9)], segs=28, wave=lambda a, z: 0.5 * sin(6 * a))
for k, (x, y) in enumerate(((-5, 3), (4, 5), (6, -4), (-7, -3), (0, -7))):  # pink blossom trees
    lathe(P(IS, "Bark"), [(0.45, 0.8), (0.35, 3.5), (0.2, 4.5)], segs=8, cx=x, cy=y)
    for j in range(3):
        ell(P(IS, "Blossom"), (x + 0.8 * cos(j * 2.1), y + 0.8 * sin(j * 2.1), 4.6 + 0.4 * j), (1.8, 1.8, 1.4), useg=12, vseg=8)
# a tiny castle with pink roofs
for (x, y, h) in ((1.5, 1.0, 9.0), (-1.5, 1.8, 6.5), (3.2, 2.8, 5.5)):
    lathe(P(IS, "Marble"), [(1.0, 0.8), (1.0, h), (1.2, h + 0.2)], segs=12, cx=x, cy=y)
    lathe(P(IS, "Pink"), [(1.4, h + 0.2), (0.02, h + 3.2)], segs=12, cx=x, cy=y)
# the waterfall pouring off the edge (front)
bm = P(IS, "Water")
for k in range(3):
    x = -2.0 + k * 1.6
    tube(bm, [(x, -12.6, 0.6), (x, -13.6, 0.2), (x, -14.0, -6), (x, -14.2, -16), (x, -14.3, -24)], 0.55, segs=8, flat=0.35, radfn=lambda t: 1 - 0.5 * t)
A.pivot(IS, (0, 0, 0))

# ============================================================== Stairs trim: a gold-capped step edge (for the entrance)
SE = "StepTrim"
box(P(SE, "Gold"), (0, 0, 0.06), (8.0, 0.3, 0.12), bevel=0.02)
A.pivot(SE, (0, 0, 0))

# ============================================================== build + export
A.build(flat_suffixes=("_Crystal",))
A.export(os.path.join(ART, "ArenaKit.glb"))

PAL = {
    "Marble": (250, 240, 236), "Cream": (255, 246, 232), "Pink": (238, 118, 168), "Rose": (214, 82, 136), "Gold": (240, 190, 70),
    "Glow": (255, 216, 120), "Crystal": (255, 120, 200), "Glass": (255, 170, 220), "Rock": (170, 120, 160), "Grass": (150, 210, 130),
    "Leaf": (110, 180, 110), "Flower": (255, 140, 190), "Blush": (255, 200, 225), "Blossom": (255, 175, 210), "Bark": (150, 100, 90),
    "Water": (170, 225, 255), "Shadow": (150, 90, 130),
}
A.paint(PAL, emissive=("Glow", "Crystal", "Water"))

# ---------------------------------------------------------------- assembled preview (same LAYOUT idea as ArenaService)
def place(kind, pos, yaw_deg=0.0, scale=1.0):
    M = Matrix.Translation(pos) @ Matrix.Rotation(math.radians(yaw_deg), 4, "Z") @ Matrix.Scale(scale, 4)
    out = []
    for name, ob in A.objs.items():
        if name.startswith(kind + "_") and not name.startswith("Pivot_"):
            c = ob.copy()
            c.matrix_world = M @ ob.matrix_world
            bpy.context.scene.collection.objects.link(c)
            out.append(c)
    return out


shown = []
shown += place("Floor", (0, 0, 0))
shown += place("Terrace", (0, 0, 0))
shown += place("Underside", (0, 0, 0))
# balustrade ring with lanterns, leaving the entrance (-Y) and the gate (+Y) open
RR = R_FLOOR + 1.2
for k in range(28):
    a = 2 * pi * (k + 0.5) / 28 - pi / 2  # angle from the +X axis; -pi/2 = front
    rel = (a + pi / 2 + pi) % (2 * pi) - pi
    if abs(rel) < 0.2 or abs(abs(rel) - pi) < 0.32:
        continue
    pos = (RR * cos(a), RR * sin(a), 0)
    shown += place("Rail", pos, math.degrees(a) + 90)
    if k % 2 == 0:
        shown += place("Planter", (RR * cos(a), RR * sin(a), 3.0), math.degrees(a) + 90, 0.9)
    b = 2 * pi * (k + 1) / 28 - pi / 2
    shown += place("Lantern", (RR * cos(b), RR * sin(b), 0), math.degrees(b) + 90)
for (x, y) in ((-9, -40), (9, -40), (-30, 24), (30, 24)):
    shown += place("Pillar", (x, y, 0), 0, 1.0)
shown += place("Gate", (0, 41, 0), 0)  # built facing -Y = toward the floor
shown += place("Halo", (0, 39.5, 25.0), 0, 1.0)
for s in (1, -1):
    shown += place("Balcony", (s * 42, 4, 0), -90 * s)
    shown += place("Banner", (s * 38.4, 4, 13.5), -90 * s)
    shown += place("Banner", (s * 11.6, 38.4, 16.5), 0)
    shown += place("Podium", (s * 12, 0, 0))
    shown += place("Island", (s * 95, 110, 30), 200 * s, 1.0)
shown += place("Island", (-30, 150, 55), 160, 0.8)
shown += place("Carpet", (0, -38, 0))
for o in A.objs.values():
    o.hide_render = True
render_rig(10)  # render settings + world
scene = bpy.context.scene
for o in list(scene.objects):
    if o.type == "LIGHT":
        bpy.data.objects.remove(o)
sun_d = bpy.data.lights.new("Sun", "SUN")
sun_d.energy = 4.0
sun_d.angle = math.radians(8)
sun = bpy.data.objects.new("Sun", sun_d)
scene.collection.objects.link(sun)
sun.rotation_euler = Vector((0.5, -0.7, 1.0)).to_track_quat("Z", "Y").to_euler()
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (1.0, 0.86, 0.93, 1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
scene.render.film_transparent = False
cam = scene.camera
cam.data.clip_end = 5000


def shoot2(direction, target, scale, path, res):
    for o in scene.objects:
        if o.type == "MESH":
            o.hide_render = o not in shown
    d = Vector(direction).normalized()
    cam.location = Vector(target) + d * 600
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = scale
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)


shoot2((0.0, -1, 0.55), (0, 8, 4), 125, os.path.join(PREVIEW, "arena_overview.png"), (1200, 900))
shoot2((0.0, -1, 0.2), (0, 6, 9), 88, os.path.join(PREVIEW, "arena_entrance.png"), (1200, 900))
shoot2((0.6, -0.5, 0.35), (0, 22, 12), 52, os.path.join(PREVIEW, "arena_gate.png"), (1000, 800))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "ArenaKit.blend"))
print("ALL_DONE")
