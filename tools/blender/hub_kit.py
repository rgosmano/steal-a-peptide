# The Starlight Trading Hub, from the user's "Starlight Trading Hub" concept sheet: a grand pink-and-gold
# trading city on a floating island. A grand main gate with twin towers and a crystal crest; outer walls
# with watchtowers and banners; a central trading plaza with a star mosaic and a tiered fountain under a
# giant pink crystal monument; a ring of market stalls (the players' stalls); the domed Grand Trading Hall;
# a covered glass arcade; an inn; a trade office; storage warehouses with a loading crane; a caravan
# arrival bay; cherry-blossom gardens; crystal lanterns and bunting everywhere; a causeway road in.
#
# Run headless:  blender -b --factory-startup -P tools/blender/hub_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/HubKit.glb (the city), art/MarketStallKit.glb (one player stall), art/HubKit.blend, previews.
#
# Naming: <Group>_<Colour>. Every group stays under 20K triangles (Roblox MeshPart limit).
# Crystal_* turns slowly about Pivot_Crystal. Col<N>_Box are invisible collision boxes (the game makes
# real parts from their size and place). Pivots: Origin (plaza centre, ground), Stall1..12 (stall
# centres; each stall's front faces the plaza), Arrive / Path1..4 / CaravanStop / CaravanFace (the
# caravan's road in), Exit (where you board to go home), Fall<N>Top/Bot (waterfalls), InnSign, HallSign.
# Faces -Y (the gate side), Z up, 1 unit = 1 stud.
#
# Stall kit: Stall_<Colour> static; Stall_StripeA / Stall_StripeB are the awning stripes (the game tints
# them per stall). Pivots: Origin (ground centre), Spot1..4 (the tops of the four display cushions),
# Sign (the owner's name board, facing front), Owner (where the owner stands, behind the counter).
import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Matrix
from math import sin, cos, pi, radians

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kitlib import *  # noqa: F401,F403

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = argv[0] if argv else os.getcwd()
PREVIEW = argv[1] if len(argv) > 1 else os.path.join(ROOT, "art")
ART = os.path.join(ROOT, "art")
os.makedirs(PREVIEW, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(7)

H = Kit("HubKit")
ISLAND_R = 96
WALL_R = 89


def ring(bm, center, normal, r, rad, n=24, segs=6):
    ax, ay, _ = frame_from(normal)
    c = Vector(center)
    tube(bm, [c + (ax * cos(2 * pi * i / n) + ay * sin(2 * pi * i / n)) * r for i in range(n)], rad, segs=segs, closed=True)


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


def placed(bm, build, xf):
    """Build a piece in its own bmesh, move it through xf(co) -> co, then merge it into bm."""
    tmp = bmesh.new()
    build(tmp)
    for v in tmp.verts:
        v.co = xf(v.co.copy())
    me = bpy.data.meshes.new("tmp_piece")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def frame_at(center, yaw):
    """xf for placed(): rotate a piece about Z by yaw, then move it to center."""
    m = Matrix.Rotation(yaw, 3, "Z")
    c = Vector(center)
    return lambda co: m @ co + c


def gable_quad(bm, pts, flip=False):
    vs = [bm.verts.new(Vector(p)) for p in pts]
    bm.faces.new(list(reversed(vs)) if flip else vs)


def arch_outline(cx, w, h, spring, n=12):
    """Points around a round-topped arch opening in the XZ plane (y=0): up one side, over, down."""
    r = w / 2
    pts = [Vector((cx - r, 0, 0)), Vector((cx - r, 0, spring))]
    for i in range(1, n):
        a = pi - pi * i / n
        pts.append(Vector((cx + r * cos(a), 0, spring + r * sin(a) * (h - spring) / r)))
    pts += [Vector((cx + r, 0, spring)), Vector((cx + r, 0, 0))]
    return pts


def arch_window(bm_frame, bm_glass, w, h, thick=0.18):
    """A gold-framed arched window in the XZ plane, centred at x=0, sill at z=0, facing -Y."""
    def build_glass(b):
        box(b, (0, 0.05, (h - w / 2) / 2), (w * 0.94, 0.08, h - w / 2), bevel=0)
        ell(b, (0, 0.05, h - w / 2), (w * 0.47, 0.04, w * 0.47), useg=12, vseg=6, post=lambda co: (co.x, co.y, max(co.z, h - w / 2)))
    build_glass(bm_glass)
    tube(bm_frame, arch_outline(0, w, h, h - w / 2), thick, segs=6)
    tube(bm_frame, [(0, -0.02, 0), (0, -0.02, h)], thick * 0.5, segs=4)
    tube(bm_frame, [(-w / 2, -0.02, (h - w / 2) * 0.55), (w / 2, -0.02, (h - w / 2) * 0.55)], thick * 0.5, segs=4)


def cone_roof(bm, cx, cy, z0, r, h, flare=0.35, segs=20):
    lathe(bm, [(r + flare, z0), (r * 0.92, z0 + 0.12 * h), (r * 0.55, z0 + 0.5 * h), (r * 0.18, z0 + 0.85 * h), (0.05, z0 + h)], segs=segs, cx=cx, cy=cy)


def finial(bm_gold, bm_gem, bm_flag, top, size=1.0, flag=True):
    t = Vector(top)
    ell(bm_gold, t + Vector((0, 0, 0.25 * size)), (0.28 * size, 0.28 * size, 0.28 * size), useg=10, vseg=6)
    tube(bm_gold, [t, t + Vector((0, 0, 2.2 * size))], 0.06 * size, segs=5)
    star4(bm_gold, t + Vector((0, 0, 1.3 * size)), (0, -1, 0), 0.5 * size, thick=0.05 * size)
    gem(bm_gem, t + Vector((0, 0, 2.5 * size)), 0.18 * size, 0.35 * size)
    if flag:
        a = bm_flag.verts.new(t + Vector((0, 0, 2.05 * size)))
        b = bm_flag.verts.new(t + Vector((0, 0, 1.55 * size)))
        c = bm_flag.verts.new(t + Vector((1.6 * size, 0.15 * size, 1.75 * size)))
        bm_flag.faces.new((a, b, c))
        a2 = bm_flag.verts.new(t + Vector((0, 0.02, 2.05 * size)))
        b2 = bm_flag.verts.new(t + Vector((0, 0.02, 1.55 * size)))
        c2 = bm_flag.verts.new(t + Vector((1.6 * size, 0.17 * size, 1.75 * size)))
        bm_flag.faces.new((a2, c2, b2))


def tower(grp, center, r, h, roof_h, windows=True):
    """A round tower: stone shaft with gold trim rings, crenellated top, flared pink cone roof, finial."""
    c = Vector(center)
    lathe(H(grp + "_Stone"), [(r * 1.08, c.z), (r * 1.08, c.z + 1.2), (r, c.z + 1.6), (r * 0.95, c.z + h)], segs=20, cx=c.x, cy=c.y)
    for z in (c.z + 1.4, c.z + h * 0.55, c.z + h - 0.2):
        lathe(H(grp + "_Gold"), [(r * 1.0, z - 0.15), (r * 1.06, z), (r * 1.0, z + 0.15)], segs=20, cx=c.x, cy=c.y)
    lathe(H(grp + "_Cream"), [(r * 0.95, c.z + h), (r * 1.18, c.z + h + 0.6), (r * 1.18, c.z + h + 1.4)], segs=20, cx=c.x, cy=c.y)
    for k in range(10):
        a = 2 * pi * k / 10
        box(H(grp + "_Cream"), (c.x + r * 1.12 * cos(a), c.y + r * 1.12 * sin(a), c.z + h + 1.9), (0.8, 0.8, 1.0), bevel=0.05)
    cone_roof(H(grp + "_Roof"), c.x, c.y, c.z + h + 1.3, r * 1.05, roof_h)
    finial(H(grp + "_Gold"), H(grp + "_Gem"), H(grp + "_Pink"), c + Vector((0, 0, h + 1.3 + roof_h)), size=r / 3)
    if windows:
        for k in range(3):
            a = 2 * pi * k / 3 + 0.4
            n = Vector((cos(a), sin(a), 0))
            p = c + n * r * 0.98 + Vector((0, 0, h * 0.68))
            ell(H(grp + "_Dark"), p, (0.45, 0.45, 1.0), axes=(n.cross(Vector((0, 0, 1))), -n, Vector((0, 0, 1))), useg=10, vseg=8)
            ring(H(grp + "_Gold"), p + n * 0.08, tuple(n), 0.52, 0.07, n=14, segs=4)


def banner(grp_cloth, grp_gold, top, yaw, w=1.6, h=4.0):
    """A hanging pink banner with a swallowtail, gold rod, gold star, facing -Y rotated by yaw."""
    def build_cloth(b):
        for off, flip in ((-0.03, False), (0.03, True)):
            vs = [b.verts.new(Vector(p)) for p in ((-w / 2, off, 0), (w / 2, off, 0), (w / 2, off, -h), (0, off, -h + 0.7), (-w / 2, off, -h))]
            b.faces.new(list(reversed(vs)) if flip else vs)
    def build_gold(b):
        tube(b, [(-w / 2 - 0.2, 0, 0.05), (w / 2 + 0.2, 0, 0.05)], 0.07, segs=6)
        star4(b, Vector((0, -0.06, -h * 0.42)), (0, -1, 0), w * 0.3, thick=0.04)
        tube(b, [(-w / 2 + 0.1, -0.05, -0.3), (w / 2 - 0.1, -0.05, -0.3)], 0.04, segs=4)
    placed(H(grp_cloth), build_cloth, frame_at(top, yaw))
    placed(H(grp_gold), build_gold, frame_at(top, yaw))


def lantern(bm_gold, bm_gem, bm_glow, top_, size=1.0):
    t = Vector(top_)
    tube(bm_gold, [t, t - Vector((0, 0, 0.2 * size))], 0.025 * size, segs=4)
    c = t - Vector((0, 0, 0.55 * size))
    lathe(bm_gold, [(0.03, c.z + 0.35 * size), (0.18 * size, c.z + 0.22 * size), (0.2 * size, c.z + 0.17 * size)], segs=8, cx=c.x, cy=c.y)
    lathe(bm_gold, [(0.2 * size, c.z - 0.25 * size), (0.15 * size, c.z - 0.3 * size), (0.03, c.z - 0.38 * size)], segs=8, cx=c.x, cy=c.y)
    for k in range(4):
        a = pi / 2 * k + pi / 4
        tube(bm_gold, [c + Vector((0.18 * size * cos(a), 0.18 * size * sin(a), 0.18 * size)), c + Vector((0.18 * size * cos(a), 0.18 * size * sin(a), -0.25 * size))], 0.02 * size, segs=4)
    gem(bm_gem, c, 0.11 * size, 0.16 * size)
    ell(bm_glow, c, (0.07 * size, 0.07 * size, 0.1 * size), useg=8, vseg=6)


def lamp_post(p, size=1.0):
    """A gold crystal-lantern street lamp with a curled arm."""
    b = Vector(p)
    lathe(H("Lamp_Gold"), [(0.35 * size, b.z), (0.25 * size, b.z + 0.4 * size), (0.12 * size, b.z + 0.6 * size), (0.1 * size, b.z + 5.2 * size), (0.16 * size, b.z + 5.4 * size)], segs=10, cx=b.x, cy=b.y)
    arm = [b + Vector((0, 0, 5.3 * size)), b + Vector((0.4 * size, 0, 5.9 * size)), b + Vector((1.0 * size, 0, 5.8 * size))]
    tube(H("Lamp_Gold"), arm, 0.06 * size, segs=5)
    lantern(H("Lamp_Gold"), H("Lamp_Gem"), H("Lamp_Glow"), b + Vector((1.0 * size, 0, 5.75 * size)), 1.6 * size)
    star4(H("Lamp_Gold"), b + Vector((0, 0, 5.75 * size)), (0, -1, 0), 0.3 * size, thick=0.04)


def cherry_tree(p, s=1.0, shade=0):
    b = Vector(p)
    tr = [b, b + Vector((0.3, 0.1, 2.4)) * s, b + Vector((-0.3, 0.2, 4.4)) * s]
    tr = [b] + [b + (q - b) for q in tr[1:]]
    tube(H("Tree_Bark"), tr, 0.55 * s, segs=10, radfn=lambda u: 1 - 0.45 * u)
    for d in ((1.6, 0.4, 3.6), (-1.5, -0.6, 3.9), (0.4, 1.4, 4.1)):
        tube(H("Tree_Bark"), [b + Vector((0, 0, 3.4)) * 1, b + Vector(d) * s], 0.25 * s, segs=6, radfn=lambda u: 1 - 0.6 * u)
    blobs = [((0, 0, 5.6), 2.4), ((1.9, 0.5, 5.0), 1.8), ((-1.8, -0.5, 5.2), 1.9), ((0.4, 1.8, 5.3), 1.7), ((-0.4, -1.8, 5.0), 1.6), ((0.8, -0.4, 6.8), 1.6), ((-0.9, 0.6, 6.6), 1.5)]
    for k, (o, r) in enumerate(blobs):
        col = "Tree_Blossom" if (k + shade) % 2 == 0 else "Tree_Light"
        ell(H(col), b + Vector(o) * s, (r * s, r * s, r * 0.82 * s), useg=12, vseg=8)


def bunting(p0, p1, sag=1.5, n=12, grp="Bunting"):
    a, b = Vector(p0), Vector(p1)
    pts = [a.lerp(b, i / n) - Vector((0, 0, sag * sin(pi * i / n))) for i in range(n + 1)]
    tube(H(grp + "_Rope"), pts, 0.04, segs=4)
    d = (b - a).normalized()
    for i in range(n):
        top = pts[i].lerp(pts[i + 1], 0.5)
        col = ("Pink", "Yellow", "Cream")[i % 3]
        bm = H(grp + "_" + col)
        for off, flip in ((-0.02, False), (0.02, True)):
            side = Vector((-d.y, d.x, 0)) * off
            v0 = bm.verts.new(top - d * 0.35 + side)
            v1 = bm.verts.new(top + d * 0.35 + side)
            v2 = bm.verts.new(top - Vector((0, 0, 0.8)) + side)
            bm.faces.new((v0, v2, v1) if flip else (v0, v1, v2))


COLN = [0]


def col_box(center, size, yaw=0.0):
    """An invisible collision box (the game turns it into a real part). Exported unrotated so the mesh's
    bounds are the box's true size; its turn about the vertical goes in the name: Col<N>r<degrees>_Box."""
    COLN[0] += 1
    deg = int(round(math.degrees(yaw))) % 180
    box(H(f"Col{COLN[0]}r{deg}_Box"), center, size, bevel=0)


# ============================================================== THE ISLAND
# grass top, a rocky cliff skirt and a jagged underside (a floating island)
lathe(H("Ground_Grass"), [(0.01, 0.0), (ISLAND_R, 0.0), (ISLAND_R + 0.8, -0.6), (ISLAND_R + 0.2, -1.4)], segs=72)
rock = H("Ground_Rock")
lathe(rock, [(ISLAND_R + 0.2, -1.4), (ISLAND_R - 1.0, -6.0), (ISLAND_R - 5.0, -12.0), (ISLAND_R - 18.0, -20.0), (60, -28), (34, -36), (12, -44), (0.5, -48)], segs=48,
      wave=lambda a, z: 2.0 * sin(5 * a + z * 0.3) + 1.2 * sin(13 * a) if z < -1.5 else 0.0)
for k in range(28):  # hanging rock spikes under the island
    a = 2 * pi * k / 28 + random.uniform(-0.1, 0.1)
    r = random.uniform(30, 80)
    p = Vector((r * cos(a), r * sin(a), -20 - (80 - r) * 0.25))
    tube(H("Ground_Stone"), [p, p + Vector((random.uniform(-2, 2), random.uniform(-2, 2), -random.uniform(6, 14)))], random.uniform(2.0, 4.0), segs=7, radfn=lambda u: 1 - 0.9 * u)
# moss and flower clumps along the cliff edge
for k in range(40):
    a = 2 * pi * k / 40 + random.uniform(-0.05, 0.05)
    p = Vector(((ISLAND_R + 0.4) * cos(a), (ISLAND_R + 0.4) * sin(a), -0.8))
    ell(H("Ground_Moss"), p, (2.2, 2.2, 1.0), useg=8, vseg=5)
    if k % 2 == 0:
        ell(H("Ground_Flower"), p + Vector((0, 0, 0.7)), (0.6, 0.6, 0.4), useg=6, vseg=4)

# ============================================================== PAVING: plaza, ring street, avenues
# (flat pieces are thin closed solids so their faces point up: MeshParts are one-sided)
disc(H("Plaza_Stone"), (0, 0, 0.04), (0, 0, 1), 30.1, 0.08, n=96)
lathe(H("Plaza_Paving"), [(30.0, 0.05), (47.0, 0.05), (47.3, 0.0), (30.0, 0.0), (30.0, 0.05)], segs=72)


def flat_ring(bm, r, width, z, n=96):
    pts = [Vector((r * cos(2 * pi * i / n), r * sin(2 * pi * i / n), z)) for i in range(n)]
    tube(bm, pts, width / 2, segs=6, closed=True, flat=0.06)


for k in range(1, 4):  # concentric pink and gold mosaic rings
    r = 10 + 6.5 * k
    flat_ring(H("Plaza_Pink"), r, 1.2, 0.09)
    flat_ring(H("Plaza_Gold"), r + 0.75, 0.3, 0.1)
for k in range(8):  # an 8-point star mosaic radiating from the fountain
    a = 2 * pi * k / 8
    big = k % 2 == 0
    L = 27 if big else 20
    d = Vector((cos(a), sin(a), 0))
    nrm = Vector((-sin(a), cos(a), 0))
    bm = H("Plaza_Pink" if big else "Plaza_Rose")
    v0 = bm.verts.new(d * 10 + nrm * 2.4 + Vector((0, 0, 0.09)))
    v1 = bm.verts.new(d * L + Vector((0, 0, 0.09)))
    v2 = bm.verts.new(d * 10 - nrm * 2.4 + Vector((0, 0, 0.09)))
    bm.faces.new((v2, v1, v0))
    tube(H("Plaza_Gold"), [d * 10 + nrm * 2.4 + Vector((0, 0, 0.1)), d * L + Vector((0, 0, 0.1)), d * 10 - nrm * 2.4 + Vector((0, 0, 0.1))], 0.12, segs=4)
AV = 6.5  # avenue half width
for yaw in (0, pi / 2, pi, 3 * pi / 2):
    def build_av(b):
        box(b, (0, -(47 + 22), 0.03), (AV * 2, 44, 0.06), bevel=0)
        for k in range(10):
            box(b, (0, -(48 + 4.4 * k), 0.07), (AV * 2 - 1.0, 0.25, 0.04), bevel=0)
    placed(H("Plaza_Paving"), build_av, frame_at((0, 0, 0), yaw))
    def build_edge(b):
        for s in (-1, 1):
            box(b, (s * AV, -(47 + 22), 0.12), (0.5, 44, 0.24), bevel=0.05)
    placed(H("Plaza_Gold"), build_edge, frame_at((0, 0, 0), yaw))
col_box((0, 0, -1.0), (ISLAND_R * 2.0, ISLAND_R * 2.0, 2.0))  # (the game trims the corners to the island's circle)

# ============================================================== THE FOUNTAIN AND CRYSTAL MONUMENT
FB = [(9.5, 0.0), (9.8, 0.3), (9.8, 1.2), (9.2, 1.4), (9.0, 0.5), (0.5, 0.5)]
lathe(H("Fountain_Stone"), FB, segs=48)
lathe(H("Fountain_Gold"), [(9.6, 1.25), (9.9, 1.4), (9.6, 1.55)], segs=48)
disc(H("Fountain_Water"), (0, 0, 0.98), (0, 0, 1), 9.15, 0.14, n=48)
for k in range(4):  # steps up to the basin at the four avenues
    a = pi / 2 * k
    def build_steps(b):
        for j in range(3):
            box(b, (0, -(10.4 + 0.9 * (2 - j)), 0.15 + 0.3 * j), (6, 0.9, 0.3), bevel=0.04)
    placed(H("Fountain_Stone"), build_steps, frame_at((0, 0, 0), a))
lathe(H("Fountain_Stone"), [(1.6, 0.5), (1.4, 2.4), (5.2, 2.6), (5.3, 3.4), (4.8, 3.5), (4.6, 2.9), (1.4, 2.9), (1.0, 4.4), (2.8, 4.6), (2.9, 5.2), (2.5, 5.3), (1.2, 5.3)], segs=36)
lathe(H("Fountain_Gold"), [(5.2, 3.3), (5.45, 3.45), (5.2, 3.6)], segs=36)
lathe(H("Fountain_Gold"), [(2.8, 5.15), (3.0, 5.3), (2.8, 5.45)], segs=36)
disc(H("Fountain_Water"), (0, 0, 3.08), (0, 0, 1), 4.75, 0.14, n=36)
disc(H("Fountain_Water"), (0, 0, 5.0), (0, 0, 1), 2.6, 0.1, n=24)
for k in range(8):  # gold swan-neck spouts around the middle tier
    a = 2 * pi * k / 8
    d = Vector((cos(a), sin(a), 0))
    tube(H("Fountain_Gold"), [d * 4.9 + Vector((0, 0, 3.4)), d * 5.4 + Vector((0, 0, 3.9)), d * 6.0 + Vector((0, 0, 3.7))], 0.12, segs=6)
    star4(H("Fountain_Gold"), d * 5.36 + Vector((0, 0, 3.0)), tuple(d), 0.3, thick=0.04)
H.pivot("FountainTop", (0, 0, 5.5))
# the monument: a gold star crown holding a giant pink crystal with satellites (turns slowly)
lathe(H("Crystal_Gold"), [(2.2, 5.3), (2.0, 5.9), (1.4, 6.3), (1.6, 6.8), (1.9, 7.1)], segs=24)
for k in range(8):
    a = 2 * pi * k / 8
    d = Vector((cos(a), sin(a), 0))
    big = k % 2 == 0
    tube(H("Crystal_Gold"), [d * 1.6 + Vector((0, 0, 6.8)), d * (3.4 if big else 2.6) + Vector((0, 0, 7.6 if big else 7.2))], 0.2, segs=6, radfn=lambda u: 1 - 0.9 * u)
gem(H("Crystal_Crystal"), (0, 0, 10.4), 1.7, 3.0)
for k in range(6):
    a = 2 * pi * k / 6 + 0.3
    d = Vector((cos(a), sin(a), 0))
    gem(H("Crystal_Crystal"), d * 2.3 + Vector((0, 0, 8.3 + 0.4 * (k % 2))), 0.45, 0.9, axis=tuple((d * 0.4 + Vector((0, 0, 1))).normalized()))
ring(H("Crystal_Gold"), (0, 0, 9.2), (0, 0, 1), 2.6, 0.12, n=32, segs=6)
for k in range(4):
    a = pi / 2 * k
    star4(H("Crystal_Gold"), Vector((2.6 * cos(a), 2.6 * sin(a), 9.2)), (cos(a), sin(a), 0), 0.6, thick=0.06)
H.pivot("Crystal", (0, 0, 9.0))
col_box((0, 0, 0.75), (19, 19, 1.5))
col_box((0, 0, 3.0), (9, 9, 6.0))

# ============================================================== THE PLAYERS' STALLS (a ring around the plaza)
STALL_R = 38.5
STALL_ANGLES = (20, 45, 70, 110, 135, 160, 200, 225, 250, 290, 315, 340)
for i, deg in enumerate(STALL_ANGLES):
    a = radians(deg)
    p = Vector((STALL_R * cos(a), STALL_R * sin(a), 0))
    H.pivot(f"Stall{i + 1}", tuple(p))
    H.pivot(f"Stall{i + 1}Face", tuple(p * 0.9))  # a point toward the plaza

# ============================================================== THE MAIN GATE (south)
GY = -WALL_R
gate = H("Gate_Stone")
for s in (-1, 1):  # two massive pillars
    box(gate, (s * 9.5, GY, 8.5), (5.0, 6.0, 17.0), bevel=0.2)
    box(H("Gate_Cream"), (s * 9.5, GY, 17.4), (5.8, 6.6, 0.8), bevel=0.1)
    for z in (1.0, 8.0, 15.5):
        box(H("Gate_Gold"), (s * 9.5, GY - 3.05, z), (5.2, 0.2, 0.35), bevel=0.05)
# the arch span over the road, gold archivolt, pink-tiled roof
def build_arch(b):
    pts = [(7.0 * cos(pi * i / 24), 0, 13.0 + 6.0 * sin(pi * i / 24)) for i in range(25)]
    tube(b, [Vector((x, 0, z)) for x, _, z in pts], 1.6, segs=10, flat=1.0)
placed(H("Gate_Cream"), build_arch, frame_at((0, GY, 0), 0))
box(H("Gate_Stone"), (0, GY, 21.5), (24.0, 6.4, 3.0), bevel=0.15)  # the wall across the top
tube(H("Gate_Gold"), [Vector((7.0 * cos(pi * i / 24), GY - 3.2, 13.0 + 6.0 * sin(pi * i / 24))) for i in range(25)], 0.3, segs=6)
tube(H("Gate_Gold"), [Vector((8.2 * cos(pi * i / 24), GY - 3.2, 13.0 + 7.0 * sin(pi * i / 24))) for i in range(25)], 0.18, segs=6)
for k in range(9):  # keystone fan of pink voussoirs
    a = pi * (0.1 + 0.8 * k / 8)
    box(H("Gate_Pink"), (7.6 * cos(a), GY - 3.25, 13.0 + 6.5 * sin(a)), (0.9, 0.2, 1.4), bevel=0.05)
# the crest: a gold star medallion with a big pink crystal on top of the gate
crest = Vector((0, GY - 3.4, 24.6))
ring(H("Gate_Gold"), crest, (0, -1, 0), 2.4, 0.22, n=32, segs=6)
star4(H("Gate_Gold"), crest, (0, -1, 0), 2.2, thick=0.18, inner=0.3)
gem(H("Gate_Gem"), crest + Vector((0, -0.3, 0)), 0.6, 1.0, axis=(0, 0, 1))
gem(H("Gate_Gem"), (0, GY, 27.4), 1.0, 2.0)
for s in (-1, 1):
    tube(H("Gate_Gold"), [Vector((s * 2.2, GY - 3.3, 23.0)), Vector((s * 6.0, GY - 3.3, 24.6)), Vector((s * 8.0, GY - 3.3, 23.5))], 0.18, segs=6)
    banner("Gate_Pink", "Gate_Gold", (s * 9.5, GY - 3.15, 15.8), 0.0, 3.2, 9.0)
    tower("Tower", (s * 15.5, GY, 0), 4.8, 26, 11)
# pink drapes swagged under the arch
for k in range(2):
    pts = [Vector((lerp(-7, 7, i / 12), GY - 3.4 + 0.1 * k, 12.6 - 1.6 * sin(pi * i / 12) - 0.6 * k)) for i in range(13)]
    tube(H("Gate_Pink"), pts, 0.35, segs=8, flat=0.4)
col_box((-9.5, GY, 8.5), (5.0, 6.0, 17.0))
col_box((9.5, GY, 8.5), (5.0, 6.0, 17.0))
H.pivot("GateCenter", (0, GY, 0))

# ============================================================== OUTER WALLS AND WATCHTOWERS
WALL_H = 11.0
n_seg = 72
for k in range(n_seg):
    a0 = 2 * pi * k / n_seg - pi / 2
    a1 = 2 * pi * (k + 1) / n_seg - pi / 2
    am = (a0 + a1) / 2
    p = Vector((WALL_R * cos(am), WALL_R * sin(am), 0))
    if abs(p.x) < 13 and p.y < 0:
        continue  # the gate gap
    seg_len = 2 * pi * WALL_R / n_seg + 0.25
    grp = "Wall" if k < n_seg // 2 else "WallB"
    def build_wall(b, seg_len=seg_len):
        box(b, (0, 0, WALL_H / 2), (seg_len, 3.0, WALL_H), bevel=0.05)
    placed(H(grp + "_Stone"), build_wall, frame_at(p, am - pi / 2))
    def build_top(b, seg_len=seg_len):
        box(b, (0, 0, WALL_H + 0.3), (seg_len, 3.6, 0.6), bevel=0.05)
        box(b, (0, -1.5, WALL_H + 1.4), (seg_len * 0.45, 0.6, 1.6), bevel=0.05)
    placed(H(grp + "_Cream"), build_top, frame_at(p, am - pi / 2))
    def build_trim(b, seg_len=seg_len):
        box(b, (0, -1.55, WALL_H - 0.6), (seg_len, 0.15, 0.3), bevel=0.02)
    placed(H(grp + "_Gold"), build_trim, frame_at(p, am - pi / 2))
    if k % 6 == 3:  # banners on the inner face
        banner(grp + "_Pink", grp + "_Gold", p * ((WALL_R - 1.7) / WALL_R) + Vector((0, 0, WALL_H - 1.0)), am + pi / 2, 2.2, 6.0)
for k in range(24):  # collision: the wall ring as 24 boxes
    a = 2 * pi * (k + 0.5) / 24 - pi / 2
    p = Vector((WALL_R * cos(a), WALL_R * sin(a), WALL_H / 2))
    if abs(p.x) < 13 and p.y < 0:
        continue
    col_box(tuple(p), (2 * pi * WALL_R / 24 + 1.0, 3.0, WALL_H + 4), a - pi / 2)
for deg in (25, 60, 95, 130, 165, 200, 235, 305, 340):  # watchtowers (the gate towers make two more)
    a = radians(deg) - pi / 2 + pi
    p = Vector((WALL_R * cos(a), WALL_R * sin(a), 0))
    if abs(p.x) < 20 and p.y < 0:
        continue
    tower("Watch" + ("A" if deg < 180 else "B"), tuple(p), 3.6, 17, 8)
    col_box(tuple(p + Vector((0, 0, 8.5))), (7.0, 7.0, 17.0))

# ============================================================== THE GRAND TRADING HALL (north)
HC = Vector((0, 66, 0))
HW, HD, HH = 46.0, 20.0, 15.0
box(H("Hall_Stone"), HC + Vector((0, 0, 1.0)), (HW + 2, HD + 2, 2.0), bevel=0.1)
box(H("Hall_Cream"), HC + Vector((0, 0, 2.0 + HH / 2)), (HW, HD, HH), bevel=0.1)
box(H("Hall_Gold"), HC + Vector((0, -HD / 2 - 0.1, 2.0 + HH)), (HW + 1.0, 0.4, 0.6), bevel=0.05)
box(H("Hall_Cream"), HC + Vector((0, 0, 2.0 + HH + 0.8)), (HW + 1.6, HD + 1.6, 1.4), bevel=0.1)
for s in (-1, 1):  # a pink-tiled hip roof over each wing
    rb = H("Hall_Roof")
    x0, x1 = (3 if s > 0 else -HW / 2 - 0.8), (HW / 2 + 0.8 if s > 0 else -3)
    z0 = 2.0 + HH + 1.5
    y0, y1 = HC.y - HD / 2 - 0.8, HC.y + HD / 2 + 0.8
    ridge = z0 + 6.0
    corners = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)]
    rx0, rx1 = x0 + 4.0, x1 - 4.0
    r0, r1 = (rx0, HC.y, ridge), (rx1, HC.y, ridge)
    gable_quad(rb, [corners[0], corners[1], r1, r0])
    gable_quad(rb, [corners[2], corners[3], r0, r1])
    gable_quad(rb, [corners[1], corners[2], r1])
    gable_quad(rb, [corners[3], corners[0], r0])
    tube(H("Hall_Gold"), [Vector(r0), Vector(r1)], 0.2, segs=6)
# the front: a colonnade of white columns with gold capitals, a deep entrance arch, arched windows
FY = HC.y - HD / 2 - 3.0
box(H("Hall_Stone"), (0, FY - 1.5, 0.4), (30, 6, 0.8), bevel=0.05)
for j in range(4):  # wide front stairs down to the plaza ring
    box(H("Hall_Stone"), (0, FY - 4.5 - 0.9 * j, 0.6 - 0.15 * j), (26 - 1.2 * j, 0.9, 0.3), bevel=0.04)
for k in range(8):
    x = lerp(-13.5, 13.5, k / 7)
    if abs(x) < 4:
        continue
    lathe(H("Hall_White"), [(0.9, 0.8), (0.75, 1.3), (0.62, 1.6), (0.55, 12.0), (0.75, 12.4)], segs=14, cx=x, cy=FY)
    lathe(H("Hall_Gold"), [(0.75, 12.3), (1.1, 12.8), (1.1, 13.2)], segs=14, cx=x, cy=FY)
    box(H("Hall_Gold"), (x, FY, 0.9), (1.9, 1.9, 0.3), bevel=0.05)
box(H("Hall_Cream"), (0, FY, 13.8), (30, 2.4, 1.6), bevel=0.08)
box(H("Hall_Gold"), (0, FY - 1.25, 13.8), (30.4, 0.15, 0.4), bevel=0.02)
# the pediment with a gold star medallion
pd = H("Hall_Cream")
for off, flip in ((-1.1, False), (1.1, True)):
    gable_quad(pd, [(-15.5, FY + off, 14.6), (15.5, FY + off, 14.6), (0, FY + off, 19.0)], flip)
tube(H("Hall_Gold"), [(-15.5, FY - 1.2, 14.6), (0, FY - 1.2, 19.0), (15.5, FY - 1.2, 14.6)], 0.25, segs=6)
star4(H("Hall_Gold"), Vector((0, FY - 1.3, 16.3)), (0, -1, 0), 1.6, thick=0.12)
gem(H("Hall_Gem"), (0, FY - 1.5, 16.3), 0.45, 0.7, axis=(0, -1, 0))
H.pivot("HallSign", (0, FY - 1.3, 12.9))
# the entrance: a tall gold-framed arch with pink doors standing open
ent = HC + Vector((0, -HD / 2 - 0.05, 2.0))
def build_door(b):
    box(b, (0, 0, 4.6), (7.0, 0.3, 9.2), bevel=0)
    ell(b, (0, 0, 9.2), (3.5, 0.15, 2.4), useg=16, vseg=8, post=lambda co: (co.x, co.y, max(co.z, 9.2)))
placed(H("Hall_Dark"), build_door, frame_at(ent, 0))
tube(H("Hall_Gold"), [ent + q for q in arch_outline(0, 7.6, 11.8, 9.2)], 0.3, segs=6)
for s in (-1, 1):
    box(H("Hall_Pink"), ent + Vector((s * 4.6, -1.0, 4.4)), (1.6, 0.25, 8.8), bevel=0.05)
# arched windows along the front of both wings, two floors
for s in (-1, 1):
    for k in range(3):
        for fl, z in enumerate((3.5, 9.8)):
            x = s * (8.8 + 4.6 * k)
            placed(H("Hall_Gold"), lambda b: tube(b, arch_outline(0, 2.4, 4.0, 2.8), 0.16, segs=5), frame_at((x, HC.y - HD / 2 - 0.08, z), 0))
            placed(H("Hall_Glass"), lambda b: box(b, (0, 0.05, 2.0), (2.3, 0.1, 4.0), bevel=0), frame_at((x, HC.y - HD / 2 - 0.05, z), 0))
    banner("Hall_Pink", "Hall_Gold", (s * 22.5, HC.y - HD / 2 - 0.4, 16.0), 0.0, 2.6, 8.0)
# corner towers
for s in (-1, 1):
    tower("HallTower", (s * (HW / 2 + 1.5), HC.y - HD / 2, 0), 3.4, 22, 9)
# the central dome: a drum with round windows, pink ribbed dome, a lantern and a crystal
DZ0 = 2.0 + HH + 1.5
lathe(H("Dome_Cream"), [(11.5, DZ0), (11.5, DZ0 + 4.5), (12.2, DZ0 + 5.0), (12.2, DZ0 + 5.6)], segs=40, cx=0, cy=HC.y)
for k in range(12):
    a = 2 * pi * k / 12
    n = Vector((cos(a), sin(a), 0))
    p = Vector((0, HC.y, DZ0 + 2.3)) + n * 11.52
    ring(H("Dome_Gold"), p, tuple(n), 1.1, 0.14, n=14, segs=4)
    disc(H("Dome_Glass"), p - n * 0.05, tuple(n), 1.0, 0.08, n=14)
dome_prof = [(11.8, DZ0 + 5.6)] + [(11.8 * cos(t), DZ0 + 5.6 + 10.0 * sin(t)) for t in [pi / 2 * i / 12 for i in range(1, 12)]] + [(2.2, DZ0 + 15.4)]
lathe(H("Dome_Pink"), dome_prof, segs=40, cx=0, cy=HC.y)
for k in range(16):  # gold ribs over the dome
    a = 2 * pi * k / 16
    pts = [Vector((0, HC.y, 0)) + Vector((r * 1.01 * cos(a), r * 1.01 * sin(a), z)) for r, z in dome_prof]
    tube(H("Dome_Gold"), pts, 0.22, segs=5)
lathe(H("Dome_Gold"), [(12.0, DZ0 + 5.5), (12.4, DZ0 + 5.8), (12.0, DZ0 + 6.1)], segs=40, cx=0, cy=HC.y)
LZ = DZ0 + 15.3
lathe(H("Dome_Cream"), [(2.3, LZ), (2.0, LZ + 0.3), (1.8, LZ + 3.4), (2.3, LZ + 3.8), (0.4, LZ + 5.4)], segs=16, cx=0, cy=HC.y)
for k in range(8):
    a = 2 * pi * k / 8
    tube(H("Dome_Gold"), [Vector((1.95 * cos(a), HC.y + 1.95 * sin(a), LZ + 0.3)), Vector((1.95 * cos(a), HC.y + 1.95 * sin(a), LZ + 3.4))], 0.12, segs=5)
gem(H("Dome_Gem"), (0, HC.y, LZ + 1.9), 1.1, 1.3)
star_top = Vector((0, HC.y, LZ + 5.4))
tube(H("Dome_Gold"), [star_top, star_top + Vector((0, 0, 2.8))], 0.14, segs=6)
star4(H("Dome_Gold"), star_top + Vector((0, 0, 2.0)), (0, -1, 0), 1.4, thick=0.1)
gem(H("Dome_Gem"), star_top + Vector((0, 0, 3.6)), 0.6, 1.1)
col_box((HC.x, HC.y, 8.0), (HW + 2, HD + 2, 16.0))
col_box((0, FY - 1.5, 0.4), (30, 6, 0.8))

# ============================================================== THE COVERED ARCADE (west)
AX = -64.0
AY0, AY1 = -26.0, 26.0
AWID = 12.0
for side in (-1, 1):  # colonnades both sides
    x = AX + side * AWID / 2
    for k in range(14):
        y = lerp(AY0, AY1, k / 13)
        lathe(H("Arcade_White"), [(0.55, 0.0), (0.42, 0.5), (0.36, 7.4), (0.5, 7.8)], segs=10, cx=x, cy=y)
        lathe(H("Arcade_Gold"), [(0.45, 7.7), (0.7, 8.1), (0.7, 8.4)], segs=10, cx=x, cy=y)
    box(H("Arcade_Cream"), (x, 0, 8.9), (1.2, AY1 - AY0 + 1.0, 1.0), bevel=0.06)
    box(H("Arcade_Gold"), (x, 0, 8.35), (1.3, AY1 - AY0 + 1.0, 0.15), bevel=0.02)


def arcade_roof(u, v, grow=0.0):
    a = lerp(-pi / 2, pi / 2, u)
    return (AX + (AWID / 2 + 0.4 + grow) * sin(a), lerp(AY0 - 0.5, AY1 + 0.5, v), 9.3 + (5.0 + grow) * cos(a))


solid_sheet(H("Arcade_Glass"), arcade_roof, 18, 4, 0.1)
for k in range(14):  # gold ribs and purlins over the glass
    tube(H("Arcade_Gold"), edge_pts(lambda u, v: arcade_roof(u, v, 0.08), 20, k / 13), 0.14, segs=5)
for u in (0.25, 0.5, 0.75):
    tube(H("Arcade_Gold"), [arcade_roof(u, j / 10, 0.1) for j in range(11)], 0.1, segs=4)
for y in (AY0 - 0.6, AY1 + 0.6):  # pink end facades: two piers, a lintel and a half-round gable
    for s in (-1, 1):
        box(H("Arcade_Pink"), (AX + s * 5.3, y, 4.6), (2.6, 1.2, 9.2), bevel=0.08)
    box(H("Arcade_Pink"), (AX, y, 8.9), (13.2, 1.2, 1.0), bevel=0.06)
    gb = H("Arcade_Pink")
    for off, flip in ((-0.5, y > 0), (0.5, y < 0)):
        ctr = gb.verts.new(Vector((AX, y + off, 9.3)))
        rim = [gb.verts.new(Vector((AX + 6.6 * cos(a), y + off, 9.3 + 5.4 * sin(a)))) for a in [pi * i / 16 for i in range(17)]]
        for i in range(16):
            gb.faces.new((ctr, rim[i + 1], rim[i]) if flip else (ctr, rim[i], rim[i + 1]))
    yo = y - 0.65 if y < 0 else y + 0.65
    tube(H("Arcade_Gold"), [(AX + 4.0 * cos(a), yo, 4.2 + 4.0 * sin(a)) for a in [pi * i / 16 for i in range(17)]], 0.2, segs=6)
    tube(H("Arcade_Gold"), [(AX + 6.6 * cos(a), yo, 9.3 + 5.4 * sin(a)) for a in [pi * i / 16 for i in range(17)]], 0.2, segs=6)
    star4(H("Arcade_Gold"), Vector((AX, yo, 11.6)), (0, -1 if y < 0 else 1, 0), 1.2, thick=0.08)
    gem(H("Arcade_Gem"), (AX, yo - (0.15 if y < 0 else -0.15), 11.6), 0.3, 0.45, axis=(0, -1 if y < 0 else 1, 0))
# shop fronts along the outer (west) side: striped awnings, crates and flower pots
for k in range(5):
    y = lerp(AY0 + 5, AY1 - 5, k / 4)
    sx = AX - AWID / 2 - 3.0
    box(H("Arcade_Cream"), (sx - 1.5, y, 3.5), (3.0, 9.0, 7.0), bevel=0.06)
    box(H("Arcade_Dark"), (sx + 0.05, y, 2.4), (0.1, 3.2, 4.4), bevel=0)
    for j in range(6):
        col = "Arcade_Pink" if j % 2 == 0 else "Arcade_Yellow"
        placed(H(col), lambda b, j=j: box(b, (0, lerp(-3.6, 3.6, (j + 0.5) / 6), 0), (1.8, 1.2, 0.08), bevel=0), lambda co, sx=sx, y=y: Matrix.Rotation(-0.35, 3, "Y") @ co + Vector((sx + 0.8, y, 5.4)))
    lantern(H("Arcade_Gold"), H("Arcade_Gem"), H("Arcade_Glow"), (sx + 1.5, y + 3.6, 6.4), 1.3)
col_box((AX - AWID / 2 - 4.5, 0, 3.5), (3.0, AY1 - AY0 - 4, 7.0))

# ============================================================== THE INN (north-west) and THE TRADE OFFICE (north-east)


def build_house(b_stone, b_cream, b_wood, b_roof, b_glass, b_gold, b_flower, w, d, floors, roof_h):
    """A half-timbered house centred at the origin, front facing -Y."""
    fh = 4.2
    box(b_stone, (0, 0, fh / 2), (w, d, fh), bevel=0.08)
    box(b_cream, (0, 0, fh + (floors - 1) * fh / 2), (w + 0.6, d + 0.6, (floors - 1) * fh), bevel=0.08)
    for f in range(1, floors):  # timber beams
        z = fh * f
        box(b_wood, (0, -d / 2 - 0.35, z), (w + 0.8, 0.2, 0.35), bevel=0.03)
        for k in range(6):
            x = lerp(-w / 2, w / 2, k / 5)
            box(b_wood, (x, -d / 2 - 0.35, z + fh / 2), (0.3, 0.2, fh), bevel=0.03)
        for k in range(5):  # windows with pink shutters and flower boxes
            x = lerp(-w / 2, w / 2, (k + 0.5) / 5)
            box(b_glass, (x, -d / 2 - 0.36, z + 2.0), (1.4, 0.1, 1.8), bevel=0)
            box(b_gold, (x, -d / 2 - 0.42, z + 1.05), (1.7, 0.12, 0.12), bevel=0.02)
            box(b_flower, (x, -d / 2 - 0.65, z + 0.9), (1.6, 0.5, 0.35), bevel=0.05)
    z0 = fh * floors
    for off, flip in ((-0.3, False), (0.3, True)):  # a steep pink gable roof
        gable_quad(b_roof, [(-w / 2 - 1.0, -d / 2 - 1.0 + off * 0, z0), (w / 2 + 1.0, -d / 2 - 1.0, z0), (w / 2 + 1.0, 0, z0 + roof_h + off), (-w / 2 - 1.0, 0, z0 + roof_h + off)], flip)
        gable_quad(b_roof, [(w / 2 + 1.0, d / 2 + 1.0, z0), (-w / 2 - 1.0, d / 2 + 1.0, z0), (-w / 2 - 1.0, 0, z0 + roof_h + off), (w / 2 + 1.0, 0, z0 + roof_h + off)], flip)
    for s in (-1, 1):
        for off, flip in ((-0.15, s > 0), (0.15, s < 0)):
            gable_quad(b_cream, [(s * (w / 2 + 0.3) + off, -d / 2 - 0.3, z0), (s * (w / 2 + 0.3) + off, d / 2 + 0.3, z0), (s * (w / 2 + 0.3) + off, 0, z0 + roof_h - 0.3)], flip)
    tube(b_gold, [(-w / 2 - 1.0, 0, z0 + roof_h + 0.1), (w / 2 + 1.0, 0, z0 + roof_h + 0.1)], 0.15, segs=5)
    box(b_stone, (w / 3, d / 4, z0 + roof_h * 0.6), (1.4, 1.4, roof_h + 2.0), bevel=0.05)  # chimney
    # the door with a gold frame
    box(b_wood, (0, -d / 2 - 0.05, 1.7), (2.4, 0.2, 3.4), bevel=0.04)
    tube(b_gold, [Vector((p.x, -d / 2 - 0.2, p.z)) for p in arch_outline(0, 2.8, 3.8, 2.4)], 0.12, segs=5)


def house_at(prefix, center, yaw, w, d, floors, roof_h):
    cols = ("Stone", "Cream", "Wood", "Roof", "Glass", "Gold", "Flower")
    tmp = {c: bmesh.new() for c in cols}
    build_house(*(tmp[c] for c in cols), w, d, floors, roof_h)
    xf = frame_at(center, yaw)
    for c, b in tmp.items():
        for v in b.verts:
            v.co = xf(v.co.copy())
        me = bpy.data.meshes.new("tmp_house")
        b.to_mesh(me)
        b.free()
        H(prefix + "_" + c).from_mesh(me)
        bpy.data.meshes.remove(me)


INN = Vector((-50, 47, 0))
INN_YAW = math.atan2(INN.y, INN.x) - pi / 2  # front (-Y) toward the plaza
house_at("Inn", INN, INN_YAW, 18, 11, 3, 6.0)
col_box(tuple(INN + Vector((0, 0, 7))), (18, 11, 14), INN_YAW)
inn_front = INN + Matrix.Rotation(INN_YAW, 3, "Z") @ Vector((0, -6.0, 0))
H.pivot("InnSign", tuple(inn_front + Vector((0, 0, 4.6))))
lantern(H("Inn_Gold"), H("Inn_Gem"), H("Inn_Glow"), tuple(inn_front + Vector((2.0, 0, 4.0))), 1.6)
OFF = Vector((50, 47, 0))
OFF_YAW = math.atan2(OFF.y, OFF.x) - pi / 2
house_at("Office", OFF, OFF_YAW, 12, 10, 2, 5.0)
col_box(tuple(OFF + Vector((0, 0, 6))), (12, 10, 12), OFF_YAW)
otw = OFF + Matrix.Rotation(OFF_YAW, 3, "Z") @ Vector((7.5, 2.0, 0))
tower("OfficeTower", tuple(otw), 3.0, 18, 8)
# the office's big gold compass clock face over its door
ofront = OFF + Matrix.Rotation(OFF_YAW, 3, "Z") @ Vector((0, -5.4, 6.4))
fn = (Matrix.Rotation(OFF_YAW, 3, "Z") @ Vector((0, -1, 0)))
ring(H("Office_Gold"), ofront, tuple(fn), 1.8, 0.2, n=28, segs=6)
disc(H("Office_Cream"), ofront - fn * 0.05, tuple(fn), 1.75, 0.1, n=28)
star4(H("Office_Gold"), ofront + fn * 0.1, tuple(fn), 1.5, thick=0.08, inner=0.25)
gem(H("Office_Gem"), ofront + fn * 0.2, 0.25, 0.35, axis=tuple(fn))

# ============================================================== STORAGE AND LOADING (east)
for k, (y, w) in enumerate(((-16, 14), (14, 14))):
    c = Vector((66, y, 0))
    sb = "Store"
    box(H(sb + "_Wood"), c + Vector((0, 0, 4.0)), (12, w, 8.0), bevel=0.08)
    box(H(sb + "_Stone"), c + Vector((0, 0, 0.6)), (12.6, w + 0.6, 1.2), bevel=0.06)
    for off, flip in ((-0.3, False), (0.3, True)):
        gable_quad(H(sb + "_Roof"), [(c.x - 6.8, c.y - w / 2 - 0.8, 8.0), (c.x - 6.8, c.y + w / 2 + 0.8, 8.0), (c.x + off, c.y + w / 2 + 0.8, 12.5), (c.x + off, c.y - w / 2 - 0.8, 12.5)], not flip)
        gable_quad(H(sb + "_Roof"), [(c.x + 6.8, c.y + w / 2 + 0.8, 8.0), (c.x + 6.8, c.y - w / 2 - 0.8, 8.0), (c.x + off, c.y - w / 2 - 0.8, 12.5), (c.x + off, c.y + w / 2 + 0.8, 12.5)], not flip)
    for s in (-1, 1):
        for off, flip in ((-0.15, s > 0), (0.15, s < 0)):
            gable_quad(H(sb + "_Cream"), [(c.x - 6.0, c.y + s * (w / 2 + 0.05) + off, 8.0), (c.x + 6.0, c.y + s * (w / 2 + 0.05) + off, 8.0), (c.x, c.y + s * (w / 2 + 0.05) + off, 12.3)], flip)
    # big barn doors facing the plaza (west) with gold X braces, and a star roundel
    dx = c.x - 6.05
    box(H(sb + "_Pink"), (dx, c.y, 3.2), (0.2, 6.0, 6.4), bevel=0.05)
    for s in (-1, 1):
        tube(H(sb + "_Gold"), [(dx - 0.12, c.y - 2.8, 0.3 + (3.0 if s > 0 else 0)), (dx - 0.12, c.y + 2.8, 3.3 - (3.0 if s > 0 else 0))], 0.1, segs=4)
        tube(H(sb + "_Gold"), [(dx - 0.12, c.y - 2.8, 3.4 + (3.0 if s > 0 else 0)), (dx - 0.12, c.y + 2.8, 6.4 - (3.0 if s > 0 else 0))], 0.1, segs=4)
    ring(H(sb + "_Gold"), (dx - 0.1, c.y, 10.0), (-1, 0, 0), 1.0, 0.12, n=18, segs=4)
    star4(H(sb + "_Gold"), Vector((dx - 0.15, c.y, 10.0)), (-1, 0, 0), 0.8, thick=0.06)
    col_box(tuple(c + Vector((0, 0, 6.0))), (12.6, w + 0.6, 12.0))
# crates, barrels, sacks and a wooden loading crane between the warehouses
for k in range(14):
    p = Vector((random.uniform(52, 60), random.uniform(-26, 26), 0))
    if abs(p.y) < AV + 1:
        continue
    s_ = random.uniform(0.9, 1.4)
    if k % 3 == 0:
        lathe(H("Deco_Wood"), [(0.5 * s_, 0), (0.62 * s_, 0.7 * s_), (0.5 * s_, 1.4 * s_)], segs=12, cx=p.x, cy=p.y)
        for z in (0.25, 1.15):
            lathe(H("Deco_Dark"), [(0.53 * s_, z * s_ - 0.05), (0.6 * s_, z * s_), (0.53 * s_, z * s_ + 0.05)], segs=12, cx=p.x, cy=p.y)
    elif k % 3 == 1:
        box(H("Deco_Wood"), p + Vector((0, 0, 0.6 * s_)), (1.2 * s_, 1.2 * s_, 1.2 * s_), bevel=0.05)
        box(H("Deco_Pink"), p + Vector((0, -0.62 * s_, 0.6 * s_)), (0.5 * s_, 0.04, 0.5 * s_), bevel=0)
    else:
        ell(H("Deco_Cream"), p + Vector((0, 0, 0.55)), (0.55, 0.45, 0.6), useg=10, vseg=6)
crane = Vector((60, 0, 0))
tube(H("Deco_Wood"), [crane + Vector((0, 8, 0)), crane + Vector((0, 8, 9))], 0.4, segs=8)
tube(H("Deco_Wood"), [crane + Vector((0, 8, 8.5)), crane + Vector((-4, 8, 9.2))], 0.3, segs=8)
tube(H("Deco_Rope"), [crane + Vector((-3.8, 8, 9.0)), crane + Vector((-3.8, 8, 5.0))], 0.06, segs=4)
box(H("Deco_Wood"), crane + Vector((-3.8, 8, 4.4)), (1.4, 1.4, 1.2), bevel=0.05)

# ============================================================== THE CARAVAN ARRIVAL BAY (south-east)
BAY = Vector((36, -62, 0))
for x in (-8, 0, 8):
    for y in (-5, 5):
        tube(H("Bay_Wood"), [BAY + Vector((x, y, 0)), BAY + Vector((x, y, 7.5))], 0.35, segs=8)
for off, flip in ((-0.2, False), (0.2, True)):
    gable_quad(H("Bay_Roof"), [(BAY.x - 9.5, BAY.y - 6.5, 7.2), (BAY.x + 9.5, BAY.y - 6.5, 7.2), (BAY.x + 9.5, BAY.y, 10.0 + off), (BAY.x - 9.5, BAY.y, 10.0 + off)], flip)
    gable_quad(H("Bay_Roof"), [(BAY.x + 9.5, BAY.y + 6.5, 7.2), (BAY.x - 9.5, BAY.y + 6.5, 7.2), (BAY.x - 9.5, BAY.y, 10.0 + off), (BAY.x + 9.5, BAY.y, 10.0 + off)], flip)
tube(H("Bay_Gold"), [(BAY.x - 9.5, BAY.y, 10.1), (BAY.x + 9.5, BAY.y, 10.1)], 0.15, segs=5)
for x in (-8, 8):
    tube(H("Bay_Wood"), [BAY + Vector((x, -5, 7.4)), BAY + Vector((x, 5, 7.4))], 0.3, segs=6)
for k in range(5):  # hay bales, a water trough, crates
    p = BAY + Vector((lerp(-7, 7, k / 4), 4.5, 0))
    box(H("Bay_Hay"), p + Vector((0, 0, 0.55)), (1.8, 1.1, 1.1), bevel=0.15)
box(H("Bay_Wood"), BAY + Vector((-6, -3, 0.5)), (3.0, 1.0, 1.0), bevel=0.05)
box(H("Bay_Water"), BAY + Vector((-6, -3, 0.95)), (2.6, 0.7, 0.1), bevel=0)
banner("Bay_Pink", "Bay_Gold", BAY + Vector((0, -6.6, 7.0)), 0.0, 2.4, 3.2)
H.pivot("BaySign", tuple(BAY + Vector((0, -6.8, 8.6))))
# the caravan's road in: from the far end of the causeway, through the gate, round into the bay
H.pivot("Path1", (0, -150, 0))
H.pivot("Path2", (0, -112, 0))
H.pivot("Path3", (0, -86, 0))
H.pivot("Path4", (0, -70, 0))
H.pivot("Path5", (14, -62, 0))
H.pivot("CaravanStop", (30, -62, 0))
H.pivot("CaravanFace", (60, -62, 0))   # the caravan faces this way when parked
H.pivot("Arrive", (30, -70, 0))        # where you step off (beside the caravan's back door)
H.pivot("Exit", (24, -66, 0))          # Lirien stands here, by her caravan

# ============================================================== THE CAUSEWAY (the road in from the sky)
for k in range(13):
    y = -92 - 5 * k
    box(H("Road_Stone"), (0, y, -0.5), (12, 5.2, 1.0), bevel=0.05)
    for s in (-1, 1):
        box(H("Road_Cream"), (s * 6.4, y, 0.6), (0.6, 5.2, 1.2), bevel=0.05)
        if k % 3 == 0:
            lamp_post((s * 6.4, y, 1.2), 0.9)
    tube(H("Road_Stone"), [(0, y, -1.0), (0, y, -4.0 - 2.0 * (k % 2))], 3.0, segs=8, radfn=lambda u: 1 - 0.8 * u)
box(H("Road_Stone"), (0, -160, -0.5), (20, 16, 1.0), bevel=0.1)  # a landing at the far end
col_box((0, -125, -0.5), (12, 70, 1.0))
col_box((0, -160, -0.5), (20, 16, 1.0))
for s in (-1, 1):
    col_box((s * 6.4, -122, 2.0), (0.8, 62, 4.0))

# ============================================================== GARDENS (south-west), TREES, LAMPS, BUNTING
GD = Vector((-38, -60, 0))
lathe(H("Garden_Cream"), [(4.4, 0), (4.4, 0.8), (4.0, 0.9)], segs=24, cx=GD.x, cy=GD.y)  # gazebo plinth
for k in range(6):
    a = 2 * pi * k / 6
    tube(H("Garden_White"), [GD + Vector((3.8 * cos(a), 3.8 * sin(a), 0.8)), GD + Vector((3.8 * cos(a), 3.8 * sin(a), 6.0))], 0.25, segs=8)
lathe(H("Garden_Pink"), [(4.8, 6.0), (4.2, 7.0), (2.5, 8.6), (0.3, 9.6)], segs=24, cx=GD.x, cy=GD.y)
finial(H("Garden_Gold"), H("Garden_Gem"), H("Garden_Pink"), GD + Vector((0, 0, 9.5)), 0.8, flag=False)
col_box((GD.x, GD.y, 0.45), (8.8, 8.8, 0.9))
for k in range(10):  # flower beds around the garden
    a = 2 * pi * k / 10
    p = GD + Vector((8 * cos(a), 8 * sin(a), 0))
    ell(H("Flora_Leaf"), p + Vector((0, 0, 0.3)), (1.5, 1.0, 0.6), useg=10, vseg=6)
    for j in range(4):
        ell(H("Flora_Flower" if j % 2 else "Flora_Yellow"), p + Vector((0.5 * cos(j * 1.7), 0.5 * sin(j * 1.7), 0.8)), (0.3, 0.3, 0.22), useg=6, vseg=4)
TREES = [(-30, -48), (-50, -66), (-24, -70), (-58, -40), (58, -40), (-70, 30), (70, 34), (-28, 78), (28, 78), (-78, -14), (78, -6), (16, -80)]
for i, (x, y) in enumerate(TREES):
    cherry_tree((x, y, 0), random.uniform(0.85, 1.15), i)
    col_box((x, y, 2.5), (1.4, 1.4, 5.0))
LAMPS = []
for yaw in (0, pi / 2, pi, 3 * pi / 2):
    for k in range(3):
        for s in (-1, 1):
            d = Vector((sin(yaw), -cos(yaw), 0))
            nrm = Vector((cos(yaw), sin(yaw), 0))
            p = d * (52 + 11 * k) + nrm * s * (AV + 0.6)
            if p.y < -80 or abs(p.x) > 82:
                continue
            LAMPS.append(p)
            lamp_post(tuple(p), 1.0)
for k in range(12):  # lamps around the plaza ring
    a = 2 * pi * (k + 0.5) / 12
    p = Vector((30.8 * cos(a), 30.8 * sin(a), 0))
    lamp_post(tuple(p), 0.9)
    LAMPS.append(p)
for yaw in (0, pi / 2, pi, 3 * pi / 2):  # bunting strung across each avenue
    d = Vector((sin(yaw), -cos(yaw), 0))
    nrm = Vector((cos(yaw), sin(yaw), 0))
    for k in range(2):
        r = 55 + 11 * k
        a = d * r + nrm * (AV + 0.6) + Vector((0, 0, 5.6))
        b = d * r - nrm * (AV + 0.6) + Vector((0, 0, 5.6))
        bunting(a, b, 1.2, 10)
for k in range(12):  # and in a ring of swags between the plaza lamps
    a0 = 2 * pi * (k + 0.5) / 12
    a1 = 2 * pi * (k + 1.5) / 12
    bunting((30.8 * cos(a0), 30.8 * sin(a0), 5.4), (30.8 * cos(a1), 30.8 * sin(a1), 5.4), 1.4, 9, grp="BuntingB")
# planters with pink flowers along the hall's front and the ring street
for k in range(16):
    a = 2 * pi * k / 16 + 0.1
    if any(abs(((a - radians(t)) + pi) % (2 * pi) - pi) < 0.12 for t in (90, 180, 270, 0)):
        continue
    p = Vector((47.5 * cos(a), 47.5 * sin(a), 0))
    box(H("Flora_Stone"), p + Vector((0, 0, 0.45)), (2.4, 1.2, 0.9), bevel=0.06)
    ell(H("Flora_Leaf"), p + Vector((0, 0, 1.0)), (1.2, 0.6, 0.45), useg=8, vseg=5)
    for j in range(3):
        ell(H("Flora_Flower"), p + Vector((lerp(-0.8, 0.8, j / 2), 0, 1.35)), (0.35, 0.35, 0.25), useg=6, vseg=4)

# waterfalls pouring off the island's edge (the game draws the falling water)
for k, deg in enumerate((70, 150, 215, 290)):
    a = radians(deg)
    p = Vector((ISLAND_R * cos(a), ISLAND_R * sin(a), 0))
    H.pivot(f"Fall{k + 1}Top", tuple(p * 1.005 + Vector((0, 0, -0.5))))
    H.pivot(f"Fall{k + 1}Bot", tuple(p * 1.06 + Vector((0, 0, -40))))
H.pivot("Origin", (0, 0, 0))

# ============================================================== THE PLAYER STALL (separate kit)
S = Kit("MarketStallKit")
SW, SD = 8.4, 4.6     # width (x), depth (y); front is -Y
CZ = 2.6             # counter top
# a wooden platform and a gold-trimmed counter
box(S("Stall_Wood"), (0, 0, 0.18), (SW + 0.6, SD + 0.6, 0.36), bevel=0.05)
box(S("Stall_Cream"), (0, -SD / 2 + 0.75, CZ / 2 + 0.18), (SW, 1.5, CZ - 0.36), bevel=0.06)
box(S("Stall_Wood"), (0, -SD / 2 + 0.75, CZ + 0.05), (SW + 0.3, 1.8, 0.2), bevel=0.04)
tube(S("Stall_Gold"), [(-SW / 2, -SD / 2 - 0.02, CZ - 0.1), (SW / 2, -SD / 2 - 0.02, CZ - 0.1)], 0.06, segs=5)
tube(S("Stall_Gold"), [(-SW / 2, -SD / 2 - 0.02, 0.5), (SW / 2, -SD / 2 - 0.02, 0.5)], 0.06, segs=5)
for k in range(4):  # pink front panels with gold stars
    x = lerp(-SW / 2, SW / 2, (k + 0.5) / 4)
    box(S("Stall_Pink"), (x, -SD / 2 - 0.02, 1.45), (SW / 4 - 0.4, 0.06, 1.6), bevel=0.02)
    star4(S("Stall_Gold"), Vector((x, -SD / 2 - 0.08, 1.45)), (0, -1, 0), 0.4, thick=0.04)
# four display cushions on gold stands along the counter (the Peps for sale sit here)
SPOTS = []
for k in range(4):
    x = lerp(-SW / 2 + 1.05, SW / 2 - 1.05, k / 3)
    p = Vector((x, -SD / 2 + 0.75, CZ + 0.15))
    lathe(S("Stall_Gold"), [(0.55, p.z), (0.42, p.z + 0.1), (0.2, p.z + 0.25), (0.25, p.z + 0.5), (0.7, p.z + 0.6)], segs=16, cx=p.x, cy=p.y)
    ell(S("Stall_Plush"), p + Vector((0, 0, 0.75)), (0.85, 0.85, 0.25), useg=16, vseg=8)
    SPOTS.append(p + Vector((0, 0, 1.0)))
for i, p in enumerate(SPOTS):
    S.pivot(f"Spot{i + 1}", tuple(p))
# shelves at the back with crates and baskets of goods
box(S("Stall_Wood"), (0, SD / 2 - 0.4, 2.4), (SW, 0.8, 4.8), bevel=0.05)
for z in (1.6, 3.0):
    box(S("Stall_Cream"), (0, SD / 2 - 0.95, z), (SW - 0.4, 0.6, 0.12), bevel=0.02)
    for k in range(6):
        x = lerp(-SW / 2 + 0.8, SW / 2 - 0.8, k / 5)
        if k % 2 == 0:
            box(S("Stall_Brown"), (x, SD / 2 - 0.95, z + 0.35), (0.7, 0.5, 0.55), bevel=0.04)
        else:
            gem(S("Stall_Gem"), (x, SD / 2 - 0.95, z + 0.4), 0.15, 0.3)
# posts and the striped awning, scalloped edge, pennants and crystal lanterns
for x in (-SW / 2, SW / 2):
    for y in (-SD / 2 - 0.2, SD / 2 - 0.1):
        tube(S("Stall_Wood"), [(x, y, 0.36), (x, y, 7.0 if y > 0 else 6.2)], 0.18, segs=8)
        lathe(S("Stall_Gold"), [(0.22, 0.36), (0.26, 0.5), (0.22, 0.64)], segs=10, cx=x, cy=y)


def awn(u, v, grow=0.0):  # high enough that the awning never hides the Peps on the cushions
    return (lerp(-SW / 2 - 0.5, SW / 2 + 0.5, u), lerp(SD / 2 + 0.3, -SD / 2 - 1.3, v), 7.2 - 1.4 * v - 0.25 * sin(pi * v) + grow)


NS = 8
for k in range(NS):
    col = "Stall_StripeA" if k % 2 == 0 else "Stall_StripeB"
    solid_sheet(S(col), lambda u, v, k=k: awn(lerp(k / NS, (k + 1) / NS, u), v), 2, 8, 0.06)
for k in range(12):
    u = (k + 0.5) / 12
    p = Vector(awn(u, 1.0))
    ell(S("Stall_StripeA" if (int(u * NS)) % 2 == 0 else "Stall_StripeB"), p + Vector((0, -0.02, -0.24)), (0.36, 0.06, 0.26), useg=10, vseg=6)
tube(S("Stall_Gold"), [awn(i / 16, 1.0, 0.05) for i in range(17)], 0.06, segs=5)
for x in (-SW / 2 - 0.3, SW / 2 + 0.3):
    lantern(S("Stall_Gold"), S("Stall_Gem"), S("Stall_Glow"), (x, -SD / 2 - 1.1, 5.9), 1.3)
for x in (-SW / 2, SW / 2):  # pennants on top of the back posts
    tube(S("Stall_Gold"), [(x, SD / 2 - 0.1, 7.0), (x, SD / 2 - 0.1, 8.4)], 0.05, segs=5)
    pf = S("Stall_StripeA")
    for off, flip in ((-0.02, False), (0.02, True)):
        a_ = pf.verts.new(Vector((x, SD / 2 - 0.1 + off, 8.35)))
        b_ = pf.verts.new(Vector((x, SD / 2 - 0.1 + off, 7.8)))
        c_ = pf.verts.new(Vector((x + (1.2 if x < 0 else -1.2), SD / 2 - 0.1 + off, 8.05)))
        pf.faces.new((a_, c_, b_) if flip else (a_, b_, c_))
# the owner's name board standing up on the awning's front edge (the game writes the name on it)
front_z = Vector(awn(0.5, 1.0)).z
NB = Vector((0, -SD / 2 - 1.1, front_z + 0.75))
box(S("Stall_Cream"), NB, (4.6, 0.14, 1.1), bevel=0.04)
tube(S("Stall_Gold"), [NB + Vector((-2.35, -0.09, 0.57)), NB + Vector((2.35, -0.09, 0.57)), NB + Vector((2.35, -0.09, -0.57)), NB + Vector((-2.35, -0.09, -0.57)), NB + Vector((-2.35, -0.09, 0.57))], 0.06, segs=4)
star4(S("Stall_Gold"), NB + Vector((0, -0.05, 0.85)), (0, -1, 0), 0.4, thick=0.04)
for x in (-1.9, 1.9):
    tube(S("Stall_Gold"), [NB + Vector((x, 0.05, -0.55)), NB + Vector((x, 0.05, -0.95))], 0.05, segs=4)
S.pivot("Sign", tuple(NB + Vector((0, -0.07, 0))))
S.pivot("Owner", (0, SD / 2 - 1.6, 0.36))
S.pivot("Origin", (0, 0, 0))

# ============================================================== build, export, preview
H.build(flat_suffixes=("_Gem", "_Crystal"))
S.build(flat_suffixes=("_Gem",))
big = [(n, sum(len(p.vertices) - 2 for p in o.data.polygons)) for n, o in H.objs.items()]
big = [b for b in big if b[1] > 19000]
print("OVER_LIMIT", big)
print("COLLIDERS", COLN[0])
H.export(os.path.join(ART, "HubKit.glb"))
S.export(os.path.join(ART, "MarketStallKit.glb"))

PAL = {
    "Grass": (196, 218, 128), "Rock": (196, 156, 144), "Stone": (226, 206, 196), "Moss": (140, 186, 98), "Flower": (255, 140, 182),
    "Paving": (238, 214, 190), "Pink": (238, 118, 168), "Rose": (226, 92, 150), "Gold": (238, 188, 78), "Water": (130, 214, 236),
    "Crystal": (255, 132, 210), "Gem": (255, 132, 210), "Cream": (255, 244, 230), "White": (255, 252, 248), "Roof": (232, 112, 158),
    "Dark": (120, 70, 80), "Glass": (200, 236, 255), "Wood": (176, 120, 86), "Hay": (240, 210, 120), "Yellow": (255, 214, 104),
    "Leaf": (126, 186, 110), "Bark": (140, 96, 80), "Blossom": (255, 166, 200), "Light": (255, 206, 226), "Rope": (220, 200, 160),
    "Glow": (255, 224, 150), "Brown": (160, 104, 76), "Plush": (255, 200, 222), "StripeA": (240, 120, 170), "StripeB": (255, 220, 120),
    "Box": (255, 0, 0),
}
H.paint(PAL, emissive=("Gem", "Crystal", "Glow"), glass=("Glass", "Water"))
S.paint(PAL, emissive=("Gem", "Glow"))
for n, o in H.objs.items():
    if n.endswith("_Box"):
        o.hide_render = True
shoot = render_rig(0)
hobjs = [o for n, o in H.objs.items() if not n.endswith("_Box")]
sobjs = list(S.objs.values())
cam = bpy.context.scene.camera
cam.data.clip_end = 2000


def far(d, t, k=250):  # ortho framing ignores distance: back the camera out of the scene
    d = Vector(d).normalized()
    return tuple(Vector(t) + d * k)


shoot((0.0, -0.001, 1), far((0, -0.001, 1), (0, -20, 0)), 260, os.path.join(PREVIEW, "hub_top.png"), res=(900, 900), show=hobjs)
shoot((0.35, -1, 0.55), far((0.35, -1, 0.55), (0, -10, 0)), 200, os.path.join(PREVIEW, "hub_persp.png"), res=(1200, 800), show=hobjs)
shoot((0.2, -1, 0.25), far((0.2, -1, 0.25), (0, 40, 12)), 90, os.path.join(PREVIEW, "hub_hall.png"), res=(1200, 700), show=hobjs)
shoot((0.1, -1, 0.15), far((0.1, -1, 0.15), (0, -88, 12)), 60, os.path.join(PREVIEW, "hub_gate.png"), res=(1000, 700), show=hobjs)
for o in sobjs:
    o.location = (300, 0, 0)
shoot((0.4, -1, 0.35), (300, 0, 3.4), 13, os.path.join(PREVIEW, "stall.png"), res=(900, 700), show=sobjs)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "HubKit.blend"))
print("ALL_DONE")
