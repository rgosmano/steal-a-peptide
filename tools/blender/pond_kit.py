# The Pinktide Fishing Pond, from the user's environment concept: a round crystal-clear pond on a
# floating grassy island; a rocky ledge behind it with two waterfalls; a ruined stone arch with an
# anchor and vines on the hill above; a big cherry tree with hanging brass lanterns and ribbons; a stone
# lantern; carved fish stepping stones; a wooden dock with a canopy umbrella and fish banner, rod rest,
# fish bucket, tackle box, cushion and a pink rug; lily pads with lotus flowers; pink crystal clusters;
# reeds, cattails, flowers and rocks; yellow and pink trees around; a flower gate at the entrance.
#
# Run headless:  blender -b --factory-startup -P tools/blender/pond_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/PondKit.glb, art/fx/fx_pond*.png and art/PondKit.blend.
#
# Pond-local coordinates: the pond's centre is the origin, the ground's top is z = 0, the entrance is at
# -Y (the arrival side), the waterfalls at +Y. 1 unit = 1 stud.
# Naming: <Group>_<Colour>. Groups the game treats specially: Lily_* bobs on the water; Glow parts get
# lights. Pivots: Pivot_Origin (pond centre, ground level), Pivot_Arrive, Pivot_Exit, Pivot_Fall1Top /
# Fall1Bot / Fall2Top / Fall2Bot (waterfall sheets), Pivot_Dock (end of the dock, the best spot).
# Water itself is made by the game (a glassy part at WATER_Z, radius POND_R).
import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Matrix
from math import sin, cos, pi

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kitlib import *  # noqa: F401,F403

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = argv[0] if argv else os.getcwd()
PREVIEW = argv[1] if len(argv) > 1 else os.path.join(ROOT, "art")
ART = os.path.join(ROOT, "art")
os.makedirs(PREVIEW, exist_ok=True)
os.makedirs(os.path.join(ART, "fx"), exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(11)

P = Kit("PondKit")
POND_R = 21.0
WATER_Z = -0.7
ISLAND_R = 54.0


def disc(bm, center, normal, r, thick, n=24, notch=0.0):
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    a0 = notch
    angs = [a0 + (2 * pi - 2 * notch) * i / n for i in range(n + 1)] if notch > 0 else [2 * pi * i / n for i in range(n)]
    top = [bm.verts.new(c + (ax * cos(a) + ay * sin(a)) * r + az * thick / 2) for a in angs]
    bot = [bm.verts.new(c + (ax * cos(a) + ay * sin(a)) * r - az * thick / 2) for a in angs]
    if notch > 0:
        ct = bm.verts.new(c + az * thick / 2)
        cb = bm.verts.new(c - az * thick / 2)
        for i in range(len(angs) - 1):
            bm.faces.new((ct, top[i], top[i + 1]))
            bm.faces.new((cb, bot[i + 1], bot[i]))
            bm.faces.new((bot[i], bot[i + 1], top[i + 1], top[i]))
        bm.faces.new((ct, cb, bot[0], top[0]))
        bm.faces.new((ct, top[-1], bot[-1], cb))
    else:
        bm.faces.new(top)
        bm.faces.new(list(reversed(bot)))
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((bot[i], bot[j], top[j], top[i]))


def ring(bm, center, normal, r, rad, n=24, segs=6):
    ax, ay, _ = frame_from(normal)
    c = Vector(center)
    tube(bm, [c + (ax * cos(2 * pi * i / n) + ay * sin(2 * pi * i / n)) * r for i in range(n)], rad, segs=segs, closed=True)


def rock(bm, center, size, squash=0.7, seed=0, bm_moss=None):
    """A lumpy rounded rock (with an optional mossy cap)."""
    rnd = random.Random(seed)
    c = Vector(center)
    def post(co):
        d = co - c
        k = 1 + 0.12 * sin(d.x * 3.1 + seed) * cos(d.y * 2.7 + seed) + 0.08 * sin(d.z * 4.0)
        return c + d * k
    ell(bm, c, (size * rnd.uniform(0.85, 1.15), size * rnd.uniform(0.8, 1.1), size * squash), useg=12, vseg=8, post=post)
    if bm_moss is not None:
        ell(bm_moss, c + Vector((0, 0, size * squash * 0.55)), (size * 0.75, size * 0.7, size * squash * 0.5), useg=10, vseg=6,
            post=lambda co: (co.x, co.y, max(co.z, c.z + size * squash * 0.55)))


def bush(bm_leaf, bm_flower, center, size, nflowers=5, flower_scale=0.22):
    c = Vector(center)
    for k in range(3):
        ell(bm_leaf, c + Vector((cos(k * 2.1) * size * 0.3, sin(k * 2.1) * size * 0.3, size * 0.3)), (size * 0.55, size * 0.5, size * 0.42), useg=10, vseg=6)
    for k in range(nflowers):
        a = 2 * pi * k / nflowers + 0.4
        p = c + Vector((cos(a) * size * 0.45, sin(a) * size * 0.45, size * (0.55 + 0.15 * (k % 2))))
        for j in range(5):
            b = 2 * pi * j / 5
            ell(bm_flower, p + Vector((cos(b), sin(b), 0)) * size * flower_scale * 0.6, (size * flower_scale * 0.55, size * flower_scale * 0.4, size * flower_scale * 0.18), useg=6, vseg=4)


def crystals(bm, center, size, n=5, seed=0):
    rnd = random.Random(seed)
    c = Vector(center)
    for k in range(n):
        tilt = rnd.uniform(-0.45, 0.45)
        turn = rnd.uniform(0, 2 * pi)
        d = Vector((sin(tilt) * cos(turn), sin(tilt) * sin(turn), cos(tilt)))
        h = size * (1.0 if k == 0 else rnd.uniform(0.45, 0.8))
        gem(bm, c + d * h * 0.45 + Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), 0)) * size * 0.4, h * 0.22, h * 0.45, axis=tuple(d))


# ============================================================== GROUND
wav = lambda a, z: 0.6 * sin(5 * a) + 0.4 * sin(11 * a + 1.3)
lathe(P("Ground_Grass"), [(POND_R - 0.2, -0.75), (POND_R + 1.4, -0.05), (POND_R + 4, 0.0), (ISLAND_R - 3, 0.0), (ISLAND_R, -0.7)], segs=72, cap=False, wave=wav)
lathe(P("Ground_Sand"), [(POND_R - 0.1, -0.74), (POND_R - 2.0, -2.4), (POND_R - 9, -3.3), (0.5, -3.5)], segs=64, cap=False, wave=lambda a, z: 0.3 * sin(5 * a))
lathe(P("Ground_Rock"), [(ISLAND_R, -0.7), (ISLAND_R - 4, -5), (ISLAND_R - 18, -14), (ISLAND_R - 40, -22), (8, -28), (0.5, -30)], segs=48, cap=False,
      wave=lambda a, z: 1.6 * sin(4 * a + z * 0.2) + 0.8 * sin(9 * a))
for k in range(36):  # pebbles on the pond floor
    a, r = random.uniform(0, 2 * pi), random.uniform(3, POND_R - 3)
    ell(P("Ground_Pebble"), (r * cos(a), r * sin(a), -3.2 - 0.004 * r * r), (random.uniform(0.3, 0.7), random.uniform(0.3, 0.6), 0.2), useg=8, vseg=5)
# the hill behind the waterfalls (the ledge the falls pour from)
ell(P("Ground_Grass"), (0, 38, -2), (38, 15.5, 11), useg=40, vseg=16, post=lambda co: (co.x, co.y, max(co.z, -0.4)))
ell(P("Ground_Rock"), (0, 38, -2.5), (38.3, 15.8, 4), useg=40, vseg=8, post=lambda co: (co.x, co.y, min(co.z, -0.4)))

# ============================================================== POND RIM STONES
DOCK_A = (-pi / 2 + 0.55, -pi / 2 + 0.95)  # the arc the dock crosses (front right) stays open
for k in range(44):
    a = 2 * pi * k / 44
    if DOCK_A[0] < (a + pi) % (2 * pi) - pi < DOCK_A[1]:
        continue
    if pi * 0.38 < a < pi * 0.62:  # the waterfall ledge has its own rocks
        continue
    r = POND_R + 0.6 + random.uniform(-0.3, 0.4)
    rock(P("Rim_Stone"), (r * cos(a), r * sin(a), -0.25), random.uniform(1.0, 1.5), squash=0.55, seed=k, bm_moss=P("Rim_Moss") if k % 3 == 0 else None)

# ============================================================== WATERFALL LEDGE + FALLS
FALLS = [(-5.5, 4.2, 7.5), (8.5, 2.6, 5.0)]  # (x, width, height) — the big fall and the small one
for k in range(26):
    x = -18 + 36 * k / 25 + random.uniform(-1, 1)
    near = min(abs(x - f[0]) - f[1] / 2 - 0.8 for f in FALLS)
    if near < 0:
        continue
    h = 5.5 + 3 * sin(k * 1.7) + random.uniform(0, 2)
    for j in range(3):
        rock(P("Rocks_Stone"), (x + random.uniform(-0.8, 0.8), POND_R + 1.5 + random.uniform(0, 4), h * j / 3 + 0.6), random.uniform(1.6, 2.6), squash=0.75, seed=100 + k * 3 + j,
             bm_moss=P("Rocks_Moss") if (j == 2 or k % 4 == 0) else None)
for i, (x, w, h) in enumerate(FALLS):
    # the lip stones either side of each fall and a shelf it pours over
    box(P("Rocks_Stone"), (x, POND_R + 2.6, h - 0.4), (w + 1.2, 3.2, 0.8), bevel=0.3)
    for s in (1, -1):
        rock(P("Rocks_Stone"), (x + s * (w / 2 + 0.9), POND_R + 1.8, h - 0.6), 1.6, squash=0.9, seed=200 + i * 2 + (s > 0), bm_moss=P("Rocks_Moss"))
    # foam blobs where it lands
    for k in range(9):
        ell(P("Falls_Foam"), (x + random.uniform(-w / 2, w / 2), POND_R - 0.5 + random.uniform(-0.8, 0.6), WATER_Z + 0.05), (random.uniform(0.4, 0.8), random.uniform(0.4, 0.7), 0.18), useg=8, vseg=5)
    P.pivot(f"Fall{i + 1}Top", (x, POND_R + 1.2, h))
    P.pivot(f"Fall{i + 1}Bot", (x, POND_R - 0.4, WATER_Z))

# ============================================================== RUINED ARCH ON THE HILL
AX, AY, AZ = 2.0, 40.0, 8.2
for s, hgt in ((-1, 9.5), (1, 7.0)):  # two pillars, the right one broken shorter
    px = AX + s * 4.2
    for j in range(int(hgt / 1.2)):
        box(P("Arch_Stone"), (px + random.uniform(-0.05, 0.05), AY, AZ + 0.6 + 1.2 * j), (1.7, 1.7, 1.15), bevel=0.12)
    box(P("Arch_Stone"), (px, AY, AZ + 0.15), (2.3, 2.3, 0.4), bevel=0.1)
for k in range(11):  # voussoirs of the arch (the right side crumbles away)
    a = pi * k / 10
    if a < 0.5:
        continue
    p = Vector((AX + 4.2 * cos(a), AY, AZ + 9.5 + 3.0 * sin(a) * 1.0))
    if k > 1:
        box(P("Arch_Stone"), tuple(p), (1.4, 1.6, 1.0), bevel=0.12)
# the gold anchor hanging from the keystone, vines with flowers over the stones
anc = Vector((AX, AY - 0.9, AZ + 11.6))
tube(P("Arch_Gold"), [anc + Vector((0, 0, 1.0)), anc], 0.06, segs=6)
ring(P("Arch_Gold"), anc + Vector((0, 0, -0.15)), (0, -1, 0), 0.25, 0.07, n=14)
tube(P("Arch_Gold"), [anc + Vector((0, 0, -0.4)), anc + Vector((0, 0, -2.2))], 0.11, segs=8)
tube(P("Arch_Gold"), [anc + Vector((-0.7, 0, -0.75)), anc + Vector((0.7, 0, -0.75))], 0.09, segs=8)
arm = [anc + Vector((0, 0, -1.6)) + Vector((0.95 * sin(a), 0, -0.95 * cos(a))) for a in [pi * (i / 14 - 0.5) for i in range(15)]]
tube(P("Arch_Gold"), arm, 0.1, segs=8)
for p in (arm[0], arm[-1]):
    gem(P("Arch_Gold"), p + Vector((0, 0, 0.12)), 0.18, 0.24)
for s in (-1, 1):
    vine = [Vector((AX + s * 4.2 + 0.9 * sin(t * 9), AY - 0.95, AZ + 0.6 + 11 * t)) for t in [i / 30 for i in range(31)]]
    tube(P("Arch_Vine"), vine, 0.08, segs=5)
    for i in range(0, 31, 3):
        ell(P("Arch_Leaf"), vine[i] + Vector((0.2, -0.1, 0)), (0.35, 0.12, 0.2), useg=8, vseg=5)
        if i % 6 == 0:
            ell(P("Arch_Flower" if i % 12 else "Arch_Yellow"), vine[i] + Vector((-0.2, -0.15, 0.15)), (0.25, 0.12, 0.25), useg=8, vseg=5)

# ============================================================== CHERRY TREE (left)
TX, TY = -30.0, 2.0
trunk = [Vector((TX + 2.5 * sin(t * 2.2) * t, TY + 1.5 * t, 13 * t)) for t in [i / 20 for i in range(21)]]
tube(P("Tree_Bark"), trunk, 1.3, segs=12, radfn=lambda u: 1.0 - 0.55 * u)
lathe(P("Tree_Bark"), [(2.4, -0.5), (1.6, 0.6), (1.3, 1.4)], segs=12, cx=TX, cy=TY, wave=lambda a, z: 0.4 * sin(5 * a))  # root flare
BR = []
for k, (dx, dy, dz, ln) in enumerate(((1.0, -0.2, 0.25, 15), (-0.8, 0.3, 0.45, 10), (0.4, 0.9, 0.5, 9), (0.7, -0.8, 0.35, 11), (-0.3, -0.6, 0.7, 7))):
    base = trunk[14 + (k % 4)]
    d = Vector((dx, dy, dz)).normalized()
    pts = [base + d * ln * t + Vector((0, 0, -1.6 * t * t * (1 if k == 0 else 0.5))) for t in [i / 10 for i in range(11)]]
    tube(P("Tree_Bark"), pts, 0.55, segs=8, radfn=lambda u: 1.0 - 0.7 * u)
    BR.append(pts)
blossom_spots = [trunk[-1] + Vector((0, 0, 1))]
for pts in BR:
    blossom_spots += pts[4::2]
for k, c in enumerate(blossom_spots):
    for j in range(6):
        off = Vector((random.uniform(-2.6, 2.6), random.uniform(-2.6, 2.6), random.uniform(-0.8, 1.8)))
        ell(P("Tree_Blossom" if (k + j) % 3 else "Tree_Light"), c + off, (random.uniform(1.6, 2.5), random.uniform(1.6, 2.4), random.uniform(1.1, 1.7)), useg=12, vseg=7)
# brass lanterns hanging from the long branch, pink and yellow ribbons
for i, t in enumerate((0.55, 0.85)):
    hp = BR[0][int(t * 10)]
    top = hp - Vector((0, 0, 0.4))
    tube(P("Tree_Gold"), [hp, top - Vector((0, 0, 1.6))], 0.04, segs=5)
    lc = top - Vector((0, 0, 2.6))
    ell(P("Tree_Glow"), lc, (0.65, 0.65, 0.8), useg=16, vseg=10)
    for k in range(6):
        a = pi / 3 * k
        tube(P("Tree_Gold"), [lc + Vector((0.66 * cos(a), 0.66 * sin(a), 0.5)), lc + Vector((0.7 * cos(a), 0.7 * sin(a), 0)), lc + Vector((0.66 * cos(a), 0.66 * sin(a), -0.5))], 0.04, segs=4)
    lathe(P("Tree_Gold"), [(0.02, lc.z + 1.15), (0.5, lc.z + 0.8), (0.55, lc.z + 0.7)], segs=12, cx=lc.x, cy=lc.y)
    lathe(P("Tree_Gold"), [(0.5, lc.z - 0.8), (0.3, lc.z - 0.95), (0.02, lc.z - 1.0)], segs=12, cx=lc.x, cy=lc.y)
    tube(P("Tree_Ribbon"), [lc - Vector((0, 0, 1.0)), lc - Vector((0, 0, 2.2)) + Vector((0.2, 0, 0))], 0.12, segs=6, flat=0.25)
for k in range(4):
    p = trunk[9 + k]
    pts = [p + Vector((0.9, -0.6, 0)) + Vector((0.25 * sin(t * 6), -0.3 * t, -3.2 * t)) for t in [i / 10 for i in range(11)]]
    tube(P("Tree_Ribbon" if k % 2 else "Tree_Yellow"), pts, 0.22, segs=6, flat=0.2, radfn=lambda u: 1 - 0.3 * u)

# ============================================================== BACKGROUND TREES (yellow + pink)
for k, (x, y, s, col) in enumerate(((22, 40, 1.0, "Yellow"), (34, 22, 0.8, "Pink"), (-20, 45, 0.9, "Yellow"), (42, -2, 0.85, "Yellow"),
                                    (-42, 22, 0.75, "Pink"), (-36, -30, 0.7, "Yellow"), (34, -32, 0.7, "Pink"), (12, 47, 0.9, "Pink"))):
    zb = 6.0 if y > 30 else 0.0
    tube(P("Trees_Bark"), [Vector((x, y, zb - 0.5)), Vector((x + 0.5, y, zb + 6 * s))], 0.7 * s, segs=8, radfn=lambda u: 1 - 0.4 * u)
    for j in range(7):
        a = 2 * pi * j / 7
        ell(P("Trees_" + col), (x + 2.2 * s * cos(a), y + 2.2 * s * sin(a), zb + (7 + random.uniform(-0.6, 1.4)) * s), (2.6 * s, 2.4 * s, 2.0 * s), useg=10, vseg=6)
    ell(P("Trees_" + col), (x, y, zb + 9 * s), (2.8 * s, 2.6 * s, 2.2 * s), useg=10, vseg=6)

# ============================================================== STONE LANTERN (left front)
SL = Vector((-17.0, -15.0, 0.0))
for (r, z0, z1) in ((1.0, 0.0, 0.4), (0.4, 0.4, 2.2), (0.9, 2.2, 2.5)):
    lathe(P("Lantern_Stone"), [(0.02, z0), (r, z0), (r, z1), (0.02, z1)], segs=8, cx=SL.x, cy=SL.y)
box(P("Lantern_Glow"), SL + Vector((0, 0, 3.15)), (1.1, 1.1, 1.2), bevel=0.05)
for (dx, dy) in ((-0.55, -0.55), (0.55, -0.55), (-0.55, 0.55), (0.55, 0.55)):
    box(P("Lantern_Stone"), SL + Vector((dx, dy, 3.15)), (0.18, 0.18, 1.25), bevel=0.03)
roof = [(1.7, 3.8), (1.3, 4.1), (0.5, 4.5), (0.02, 4.6)]
lathe(P("Lantern_Stone"), [(0.02, 3.75)] + roof, segs=4, cx=SL.x, cy=SL.y)
for k in range(4):  # upturned corners
    a = pi / 4 + pi / 2 * k
    p = SL + Vector((1.7 * cos(a) * 0.71, 1.7 * sin(a) * 0.71, 3.8))
    tube(P("Lantern_Stone"), [p, p + Vector((0.3 * cos(a), 0.3 * sin(a), 0.35))], 0.12, segs=6, radfn=lambda u: 1 - 0.6 * u)
lathe(P("Lantern_Gold"), [(0.2, 4.55), (0.25, 4.8), (0.1, 5.1), (0.02, 5.3)], segs=10, cx=SL.x, cy=SL.y)
for s in (1, -1):  # fish emblem in the light window + pink tassels
    ell(P("Lantern_Gold"), SL + Vector((0, -0.57, 3.15)), (0.3, 0.03, 0.12), useg=10, vseg=6)
    tp = SL + Vector((s * 0.9, -0.9, 3.75))
    tube(P("Lantern_Pink"), [tp, tp - Vector((0, 0, 1.1))], 0.07, segs=6, radfn=lambda u: 0.5 + 1.0 * u)

# ============================================================== STEPPING STONES WITH FISH CARVINGS
path = [Vector((2 - 10 * t + 3 * sin(t * 3), -44 + 21 * t, 0)) for t in [i / 6 for i in range(7)]]
for k, p in enumerate(path):
    a = random.uniform(0, pi)
    lathe(P("Path_Stone"), [(0.02, 0.0), (2.1, 0.0), (2.2, 0.22), (2.0, 0.34), (0.02, 0.36)], segs=16, cx=p.x, cy=p.y,
          wave=lambda aa, z, k=k: 0.15 * sin(3 * aa + k))
    d = Vector((cos(a), sin(a), 0))
    q = Vector((p.x, p.y, 0.37))
    ell(P("Path_Carve"), q, (0.95, 0.35, 0.02), axes=(d, Vector((-d.y, d.x, 0)), Vector((0, 0, 1))), useg=12, vseg=4)
    tb = P("Path_Carve")
    t0 = tb.verts.new(q + d * 0.85 + Vector((0, 0, 0.005)))
    t1 = tb.verts.new(q + d * 1.4 + Vector((-d.y, d.x, 0)) * 0.4 + Vector((0, 0, 0.005)))
    t2 = tb.verts.new(q + d * 1.4 - Vector((-d.y, d.x, 0)) * 0.4 + Vector((0, 0, 0.005)))
    tb.faces.new((t0, t1, t2))

# ============================================================== THE DOCK (front right, into the pond)
DX0, DX1 = 9.0, 15.0
DY0, DY1 = -27.0, -11.0  # shore end .. pond end
DZ = 0.55
for i in range(int((DY1 - DY0) / 0.8)):
    y = DY0 + 0.4 + 0.8 * i
    box(P("Dock_Plank" if i % 3 else "Dock_Wood"), ((DX0 + DX1) / 2 + random.uniform(-0.05, 0.05), y, DZ - 0.1), (DX1 - DX0, 0.74, 0.2), bevel=0.03)
for x in (DX0 + 0.3, DX1 - 0.3):
    box(P("Dock_Dark"), (x, (DY0 + DY1) / 2, DZ - 0.35), (0.35, DY1 - DY0, 0.35), bevel=0.04)
for x in (DX0, DX1):
    for y in (DY0 + 4, DY0 + 10, DY1):
        lathe(P("Dock_Wood"), [(0.32, -3.3), (0.32, DZ + 1.0), (0.36, DZ + 1.08), (0.25, DZ + 1.2)], segs=10, cx=x, cy=y)
        for k in range(3):
            lathe(P("Dock_Rope"), [(0.335, DZ + 0.4 + 0.1 * k), (0.35, DZ + 0.45 + 0.1 * k), (0.335, DZ + 0.5 + 0.1 * k)], segs=10, cx=x, cy=y)
        tube(P("Dock_Pink"), [Vector((x, y - 0.36, DZ + 0.62)), Vector((x, y - 0.4, DZ - 0.3))], 0.06, segs=6, radfn=lambda u: 0.5 + 1.2 * u)
# rod rest: two gold U-forks on a crossbar at the pond end
for x in (DX0 + 1.5, DX0 + 3.5):
    tube(P("Dock_Wood"), [Vector((x, DY1 - 0.6, DZ)), Vector((x, DY1 - 0.6, DZ + 0.9))], 0.08, segs=6)
    arc = [Vector((x + 0.3 * cos(a), DY1 - 0.6, DZ + 1.2 + 0.3 * sin(a))) for a in [pi + pi * i / 10 for i in range(11)]]
    tube(P("Dock_Gold"), arc, 0.06, segs=6)
tube(P("Dock_Wood"), [Vector((DX0 + 1.2, DY1 - 0.6, DZ + 0.5)), Vector((DX0 + 3.8, DY1 - 0.6, DZ + 0.5))], 0.07, segs=6)
# fish bucket (pink, fish emblem) and the open tackle box with lures
bk = Vector((DX1 - 1.2, DY1 - 2.6, DZ))
lathe(P("Dock_Pink"), [(0.02, bk.z), (0.5, bk.z), (0.58, bk.z + 0.8), (0.62, bk.z + 0.86), (0.55, bk.z + 0.8), (0.02, bk.z + 0.7)], segs=24, cx=bk.x, cy=bk.y)
lathe(P("Dock_Gold"), [(0.6, bk.z + 0.82), (0.64, bk.z + 0.86), (0.6, bk.z + 0.9)], segs=24, cx=bk.x, cy=bk.y)
disc(P("Dock_Water"), bk + Vector((0, 0, 0.72)), (0, 0, 1), 0.54, 0.02, n=24)
ell(P("Dock_White"), bk + Vector((0, -0.56, 0.42)), (0.28, 0.04, 0.11), useg=10, vseg=6)
tb = Vector((DX1 - 1.4, DY1 - 5.0, DZ))
box(P("Dock_Brown"), tb + Vector((0, 0, 0.32)), (1.3, 0.8, 0.64), bevel=0.05)
box(P("Dock_Brown"), tb + Vector((0, 0.55, 0.95)), (1.3, 0.12, 0.8), bevel=0.04)  # open lid
box(P("Dock_Gold"), tb + Vector((0, -0.41, 0.4)), (0.18, 0.04, 0.14), bevel=0.01)
for k, col in enumerate(("Dock_Pink", "Dock_Yellow", "Dock_Sky", "Dock_Pink")):
    ell(P(col), tb + Vector((-0.45 + 0.3 * k, 0, 0.66)), (0.1, 0.28, 0.08), useg=10, vseg=6)
# a yellow cushion and the pink patterned rug draped over the edge
ell(P("Dock_Yellow"), (DX0 + 2.0, DY1 - 3.0, DZ + 0.22), (0.8, 0.8, 0.22), useg=16, vseg=8, post=lambda co: (co.x, co.y, max(co.z, DZ)))
for k in range(8):
    box(P("Dock_Rug" if k % 2 else "Dock_Pink"), (DX0 - 0.15 + 0.0, DY1 - 9.0 + 0.6 * k, DZ + 0.02), (0.02, 0.6, 0.02), bevel=0.0)
rug = P("Dock_Rug")
r0 = [rug.verts.new(Vector((DX0 + 1.2, DY1 - 9.2 + 0.6 * k, DZ + 0.02))) for k in range(9)]
r1 = [rug.verts.new(Vector((DX0 - 0.1, DY1 - 9.2 + 0.6 * k, DZ + 0.02))) for k in range(9)]
r2 = [rug.verts.new(Vector((DX0 - 0.25, DY1 - 9.2 + 0.6 * k, DZ - 1.1 - 0.15 * sin(k)))) for k in range(9)]
b1 = [rug.verts.new(v.co + Vector((0.04, 0, -0.02))) for v in r1]  # an offset back layer (MeshParts are one-sided)
b2 = [rug.verts.new(v.co + Vector((0.04, 0, 0))) for v in r2]
for k in range(8):
    rug.faces.new((r0[k], r0[k + 1], r1[k + 1], r1[k]))
    rug.faces.new((r1[k], r1[k + 1], r2[k + 1], r2[k]))
    rug.faces.new((b2[k], b2[k + 1], b1[k + 1], b1[k]))
# the canopy umbrella with a scalloped pink & yellow shade, and the fish banner pole
UP = Vector((DX1 - 0.6, DY1 - 7.0, DZ))
tube(P("Dock_Wood"), [UP, UP + Vector((0, 0, 7.2))], 0.12, segs=8)
for k in range(12):
    a0, a1 = 2 * pi * k / 12, 2 * pi * (k + 1) / 12
    bm = P("Dock_Pink" if k % 2 else "Dock_Yellow")
    apex = bm.verts.new(UP + Vector((0, 0, 7.4)))
    e0 = bm.verts.new(UP + Vector((3.4 * cos(a0), 3.4 * sin(a0), 6.2)))
    e1 = bm.verts.new(UP + Vector((3.4 * cos(a1), 3.4 * sin(a1), 6.2)))
    bm.faces.new((apex, e0, e1))
    apex_b = bm.verts.new(UP + Vector((0, 0, 7.34)))  # underside layer
    e0b = bm.verts.new(UP + Vector((3.38 * cos(a0), 3.38 * sin(a0), 6.15)))
    e1b = bm.verts.new(UP + Vector((3.38 * cos(a1), 3.38 * sin(a1), 6.15)))
    bm.faces.new((apex_b, e1b, e0b))
    am = (a0 + a1) / 2
    ell(P("Dock_Yellow" if k % 2 else "Dock_Pink"), UP + Vector((3.2 * cos(am), 3.2 * sin(am), 6.0)), (0.9, 0.08, 0.35), axes=(Vector((-sin(am), cos(am), 0)), Vector((cos(am), sin(am), 0)), Vector((0, 0, 1))), useg=10, vseg=6,
        post=lambda co, c=UP.z + 6.2: (co.x, co.y, min(co.z, c)))
lathe(P("Dock_Gold"), [(0.2, UP.z + 7.35), (0.15, UP.z + 7.6), (0.02, UP.z + 7.9)], segs=10, cx=UP.x, cy=UP.y)
BP = Vector((DX1 + 0.2, DY0 + 2.5, DZ))
tube(P("Dock_Wood"), [BP, BP + Vector((0, 0, 8.0))], 0.13, segs=8)
tube(P("Dock_Wood"), [BP + Vector((-1.6, 0, 7.6)), BP + Vector((0.2, 0, 7.6))], 0.08, segs=6)
lathe(P("Dock_Gold"), [(0.18, BP.z + 8.0), (0.1, BP.z + 8.3), (0.02, BP.z + 8.5)], segs=10, cx=BP.x, cy=BP.y)
ban = P("Dock_Pink")
for dy, flip in ((-0.03, False), (0.03, True)):  # front and back layers of the banner
    bw = [ban.verts.new(BP + Vector((-1.5 + 1.3 * (k % 2), dy, 7.5 - 2.4 * (k // 2)))) for k in range(4)]
    tipv = ban.verts.new(BP + Vector((-0.85, dy, 4.5)))
    quad, tri_ = (bw[0], bw[1], bw[3], bw[2]), (bw[2], bw[3], tipv)
    ban.faces.new(tuple(reversed(quad)) if flip else quad)
    ban.faces.new(tuple(reversed(tri_)) if flip else tri_)
ell(P("Dock_White"), BP + Vector((-0.85, -0.06, 6.3)), (0.45, 0.03, 0.18), useg=10, vseg=6)
# a hexagonal brass lantern on the pond-end post
hl = Vector((DX1, DY1, DZ + 1.25))
lathe(P("Dock_Gold"), [(0.02, hl.z), (0.32, hl.z), (0.32, hl.z + 0.06), (0.02, hl.z + 0.07)], segs=6, cx=hl.x, cy=hl.y)
lathe(P("Dock_Glow"), [(0.02, hl.z + 0.07), (0.27, hl.z + 0.1), (0.27, hl.z + 0.75), (0.02, hl.z + 0.8)], segs=6, cx=hl.x, cy=hl.y)
for k in range(6):
    a = pi / 3 * k
    tube(P("Dock_Gold"), [hl + Vector((0.3 * cos(a), 0.3 * sin(a), 0.06)), hl + Vector((0.3 * cos(a), 0.3 * sin(a), 0.82))], 0.025, segs=4)
lathe(P("Dock_Gold"), [(0.36, hl.z + 0.82), (0.02, hl.z + 1.2)], segs=6, cx=hl.x, cy=hl.y)
P.pivot("Dock", ((DX0 + DX1) / 2, DY1 - 0.8, DZ))

# ============================================================== LILY PADS + LOTUS (bob on the water)
for k in range(16):
    a, r = random.uniform(0, 2 * pi), random.uniform(5, POND_R - 3)
    c = Vector((r * cos(a), r * sin(a), WATER_Z + 0.12))
    if DX0 - 2 < c.x < DX1 + 2 and c.y < DY1 + 2:
        continue
    disc(P("Lily_Leaf"), c, (0, 0, 1), random.uniform(1.0, 1.6), 0.08, n=18, notch=0.3)
    if k % 3 == 0:
        fc = c + Vector((0.2, 0.1, 0.12))
        for j in range(8):
            b = 2 * pi * j / 8
            d = Vector((cos(b), sin(b), 0.9)).normalized()
            ell(P("Lily_Flower"), fc + d * 0.28, (0.12, 0.22, 0.32), axes=(Vector((-sin(b), cos(b), 0)), d.cross(Vector((-sin(b), cos(b), 0))), d), useg=8, vseg=6)
        ell(P("Lily_Yellow"), fc + Vector((0, 0, 0.12)), (0.12, 0.12, 0.08), useg=8, vseg=6)

# ============================================================== CRYSTALS, REEDS, FLOWERS, ROCKS
for k, (x, y, s) in enumerate(((-13, 14, 2.6), (14, 14, 2.0), (-22, -6, 1.8), (24, -2, 2.2), (-6, 26, 2.8), (17, 28, 2.4), (-36, -16, 1.6), (30, 12, 1.5))):
    crystals(P("Crystal_Crystal"), (x * (POND_R + 3) / max(1, (x * x + y * y) ** 0.5) if (x * x + y * y) ** 0.5 < POND_R + 2 else x, y if (x * x + y * y) ** 0.5 >= POND_R + 2 else y * (POND_R + 3) / max(1, (x * x + y * y) ** 0.5), 0), s, n=5, seed=k)
for k in range(14):  # reeds and cattails along the water's edge
    a = random.uniform(0, 2 * pi)
    if DOCK_A[0] - 0.1 < (a + pi) % (2 * pi) - pi < DOCK_A[1] + 0.1 or pi * 0.35 < a < pi * 0.65:
        continue
    c = Vector(((POND_R + 1.2) * cos(a), (POND_R + 1.2) * sin(a), 0))
    for j in range(7):
        b = random.uniform(0, 2 * pi)
        base = c + Vector((cos(b), sin(b), 0)) * random.uniform(0, 0.7)
        h = random.uniform(2.2, 3.6)
        lean = Vector((random.uniform(-0.3, 0.3), random.uniform(-0.3, 0.3), 0))
        tube(P("Flora_Reed"), [base, base + lean * 0.5 + Vector((0, 0, h * 0.5)), base + lean + Vector((0, 0, h))], 0.06, segs=4, radfn=lambda u: 1 - 0.7 * u)
        if j % 2 == 0:
            ell(P("Flora_Cattail"), base + lean * 0.85 + Vector((0, 0, h * 0.85)), (0.12, 0.12, 0.38), useg=8, vseg=6)
for k in range(40):  # flower bushes all round the island
    a, r = random.uniform(0, 2 * pi), random.uniform(POND_R + 4, ISLAND_R - 6)
    c = Vector((r * cos(a), r * sin(a), 0))
    if (c - Vector((-3, -36, 0))).length < 8 or (DX0 - 3 < c.x < DX1 + 3 and DY0 - 3 < c.y < DY1):
        continue  # keep the entrance and the dock clear
    bush(P("Flora_Leaf"), P("Flora_Pink" if k % 2 else "Flora_Yellow"), c, random.uniform(1.3, 2.2), nflowers=4)
for k in range(18):
    a, r = random.uniform(0, 2 * pi), random.uniform(POND_R + 5, ISLAND_R - 4)
    rock(P("Rocks_Stone"), (r * cos(a), r * sin(a), 0.1), random.uniform(0.8, 1.8), squash=0.6, seed=300 + k, bm_moss=P("Rocks_Moss") if k % 2 else None)

# ============================================================== THE FLOWER GATE (entrance / exit)
GY = -47.0
for s in (1, -1):
    lathe(P("Gate_Wood"), [(0.35, 0.0), (0.3, 5.6), (0.38, 5.8)], segs=10, cx=s * 3.2, cy=GY)
arch = [Vector((3.2 * cos(a), GY, 5.6 + 1.8 * sin(a))) for a in [pi * i / 20 for i in range(21)]]
tube(P("Gate_Wood"), arch, 0.28, segs=8)
for i in range(0, 21, 2):
    ell(P("Gate_Flower" if i % 4 else "Gate_Yellow"), arch[i] + Vector((0, -0.2, 0.1)), (0.45, 0.3, 0.42), useg=10, vseg=6)
    ell(P("Gate_Leaf"), arch[i] + Vector((0.3, -0.1, -0.2)), (0.4, 0.2, 0.25), useg=8, vseg=5)
box(P("Gate_Plank"), (0, GY - 0.3, 6.3), (3.6, 0.15, 0.9), bevel=0.06)  # sign (text by the game on Pivot_Exit)
P.pivot("Exit", (0, GY - 0.4, 6.3))
P.pivot("Arrive", (0, GY + 5, 0))
P.pivot("Origin", (0, 0, 0))

# ============================================================== build, export, preview
P.build(flat_suffixes=("_Crystal",))
too_big = [(n, sum(len(p.vertices) - 2 for p in o.data.polygons)) for n, o in P.objs.items()]
for n, t in too_big:
    if t > 18000:
        print("WARN_TRIS", n, t)
P.export(os.path.join(ART, "PondKit.glb"))

PAL = {
    "Grass": (196, 214, 120), "Sand": (236, 214, 176), "Rock": (190, 150, 140), "Pebble": (220, 200, 190), "Stone": (214, 196, 186), "Moss": (150, 190, 100),
    "Foam": (255, 255, 255), "Gold": (238, 188, 78), "Vine": (90, 150, 80), "Leaf": (120, 190, 100), "Flower": (255, 140, 180), "Yellow": (255, 212, 90),
    "Bark": (140, 96, 80), "Blossom": (255, 160, 196), "Light": (255, 200, 222), "Glow": (255, 220, 140), "Ribbon": (245, 120, 170), "Pink": (240, 120, 170),
    "Plank": (196, 150, 110), "Wood": (170, 120, 86), "Dark": (110, 80, 66), "Rope": (220, 200, 160), "Water": (130, 210, 230), "White": (255, 255, 255),
    "Brown": (150, 96, 70), "Sky": (130, 200, 255), "Rug": (255, 200, 210), "Crystal": (255, 140, 210), "Reed": (120, 170, 90), "Cattail": (150, 100, 70),
    "Carve": (190, 160, 150),
}
P.paint(PAL, emissive=("Glow", "Crystal"))
# a quick water disc for the preview only
wm = bpy.data.meshes.new("PreviewWater")
bmw = bmesh.new()
disc(bmw, (0, 0, WATER_Z), (0, 0, 1), POND_R, 0.05, n=64)
bmw.to_mesh(wm)
bmw.free()
wo = bpy.data.objects.new("PreviewWater", wm)
bpy.context.scene.collection.objects.link(wo)
mw = bpy.data.materials.new("PW")
mw.use_nodes = True
pw = mw.node_tree.nodes.get("Principled BSDF")
pw.inputs["Base Color"].default_value = (0.25, 0.65, 0.75, 1)
pw.inputs["Alpha"].default_value = 0.55
wm.materials.append(mw)
shoot = render_rig(0)
objs = list(P.objs.values()) + [wo]
shoot((0.0, -1, 0.55), (0, 6, 2), 110, os.path.join(PREVIEW, "pond_view.png"), res=(1000, 700), show=objs)
shoot((0.0, -0.05, 1), (0, 0, 0), 150, os.path.join(PREVIEW, "pond_top.png"), res=(800, 800), show=objs)
shoot((0.3, -1, 0.25), (2, 12, 4), 60, os.path.join(PREVIEW, "pond_close.png"), res=(1000, 700), show=objs)

# ---------------------------------------------------------------- FX textures (white + alpha)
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


N = 256
yy, xx = np.mgrid[0:N, 0:N] / N
# tileable caustic ripples: sum of sines in a few directions, sharpened into bright lines
acc = np.zeros((N, N))
for k, (fx_, fy_) in enumerate(((3, 1), (-2, 3), (1, -4), (4, 2), (-3, -2))):
    acc += np.sin(2 * pi * (fx_ * xx + fy_ * yy) + k * 1.7)
lines = np.exp(-((acc - 1.6) / 0.55) ** 2) * 0.7 + np.exp(-((acc + 2.2) / 0.4) ** 2) * 0.25
save_tex("fx_pondripple", lines)
# waterfall streaks: vertical, tileable top to bottom, brighter at random columns
cols = np.zeros(N)
for k in range(28):
    c = random.randint(0, N - 1)
    w = random.uniform(1.5, 6)
    cols += np.exp(-(((np.arange(N) - c + N / 2) % N - N / 2) / w) ** 2) * random.uniform(0.4, 1.0)
streak = np.clip(cols[None, :] * (0.65 + 0.35 * np.sin(2 * pi * (yy * 3 + xx * 0.5))), 0, 1)
save_tex("fx_pondfall", 0.35 + 0.65 * streak)
# a soft cherry petal
X = (xx - 0.5) * 2
Y = (yy - 0.5) * 2
petal = np.clip(1 - ((X / 0.55) ** 2 + ((Y + 0.15 * X * X) / 0.85) ** 2), 0, 1) ** 0.6
notch = np.exp(-((X / 0.12) ** 2 + ((Y + 0.8) / 0.18) ** 2))
save_tex("fx_pondpetal", np.clip(petal - notch, 0, 1), rgb=(1.0, 0.78, 0.86))
# splash ring of droplets
R = np.sqrt(X * X + Y * Y)
A = np.arctan2(Y, X)
drops = np.zeros((N, N))
for k in range(14):
    a = 2 * pi * k / 14 + random.uniform(-0.1, 0.1)
    r = random.uniform(0.55, 0.8)
    drops += np.exp(-(((X - r * np.cos(a)) / 0.06) ** 2 + ((Y - r * np.sin(a)) / 0.06) ** 2))
save_tex("fx_pondsplash", np.clip(drops + 0.6 * np.exp(-((R - 0.62) / 0.05) ** 2), 0, 1))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "PondKit.blend"))
print("ALL_DONE")
