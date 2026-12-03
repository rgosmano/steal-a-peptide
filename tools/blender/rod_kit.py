# The fishing rods sold by the Pinktide Fisherman, from the user's rod sheet, plus a starter rod and
# the bobber. Each rod stands upright (butt at z = 0, tip at the top, the reel hanging toward -Y).
#   Twig      bamboo starter rod: knotted segments, twine grip, little wooden reel, red-white float
#   Starlight Starlight Ribbon Rod: pink + white enamel, gold filigree, quilted grip, big pink bow,
#             gold reel with a star, star-gem butt, bow-and-star lure
#   River     Riverbloom Rod: blue enamel wrapped in green vines and leaves, silver fittings, wave
#             reel, braided green grip, water-drop orb butt, little fish lure
#   Crimson   Crimson Reaver Rod: dark forged metal with red thorns, red reel with a star, black
#             grip with red wraps, ruby crystal butt, spiky red fish lure
#
# Run headless:  blender -b --factory-startup -P tools/blender/rod_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/RodKit.glb, art/ui/rod_<id>.png and art/RodKit.blend.
# Naming: <Rod>_<Colour> (Twig_, Starlight_, River_, Crimson_, Bobber_). Pivot_<Rod>Grip = where the
# hand holds it, Pivot_<Rod>Tip = the line's end at the tip, Pivot_Bobber = the float's centre.
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix
from math import sin, cos, pi

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kitlib import *  # noqa: F401,F403

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = argv[0] if argv else os.getcwd()
PREVIEW = argv[1] if len(argv) > 1 else os.path.join(ROOT, "art")
ART = os.path.join(ROOT, "art")
UI = os.path.join(ART, "ui")
os.makedirs(PREVIEW, exist_ok=True)
os.makedirs(UI, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

K = Kit("RodKit")
L = 7.6  # rod length (studs)
GRIP_Z = 1.55  # where the hand holds it


def ring(bm, center, normal, r, rad, n=20, segs=5):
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


class Rod:
    """A rod blank along a gently bending curve, with helpers to dress it."""

    def __init__(self, name, x, bend=0.55):
        self.name, self.x, self.bend = name, x, bend

    def at(self, t, off=Vector((0, 0, 0))):
        """Point on the blank's centre line at t (0 = butt, 1 = tip)."""
        z = L * t
        bx = self.bend * max(0.0, (t - 0.45) / 0.55) ** 2.2
        return Vector((self.x + bx, 0, z)) + off

    def axis(self, t):
        return (self.at(min(1, t + 0.01)) - self.at(max(0, t - 0.01))).normalized()

    def blank(self, colour, r0, r1, t0=0.0, t1=1.0, steps=40):
        pts = [self.at(lerp(t0, t1, i / steps)) for i in range(steps + 1)]
        tube(K(f"{self.name}_{colour}"), pts, r0, segs=12, radfn=lambda u: lerp(1.0, r1 / r0, u))

    def band(self, colour, t, r, w=0.06):
        p = self.at(t)
        ax = self.axis(t)
        tube(K(f"{self.name}_{colour}"), [p - ax * w / 2, p + ax * w / 2], r, segs=14)

    def guides(self, colour, wrap, ts, r_blank):
        for i, t in enumerate(ts):
            p, ax = self.at(t), self.axis(t)
            size = lerp(0.2, 0.08, t)
            c = p + Vector((0, -size - r_blank, 0))
            ring(K(f"{self.name}_{colour}"), c, ax, size, 0.018, n=16, segs=4)
            tube(K(f"{self.name}_{colour}"), [c + Vector((0, size, 0)), p + Vector((0, -r_blank * 0.6, 0))], 0.02, segs=4)
            self.band(wrap, t, r_blank + 0.012, 0.09)

    def tip(self):
        return self.at(1.0)


def reel(rod, t, body, side, spool, handle, knob, emblem=None, r=0.32):
    """A baitcaster-style reel hanging under the rod at t: two side plates, a spool, a crank."""
    p = rod.at(t)
    c = p + Vector((0, -0.42, 0))
    tube(K(f"{rod.name}_{body}"), [p + Vector((0, -0.05, 0)), c + Vector((0, 0.12, 0))], 0.07, segs=8)  # foot
    for s in (1, -1):
        disc(K(f"{rod.name}_{side}"), c + Vector((s * 0.2, 0, 0)), (1, 0, 0), r, 0.07, n=28)
        ring(K(f"{rod.name}_{body}"), c + Vector((s * 0.24, 0, 0)), (1, 0, 0), r * 0.95, 0.025, n=28)
    # the spool: built along Z in its own mesh, laid along X at the reel centre
    RY = Matrix.Rotation(pi / 2, 3, "Y")
    placed(K(f"{rod.name}_{spool}"), lambda b: lathe(b, [(r * 0.7, -0.17), (r * 0.78, -0.12), (r * 0.78, 0.12), (r * 0.7, 0.17)], segs=24), lambda co: c + RY @ co)
    # crank arm + knob on the +X side
    arm0 = c + Vector((0.3, 0, 0))
    arm1 = arm0 + Vector((0.08, 0.05, -0.42))
    tube(K(f"{rod.name}_{handle}"), [arm0, arm1], 0.035, segs=6)
    ell(K(f"{rod.name}_{knob}"), arm1 + Vector((0.12, 0, 0)), (0.12, 0.08, 0.08), useg=12, vseg=8)
    if emblem:
        emblem(c + Vector((-0.27, 0, 0)))
    return c


def placed(bm, build, xf):
    """Build a piece in its own bmesh (build(tmp)), move it through xf(co) -> co, merge into bm."""
    tmp = bmesh.new()
    build(tmp)
    for v in tmp.verts:
        v.co = xf(v.co.copy())
    me = bpy.data.meshes.new("tmp_piece")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


# ============================================================== TWIG (starter, bamboo)
tw = Rod("Twig", 0.0, bend=0.35)
tw.blank("Bamboo", 0.075, 0.025, 0.0, 1.0)
for k in range(1, 9):
    t = k / 9.5
    tw.band("Node", t, lerp(0.085, 0.032, t), 0.07)
for k in range(10):  # twine wrapped grip
    t = lerp(0.12, 0.3, k / 9)
    tw.band("Twine", t, 0.09, 0.05)
tw.band("Node", 0.0, 0.08, 0.12)
tw.guides("Node", "Twine", [0.42, 0.58, 0.72, 0.85, 0.95], 0.05)
reel(tw, 0.36, "Wood", "Wood", "Spool", "Wood", "Node", r=0.26)
# a little red-and-white float clipped to the line by the tip
fl = tw.tip() + Vector((0.05, 0, -1.1))
tube(K("Twig_Line"), [tw.tip(), fl + Vector((0, 0, 0.18))], 0.008, segs=4)
ell(K("Twig_Red"), fl + Vector((0, 0, 0.06)), (0.12, 0.12, 0.12), useg=14, vseg=8, post=lambda co: (co.x, co.y, max(co.z, fl.z + 0.0)))
ell(K("Twig_Node"), fl, (0.12, 0.12, 0.12), useg=14, vseg=8, post=lambda co: (co.x, co.y, min(co.z, fl.z)))

# ============================================================== STARLIGHT RIBBON ROD
st = Rod("Starlight", 3.0)
st.blank("White", 0.085, 0.024, 0.0, 1.0)
for (t0, t1) in ((0.36, 0.5), (0.62, 0.7), (0.8, 0.86)):  # pink enamel sections
    st.blank("Pink", lerp(0.088, 0.025, t0) + 0.006, lerp(0.088, 0.025, t1) + 0.006, t0, t1, steps=10)
    st.band("Gold", t0, lerp(0.09, 0.026, t0) + 0.012, 0.05)
    st.band("Gold", t1, lerp(0.09, 0.026, t1) + 0.012, 0.05)
# quilted white grip: crossing gold diamond lines over a fat white handle
g0, g1 = 0.11, 0.31
st.blank("Cream", 0.12, 0.11, g0, g1, steps=10)
for d in (1, -1):
    for k in range(6):
        pts = []
        for i in range(25):
            u = i / 24
            t = lerp(g0, g1, u)
            a = d * 2 * pi * u * 1.2 + k * pi / 3
            pts.append(st.at(t) + Vector((0.123 * cos(a), 0.123 * sin(a), 0)))
        tube(K("Starlight_Gold"), pts, 0.009, segs=4)
for t in (g0, g1):
    st.band("Gold", t, 0.135, 0.07)
st.blank("Pink", 0.1, 0.095, 0.03, g0, steps=4)
# star-gem butt: a gold 4-point star with a pink crystal
bp = st.at(0.0) + Vector((0, 0, -0.25))
star4(K("Starlight_Gold"), bp, (0, -1, 0), 0.34, thick=0.06)
gem(K("Starlight_Gem"), bp + Vector((0, -0.07, 0)), 0.1, 0.16, axis=(0, -1, 0))
tube(K("Starlight_Gold"), [st.at(0.0), bp + Vector((0, 0, 0.2))], 0.06, segs=8)
# the big pink bow at the top of the grip, with long satin tails
bw = st.at(0.33) + Vector((0, -0.12, 0))
for s in (1, -1):
    ell(K("Starlight_Pink"), bw + Vector((s * 0.32, -0.02, 0.06)), (0.32, 0.08, 0.2), axes=frame_from((s * 0.6, -1, 0.35)), useg=14, vseg=8)
    pts = [bw + Vector((s * (0.08 + 0.2 * u), -0.04, -0.15 - 1.6 * u)) + Vector((0.07 * sin(u * 7), 0, 0)) for u in [i / 12 for i in range(13)]]
    tube(K("Starlight_Rose"), pts, 0.09, segs=8, flat=0.2, radfn=lambda u: 1 - 0.3 * u)
ell(K("Starlight_Gold"), bw + Vector((0, -0.06, 0.04)), (0.09, 0.07, 0.09), useg=10, vseg=8)
star4(K("Starlight_Gold"), bw + Vector((0, -0.14, 0.04)), (0, -1, 0), 0.16, thick=0.03)
st.guides("Gold", "Pink", [0.45, 0.58, 0.69, 0.79, 0.88, 0.96], 0.05)
for t in (0.55, 0.75, 0.92):  # little gold stars along the blank
    star4(K("Starlight_Gold"), st.at(t) + Vector((0.0, -0.06, 0)), (0, -1, 0), 0.08, thick=0.015)


def star_emblem(c):
    star4(K("Starlight_Gold"), c, (-1, 0, 0), 0.2, thick=0.03)
    gem(K("Starlight_Gem"), c + Vector((-0.03, 0, 0)), 0.05, 0.07, axis=(-1, 0, 0))


reel(st, 0.4, "Gold", "Gold", "Spool", "Gold", "Pink", star_emblem)
# lure: a little pink bow with a star crystal hanging from the tip
lt = st.tip() + Vector((0.02, 0, -1.25))
tube(K("Starlight_Line"), [st.tip(), lt + Vector((0, 0, 0.12))], 0.008, segs=4)
for s in (1, -1):
    ell(K("Starlight_Pink"), lt + Vector((s * 0.13, 0, 0.05)), (0.13, 0.04, 0.08), axes=frame_from((s * 0.5, -1, 0.3)), useg=10, vseg=6)
gem(K("Starlight_Gem"), lt + Vector((0, 0, -0.18)), 0.07, 0.12)
star4(K("Starlight_Gold"), lt + Vector((0, -0.03, 0.04)), (0, -1, 0), 0.07, thick=0.012)

# ============================================================== RIVERBLOOM ROD
rv = Rod("River", 6.0)
rv.blank("Blue", 0.085, 0.024, 0.0, 1.0)
# braided green grip
g0, g1 = 0.12, 0.32
rv.blank("Moss", 0.115, 0.108, g0, g1, steps=10)
for d in (1, -1):
    for k in range(4):
        pts = []
        for i in range(31):
            u = i / 30
            a = d * 2 * pi * u * 2.0 + k * pi / 2
            pts.append(rv.at(lerp(g0, g1, u)) + Vector((0.118 * cos(a), 0.118 * sin(a), 0)))
        tube(K("River_Leaf"), pts, 0.02, segs=4)
for t in (g0, g1, 0.36):
    rv.band("Silver", t, 0.13, 0.06)
# silver ferrule and the glass water-drop orb at the butt
lathe(K("River_Silver"), [(0.06, -0.05), (0.13, 0.0), (0.12, 0.12), (0.1, 0.18)], segs=16, cx=rv.x)
ell(K("River_Glass"), rv.at(0) + Vector((0, 0, -0.32)), (0.24, 0.24, 0.27), useg=20, vseg=12)
ring(K("River_Silver"), rv.at(0) + Vector((0, 0, -0.12)), (0, 0, 1), 0.14, 0.03, n=16)
for k in range(4):
    a = pi / 2 * k
    tube(K("River_Silver"), [rv.at(0) + Vector((0.14 * cos(a), 0.14 * sin(a), -0.12)), rv.at(0) + Vector((0.2 * cos(a), 0.2 * sin(a), -0.3))], 0.015, segs=4)
# green vines spiralling up the blank with leaves
vine = []
for i in range(81):
    t = lerp(0.3, 0.97, i / 80)
    a = 2 * pi * 4.5 * i / 80
    r = lerp(0.1, 0.035, t)
    vine.append(rv.at(t) + Vector((r * cos(a), r * sin(a), 0)))
tube(K("River_Vine"), vine, 0.018, segs=5)
for i in range(4, 80, 7):
    p = vine[i]
    out = (p - rv.at((p.z) / L)).normalized() if (p - rv.at(p.z / L)).length > 1e-4 else Vector((1, 0, 0))
    d = (out + Vector((0, 0, 0.6))).normalized()
    ell(K("River_Leaf"), p + d * 0.12, (0.16, 0.035, 0.06), axes=(d, d.cross(Vector((0, 0, 1))).normalized(), Vector((0, 0, 1))), useg=10, vseg=6)
# a few big leaves at the grip top
for s in (1, -1):
    d = Vector((s * 0.8, -0.4, 0.5)).normalized()
    ell(K("River_Leaf"), rv.at(0.34) + d * 0.3, (0.32, 0.05, 0.11), axes=(d, d.cross(Vector((0, 0, 1))).normalized(), Vector((0, 0, 1))), useg=12, vseg=6)
rv.guides("Silver", "Silver", [0.45, 0.58, 0.69, 0.79, 0.88, 0.96], 0.05)


def wave_emblem(c):
    pts = [c + Vector((-0.02, 0.18 * cos(a) * (1 - a / (3 * pi)), 0.18 * sin(a) * (1 - a / (3 * pi)))) for a in [3 * pi * i / 30 for i in range(31)]]
    tube(K("River_Silver"), pts, 0.022, segs=5)


reel(rv, 0.42, "Silver", "Blue", "Spool", "Silver", "Moss", wave_emblem)
# lure: a little green-gold fish with a tail fin and two hooks
lt = rv.tip() + Vector((0.02, 0, -1.3))
tube(K("River_Line"), [rv.tip(), lt + Vector((0, 0, 0.16))], 0.008, segs=4)
ell(K("River_Leaf"), lt, (0.07, 0.06, 0.2), useg=12, vseg=8)
ell(K("River_Gold"), lt + Vector((0, -0.01, 0.05)), (0.05, 0.05, 0.09), useg=10, vseg=6)
tri = K("River_Blue")
a0 = tri.verts.new(lt + Vector((0, 0, -0.17)))
a1 = tri.verts.new(lt + Vector((0, -0.02, -0.34)) + Vector((0.13, 0, 0)))
a2 = tri.verts.new(lt + Vector((0, -0.02, -0.34)) + Vector((-0.13, 0, 0)))
tri.faces.new((a0, a1, a2))
for s in (1, -1):
    hk = lt + Vector((s * 0.05, -0.05, -0.05))
    tube(K("River_Silver"), [hk, hk + Vector((0, -0.04, -0.1)), hk + Vector((s * 0.04, -0.02, -0.14)), hk + Vector((s * 0.05, 0.02, -0.08))], 0.01, segs=4)

# ============================================================== CRIMSON REAVER ROD
cr = Rod("Crimson", 9.0)
cr.blank("Dark", 0.09, 0.026, 0.0, 1.0)
g0, g1 = 0.11, 0.31
cr.blank("Black", 0.12, 0.112, g0, g1, steps=10)
for d in (1, -1):  # red crossing wraps on the textured black grip
    for k in range(3):
        pts = []
        for i in range(25):
            u = i / 24
            a = d * 2 * pi * u * 1.4 + k * 2 * pi / 3
            pts.append(cr.at(lerp(g0, g1, u)) + Vector((0.124 * cos(a), 0.124 * sin(a), 0)))
        tube(K("Crimson_Red"), pts, 0.016, segs=4)
for t in (g0, g1, 0.36, 0.52, 0.7, 0.86):
    cr.band("Dark", t, lerp(0.14, 0.04, t), 0.07)
    cr.band("Red", t + 0.012, lerp(0.13, 0.036, t), 0.02)
# red thorns sweeping back along the blank, bigger near the grip
for k in range(14):
    t = lerp(0.33, 0.93, k / 13)
    a = 2 * pi * k * 0.38
    p = cr.at(t)
    out = Vector((cos(a), sin(a), 0))
    size = lerp(0.45, 0.16, (t - 0.33) / 0.6)
    tipp = p + out * size + Vector((0, 0, -size * 0.75))
    ax_, ay_, az_ = frame_from((tipp - p).normalized())
    bmt = K("Crimson_Red")
    base = [bmt.verts.new(p + out * 0.03 + (ax_ * cos(2 * pi * j / 5) + ay_ * sin(2 * pi * j / 5)) * size * 0.16) for j in range(5)]
    top = bmt.verts.new(tipp)
    for j in range(5):
        bmt.faces.new((base[j], base[(j + 1) % 5], top))
    bmt.faces.new(list(reversed(base)))
# ruby crystal butt in a spiky dark crown
bp = cr.at(0.0) + Vector((0, 0, -0.3))
gem(K("Crimson_Gem"), bp, 0.13, 0.2, axis=(0, 0, -1))
lathe(K("Crimson_Dark"), [(0.07, 0.0), (0.15, -0.05), (0.13, -0.14)], segs=8, cx=cr.x)
for k in range(5):
    a = 2 * pi * k / 5
    tube(K("Crimson_Dark"), [cr.at(0) + Vector((0.12 * cos(a), 0.12 * sin(a), -0.08)), cr.at(0) + Vector((0.26 * cos(a), 0.26 * sin(a), -0.34))], 0.035, segs=5, radfn=lambda u: 1 - 0.8 * u)
cr.guides("Dark", "Red", [0.45, 0.58, 0.69, 0.79, 0.88, 0.96], 0.055)


def crimson_emblem(c):
    star4(K("Crimson_Red"), c, (-1, 0, 0), 0.22, thick=0.03, inner=0.2)
    star4(K("Crimson_Red"), c, (-1, 0, 0), 0.15, thick=0.03, rot=pi / 4, inner=0.2)


reel(cr, 0.4, "Dark", "Red", "Spool", "Dark", "Red", crimson_emblem, r=0.34)
for k in range(6):  # spikes round the reel rim
    a = 2 * pi * k / 6
    c = cr.at(0.4) + Vector((0, -0.42, 0))
    for s in (1, -1):
        tube(K("Crimson_Dark"), [c + Vector((s * 0.2, 0.33 * cos(a), 0.33 * sin(a))), c + Vector((s * 0.2, 0.46 * cos(a), 0.46 * sin(a)))], 0.03, segs=4, radfn=lambda u: 1 - 0.9 * u)
# lure: a spiky red fish with two hooks
lt = cr.tip() + Vector((0.02, 0, -1.3))
tube(K("Crimson_Line"), [cr.tip(), lt + Vector((0, 0, 0.17))], 0.008, segs=4)
ell(K("Crimson_Red"), lt, (0.07, 0.065, 0.22), useg=12, vseg=8)
for k in range(4):
    p = lt + Vector((0, 0.05, 0.1 - 0.07 * k))
    tube(K("Crimson_Dark"), [p, p + Vector((0, 0.1, 0.03))], 0.02, segs=4, radfn=lambda u: 1 - 0.9 * u)
for s in (1, -1):
    hk = lt + Vector((s * 0.05, -0.05, -0.1))
    tube(K("Crimson_Dark"), [hk, hk + Vector((0, -0.04, -0.1)), hk + Vector((s * 0.04, -0.02, -0.14)), hk + Vector((s * 0.05, 0.02, -0.08))], 0.012, segs=4)

# ============================================================== THE BOBBER (cast float)
BB = Vector((12.0, 0, 0.5))
ell(K("Bobber_Pink"), BB, (0.28, 0.28, 0.3), useg=20, vseg=12, post=lambda co: (co.x, co.y, max(co.z, BB.z)))
ell(K("Bobber_White"), BB, (0.28, 0.28, 0.26), useg=20, vseg=12, post=lambda co: (co.x, co.y, min(co.z, BB.z)))
ring(K("Bobber_Gold"), BB, (0, 0, 1), 0.285, 0.03, n=28)
tube(K("Bobber_Gold"), [BB + Vector((0, 0, 0.28)), BB + Vector((0, 0, 0.5))], 0.02, segs=6)
star4(K("Bobber_Gold"), BB + Vector((0, 0, 0.58)), (0, -1, 0), 0.1, thick=0.02)

for nm, rod in (("Twig", tw), ("Starlight", st), ("River", rv), ("Crimson", cr)):
    K.pivot(nm + "Grip", tuple(rod.at(GRIP_Z / L)))
    K.pivot(nm + "Tip", tuple(rod.tip()))
K.pivot("Bobber", tuple(BB))
K.pivot("Origin", (0, 0, 0))

K.build(flat_suffixes=("_Gem",))
K.export(os.path.join(ART, "RodKit.glb"))

PAL = {
    "Spool": (255, 150, 200), "Bamboo": (222, 196, 130), "Node": (180, 150, 92), "Twine": (235, 220, 190), "Wood": (170, 112, 80), "Line": (255, 255, 255), "Red": (230, 70, 80),
    "White": (255, 248, 246), "Pink": (255, 128, 180), "Rose": (240, 100, 160), "Cream": (255, 244, 232), "Gold": (240, 190, 80), "Gem": (255, 150, 220),
    "Blue": (60, 130, 230), "Moss": (90, 160, 80), "Leaf": (120, 200, 90), "Vine": (80, 150, 70), "Silver": (210, 215, 225), "Glass": (150, 210, 255),
    "Dark": (60, 56, 66), "Black": (30, 28, 34),
}
K.paint(PAL, emissive=("Gem",), glass=("Glass",))
# Crimson's own reds and gem
for o in K.objs.values():
    if o.name.startswith("Crimson_Gem"):
        o.data.materials.clear()
        m = bpy.data.materials.new("K_Ruby")
        m.use_nodes = True
        p = m.node_tree.nodes.get("Principled BSDF")
        p.inputs["Base Color"].default_value = (0.8, 0.02, 0.05, 1)
        p.inputs["Emission Color"].default_value = (0.8, 0.02, 0.05, 1)
        p.inputs["Emission Strength"].default_value = 0.5
        o.data.materials.append(m)
shoot = render_rig(3.8)
allobjs = [o for o in K.objs.values() if not o.name.startswith("Bobber")]
shoot((0.15, -1, 0.15), (4.6, 0, 3.8), 9.5, os.path.join(PREVIEW, "rods_all.png"), res=(900, 800), show=allobjs)
# UI icons: each rod tilted 45 degrees, rendered alone
for nm, rod in (("Twig", tw), ("Starlight", st), ("River", rv), ("Crimson", cr)):
    objs = [o for n, o in K.objs.items() if n.startswith(nm + "_")]
    pivot = Vector((rod.x, 0, L / 2))
    for o in objs:
        o.matrix_world = Matrix.Translation(pivot) @ Matrix.Rotation(-pi / 4, 4, "Y") @ Matrix.Translation(-pivot)
    shoot((0.1, -1, 0.1), tuple(pivot), 5.9, os.path.join(UI, f"rod_{nm.lower()}.png"), res=(256, 256), show=objs)
    for o in objs:
        o.matrix_world = Matrix.Identity(4)
bob = [o for n, o in K.objs.items() if n.startswith("Bobber")]
shoot((0.3, -1, 0.4), tuple(BB + Vector((0, 0, 0.1))), 1.3, os.path.join(PREVIEW, "bobber.png"), res=(256, 256), show=bob)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "RodKit.blend"))
print("ALL_DONE")
