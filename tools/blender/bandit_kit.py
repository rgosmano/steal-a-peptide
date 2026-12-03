# The Bead Bandit: a hooded candy rogue (from the user's character sheet), built as rigid
# body pieces for code-driven animation in Roblox.
# Run headless:  blender -b --factory-startup -P tools/blender/bandit_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/BanditKit.glb, art/BanditKit.blend and preview renders.
#
# Every mesh is ONE colour, named <Bone>_<Colour> (the game tints by the colour suffix and moves
# each piece with its bone). Tiny "Pivot_<Bone>" cubes mark each joint; "Pivot_Origin" is the
# point between the feet. Facing -Y (Roblox LookVector), Z up, 1 unit = 1 stud.
# Left/right are HER left/right: her left is +X here.
# Kid-friendly by design: no dagger, no potion bottle (project theme rules), modest outfit.
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix
from math import sin, cos, pi

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = argv[0] if argv else os.getcwd()
PREVIEW = argv[1] if len(argv) > 1 else os.path.join(ROOT, "art")
ART = os.path.join(ROOT, "art")
os.makedirs(PREVIEW, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
KIT = bpy.data.collections.new("BanditKit")
scene.collection.children.link(KIT)

BMS = {}


def B(name):
    if name not in BMS:
        BMS[name] = bmesh.new()
    return BMS[name]


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return a + (b - a) * t


# ------------------------------------------------------------------ primitives
def lathe(bm, prof, segs=24, cx=0.0, cy=0.0, ys=1.0, cap=True, wave=None):
    rings = []
    for r, z in prof:
        ring = []
        for i in range(segs):
            a = 2 * pi * i / segs
            rr = r + (wave(a, z) if wave else 0.0)
            ring.append(bm.verts.new((cx + rr * cos(a), cy + rr * sin(a) * ys, z)))
        rings.append(ring)
    for j in range(len(rings) - 1):
        for i in range(segs):
            bm.faces.new((rings[j][i], rings[j][(i + 1) % segs], rings[j + 1][(i + 1) % segs], rings[j + 1][i]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def tube(bm, pts, rad, segs=10, closed=False, radfn=None, flat=1.0, cap=True):
    pts = [Vector(p) for p in pts]
    n = len(pts)
    tans = []
    for i in range(n):
        if closed:
            a, b = pts[(i - 1) % n], pts[(i + 1) % n]
        else:
            a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
        tans.append((b - a).normalized())
    t0 = tans[0]
    up = Vector((0, 0, 1)) if abs(t0.z) < 0.9 else Vector((1, 0, 0))
    nrm = t0.cross(up).normalized()
    rings = []
    for i in range(n):
        t = tans[i]
        nrm = (nrm - t * nrm.dot(t)).normalized()
        bi = t.cross(nrm)
        r = rad * (radfn(i / (n - 1)) if radfn else 1.0)
        rings.append([bm.verts.new(pts[i] + nrm * (cos(2 * pi * k / segs) * r * flat) + bi * (sin(2 * pi * k / segs) * r)) for k in range(segs)])
    last = n if closed else n - 1
    for j in range(last):
        r0, r1 = rings[j], rings[(j + 1) % n]
        for k in range(segs):
            bm.faces.new((r0[k], r0[(k + 1) % segs], r1[(k + 1) % segs], r1[k]))
    if cap and not closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def ell(bm, center, radii, axes=None, useg=20, vseg=12, post=None):
    """Ellipsoid; axes = (ax, ay, az) unit vectors (default world)."""
    res = bmesh.ops.create_uvsphere(bm, u_segments=useg, v_segments=vseg, radius=1.0)
    ax, ay, az = axes if axes else (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
    c = Vector(center)
    for v in res["verts"]:
        p = v.co.copy()
        v.co = c + ax * (p.x * radii[0]) + ay * (p.y * radii[1]) + az * (p.z * radii[2])
        if post:
            v.co = Vector(post(v.co))


def frame_from(axis):
    """Orthonormal axes with `az` along `axis`."""
    az = Vector(axis).normalized()
    ref = Vector((0, 1, 0)) if abs(az.y) < 0.9 else Vector((1, 0, 0))
    ax = ref.cross(az).normalized()
    ay = az.cross(ax)
    return ax, ay, az


def gem(bm, center, rx, rz, axis=(0, 0, 1)):
    """Long faceted diamond (pendant / brooch)."""
    ax, ay, az = frame_from(axis)
    c = Vector(center)
    top = bm.verts.new(c + az * rz)
    bot = bm.verts.new(c - az * rz * 1.5)
    ring = [bm.verts.new(c + (ax * cos(2 * pi * i / 6) + ay * sin(2 * pi * i / 6)) * rx) for i in range(6)]
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((ring[i], ring[j], top))
        bm.faces.new((ring[j], ring[i], bot))


def star4(bm, center, normal, size, thick=0.02, rot=0.0, inner=0.3):
    """Flat 4-point sparkle star (the gold motif all over her clothes)."""
    ax, ay, az = frame_from(normal)
    c = Vector(center)
    pts = []
    for i in range(8):
        a = rot + pi / 2 * (i // 2) + (pi / 4 if i % 2 else 0)
        r = size if i % 2 == 0 else size * inner
        pts.append(ax * cos(a) * r + ay * sin(a) * r)
    front = [bm.verts.new(c + p + az * thick) for p in pts]
    back = [bm.verts.new(c + p - az * thick * 0.2) for p in pts]
    fc = bm.verts.new(c + az * thick * 1.6)
    for i in range(8):
        j = (i + 1) % 8
        bm.faces.new((front[i], front[j], fc))
        bm.faces.new((front[j], front[i], back[i], back[j]))
    bm.faces.new(list(reversed(back)))


def box(bm, center, size, bevel=0.03):
    res = bmesh.ops.create_cube(bm, size=1.0)
    vs = res["verts"]
    for v in vs:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(center)
    if bevel > 0:
        edges = list({e for v in vs for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges + vs, offset=bevel, segments=2, affect="EDGES", profile=0.5)


def solid_sheet(bm, fn, nu, nv, thick, closed_u=False):
    """Thin solid surface from fn(u, v) -> point (both faces render; MeshParts are one-sided)."""
    nU = nu if closed_u else nu + 1
    P = [[Vector(fn(i / nu, j / nv)) for i in range(nU)] for j in range(nv + 1)]

    def normal(j, i):
        a = P[j][(i + 1) % nU] if (closed_u or i + 1 < nU) else P[j][i]
        b = P[j][(i - 1) % nU] if (closed_u or i - 1 >= 0) else P[j][i]
        c = P[min(j + 1, nv)][i]
        d = P[max(j - 1, 0)][i]
        n = (a - b).cross(c - d)
        return n.normalized() if n.length > 1e-9 else Vector((0, 0, 1))

    outer = [[bm.verts.new(P[j][i]) for i in range(nU)] for j in range(nv + 1)]
    inner = [[bm.verts.new(P[j][i] - normal(j, i) * thick) for i in range(nU)] for j in range(nv + 1)]
    cols = nU if closed_u else nU - 1
    for j in range(nv):
        for i in range(cols):
            i2 = (i + 1) % nU
            bm.faces.new((outer[j][i], outer[j][i2], outer[j + 1][i2], outer[j + 1][i]))
            bm.faces.new((inner[j][i], inner[j + 1][i], inner[j + 1][i2], inner[j][i2]))
    for i in range(cols):
        i2 = (i + 1) % nU
        for j in (0, nv):
            bm.faces.new((outer[j][i], outer[j][i2], inner[j][i2], inner[j][i]))
    if not closed_u:
        for j in range(nv):
            for i in (0, nU - 1):
                bm.faces.new((outer[j][i], outer[j + 1][i], inner[j + 1][i], inner[j][i]))
    return P


def edge_pts(fn, nu, v, grow_fn=None, closed=False):
    n = nu if closed else nu + 1
    return [fn(i / nu, v) for i in range(n)]


SIDES = {"L": 1.0, "R": -1.0}  # her left is +X

# ================================================================== HEAD (pivot: neck)
HZ = 5.55  # head centre
HRAD = (0.5, 0.48, 0.58)


def face_taper(co):
    # narrower, softer chin
    k = max(0.0, (HZ - co.z) / HRAD[2])
    s = 1.0 - 0.22 * k ** 1.6
    return (co.x * s, co.y * s, co.z)


ell(B("Head_Skin"), (0, 0, HZ), HRAD, useg=28, vseg=18, post=face_taper)
# ears (mostly under hair)
for s in SIDES.values():
    ell(B("Head_Skin"), (s * 0.48, 0.02, 5.5), (0.06, 0.1, 0.13))

# eyes: gold iris, dark pupil, white shine, dark lash line
for s in SIDES.values():
    ex, ez = s * 0.19, 5.6
    ell(B("Head_Eye"), (ex, -0.425, ez), (0.105, 0.035, 0.125), useg=16, vseg=10)
    ell(B("Head_Dark"), (ex + s * 0.005, -0.452, ez - 0.01), (0.055, 0.02, 0.075), useg=12, vseg=8)
    ell(B("Head_White"), (ex - s * 0.035, -0.47, ez + 0.05), (0.032, 0.012, 0.032), useg=10, vseg=6)
    lash = []
    for k in range(9):
        t = k / 8
        a = lerp(-0.25, 1.25, t) * pi / 2  # inner corner -> outer corner arc
        x = ex - s * 0.11 * cos(a + 0.35) + s * 0.03 * t
        z = ez + 0.115 * sin(a + 0.35) + 0.03 * t * t
        lash.append((x, -0.45 + 0.02 * t, z))
    tube(B("Head_Dark"), lash, 0.022, segs=6, radfn=lambda t: 0.5 + 0.7 * t, flat=0.5)
    # a little flick at the outer corner
    tube(B("Head_Dark"), [lash[-1], (lash[-1][0] + s * 0.05, lash[-1][1] + 0.02, lash[-1][2] + 0.03)], 0.02, segs=6, radfn=lambda t: 1 - 0.7 * t)


# mask over the nose and mouth (with a gold top edge and a star)
def mask_pt(u, v, grow=0.0):
    a = lerp(-1.32, 1.32, u)
    z = lerp(5.47, 4.99, v)
    k = max(0.0, (HZ - z) / HRAD[2])
    s = (1.0 - 0.22 * k ** 1.6) * math.sqrt(max(0.0, 1 - ((z - HZ) / HRAD[2]) ** 2))
    g = 1.06 + grow
    return (g * HRAD[0] * s * sin(a), -g * HRAD[1] * s * cos(a) - 0.01, z)


solid_sheet(B("Head_Magenta"), mask_pt, 24, 8, 0.025)
tube(B("Head_Gold"), edge_pts(lambda u, v: mask_pt(u, v, 0.03), 24, 0.0), 0.018, segs=6)
star4(B("Head_Gold"), mask_pt(0.72, 0.5, 0.06), Vector(mask_pt(0.72, 0.5)) - Vector((0, 0, 5.2)), 0.07)
star4(B("Head_Gold"), mask_pt(0.28, 0.5, 0.06), Vector(mask_pt(0.28, 0.5)) - Vector((0, 0, 5.2)), 0.07)

# hood: frames the face, reaches down the back of the neck
HC = Vector((0, 0.06, 5.62))
HOOD = (0.66, 0.68, 0.72)


def hood_pmax(a):
    return lerp(2.45, 1.02, smoothstep(0.55 * pi, 0.93 * pi, abs(a)))


def hood_pt(u, v, grow=0.0):
    a = -pi + 2 * pi * u
    p = 0.04 + (hood_pmax(a) - 0.04) * v
    flare = 1 + 0.2 * smoothstep(1.5, 2.45, p)
    return (
        (HOOD[0] + grow) * sin(p) * sin(a) * flare,
        HC.y + (HOOD[1] + grow) * sin(p) * cos(a) * flare,
        HC.z + (HOOD[2] + grow) * cos(p),
    )


solid_sheet(B("Head_Magenta"), hood_pt, 48, 16, 0.04, closed_u=True)
# yellow lining: frames her face like on the sheet
solid_sheet(B("Head_Yellow"), lambda u, v: hood_pt(u, min(v * 1.005, 1.0), -0.05), 48, 16, 0.02, closed_u=True)
tube(B("Head_Yellow"), edge_pts(lambda u, v: hood_pt(u, v, -0.02), 64, 1.0, closed=True), 0.075, segs=10, closed=True, flat=0.7)
tube(B("Head_Gold"), edge_pts(lambda u, v: hood_pt(u, v, 0.03), 64, 0.985, closed=True), 0.028, segs=6, closed=True)
for s in SIDES.values():
    u = 0.5 + s * 0.25
    p = Vector(hood_pt(u, 0.55, 0.012))
    star4(B("Head_Gold"), p, p - HC, 0.17)
    p2 = Vector(hood_pt(0.5 + s * 0.12, 0.35, 0.012))
    star4(B("Head_Gold"), p2, p2 - HC, 0.09, rot=pi / 4)
# droopy hood point with a gem on the end
tip = [(0, 0.2, 6.28), (0, 0.5, 6.45), (0, 0.82, 6.42), (0, 1.03, 6.2), (0, 1.1, 5.95)]
tube(B("Head_Magenta"), tip, 0.26, segs=14, radfn=lambda t: max(0.14, 1 - 0.86 * t))
ell(B("Head_Gold"), (0, 1.1, 5.9), (0.06, 0.06, 0.05))
gem(B("Head_Gem"), (0, 1.1, 5.78), 0.06, 0.09)

# hair: a cap under the hood, side-swept bangs, cheek locks, a braid with a yellow bow, a long lock
bm = B("Head_Hair")
ell(bm, (0, 0.04, 5.62), (0.54, 0.54, 0.62), useg=28, vseg=16)
# fringe: one sheet over the forehead, cut into pointed locks
def fringe_pt(u, v, grow=0.0):
    x = lerp(-0.5, 0.5, u)
    lock = abs(sin(4.5 * pi * u))
    zb = 5.7 + 0.1 * abs(x) - 0.13 * lock ** 0.7
    z = lerp(6.08, zb, v)
    k2 = 1 - (x / (0.57 + grow)) ** 2 - ((z - 5.62) / (0.65 + grow)) ** 2
    y = 0.04 - (0.57 + grow) * math.sqrt(max(k2, 0.0)) - 0.035 * v
    return (x * (1 + 0.04 * v), y, z)


solid_sheet(bm, fringe_pt, 54, 6, 0.05)
for s in SIDES.values():
    lock = [(s * 0.42, -0.3, 5.85), (s * 0.5, -0.33, 5.45), (s * 0.5, -0.28, 5.05), (s * 0.46, -0.3, 4.7)]
    tube(bm, lock, 0.12, segs=10, radfn=lambda t: 1 - 0.8 * t, flat=0.55)
# braid over her right shoulder
br0 = Vector((-0.5, -0.14, 5.3))
for k in range(9):
    t = k / 8
    c = br0 + Vector((0.06 * t, -0.2 * t, -0.95 * t)) + Vector((0.04 * (1 if k % 2 else -1), 0, 0))
    ell(bm, c, (0.1 - 0.025 * t, 0.09 - 0.02 * t, 0.085), useg=12, vseg=8)
tube(bm, [(-0.44, -0.34, 4.32), (-0.43, -0.38, 4.12), (-0.45, -0.36, 3.98)], 0.07, segs=8, radfn=lambda t: 1 - 0.85 * t)
# long lock flowing out on her left
tube(bm, [(0.42, 0.25, 5.4), (0.7, 0.35, 4.95), (0.78, 0.45, 4.35), (0.7, 0.55, 3.75)], 0.16, segs=10, radfn=lambda t: 1 - 0.85 * t, flat=0.6)
# back hair
for x in (-0.22, 0.0, 0.22):
    tube(bm, [(x, 0.45, 5.4), (x * 1.3, 0.62, 4.8), (x * 1.5, 0.7, 4.2)], 0.17, segs=10, radfn=lambda t: 1 - 0.8 * t, flat=0.6)
# yellow bow at the top of the braid
for s in (1, -1):
    loop = []
    for i in range(20):
        t = 2 * pi * i / 20
        x, z = 0.17 * (1 - cos(t)), 0.1 * sin(t)
        loop.append((-0.5 + s * x * 0.9, -0.24 - s * x * 0.35, 5.28 + z + x * 0.25))
    tube(B("Head_Yellow"), loop, 0.05, segs=8, closed=True, flat=0.5)
    tube(B("Head_Yellow"), [(-0.5, -0.26, 5.26), (-0.5 + s * 0.08, -0.3, 5.05), (-0.5 + s * 0.12, -0.32, 4.88)], 0.04, segs=6, flat=0.4)
ell(B("Head_Yellow"), (-0.5, -0.27, 5.27), (0.07, 0.06, 0.07))
# earrings: gold ring + pink drop
for s in SIDES.values():
    tube(B("Head_Gold"), [(s * 0.5, -0.02 + 0.03 * cos(2 * pi * i / 10), 5.36 + 0.03 * sin(2 * pi * i / 10)) for i in range(10)], 0.009, segs=5, closed=True)
    gem(B("Head_Gem"), (s * 0.5, -0.02, 5.22), 0.035, 0.06)

# ================================================================== TORSO (pivot: waist)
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


lathe(B("Torso_Blouse"), BLOUSE, segs=28, ys=YS)
lathe(B("Torso_Skin"), [(0.12, 4.85), (0.12, 5.25)], segs=14)
CORSET = [(0.355, 3.38), (0.335, 3.6), (0.36, 3.85), (0.41, 4.08), (0.415, 4.13)]
lathe(B("Torso_Magenta"), CORSET, segs=28, ys=0.74)
# frilly blouse peplum under the corset
lathe(B("Torso_Blouse"), [(0.36, 3.42), (0.44, 3.3), (0.46, 3.26)], segs=40, ys=0.78, wave=lambda a, z: 0.025 * sin(a * 14) * (3.42 - z) / 0.16, cap=False)
# corset belts, buckles and chest straps
for z in (3.52, 3.74, 3.96):
    r = 0.37 + 0.18 * max(0.0, z - 3.75)
    tube(B("Torso_Brown"), [(r * cos(2 * pi * i / 32), r * 0.76 * sin(2 * pi * i / 32), z) for i in range(32)], 0.045, segs=6, closed=True, flat=0.35)
    yb = -r * 0.76 - 0.02
    tube(B("Torso_Gold"), [(-0.07, yb, z - 0.055), (0.07, yb, z - 0.055), (0.07, yb, z + 0.055), (-0.07, yb, z + 0.055)], 0.015, segs=5, closed=True)
for s in SIDES.values():
    tube(B("Torso_Brown"), [on_chest(s * x, z) for x, z in [(0.27, 4.78), (0.25, 4.5), (0.21, 4.25), (0.18, 4.08)]], 0.04, segs=6, flat=0.35)
    star4(B("Torso_Gold"), on_chest(s * 0.25, 4.5, 0.05), Vector((0, -1, 0)), 0.05, rot=pi / 4)


# capelet over the shoulders (magenta, yellow lining, scalloped gold hem, brooch at the throat)
def capelet_pt(u, v, shrink=0.0):
    a = -(pi - 0.3) + 2 * (pi - 0.3) * u
    r = 0.33 + 0.55 * v ** 0.9 - shrink
    z = 5.02 - 0.62 * v - 0.12 * v * abs(sin(5 * a))
    return (r * sin(a), 0.03 + r * 0.82 * cos(a), z)


solid_sheet(B("Torso_Magenta"), capelet_pt, 40, 8, 0.03)
solid_sheet(B("Torso_Yellow"), lambda u, v: capelet_pt(u, v, 0.035), 40, 8, 0.015)
tube(B("Torso_Gold"), edge_pts(lambda u, v: capelet_pt(u, v, -0.012), 60, 1.0), 0.026, segs=6, flat=0.6)
for s in SIDES.values():
    p = Vector(capelet_pt(0.5 + s * 0.2, 0.62, -0.03))
    star4(B("Torso_Gold"), p, p - Vector((0, 0, 4.9)), 0.1)
tube(B("Torso_Gold"), [(0.1 * cos(2 * pi * i / 12), -0.36, 4.86 + 0.13 * sin(2 * pi * i / 12)) for i in range(12)], 0.022, segs=6, closed=True)
gem(B("Torso_Gem"), (0, -0.37, 4.86), 0.08, 0.1, axis=(0, 0, 1))

# ================================================================== HIPS (root pivot)
lathe(B("Hips_Dark"), [(0.32, 3.45), (0.35, 3.2), (0.37, 2.95), (0.35, 2.8)], segs=24, ys=0.78)


def skirt_pt(u, v, shrink=0.0, drop=0.0, points=3.5):
    a = -pi + 2 * pi * u
    front = smoothstep(0.55 * pi, pi, abs(a))
    hem = 2.55 + 0.32 * front - 0.24 * abs(sin(points * a)) ** 4 - drop
    r = 0.38 + 0.42 * v ** 0.8 + 0.04 * v * sin(14 * a) - shrink
    return (r * sin(a), 0.78 * r * cos(a), lerp(3.4, hem, v))


solid_sheet(B("Hips_Blouse"), lambda u, v: skirt_pt(u, v, 0.03, 0.1, 5.5), 72, 8, 0.02, closed_u=True)
solid_sheet(B("Hips_Pink"), skirt_pt, 72, 8, 0.025, closed_u=True)
tube(B("Hips_Gold"), edge_pts(lambda u, v: skirt_pt(u, v, -0.01), 96, 1.0, closed=True), 0.022, segs=6, closed=True, flat=0.6)
for k in range(4):
    u = (k + 0.5) / 4
    p = Vector(skirt_pt(u, 0.65, -0.03))
    star4(B("Hips_Gold"), p, p - Vector((0, 0, p.z)), 0.08)
# hip belt, slung low on her right
tilt = Matrix.Rotation(math.radians(9), 3, "Y")
belt = [tilt @ Vector((0.43 * cos(2 * pi * i / 36), 0.36 * sin(2 * pi * i / 36), 0)) + Vector((0, 0, 3.17)) for i in range(36)]
tube(B("Hips_Brown"), belt, 0.06, segs=6, closed=True, flat=0.35)
buckle_c = tilt @ Vector((0.1, -0.39, 0)) + Vector((0, 0, 3.17))
tube(B("Hips_Gold"), [buckle_c + Vector(d) for d in [(-0.08, 0, -0.07), (0.08, 0, -0.07), (0.08, 0, 0.07), (-0.08, 0, 0.07)]], 0.018, segs=5, closed=True)
# coin pouch on her right hip
box(B("Hips_Brown"), (-0.47, -0.08, 2.92), (0.2, 0.4, 0.34), bevel=0.05)
box(B("Hips_Brown"), (-0.575, -0.08, 3.03), (0.04, 0.42, 0.18), bevel=0.015)
star4(B("Hips_Gold"), (-0.6, -0.08, 2.98), Vector((-1, 0, 0)), 0.08)
for dy in (-0.18, 0.18):
    tube(B("Hips_Brown"), [(-0.47, -0.08 + dy, 3.08), (-0.45, -0.08 + dy, 3.16)], 0.025, segs=5)
# yellow sash tails
ell(B("Hips_Yellow"), (0.16, -0.36, 3.12), (0.07, 0.04, 0.06))
tube(B("Hips_Yellow"), [(0.17, -0.37, 3.08), (0.24, -0.43, 2.7), (0.28, -0.46, 2.3), (0.3, -0.47, 2.0)], 0.075, segs=8, flat=0.25, radfn=lambda t: 1 - 0.2 * t)
tube(B("Hips_Yellow"), [(0.13, -0.38, 3.08), (0.1, -0.44, 2.75), (0.06, -0.47, 2.4), (0.04, -0.48, 2.15)], 0.07, segs=8, flat=0.25, radfn=lambda t: 1 - 0.2 * t)

# ================================================================== ARMS
SH = {s: Vector((sv * 0.58, 0, 4.62)) for s, sv in SIDES.items()}
EL = {s: Vector((sv * 0.68, 0, 3.85)) for s, sv in SIDES.items()}
WR = {s: Vector((sv * 0.7, -0.02, 3.15)) for s, sv in SIDES.items()}
for s, sv in SIDES.items():
    up, lo = "ArmU" + s, "ArmL" + s
    axis = (EL[s] - SH[s]).normalized()
    mid = SH[s].lerp(EL[s], 0.45)
    fx, fy, fz = frame_from(axis)
    ell(B(up + "_Blouse"), mid, (0.21, 0.21, 0.36), axes=(fx, fy, fz), useg=20, vseg=12)
    # ruffled cuff at the elbow
    cuffc = SH[s].lerp(EL[s], 0.86)
    tube(B(up + "_Blouse"), [cuffc + (fx * cos(2 * pi * i / 40) + fy * sin(2 * pi * i / 40)) * (0.18 + 0.025 * sin(10 * 2 * pi * i / 40)) for i in range(40)], 0.045, segs=6, closed=True)
    # strap with a buckle
    bandc = SH[s].lerp(EL[s], 0.62)
    tube(B(up + "_Brown"), [bandc + (fx * cos(2 * pi * i / 24) + fy * sin(2 * pi * i / 24)) * 0.205 for i in range(24)], 0.035, segs=6, closed=True, flat=0.4)
    box(B(up + "_Gold"), bandc + Vector((sv * 0.2, -0.05, 0)), (0.03, 0.08, 0.08), bevel=0.01)
    # long glove, bracer with gold bands, hand
    ax2 = (WR[s] - EL[s]).normalized()
    gx, gy, gz = frame_from(ax2)
    tube(B(lo + "_Brown"), [EL[s] + Vector((0, 0, 0.03)), EL[s].lerp(WR[s], 0.5), WR[s]], 0.105, segs=14, radfn=lambda t: 1 - 0.22 * t)
    tube(B(lo + "_Brown"), [EL[s].lerp(WR[s], 0.5), EL[s].lerp(WR[s], 0.92)], 0.12, segs=14)
    for t in (0.52, 0.9):
        c = EL[s].lerp(WR[s], t)
        tube(B(lo + "_Gold"), [c + (gx * cos(2 * pi * i / 20) + gy * sin(2 * pi * i / 20)) * 0.122 for i in range(20)], 0.018, segs=5, closed=True)
    c = EL[s] + Vector((0, 0, 0.02))
    tube(B(lo + "_Gold"), [c + (gx * cos(2 * pi * i / 20) + gy * sin(2 * pi * i / 20)) * 0.11 for i in range(20)], 0.02, segs=5, closed=True)
    hand = WR[s] + Vector((sv * 0.005, -0.01, -0.14))
    ell(B(lo + "_Brown"), hand, (0.06, 0.1, 0.14), useg=14, vseg=10)
    ell(B(lo + "_Brown"), hand + Vector((-sv * 0.03, -0.09, 0.05)), (0.035, 0.035, 0.07), axes=frame_from((0, -0.5, -1)), useg=10, vseg=6)

# ================================================================== LEGS
for s, sv in SIDES.items():
    cx = sv * 0.2
    lathe(B("LegU" + s + "_Stocking"), [(0.17, 3.2), (0.2, 3.0), (0.19, 2.6), (0.165, 2.2), (0.14, 1.95), (0.13, 1.8)], segs=20, cx=cx)
    BOOT = [(0.14, 1.8), (0.145, 1.45), (0.13, 1.0), (0.11, 0.55), (0.115, 0.35), (0.12, 0.2)]
    lathe(B("LegL" + s + "_Boot"), BOOT, segs=20, cx=cx)

    def boot_r(z):
        for (r0, z0), (r1, z1) in zip(BOOT[1:], BOOT):
            if z0 <= z <= z1:
                return lerp(r0, r1, (z - z0) / (z1 - z0))
        return 0.12

    ell(B("LegL" + s + "_Boot"), (cx, -0.1, 0.16), (0.125, 0.27, 0.15), useg=18, vseg=10, post=lambda co: (co.x, co.y, max(co.z, 0.04)))
    lathe(B("LegL" + s + "_Boot"), [(0.075, 0.0), (0.07, 0.17)], segs=12, cx=cx, cy=0.1)
    ell(B("LegL" + s + "_Gold"), (cx, -0.08, 0.035), (0.13, 0.28, 0.03), useg=18, vseg=6)
    # folded cuff, gold rim, gem
    lathe(B("LegL" + s + "_Blouse"), [(0.15, 1.6), (0.21, 1.68), (0.235, 1.94), (0.2, 1.97)], segs=20, cx=cx)
    tube(B("LegL" + s + "_Gold"), [(cx + 0.236 * cos(2 * pi * i / 24), 0.236 * sin(2 * pi * i / 24), 1.955) for i in range(24)], 0.02, segs=5, closed=True)
    gem(B("LegL" + s + "_Gem"), (cx, -0.245, 1.8), 0.05, 0.07, axis=(0, 0, 1))
    tube(B("LegL" + s + "_Gold"), [(cx + 0.06 * cos(2 * pi * i / 12), -0.238, 1.8 + 0.085 * sin(2 * pi * i / 12)) for i in range(12)], 0.012, segs=5, closed=True)
    # criss-cross laces up the front
    lace = []
    for k in range(13):
        z = lerp(0.42, 1.52, k / 12)
        lace.append((cx + (0.055 if k % 2 else -0.055), -(boot_r(z) + 0.008), z))
    tube(B("LegL" + s + "_Gold"), lace, 0.014, segs=5)
# thigh straps on her right leg
for z in (2.55, 2.25):
    r = 0.19 if z > 2.4 else 0.172
    tube(B("LegUR_Brown"), [(-0.2 + (r + 0.012) * cos(2 * pi * i / 24), (r + 0.012) * sin(2 * pi * i / 24), z) for i in range(24)], 0.035, segs=6, closed=True, flat=0.4)
    box(B("LegUR_Gold"), (-0.2 - r - 0.03, -0.02, z), (0.025, 0.08, 0.08), bevel=0.01)

# ================================================================== CAPE (pivot: upper back)
A0 = 1.95


def cape_pt(u, v, shrink=0.0):
    a = -A0 + 2 * A0 * u
    hemdrop = 0.42 * abs(sin(2.5 * a)) ** 2
    z = 4.78 - (3.85 + hemdrop) * v
    r = 0.5 + 0.62 * v ** 0.85 + 0.06 * v * sin(a * 9) - shrink
    return (r * sin(a) * 1.05, 0.16 + r * 0.8 * cos(a), z)


solid_sheet(B("Cape_Magenta"), cape_pt, 56, 22, 0.025)
solid_sheet(B("Cape_Yellow"), lambda u, v: cape_pt(u, v, 0.035), 56, 22, 0.018)
tube(B("Cape_Gold"), edge_pts(lambda u, v: cape_pt(u, v, -0.012), 112, 1.0), 0.026, segs=6, flat=0.6)
for u in (0.0, 1.0):
    tube(B("Cape_Gold"), [cape_pt(u, j / 20, -0.012) for j in range(21)], 0.024, segs=6, flat=0.6)
# big star emblem on the back + smaller stars near the hem
c = Vector(cape_pt(0.5, 0.36, -0.03))
star4(B("Cape_Gold"), c, Vector((0, 1, 0)), 0.42, inner=0.22)
star4(B("Cape_Gold"), c + Vector((0, 0.005, 0)), Vector((0, 1, 0)), 0.26, rot=pi / 4, inner=0.3)
tube(B("Cape_Gold"), [c + Vector((0.3 * cos(2 * pi * i / 32), 0.012, 0.3 * sin(2 * pi * i / 32))) for i in range(32)], 0.014, segs=5, closed=True)
for u in (0.2, 0.8):
    p = Vector(cape_pt(u, 0.78, -0.03))
    star4(B("Cape_Gold"), p, p - Vector((0, 0.16, p.z)), 0.16)
# gem pendants on the hem points
for a in (-1.885, -0.628, 0.628, 1.885):
    u = (a + A0) / (2 * A0)
    p = Vector(cape_pt(u, 1.0))
    ell(B("Cape_Gold"), p + Vector((0, 0, -0.05)), (0.035, 0.035, 0.05))
    gem(B("Cape_Gem"), p + Vector((0, 0, -0.17)), 0.06, 0.09)

# ================================================================== COIN (she flips it while she waits)
COIN = Vector((-0.71, -0.16, 2.88))
lathe(B("Coin_Gold"), [(0.12, -0.02), (0.13, 0.0), (0.12, 0.02)], segs=24, cap=True)
for v in B("Coin_Gold").verts:
    p = v.co.copy()
    v.co = COIN + Vector((p.x, p.z, p.y))  # disc faces front/back
star4(B("Coin_Gold"), COIN + Vector((0, -0.022, 0)), Vector((0, -1, 0)), 0.075, thick=0.008)
star4(B("Coin_Gold"), COIN + Vector((0, 0.022, 0)), Vector((0, 1, 0)), 0.075, thick=0.008)

# ================================================================== pivots
PIVOTS = {
    "Origin": (0, 0, 0),
    "Hips": (0, 0, 3.3),
    "Torso": (0, 0, 3.55),
    "Head": (0, 0, 5.0),
    "Cape": (0, 0.25, 4.75),
    "ArmUL": tuple(SH["L"]),
    "ArmLL": tuple(EL["L"]),
    "ArmUR": tuple(SH["R"]),
    "ArmLR": tuple(EL["R"]),
    "LegUL": (0.21, 0, 3.15),
    "LegLL": (0.2, 0, 1.85),
    "LegUR": (-0.21, 0, 3.15),
    "LegLR": (-0.2, 0, 1.85),
    "Coin": tuple(COIN),
}
for name, p in PIVOTS.items():
    box(B("Pivot_" + name), p, (0.06, 0.06, 0.06), bevel=0)

# ================================================================== build objects
objs = {}
for name, bm in BMS.items():
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    KIT.objects.link(ob)
    flat = name.endswith(("_Gem", "_Gold")) and not name.startswith(("Hips_Gold", "Cape_Gold"))
    for p in me.polygons:
        p.use_smooth = not name.endswith("_Gem")
    if not name.endswith("_Gem"):
        me.set_sharp_from_angle(angle=math.radians(50 if flat else 70))
    objs[name] = ob
print("PARTS", len(objs), "TRIS", sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs.values()))

bpy.ops.object.select_all(action="DESELECT")
for o in objs.values():
    o.select_set(True)
bpy.context.view_layer.objects.active = next(iter(objs.values()))
glb = os.path.join(ART, "BanditKit.glb")
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_apply=True, export_materials="NONE", export_yup=True)
print("EXPORTED", glb, os.path.getsize(glb))

# ================================================================== preview renders
PALETTE = {
    "Skin": (250, 212, 190), "Hair": (245, 130, 172), "Magenta": (178, 32, 98), "Pink": (232, 78, 150),
    "Blouse": (255, 222, 230), "Yellow": (255, 208, 88), "Gold": (240, 186, 64), "Brown": (112, 60, 54),
    "Dark": (70, 36, 42), "Stocking": (96, 50, 58), "Boot": (122, 46, 58), "Gem": (255, 92, 172),
    "Eye": (236, 170, 40), "White": (255, 255, 255),
}
mats = {}
for key, rgb in PALETTE.items():
    m = bpy.data.materials.new(key)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = tuple((c / 255.0) ** 2.2 for c in rgb) + (1.0,)
    p.inputs["Roughness"].default_value = 0.25 if key in ("Gold", "Gem") else 0.55
    p.inputs["Metallic"].default_value = 0.7 if key == "Gold" else 0.0
    if key in ("Eye", "Gem", "White"):
        p.inputs["Emission Color"].default_value = tuple((c / 255.0) ** 2.2 for c in rgb) + (1.0,)
        p.inputs["Emission Strength"].default_value = 0.4
    mats[key] = m
for name, ob in objs.items():
    if name.startswith("Pivot_"):
        ob.hide_render = True
        continue
    ob.data.materials.append(mats[name.split("_")[-1]])

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.45
scene.world = world
for nm, loc, e in [("Key", (-4, -6, 8), 1400), ("Fill", (6, -4, 3), 450), ("Rim", (2, 7, 7), 900)]:
    ld = bpy.data.lights.new(nm, "AREA")
    ld.energy = e
    ld.size = 4
    lo = bpy.data.objects.new(nm, ld)
    scene.collection.objects.link(lo)
    lo.location = loc
    lo.rotation_euler = (Vector((0, 0, 3)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
cd = bpy.data.cameras.new("Cam")
cd.type = "ORTHO"
cam = bpy.data.objects.new("Cam", cd)
scene.collection.objects.link(cam)
scene.camera = cam


def shoot(direction, target, scale, path, res=(420, 640)):
    d = Vector(direction).normalized()
    cam.location = Vector(target) + d * 20
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cd.ortho_scale = scale
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)


shoot((0.15, -1, 0.12), (0, 0, 3.35), 7.2, os.path.join(PREVIEW, "bandit_front.png"))
shoot((1, -0.1, 0.1), (0, 0, 3.35), 7.2, os.path.join(PREVIEW, "bandit_side.png"))
shoot((-0.35, 1, 0.15), (0, 0, 3.35), 7.2, os.path.join(PREVIEW, "bandit_back.png"))
shoot((0.2, -1, 0.1), (0, 0, 5.35), 2.0, os.path.join(PREVIEW, "bandit_face.png"), res=(512, 512))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "BanditKit.blend"))
print("ALL_DONE")
