# Lunette's Thrift Boutique: Pep accessories, hangers, racks and the shop's props.
# Run headless:  blender -b --factory-startup -P tools/blender/thrift_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/ThriftAccKit.glb (ReplicatedStorage.Art.Thrift), art/ThriftShopKit.glb
# (ServerStorage.Art.ThriftShop), art/ThriftKit.blend, preview renders and icon_style.png.
#
# ThriftAccKit, two versions of every accessory kind:
#   <Kind>_<Colour>    worn on a Pep: modelled around the head bead at s = 1 (bead radius 0.8,
#                      centre = Pivot_Head at the origin, face towards -Y, eyes at z = 0.18)
#   D<Kind>_<Colour>   how it hangs on a hanger in the shop (hanger space, Pivot_Hook = the centre
#                      of the rack bar the hook wraps around; the hanger itself is Hanger_Wood/_Gold)
#   Colours A / B / C are tinted per colourway by the game; Gold and Lens are fixed materials.
# ThriftShopKit: one group per prop (Rack, Counter, Shelf, ...), Pivot_<Prop> at the base centre,
#   front towards -Y. Extra pivots: RackSlot1..4 (hanger spots on the bar), RackSign, SignText,
#   EaselText, BinText, DoorText, FittingText, DummyHead (a Pep head at s = 1.3).
# Z up, 1 unit = 1 stud. Theme rules: clothes, gems, plush and plants only.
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

V = Vector
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))


# ------------------------------------------------------------------ helpers
def neck(a, z0, R, sag=0.0):
    """Point on a necklace line around the head; the front (-Y) droops by `sag`."""
    f = max(0.0, -sin(a))
    return V((R * cos(a), R * sin(a), z0 - sag * f * f))


def star_outline(n=5, ro=1.0, ri=0.5, rot=pi / 2):
    return [((ro if i % 2 == 0 else ri) * cos(rot + pi * i / n), (ro if i % 2 == 0 else ri) * sin(rot + pi * i / n)) for i in range(2 * n)]


def heart_outline(size, n=48):
    pts = []
    for i in range(n):
        t = 2 * pi * i / n
        x = 16 * sin(t) ** 3
        y = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)
        pts.append((x / 17 * size, (y + 2) / 17 * size))
    return pts


def circle_outline(r, n=28, rx=None):
    return [((rx or r) * cos(2 * pi * i / n), r * sin(2 * pi * i / n)) for i in range(n)]


def rrect_outline(w, h, r, n=6, bump=0.0, bumps=0):
    """Rounded rectangle (optionally scalloped along the long edges)."""
    pts = []
    corners = [(w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, pi / 2), (-w / 2 + r, -h / 2 + r, pi), (w / 2 - r, -h / 2 + r, 1.5 * pi)]
    for k, (cx, cy, a0) in enumerate(corners):
        for i in range(n + 1):
            a = a0 + (pi / 2) * i / n
            pts.append((cx + r * cos(a), cy + r * sin(a)))
        if bumps and k in (0, 2):  # top edge (after corner 0) and bottom edge (after corner 2)
            sgn = 1 if k == 0 else -1
            for j in range(1, bumps * 4):
                t = j / (bumps * 4)
                x = (w / 2 - r) - t * (w - 2 * r)
                pts.append((x * sgn, sgn * (h / 2 + bump * abs(sin(pi * bumps * t)))))
    return pts


def onplane(pts2d, center, ax=X, az=Z, k=1.0):
    c = V(center)
    return [c + ax * (u * k) + az * (v * k) for u, v in pts2d]


def flat_poly(bm, pts, normal, thick):
    """Solid flat shape from a closed outline (fanned from its centroid)."""
    n = V(normal).normalized()
    N = len(pts)
    f = [bm.verts.new(p + n * thick / 2) for p in pts]
    b = [bm.verts.new(p - n * thick / 2) for p in pts]
    faces = [bm.faces.new(f), bm.faces.new(list(reversed(b)))]
    for i in range(N):
        j = (i + 1) % N
        faces.append(bm.faces.new((f[j], f[i], b[i], b[j])))
    # well-shaped triangles (a centroid fan streaks the shading on long boards)
    bmesh.ops.triangulate(bm, faces=faces[:2], quad_method="BEAUTY", ngon_method="BEAUTY")


def ribbon(bm, pts, w, th, side=(1, 0, 0), segs=10, wfn=None, cap=True):
    """Flat band along a path: width w along `side`, thickness th."""
    pts = [V(p) for p in pts]
    n = len(pts)
    rings = []
    for i in range(n):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
        t = (b - a).normalized()
        s = V(side) - t * V(side).dot(t)
        s = s.normalized() if s.length > 1e-6 else t.orthogonal().normalized()
        nn = t.cross(s)
        k = wfn(i / (n - 1)) if wfn else 1.0
        rings.append([bm.verts.new(pts[i] + s * (cos(2 * pi * j / segs) * w / 2 * k) + nn * (sin(2 * pi * j / segs) * th / 2)) for j in range(segs)])
    for j in range(n - 1):
        for q in range(segs):
            bm.faces.new((rings[j][q], rings[j][(q + 1) % segs], rings[j + 1][(q + 1) % segs], rings[j + 1][q]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def resample(pts, n):
    """n points evenly spaced along a polyline."""
    pts = [V(p) for p in pts]
    d = [0.0]
    for i in range(1, len(pts)):
        d.append(d[-1] + (pts[i] - pts[i - 1]).length)
    out = []
    for k in range(n):
        s = d[-1] * k / (n - 1)
        i = 1
        while i < len(d) - 1 and d[i] < s:
            i += 1
        t = (s - d[i - 1]) / max(1e-9, d[i] - d[i - 1])
        out.append(pts[i - 1].lerp(pts[i], t))
    return out


def slice_path(pts, a, b, n=5):
    """The part of a polyline between fractions a..b of its length."""
    dense = resample(pts, 200)
    i0, i1 = int(a * 199), max(int(a * 199) + 1, int(b * 199))
    return resample(dense[i0:i1 + 1], n)


def bow(bm_loops, bm_knot, center, normal, size, tails=0.0, loop_rad=0.05):
    az = V(normal).normalized()
    ay = Z - az * Z.dot(az)
    if ay.length < 0.2:
        ay = Y - az * az.y
    ay.normalize()
    ax = ay.cross(az)
    c = V(center)
    for s in (1, -1):
        loop = []
        for i in range(22):
            t = 2 * pi * i / 22
            x, y = size * (1 - cos(t)), size * 0.55 * sin(t)
            loop.append(c + ax * (s * x) + ay * (y + 0.25 * x) + az * 0.02)
        tube(bm_loops, loop, loop_rad, segs=8, closed=True, flat=0.5)
        if tails > 0:
            tail = [c + ax * (s * size * 0.35 * t) - ay * (tails * t) + az * 0.01 for t in (0, 0.33, 0.66, 1.0)]
            tube(bm_loops, tail, loop_rad * 0.9, segs=6, flat=0.35, radfn=lambda t: 1 - 0.2 * t)
    ell(bm_knot, c + az * 0.02, (size * 0.3, size * 0.3, size * 0.22), axes=(ax, ay, az), useg=12, vseg=8)


def flower(bmp, bmp2, bmc, c, normal, size, rot=0.0):
    ax, ay, az = frame_from(normal)
    c = V(c)
    for i in range(5):
        a = rot + 2 * pi * i / 5
        d = ax * cos(a) + ay * sin(a)
        p = d.cross(az)
        ell(bmp if i % 2 == 0 else bmp2, c + d * size * 0.55 + az * 0.01, (size * 0.48, size * 0.32, size * 0.12), axes=(d, p, az), useg=10, vseg=6)
    ell(bmc, c + az * size * 0.12, (size * 0.26, size * 0.26, size * 0.16), axes=(ax, ay, az), useg=10, vseg=6)


def placed(kit, prefix, gen, M):
    """Run gen(K) where K(colour) -> bmesh of <prefix>_<colour>, then transform what it made by M."""
    snaps = {}

    def K(col):
        name = prefix + "_" + col
        bm = kit(name)
        if name not in snaps:
            snaps[name] = set(bm.verts)
        return bm

    gen(K)
    for name, before in snaps.items():
        bm = kit.bms[name]
        new = [v for v in bm.verts if v not in before]
        bmesh.ops.transform(bm, matrix=M, verts=new)


def u_drape(n, half=0.8, depth=1.35, top=-1.0, y=-0.1):
    """Necklace hanging off the hanger bar in a U."""
    return [V((-half + 2 * half * t, y, top - depth * sin(pi * t) ** 0.85)) for t in [i / (n - 1) for i in range(n)]]


IDENT = Matrix.Identity(4)
A = Kit("ThriftAccKit")

# ================================================================== accessories (worn, head space)


def glasses(K, style, C=(0, -0.98, 0.2), k=1.0, folded=False):
    C = V(C)
    for s in (1, -1):
        lc = C + X * (s * 0.34 * k)
        if style == "star":
            o = star_outline(5, 0.31, 0.17)
        elif style == "heart":
            o = heart_outline(0.31)
        else:
            o = circle_outline(0.24)
        tube(K("A"), onplane(o, lc, k=k), 0.04 * k, segs=8, closed=True)
        flat_poly(K("Lens"), onplane([(u * 0.93, v * 0.93) for u, v in o], lc + Y * (0.004 * k), k=k), (0, -1, 0), 0.025 * k)
        if folded:
            arm = [(0.6, 0, 0.07), (0.66, 0.1, 0.07), (0.5, 0.17, 0.07), (-0.05, 0.19, 0.05)]
        else:
            arm = [(0.6, 0, 0.07), (0.74, 0.16, 0.07), (0.83, 0.55, 0.05), (0.8, 0.93, -0.04)]
        tube(K("A"), [C + V((s * x * k, y * k, z * k)) for x, y, z in arm], 0.035 * k, segs=6)
    tube(K("A"), [C + V((x * k, 0, z * k)) for x, z in [(-0.14, 0.06), (0, 0.12), (0.14, 0.06)]], 0.035 * k, segs=6)


def scarf_worn(K):
    Z0, R = -0.42, 0.72
    loop = [neck(2 * pi * i / 48, Z0, R, 0.06) for i in range(48)]
    tube(K("A"), loop, 0.13, segs=12, closed=True, radfn=lambda t: 1 + 0.07 * sin(t * 2 * pi * 20), flat=0.75)
    for a0 in (0.25, 1.45, 2.65, 3.85, 5.05):
        tube(K("B"), [neck(a0 + d, Z0, R, 0.06) for d in (-0.1, 0, 0.1)], 0.145, segs=12, flat=0.78)
    p0 = neck(-pi / 2 + 0.5, Z0, R + 0.03, 0.06)
    tail = [p0 + V(d) for d in [(0, 0, 0.02), (0.03, -0.1, -0.15), (0.06, -0.13, -0.32), (0.08, -0.12, -0.47)]]
    ribbon(K("A"), resample(tail, 8), 0.36, 0.11, segs=12)
    for a, b in ((0.42, 0.55), (0.68, 0.8)):
        ribbon(K("B"), slice_path(tail, a, b, 3), 0.375, 0.125, segs=12)
    end = tail[-1]
    for dx in (-0.13, -0.065, 0, 0.065, 0.13):
        tube(K("C"), [end + V((dx, 0, 0)), end + V((dx * 1.15, -0.01, -0.13))], 0.028, segs=6)


def bandana_worn(K):
    tube(K("A"), [neck(2 * pi * i / 40, -0.42, 0.72) for i in range(40)], 0.055, segs=8, closed=True)

    def flap(u, v):
        top = neck(-pi / 2 + (u - 0.5) * 2.0, -0.40, 0.75)
        p = top.lerp(V((0, -0.86, -0.98)), v)
        p.y -= 0.06 * sin(pi * v) * (1 - abs(2 * u - 1))
        return p

    solid_sheet(K("A"), flap, 16, 8, 0.035)
    for u, v in [(0.5, 0.22), (0.27, 0.12), (0.73, 0.12), (0.39, 0.48), (0.61, 0.48), (0.5, 0.74)]:
        ell(K("B"), flap(u, v) + V((0, -0.022, 0)), (0.045, 0.012, 0.045), useg=10, vseg=6)
    knot = neck(pi / 2, -0.42, 0.74)
    ell(K("A"), knot, (0.09, 0.07, 0.075))
    for s in (1, -1):
        ribbon(K("A"), [knot, knot + V((s * 0.06, 0.08, -0.12)), knot + V((s * 0.1, 0.1, -0.24))], 0.12, 0.03, segs=8)


def bowtie(K, C=(0, -0.74, -0.46), k=1.0):
    C = V(C)
    for s in (1, -1):
        def post(p, s=s):
            f = 0.3 + 0.7 * smoothstep(0, 0.36 * k, abs(p.x - C.x))
            return V((p.x, C.y + (p.y - C.y) * f, C.z + (p.z - C.z) * f))
        ell(K("A"), C + V((s * 0.19 * k, 0, 0)), (0.19 * k, 0.07 * k, 0.16 * k), post=post, useg=18, vseg=10)
    ell(K("B"), C + V((0, -0.035 * k, 0)), (0.07 * k, 0.08 * k, 0.085 * k), useg=12, vseg=8)


def collar(K, with_bow=True):
    def fn(u, v):
        a = 2 * pi * u
        r = lerp(0.62, 1.0, v)
        return V((r * cos(a), r * sin(a), -0.34 - 0.14 * v + 0.05 * v * sin(16 * a)))

    solid_sheet(K("A"), fn, 64, 4, 0.03, closed_u=True)
    for i in range(32):
        ell(K("C"), fn(i / 32 + 1 / 64, 1.0), (0.042, 0.042, 0.042), useg=8, vseg=6)
    if with_bow:
        bow(K("B"), K("B"), (0, -0.74, -0.36), (0, -1, 0.35), 0.11, tails=0.16, loop_rad=0.03)


def lei_worn(K):
    for i in range(14):
        a = 2 * pi * i / 14 + 0.1
        c = neck(a, -0.42, 0.78, 0.1)
        flower(K("A"), K("B"), K("C"), c, V((cos(a), sin(a), -0.35)), 0.17, rot=i)


def pearls_worn(K):
    for i in range(24):
        a = 2 * pi * i / 24
        ell(K("A"), neck(a, -0.44, 0.72, 0.2), (0.056, 0.056, 0.056), useg=10, vseg=6)
    ell(K("Gold"), V((0, -0.75, -0.69)), (0.035, 0.03, 0.035), useg=8, vseg=6)
    flat_poly(K("B"), onplane(heart_outline(0.13), V((0, -0.77, -0.8))), (0, -1, 0), 0.05)


def cape_worn(K):
    def fn(u, v):
        # the back half of the neck, falling straight down and a little outwards
        a = lerp(0.02 * pi, 0.98 * pi, u)
        R = 0.8 + 0.16 * v + 0.05 * v * sin(9 * a)
        return V((R * cos(a) * (1 + 0.12 * v), R * sin(a) + 0.22 * v, -0.3 - 0.72 * v))

    solid_sheet(K("A"), fn, 40, 8, 0.035)
    tube(K("B"), [fn(i / 30, 0) + V((0, 0, 0.02)) for i in range(31)], 0.06, segs=8)
    clasp = V((0, -0.82, -0.36))
    for u in (0, 1):
        side = fn(u, 0) + V((0, 0, 0.02))
        tube(K("B"), [side, side.lerp(clasp, 0.5) + V((0.05, -0.32, -0.03)), clasp], 0.045, segs=6)
    flat_poly(K("Gold"), onplane(star_outline(5, 0.13, 0.06), clasp + V((0, -0.02, 0))), (0, -1, 0), 0.05)


WORN = {
    "Scarf": scarf_worn,
    "Bandana": bandana_worn,
    "Bowtie": lambda K: bowtie(K),
    "Collar": lambda K: collar(K),
    "Lei": lei_worn,
    "Pearls": pearls_worn,
    "Cape": cape_worn,
    "Shades": lambda K: glasses(K, "star"),
    "Hearts": lambda K: glasses(K, "heart"),
    "Specs": lambda K: glasses(K, "round"),
}
for kind, gen in WORN.items():
    placed(A, kind, gen, IDENT)
A.pivot("Head", (0, 0, 0))

# ================================================================== hanger + displays (hanger space)
HOOK = V((0, 0.15, -0.17))


def hanger(K):
    ribbon(K("Wood"), resample([(-1.12, 0, -1.0), (-0.6, 0, -0.79), (0, 0, -0.6), (0.6, 0, -0.79), (1.12, 0, -1.0)], 16), 0.2, 0.09, side=(0, 0, 1), segs=10)
    for s in (1, -1):
        ell(K("Wood"), V((s * 1.12, 0, -0.99)), (0.1, 0.07, 0.11))
    tube(K("Wood"), [V((-1.1, 0, -1.0)), V((1.1, 0, -1.0))], 0.05, segs=8)
    ell(K("Gold"), V((0, 0, -0.6)), (0.07, 0.07, 0.07))
    hook = [V((0, 0, -0.6)), V((0, 0, -0.3))]
    for i in range(15):
        th = pi - (pi + 0.75) * i / 14
        hook.append(HOOK + V((0, 0.15 * cos(th), 0.15 * sin(th))))
    tube(K("Gold"), hook, 0.035, segs=8)
    ell(K("Gold"), hook[-1], (0.045, 0.045, 0.045))


def clip(K, z=-1.38):
    tube(K("Gold"), [V((0, -0.06, -1.0)), V((0, -0.08, z))], 0.05, segs=8)
    box(K("Gold"), V((0, -0.08, z)), (0.22, 0.1, 0.12), bevel=0.03)


def scarf_disp(K):
    path = [V((-0.2 + 0.05 * sin(i * 0.8), -0.14, -2.75 + 1.75 * i / 8)) for i in range(9)]
    for i in range(1, 8):
        ph = pi - pi * i / 8
        path.append(V((-0.2 + 0.4 * i / 8, 0.14 * cos(ph), -1.0 + 0.14 * sin(ph))))
    path += [V((0.2 + 0.04 * sin(i), 0.14, -1.0 - 1.3 * i / 6)) for i in range(7)]
    path = resample(path, 40)
    ribbon(K("A"), path, 0.84, 0.13, segs=12)
    for a, b in ((0.05, 0.09), (0.14, 0.18), (0.23, 0.27), (0.9, 0.94)):
        ribbon(K("B"), slice_path(path, a, b, 3), 0.86, 0.15, segs=12)
    for end, dz in ((path[0], -0.2), (path[-1], -0.2)):
        for dx in (-0.3, -0.15, 0, 0.15, 0.3):
            tube(K("C"), [end + V((dx, 0, 0.02)), end + V((dx * 1.08, 0, dz))], 0.04, segs=6)


def bandana_disp(K):
    for yy, tip in ((-0.08, V((0, -0.12, -2.25))), (0.08, V((0, 0.12, -1.75)))):
        def tri(u, v, yy=yy, tip=tip):
            p = V((lerp(-1.0, 1.0, u), yy, -1.0)).lerp(tip, v)
            p.y += (-0.04 if yy < 0 else 0.04) * sin(pi * v)
            return p
        solid_sheet(K("A"), tri, 12, 8, 0.035)
        if yy < 0:
            for u, v in [(0.5, 0.2), (0.25, 0.1), (0.75, 0.1), (0.38, 0.45), (0.62, 0.45), (0.5, 0.7)]:
                ell(K("B"), tri(u, v) + V((0, -0.03, 0)), (0.07, 0.015, 0.07), useg=10, vseg=6)
    tube(K("A"), [V((-1.0, 0, -0.95)), V((1.0, 0, -0.95))], 0.09, segs=8)


def bowtie_disp(K):
    tube(K("A"), [V((0.36 * sin(2 * pi * i / 24), -0.05, -1.28 + 0.3 * cos(2 * pi * i / 24))) for i in range(24)], 0.04, segs=6, closed=True)
    bowtie(K, C=(0, -0.12, -1.62), k=1.7)


def collar_disp(K):
    M = Matrix.Translation((0, -0.06, -2.2)) @ Matrix.Scale(1.25, 4) @ Matrix.Rotation(pi / 2, 4, "X") @ Matrix.Translation((0, 0, 0.42))
    placed_inner(K, lambda K2: collar(K2, with_bow=False), M)
    bow(K("B"), K("B"), (0, -0.2, -1.02), (0, -1, 0), 0.17, tails=0.3, loop_rad=0.045)


def placed_inner(K, gen, M):
    snaps = {}

    def K2(col):
        bm = K(col)
        if col not in snaps:
            snaps[col] = (bm, set(bm.verts))
        return bm

    gen(K2)
    for bm, before in snaps.values():
        bmesh.ops.transform(bm, matrix=M, verts=[v for v in bm.verts if v not in before])


def lei_disp(K):
    pts = u_drape(11, 0.85, 1.3, -1.02, -0.12)
    for i, c in enumerate(pts):
        flower(K("A"), K("B"), K("C"), c, V((0, -1, 0.1)), 0.27, rot=i)
    for x in (-0.5, 0, 0.5):
        flower(K("A"), K("B"), K("C"), V((x, 0.12, -1.1)), V((0, 1, 0.1)), 0.24, rot=x)


def pearls_disp(K):
    for c in u_drape(27, 0.78, 1.25, -1.0, -0.1):
        ell(K("A"), c, (0.085, 0.085, 0.085), useg=10, vseg=6)
    for c in u_drape(9, 0.7, 0.25, -1.0, 0.1):
        ell(K("A"), c, (0.08, 0.08, 0.08), useg=10, vseg=6)
    ell(K("Gold"), V((0, -0.11, -2.33)), (0.05, 0.04, 0.05))
    flat_poly(K("B"), onplane(heart_outline(0.24), V((0, -0.12, -2.55))), (0, -1, 0), 0.08)


def cape_disp(K):
    def fn(u, v):
        return V(((2 * u - 1) * (0.95 + 0.42 * v), -0.1 - 0.05 * v + 0.07 * v * sin(5 * pi * u), -0.6 - 0.38 * abs(2 * u - 1) - 2.45 * v))

    solid_sheet(K("A"), fn, 24, 10, 0.04)
    tube(K("B"), [fn(i / 20, 0) + V((0, -0.03, 0.02)) for i in range(21)], 0.075, segs=8)
    flat_poly(K("Gold"), onplane(star_outline(5, 0.2, 0.09), V((0, -0.2, -0.66))), (0, -1, 0), 0.07)


def glasses_disp(style):
    def g(K):
        clip(K)
        glasses(K, style, C=(0, -0.1, -1.62), k=1.9, folded=True)
    return g


DISP = {
    "Scarf": scarf_disp,
    "Bandana": bandana_disp,
    "Bowtie": bowtie_disp,
    "Collar": collar_disp,
    "Lei": lei_disp,
    "Pearls": pearls_disp,
    "Cape": cape_disp,
    "Shades": glasses_disp("star"),
    "Hearts": glasses_disp("heart"),
    "Specs": glasses_disp("round"),
}
placed(A, "Hanger", hanger, IDENT)
for kind, gen in DISP.items():
    placed(A, "D" + kind, gen, IDENT)
A.pivot("Hook", tuple(HOOK))

# ================================================================== shop props
S = Kit("ThriftShopKit")
OFF = {}


def prop(name, off):
    OFF[name] = V(off)
    S.pivot(name, off)
    return V(off), (lambda col: S(name + "_" + col))


# ---------------- clothes rack (bar along X, hangers face -Y)
O, P = prop("Rack", (0, 0, 0))
BZ, L = 6.4, 5.6
tube(P("Gold"), [O + V((-L - 0.2, 0, BZ)), O + V((L + 0.2, 0, BZ))], 0.09, segs=12)
for s in (1, -1):
    ell(P("Gold"), O + V((s * (L + 0.3), 0, BZ)), (0.17, 0.17, 0.17))
    tube(P("Gold"), [O + V((s * L, 0, 0.6)), O + V((s * L, 0, BZ))], 0.09, segs=10)
    tube(P("Gold"), [O + V((s * L, 0, 4.9)), O + V((s * (L - 0.5), 0, 5.6)), O + V((s * (L - 0.55), 0, BZ))], 0.05, segs=8)
    box(P("Wood"), O + V((s * L, 0, 0.42)), (0.45, 2.6, 0.32), bevel=0.1)
    for dy in (1.1, -1.1):
        ell(P("Dark"), O + V((s * L, dy, 0.15)), (0.14, 0.14, 0.14))
        lathe(P("Gold"), [(0.1, 0.27), (0.08, 0.3)], segs=10, cx=O.x + s * L, cy=O.y + dy)
box(P("Wood"), O + V((0, 0, 1.15)), (2 * L - 0.1, 1.5, 0.14), bevel=0.05)
for i, col in enumerate(("Rose", "Mint", "Butter", "Lilac", "Rose", "Aqua")):
    x = -4.2 + i * 1.68
    for j in range(2 if i % 2 else 3):
        box(P(col if j % 2 == 0 else "Cream"), O + V((x, 0, 1.4 + j * 0.28)), (1.25, 1.05, 0.26), bevel=0.1)
tube(P("Gold"), [O + V((0, 0, BZ)), O + V((0, 0, BZ + 0.85))], 0.05, segs=8)
SIGNC = O + V((0, 0, BZ + 1.3))
card = rrect_outline(2.6, 0.95, 0.25, bump=0.07, bumps=5)
flat_poly(P("Cream"), onplane(card, SIGNC), (0, -1, 0), 0.12)
tube(P("Pink"), onplane(card, SIGNC + V((0, -0.065, 0)), k=1.0), 0.04, segs=6, closed=True)
S.pivot("RackSign", SIGNC + V((0, -0.07, 0)))
for i, x in enumerate((-3.75, -1.25, 1.25, 3.75)):
    S.pivot("RackSlot%d" % (i + 1), O + V((x, 0, BZ)))

# ---------------- checkout counter
O, P = prop("Counter", (16, 0, 0))
box(P("Wood"), O + V((0, 0, 1.75)), (8, 2.6, 3.3), bevel=0.1)
box(P("WoodDark"), O + V((0, 0, 0.15)), (8.15, 2.75, 0.3), bevel=0.06)
box(P("WoodDark"), O + V((0, 0.1, 3.52)), (8.5, 3.1, 0.25), bevel=0.08)
for x in (-2.65, 0, 2.65):
    box(P("Cream"), O + V((x, -1.31, 1.6)), (2.2, 0.08, 2.1), bevel=0.06)
    flat_poly(P("Gold"), onplane(star_outline(5, 0.32, 0.14), O + V((x, -1.37, 1.6))), (0, -1, 0), 0.06)
for i in range(17):
    x = -4 + i * 0.5
    ell(P("Pink"), O + V((x, -1.36, 3.22)), (0.27, 0.06, 0.2), useg=12, vseg=6)
R0 = O + V((-2.5, 0.25, 3.65))
box(P("Pink"), R0 + V((0, 0, 0.45)), (1.7, 1.3, 0.9), bevel=0.15)
box(P("Pink"), R0 + V((0, 0.35, 1.15)), (1.3, 0.5, 0.6), bevel=0.12)
box(P("Cream"), R0 + V((0, 0.08, 1.2)), (1.0, 0.08, 0.38), bevel=0.04)
for kx in range(3):
    for ky in range(2):
        box(P("Cream"), R0 + V((-0.45 + kx * 0.45, -0.38 + ky * 0.28, 0.95 + ky * 0.06)), (0.3, 0.22, 0.1), bevel=0.04)
box(P("Gold"), R0 + V((0, -0.66, 0.3)), (0.6, 0.06, 0.12), bevel=0.03)
tube(P("Gold"), [R0 + V((0.86, 0, 0.5)), R0 + V((1.05, 0, 0.5)), R0 + V((1.05, 0, 0.95))], 0.05, segs=8)
ell(P("Gold"), R0 + V((1.05, 0, 1.0)), (0.1, 0.1, 0.1))
B0 = O + V((0.6, -0.4, 3.65))
lathe(P("Dark"), [(0.32, B0.z), (0.34, B0.z + 0.05), (0.32, B0.z + 0.12)], segs=20, cx=B0.x, cy=B0.y)
lathe(P("Gold"), [(r, B0.z + z) for r, z in [(0.3, 0.12), (0.28, 0.2), (0.22, 0.32), (0.12, 0.4), (0.02, 0.42)]], segs=20, cx=B0.x, cy=B0.y)
ell(P("Gold"), B0 + V((0, 0, 0.46)), (0.06, 0.06, 0.06))
# paper shopping bags with rope handles
for k, (bx, by, col) in enumerate(((2.6, 0.45, "Cream"), (3.4, -0.2, "Rose"))):
    c = O + V((bx, by, 3.65))
    w, d, h = (1.0, 0.55, 1.15) if k == 0 else (0.8, 0.45, 0.9)
    box(P(col), c + V((0, 0, h / 2)), (w, d, h), bevel=0.04)
    band = "Pink" if col == "Cream" else "Cream"
    box(P(band), c + V((0, 0, h * 0.62)), (w + 0.03, d + 0.03, 0.16), bevel=0.02)
    for yy in (-d / 2 + 0.03, d / 2 - 0.03):
        tube(P(band), [c + V((-w * 0.25, yy, h - 0.05)), c + V((-w * 0.18, yy, h + 0.32)), c + V((w * 0.18, yy, h + 0.32)), c + V((w * 0.25, yy, h - 0.05))], 0.035, segs=6)
    flat_poly(P("Gold"), onplane(star_outline(5, 0.18, 0.08), c + V((0, -d / 2 - 0.02, h * 0.35))), (0, -1, 0), 0.03)
for j, col in enumerate(("Mint", "Butter", "Lilac", "Rose")):
    box(P(col), O + V((-0.6, 0.55, 3.8 + j * 0.27)), (1.3 - j * 0.06, 0.95, 0.25), bevel=0.1)

# ---------------- wall shelves (back on +Y)
O, P = prop("Shelf", (30, 0, 0))
for s in (1, -1):
    box(P("Wood"), O + V((s * 4.0, 0, 4.6)), (0.3, 1.7, 9.2), bevel=0.06)
box(P("Wood"), O + V((0, -0.05, 9.25)), (8.8, 1.9, 0.3), bevel=0.08)
box(P("Cream"), O + V((0, 0.8, 4.6)), (8.0, 0.1, 9.2), bevel=0.0)
for z in (0.3, 3.1, 6.0):
    box(P("Wood"), O + V((0, 0, z)), (8.0, 1.6, 0.2), bevel=0.04)
for i in range(18):
    ell(P("Pink"), O + V((-4.25 + i * 0.5, -0.96, 8.98)), (0.27, 0.06, 0.2), useg=12, vseg=6)
SWEATERS = ("Rose", "Mint", "Butter", "Lilac", "Aqua", "Cream")
for si, z in enumerate((0.4, 3.2, 6.1)):
    for k, x in enumerate((-2.9, -1.2)):
        for j in range(4 - (si + k) % 2):
            col = SWEATERS[(si * 3 + k * 2 + j) % len(SWEATERS)]
            box(P(col), O + V((x + 0.03 * ((j % 2) * 2 - 1), -0.05, z + 0.15 + j * 0.34)), (1.5, 1.15, 0.32), bevel=0.13)
    hb = O + V((1.5 if si != 1 else 2.2, -0.1, z + 0.1))
    lathe(P("Pink" if si != 1 else "Mint"), [(0.72, hb.z), (0.72, hb.z + 1.0)], segs=24, cx=hb.x, cy=hb.y)
    lathe(P("Cream"), [(0.78, hb.z + 0.9), (0.78, hb.z + 1.15)], segs=24, cx=hb.x, cy=hb.y)
    tube(P("Cream"), [hb + V((0.735 * cos(2 * pi * i / 24), 0.735 * sin(2 * pi * i / 24), 0.45)) for i in range(24)], 0.05, segs=6, closed=True)
    if si != 1:
        bk = O + V((3.15, -0.1, z + 0.1))
        lathe(P("WoodDark"), [(0.45, bk.z), (0.55, bk.z + 0.6), (0.58, bk.z + 0.65)], segs=20, cx=bk.x, cy=bk.y, wave=lambda a, zz: 0.03 * sin(10 * a + zz * 20))
        ell(P("Lilac" if si == 0 else "Butter"), bk + V((0, 0, 0.62)), (0.45, 0.45, 0.25))
bow(P("Pink"), P("Gold"), O + V((0, -1.02, 9.25)), (0, -1, 0), 0.32, tails=0.35, loop_rad=0.07)

# ---------------- standing mirror
O, P = prop("Mirror", (42, 0, 0))
MC = O + V((0, 0, 4.7))
ov = circle_outline(2.5, 48, rx=1.35)
tube(P("Gold"), onplane(ov, MC), 0.15, segs=10, closed=True)
flat_poly(P("Mirror"), onplane([(u * 0.97, v * 0.97) for u, v in ov], MC), (0, -1, 0), 0.08)
flat_poly(P("Wood"), onplane([(u * 1.0, v * 1.0) for u, v in ov], MC + V((0, 0.12, 0))), (0, -1, 0), 0.08)
for s in (1, -1):
    tube(P("Wood"), [MC + V((s * 1.5, 0, 0)), MC + V((s * 1.62, 0, -1.6)), O + V((s * 1.9, 0.7, 0.08))], 0.11, segs=8)
    tube(P("Wood"), [MC + V((s * 1.62, 0, -1.6)), O + V((s * 1.9, -0.7, 0.08))], 0.09, segs=8)
    ell(P("Gold"), MC + V((s * 1.52, 0, 0)), (0.16, 0.16, 0.16))
flat_poly(P("Gold"), onplane(star_outline(5, 0.42, 0.18), MC + V((0, -0.02, 2.85))), (0, -1, 0), 0.12)
bow(P("Pink"), P("Pink"), MC + V((0, -0.18, -2.45)), (0, -1, 0), 0.3, tails=0.4, loop_rad=0.07)

# ---------------- fitting room (open front, back against a wall on +Y)
O, P = prop("Fitting", (54, 0, 0))
RZ, W2 = 8.4, 2.9
rail = [O + V((-W2, W2, RZ)), O + V((-W2, -W2 + 0.5, RZ)), O + V((-W2 + 0.5, -W2, RZ)), O + V((W2 - 0.5, -W2, RZ)), O + V((W2, -W2 + 0.5, RZ)), O + V((W2, W2, RZ))]
tube(P("Gold"), resample(rail, 30), 0.08, segs=8)
for s in (1, -1):
    tube(P("Gold"), [O + V((s * W2, -W2, 0)), O + V((s * W2, -W2, RZ))], 0.09, segs=8)
    ell(P("Gold"), O + V((s * W2, -W2, RZ + 0.1)), (0.16, 0.16, 0.16))
    lathe(P("Gold"), [(0.25, 0.0), (0.22, 0.12)], segs=12, cx=O.x + s * W2, cy=O.y - W2)


def curtain(p0, p1, folds, top, bottom, gather=None):
    p0, p1 = V(p0), V(p1)
    d = (p1 - p0)
    nrm = d.cross(Z).normalized()

    def fn(u, v):
        g = 1.0 if gather is None else lerp(1.0, gather, smoothstep(0.35, 0.55, v) * (1 - smoothstep(0.55, 0.95, v)))
        uu = u * g if gather is not None else u
        p = p0 + d * uu
        z = lerp(top, bottom, v)
        return p + nrm * (0.14 * sin(folds * 2 * pi * u)) + V((0, 0, z))

    solid_sheet(P("Pink"), fn, folds * 6, 10, 0.05)


curtain(O + V((-W2, -W2, 0)), O + V((0.4, -W2, 0)), 6, RZ - 0.1, 0.25, gather=0.75)
curtain(O + V((-W2, W2, 0)), O + V((-W2, -W2, 0)), 7, RZ - 0.1, 0.25)
curtain(O + V((W2, -W2, 0)), O + V((W2, W2, 0)), 7, RZ - 0.1, 0.25)
for i in range(13):
    x = -W2 + i * (2 * W2) / 12
    ell(P("Rose"), O + V((x, -W2 - 0.08, RZ - 0.15)), (0.27, 0.08, 0.3), useg=12, vseg=6)
tube(P("Gold"), [O + V((-1.1, -W2 - 0.15, 4.0 + 0.25 * cos(2 * pi * i / 12))) + V((0.25 * sin(2 * pi * i / 12), 0, 0)) for i in range(12)], 0.06, segs=6, closed=True)
FT = O + V((0, -W2 - 0.1, RZ + 1.15))
tube(P("Gold"), [FT + V((0, 0.05, -0.55)), FT + V((0, 0.05, -1.05))], 0.04, segs=6)
oval = circle_outline(0.55, 36, rx=1.4)
flat_poly(P("Cream"), onplane(oval, FT), (0, -1, 0), 0.12)
tube(P("Gold"), onplane(oval, FT + V((0, -0.065, 0))), 0.05, segs=6, closed=True)
S.pivot("FittingText", FT + V((0, -0.07, 0)))
rug = lambda u, v: V((O.x + v * (2.1 + 0.12 * sin(14 * 2 * pi * u)) * cos(2 * pi * u), O.y + v * (2.1 + 0.12 * sin(14 * 2 * pi * u)) * sin(2 * pi * u), 0.05))
solid_sheet(P("Cream"), rug, 56, 2, 0.05, closed_u=True)

# ---------------- Pep mannequin (a foam Pep on a stand)
O, P = prop("Dummy", (64, 0, 0))
lathe(P("WoodDark"), [(1.0, 0.0), (1.05, 0.12), (0.9, 0.28), (0.0, 0.3)], segs=28, cx=O.x, cy=O.y)
tube(P("Gold"), [O + V((0, 0, 0.25)), O + V((0, 0, 2.7))], 0.09, segs=10)
ell(P("Gold"), O + V((0, 0, 1.4)), (0.15, 0.15, 0.08))
ell(P("Foam"), O + V((0, 0.12, 3.3)), (1.05, 0.95, 0.9))
HC = O + V((0, -0.05, 4.95))
HR = 0.8 * 1.3
ell(P("Foam"), HC, (HR, HR, HR), useg=28, vseg=16)
for s in (1, -1):
    ell(P("Dark"), HC + V((s * 0.36, -HR * 0.93, 0.2)), (0.1, 0.05, 0.13), useg=10, vseg=6)
    ell(P("Rose"), HC + V((s * 0.6, -HR * 0.8, -0.12)), (0.14, 0.05, 0.09), useg=10, vseg=6)
S.pivot("DummyHead", HC)

# ---------------- bargain bin
O, P = prop("Bin", (72, 0, 0))
lathe(P("WoodDark"), [(1.5, 0.05), (1.6, 0.4), (1.85, 1.8), (1.75, 1.8), (1.5, 0.45), (0.0, 0.4)], segs=36, cx=O.x, cy=O.y, wave=lambda a, z: 0.035 * sin(14 * a + z * 9))
tube(P("Wood"), [O + V((1.86 * cos(2 * pi * i / 36), 1.86 * sin(2 * pi * i / 36), 1.84)) for i in range(36)], 0.1, segs=8, closed=True)
for k, (dx, dy, dz, r, col) in enumerate([(-0.6, 0.2, 1.75, 0.8, "Rose"), (0.5, -0.3, 1.8, 0.75, "Mint"), (0.1, 0.6, 1.95, 0.7, "Butter"), (0.8, 0.5, 1.7, 0.6, "Lilac"), (-0.4, -0.6, 1.85, 0.62, "Aqua")]):
    ell(P(col), O + V((dx, dy, dz)), (r, r * 0.85, r * 0.42), post=lambda p, k=k: p + V((0, 0, 0.06 * sin(p.x * 6 + k))))
ribbon(P("Rose"), [O + V((1.2, -1.1, 1.9)), O + V((1.6, -1.5, 1.5)), O + V((1.7, -1.65, 0.9))], 0.45, 0.06, segs=8)
BT = O + V((0, -1.2, 3.25))
tube(P("Gold"), [O + V((0, -0.4, 1.6)), BT + V((0, 0.06, -0.4))], 0.05, segs=6)
tag_o = rrect_outline(2.0, 0.85, 0.22)
flat_poly(P("Cream"), onplane(tag_o, BT), (0, -1, 0), 0.1)
tube(P("Pink"), onplane(tag_o, BT + V((0, -0.06, 0))), 0.04, segs=6, closed=True)
S.pivot("BinText", BT + V((0, -0.06, 0)))

# ---------------- pendant lamp (pivot at the ceiling)
O, P = prop("Lamp", (80, 0, 10))
lathe(P("Gold"), [(0.35, O.z), (0.3, O.z - 0.18)], segs=16, cx=O.x, cy=O.y)
tube(P("Dark"), [O + V((0, 0, -0.15)), O + V((0, 0, -2.0))], 0.04, segs=6)


def shade(u, v):
    a = 2 * pi * u
    r = lerp(0.28, 1.25, v ** 1.3) + 0.07 * v * abs(sin(6 * a))
    return V((O.x + r * cos(a), O.y + r * sin(a), O.z - 2.0 - 0.95 * v))


solid_sheet(P("Pink"), shade, 48, 6, 0.04, closed_u=True)
ell(P("Glow"), O + V((0, 0, -2.75)), (0.32, 0.32, 0.36))
for i in range(12):
    a = 2 * pi * (i + 0.5) / 12
    ell(P("Cream"), shade((i + 0.5) / 12, 1.0) + V((0, 0, -0.1)), (0.08, 0.08, 0.08))

# ---------------- potted plant
O, P = prop("Plant", (88, 0, 0))
lathe(P("Cream"), [(0.0, 0.0), (0.7, 0.0), (0.82, 0.8), (0.98, 1.6), (0.9, 1.6), (0.0, 1.45)], segs=28, cx=O.x, cy=O.y)
lathe(P("Pink"), [(0.84, 0.95), (0.9, 1.2)], segs=28, cx=O.x, cy=O.y)
lathe(P("Pink"), [(0.92, 1.18), (0.81, 0.95)], segs=28, cx=O.x, cy=O.y)
for i in range(9):
    a = 2 * pi * i / 9 + 0.3
    lean = 0.5 + 0.35 * (i % 3) / 2
    tip = O + V((cos(a) * 1.7 * lean, sin(a) * 1.7 * lean, 2.6 + 1.1 * (1 - lean) + 0.4 * (i % 2)))
    base = O + V((cos(a) * 0.15, sin(a) * 0.15, 1.45))
    mid = base.lerp(tip, 0.6) + V((0, 0, 0.5))
    tube(P("Leaf"), [base, mid, tip], 0.05, segs=6)
    d = (tip - mid).normalized()
    side = d.cross(Z).normalized()
    up = side.cross(d).normalized()
    ell(P("Leaf"), tip + d * 0.45, (0.6, 0.38, 0.05), axes=(d, side, up), useg=16, vseg=8, post=lambda p, c=tip + d * 0.45, up=up, d=d: p + up * (0.12 * ((p - c).dot(d)) ** 2 * -1.2))

# ---------------- exit door (arched, front faces -Y into the room)
O, P = prop("Door", (98, 0, 0))
DW, DH = 5.2, 8.2


def arch(w, h, n=20):
    pts = [(w / 2, 0.0)]
    for i in range(n + 1):
        a = pi * i / n
        pts.append(((w / 2) * cos(a), h - w / 2 + (w / 2) * sin(a)))
    pts.append((-w / 2, 0.0))
    return pts


flat_poly(P("Pink"), onplane(arch(DW, DH), O + V((0, 0, 0))), (0, -1, 0), 0.4)
tube(P("Wood"), onplane(arch(DW + 0.5, DH + 0.25), O + V((0, -0.05, 0)))[1:-1], 0.3, segs=8)
for s in (1, -1):
    box(P("Wood"), O + V((s * (DW / 2 + 0.25), -0.05, (DH - DW / 2) / 2)), (0.6, 0.6, DH - DW / 2), bevel=0.08)
    box(P("Cream"), O + V((s * 1.15, -0.22, 2.0)), (1.6, 0.08, 2.6), bevel=0.06)
box(P("WoodDark"), O + V((0, -0.3, 0.12)), (DW + 1.4, 0.9, 0.24), bevel=0.06)
WC = O + V((0, -0.22, DH - DW / 2 + 0.2))
flat_poly(P("Sky"), onplane(circle_outline(1.25, 32), WC), (0, -1, 0), 0.1)
tube(P("Gold"), onplane(circle_outline(1.25, 32), WC + V((0, -0.06, 0))), 0.1, segs=8, closed=True)
flat_poly(P("Gold"), onplane(star_outline(5, 0.7, 0.3), WC + V((0, -0.1, 0))), (0, -1, 0), 0.08)
tube(P("Gold"), [O + V((1.7, -0.35, 4.0)), O + V((1.7, -0.6, 4.0))], 0.09, segs=8)
ell(P("Gold"), O + V((1.7, -0.62, 4.0)), (0.2, 0.2, 0.2))
DT = O + V((0, -0.35, DH + 0.9))
sign_o = rrect_outline(3.2, 0.95, 0.3, bump=0.06, bumps=6)
flat_poly(P("Cream"), onplane(sign_o, DT), (0, -1, 0), 0.14)
tube(P("Pink"), onplane(sign_o, DT + V((0, -0.075, 0))), 0.045, segs=6, closed=True)
S.pivot("DoorText", DT + V((0, -0.08, 0)))
for s in (1, -1):
    flat_poly(P("Gold"), onplane(star_outline(5, 0.32, 0.14), DT + V((s * 2.05, -0.05, 0))), (0, -1, 0), 0.08)

# ---------------- big shop sign (pivot at its centre)
O, P = prop("Sign", (112, 0, 6))
box(P("Cream"), O, (15.0, 0.35, 3.0), bevel=0.5)
sg = rrect_outline(15.1, 3.1, 0.75)
tube(P("Pink"), onplane(sg, O + V((0, -0.17, 0))), 0.13, segs=8, closed=True)
for i in range(27):
    x = -6.5 + i * 0.5
    for zz in (1.62, -1.62):
        ell(P("Pink"), O + V((x, -0.05, zz)), (0.27, 0.12, 0.2), useg=12, vseg=6)
for s in (1, -1):
    flat_poly(P("Gold"), onplane(star_outline(5, 0.75, 0.32), O + V((s * 6.5, -0.22, 0.05))), (0, -1, 0), 0.14)
    ell(P("Gold"), O + V((s * 5.4, -0.2, 1.45)), (0.12, 0.12, 0.12))
    tube(P("Gold"), [O + V((s * 5.4, 0, 1.45)), O + V((s * 5.4, 0, 3.6))], 0.05, segs=6)
S.pivot("SignText", O + V((0, -0.2, 0)))

# ---------------- chalkboard easel
O, P = prop("Easel", (126, 0, 0))
for s in (1, -1):
    tube(P("Wood"), [O + V((s * 1.55, -0.35, 0)), O + V((s * 1.45, 0, 5.6))], 0.1, segs=8)
tube(P("Wood"), [O + V((0, 1.4, 0)), O + V((0, 0.15, 5.2))], 0.09, segs=8)
EC = O + V((0, -0.25, 3.3))
box(P("Dark"), EC, (2.9, 0.12, 2.9), bevel=0.04)
for z in (1.45, -1.45):
    box(P("Wood"), EC + V((0, -0.02, z)), (3.2, 0.2, 0.22), bevel=0.05)
for s in (1, -1):
    box(P("Wood"), EC + V((s * 1.5, -0.02, 0)), (0.22, 0.2, 3.1), bevel=0.05)
box(P("Wood"), EC + V((0, -0.25, -1.55)), (2.8, 0.45, 0.1), bevel=0.03)
for i, col in enumerate(("Cream", "Pink", "Butter")):
    tube(P(col), [EC + V((-0.9 + i * 0.35, -0.38, -1.48)), EC + V((-0.62 + i * 0.35, -0.38, -1.48))], 0.05, segs=6)
top_o = rrect_outline(3.0, 0.9, 0.3, bump=0.06, bumps=5)
flat_poly(P("Pink"), onplane(top_o, EC + V((0, -0.05, 2.1))), (0, -1, 0), 0.12)
S.pivot("EaselText", EC + V((0, -0.07, 0)))
S.pivot("EaselTitle", EC + V((0, -0.12, 2.1)))

# ---------------- round rug
O, P = prop("Rug", (0, 16, 0))
for col, R0_, z in (("Pink", 7.0, 0.05), ("Cream", 5.7, 0.08), ("Rose", 4.3, 0.11)):
    solid_sheet(P(col), lambda u, v, R0_=R0_, z=z: V((O.x + v * (R0_ + 0.22 * abs(sin(10 * pi * u))) * cos(2 * pi * u), O.y + v * (R0_ + 0.22 * abs(sin(10 * pi * u))) * sin(2 * pi * u), z)), 80, 3, 0.04, closed_u=True)

# ---------------- arched window (fake, sunny)
O, P = prop("Window", (138, 0, 0))
WW, WH, WZ = 4.4, 6.4, 3.0
win = arch(WW, WH)
flat_poly(P("Sky"), onplane(win, O + V((0, 0.05, WZ))), (0, -1, 0), 0.1)
tube(P("Wood"), onplane(win, O + V((0, -0.05, WZ)))[1:-1] + [O + V((-WW / 2, -0.05, WZ)), O + V((WW / 2, -0.05, WZ))], 0.18, segs=8, closed=True)
tube(P("Wood"), [O + V((0, -0.05, WZ)), O + V((0, -0.05, WZ + WH))], 0.09, segs=6)
tube(P("Wood"), [O + V((-WW / 2, -0.05, WZ + 2.6)), O + V((WW / 2, -0.05, WZ + 2.6))], 0.09, segs=6)
box(P("Wood"), O + V((0, -0.35, WZ - 0.1)), (WW + 1.0, 0.8, 0.22), bevel=0.06)
for s in (1, -1):
    def drape(u, v, s=s):
        x = s * (WW / 2 + 0.2 - (0.9 + 0.25 * sin(3 * pi * u)) * u * (1 - 0.55 * smoothstep(0.35, 0.6, v) * (1 - smoothstep(0.6, 1.0, v))))
        return V((O.x + x, O.y - 0.3 - 0.1 * sin(4 * pi * u), WZ + WH + 0.3 - (WH + 0.1) * v))
    solid_sheet(P("Rose"), drape, 12, 12, 0.05)
    ell(P("Gold"), O + V((s * (WW / 2 - 0.15), -0.4, WZ + 2.4)), (0.18, 0.12, 0.16))
tube(P("Gold"), [O + V((-WW / 2 - 0.7, -0.35, WZ + WH + 0.35)), O + V((WW / 2 + 0.7, -0.35, WZ + WH + 0.35))], 0.07, segs=8)
for s in (1, -1):
    ell(P("Gold"), O + V((s * (WW / 2 + 0.8), -0.35, WZ + WH + 0.35)), (0.15, 0.15, 0.15))

# ---------------- tufted pouf
O, P = prop("Pouf", (146, 0, 0))
ell(P("Pink"), O + V((0, 0, 0.75)), (1.25, 1.25, 0.7), useg=32, vseg=16, post=lambda p: p + (p - (O + V((0, 0, 0.75)))).normalized() * (-0.05 * abs(sin(4 * math.atan2(p.y - O.y, p.x - O.x)))))
tube(P("Cream"), [O + V((1.27 * cos(2 * pi * i / 40), 1.27 * sin(2 * pi * i / 40), 0.75)) for i in range(40)], 0.07, segs=6, closed=True)
for i in range(4):
    a = 2 * pi * i / 4 + pi / 4
    ell(P("Gold"), O + V((0.6 * cos(a), 0.6 * sin(a), 1.32)), (0.07, 0.07, 0.05))
ell(P("Gold"), O + V((0, 0, 1.45)), (0.08, 0.08, 0.06))
for i in range(4):
    a = 2 * pi * i / 4 + pi / 4
    lathe(P("Wood"), [(0.12, 0.0), (0.1, 0.2)], segs=10, cx=O.x + 0.85 * cos(a), cy=O.y + 0.85 * sin(a))

# ================================================================== build, export, preview
A.build(flat_suffixes=("_Lens",))
S.build(flat_suffixes=("_Sky", "_Mirror", "Sign_Cream", "Door_Pink", "Easel_Pink", "Bin_Cream", "Fitting_Cream"))
for kit in (A, S):
    for n, o in kit.objs.items():
        t = sum(len(p.vertices) - 2 for p in o.data.polygons)
        if t > 8000:
            print("BIG", n, t)
A.export(os.path.join(ART, "ThriftAccKit.glb"))
S.export(os.path.join(ART, "ThriftShopKit.glb"))

PAL = {
    "A": (255, 105, 165), "B": (255, 245, 250), "C": (255, 205, 80), "Gold": (240, 188, 70), "Lens": (70, 45, 85),
    "Wood": (232, 178, 128), "WoodDark": (176, 114, 88), "Cream": (255, 246, 236), "Pink": (240, 96, 156),
    "Rose": (255, 165, 198), "Dark": (70, 36, 44), "Leaf": (110, 200, 120), "Sky": (175, 225, 255),
    "Mint": (160, 235, 200), "Butter": (255, 225, 130), "Lilac": (200, 170, 255), "Aqua": (125, 215, 255),
    "Mirror": (215, 232, 245), "Glow": (255, 226, 150), "Foam": (250, 238, 228),
}
A.paint(PAL, emissive=(), glass=())
S.paint(PAL, emissive=("Glow", "Sky"), glass=())

# preview head (not exported)
hb = bmesh.new()
ell(hb, (0, 0, 0), (0.8, 0.8, 0.8), useg=32, vseg=16)
for s in (1, -1):
    ell(hb, (s * 0.32, -0.6, 0.18), (0.275, 0.275, 0.275))
headme = bpy.data.meshes.new("PreviewHead")
hb.to_mesh(headme)
head = bpy.data.objects.new("PreviewHead", headme)
bpy.context.scene.collection.objects.link(head)
hm = bpy.data.materials.new("HeadMat")
hm.use_nodes = True
hm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.35, 0.75, 1.0, 1)
headme.materials.append(hm)
for p in headme.polygons:
    p.use_smooth = True

shoot = render_rig(0.0)
tiles = []
for kind in WORN:
    objs = [o for n, o in A.objs.items() if n.startswith(kind + "_")]
    path = os.path.join(PREVIEW, "worn_%s.png" % kind)
    shoot((0.55, -1, 0.35), (0, 0, -0.15), 2.8, path, res=(300, 300), show=objs + [head])
for kind in DISP:
    objs = [o for n, o in A.objs.items() if n.startswith("D" + kind + "_") or n.startswith("Hanger_")]
    path = os.path.join(PREVIEW, "disp_%s.png" % kind)
    shoot((0.2, -1, 0.1), (0, 0, -1.7), 4.2, path, res=(260, 360), show=objs)
icon_objs = [o for n, o in A.objs.items() if n.startswith("DScarf_") or n.startswith("Hanger_")]
ICON = os.path.join(ART, "ui", "icon_style.png")
os.makedirs(os.path.dirname(ICON), exist_ok=True)
shoot((0.25, -1, 0.15), (0, 0, -1.4), 3.6, ICON, res=(256, 256), show=icon_objs)


def post_icon(path):
    """Punchier colours, and bleed edge colours into the transparent pixels (no dark fringes)."""
    import numpy as np
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb = a[..., :3]
    lum = (rgb * np.array([0.299, 0.587, 0.114])).sum(-1, keepdims=True)
    rgb = np.clip(lum + (rgb - lum) * 1.3, 0, 1)
    al = a[..., 3:4]
    filled = (al[..., 0] > 0.02).copy()
    col = np.where(filled[..., None], rgb, 0)
    for _ in range(12):
        acc = np.zeros_like(col)
        cnt = np.zeros(filled.shape, np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                acc += np.roll(np.roll(col * filled[..., None], dy, 0), dx, 1)
                cnt += np.roll(np.roll(filled.astype(np.float32), dy, 0), dx, 1)
        grow = (~filled) & (cnt > 0)
        col[grow] = acc[grow] / cnt[grow][:, None]
        filled = filled | grow
    out = np.concatenate([np.where((al > 0.02), rgb, col), al], -1)
    img.pixels.foreach_set(out.astype(np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()


post_icon(ICON)
sobjs = list(S.objs.values())
for name, off in OFF.items():
    objs = [o for n, o in S.objs.items() if n.startswith(name + "_")]
    if not objs:
        continue
    # frame each prop by its bounds
    lo = V((1e9, 1e9, 1e9))
    hi = V((-1e9, -1e9, -1e9))
    for o in objs:
        for v in o.data.vertices:
            lo = V((min(lo.x, v.co.x), min(lo.y, v.co.y), min(lo.z, v.co.z)))
            hi = V((max(hi.x, v.co.x), max(hi.y, v.co.y), max(hi.z, v.co.z)))
    c = (lo + hi) / 2
    size = max(hi.x - lo.x, hi.z - lo.z, (hi.y - lo.y) * 0.6) * 1.15
    shoot((0.45, -1, 0.35), c, size, os.path.join(PREVIEW, "prop_%s.png" % name), res=(320, 320), show=objs)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "ThriftKit.blend"))
print("ALL_DONE")
