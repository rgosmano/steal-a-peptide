# The Lucky Wheel stand (west plaza), the gumball the plaza dispensers pop out, and UI icons for the
# simulator bonuses (Sugar Rush, Coin Magnet, a bonus spin, a gumball).
#
# Run headless:  blender -b --factory-startup -P tools/blender/wheel_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/WheelKit.glb, art/ui/bonus_*.png, art/WheelKit.blend and previews.
#
# Naming (see kitlib.py): <Group>_<Colour>. Stand_* is static; Wheel_* turns about Pivot_Wheel (its
# axis is the stand's forward axis); Pointer_* is the flapper, hinged at Pivot_Pointer; Gumball_* is a
# template the game clones (radius 0.5 about Pivot_Gumball). Pivot_Sign = name board, Pivot_Bulbs =
# centre of the marquee ring (the game hangs chase-light bulbs on it, radius BULB_R).
# The wheel has 8 segments; segment i is centred i*45 degrees CLOCKWISE (seen from the front) from the
# top, where the pointer sits. Faces -Y (Roblox LookVector), Z up, 1 unit = 1 stud.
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

K = Kit("WheelKit")


def ring(bm, center, normal, r, rad, n=32, segs=6):
    ax, ay, _ = frame_from(normal)
    c = Vector(center)
    tube(bm, [c + (ax * cos(2 * pi * i / n) + ay * sin(2 * pi * i / n)) * r for i in range(n)], rad, segs=segs, closed=True)


def disc(bm, center, normal, r, thick, n=32):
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


RX90 = Matrix.Rotation(pi / 2, 3, "X")  # +Z -> -Y (toward the front)


def candy_post(bm_white, bm_stripe, base, height, r, turns=5.0, tilt=None):
    """A candy-cane striped pole: white shaft with a spiral stripe."""
    b = Vector(base)
    lathe(bm_white, [(r, b.z), (r, b.z + height)], segs=16, cx=b.x, cy=b.y)
    pts = [Vector((b.x + (r + 0.01) * cos(2 * pi * turns * t), b.y + (r + 0.01) * sin(2 * pi * turns * t), b.z + height * t)) for t in [i / 80 for i in range(81)]]
    tube(bm_stripe, pts, r * 0.32, segs=6, flat=0.45)


# ============================================================== THE STAND
BASE_H = 0.55
lathe(K("Stand_Cream"), [(0.02, 0.0), (4.6, 0.0), (4.6, 0.3), (4.2, 0.32), (4.2, BASE_H), (0.02, BASE_H)], segs=48)
lathe(K("Stand_Pink"), [(4.58, 0.06), (4.66, 0.08), (4.66, 0.24), (4.58, 0.26)], segs=48)
lathe(K("Stand_Gold"), [(4.18, BASE_H), (4.18, BASE_H + 0.03), (4.26, BASE_H + 0.03), (4.26, BASE_H)], segs=48)
for k in range(12):  # a ring of little stars set into the floor
    a = 2 * pi * k / 12
    star4(K("Stand_Gold"), (3.4 * cos(a), 3.4 * sin(a), BASE_H + 0.01), (0, 0, 1), 0.28, thick=0.02, rot=a)
# front steps
for i, (w, d, h) in enumerate(((3.2, 0.9, 0.18), (2.6, 0.7, 0.36))):
    box(K("Stand_Pink" if i == 0 else "Stand_Cream"), (0, -4.5 - 0.35 + 0.35 * i, h / 2), (w, d, h), bevel=0.05)

WC = Vector((0, -0.35, 7.2))  # wheel centre
WR = 4.6  # wheel radius
# candy-cane posts holding the axle, a gold A-frame behind
for s in (1, -1):
    candy_post(K("Stand_White"), K("Stand_Pink"), (s * 2.9, 0.75, BASE_H), WC.z - BASE_H + 0.4, 0.32)
    lathe(K("Stand_Gold"), [(0.42, BASE_H), (0.45, BASE_H + 0.15), (0.36, BASE_H + 0.3)], segs=16, cx=s * 2.9, cy=0.75)
    ell(K("Stand_Gold"), (s * 2.9, 0.75, WC.z + 0.45), (0.42, 0.42, 0.42), useg=16, vseg=10)
    tube(K("Stand_Gold"), [Vector((s * 2.9, 0.75, WC.z + 0.1)), Vector((s * 0.4, 0.6, WC.z))], 0.12, segs=8)
    tube(K("Stand_Gold"), [Vector((s * 2.0, 1.4, BASE_H)), Vector((s * 0.5, 0.95, WC.z - 0.4))], 0.1, segs=8)
# axle housing: built along Z at the origin, laid along Y through the wheel centre
placed(K("Stand_Gold"), lambda b: lathe(b, [(0.32, -0.95), (0.32, 0.6)], segs=16), lambda co: WC + RX90 @ co)
# marquee ring of gold bulb cups behind the wheel (the game puts glowing bulbs in them)
BULB_R = WR + 0.75
ring(K("Stand_Gold"), WC + Vector((0, 0.35, 0)), (0, -1, 0), BULB_R, 0.14, n=64, segs=8)
ring(K("Stand_Pink"), WC + Vector((0, 0.42, 0)), (0, -1, 0), BULB_R + 0.32, 0.18, n=64, segs=8)
for k in range(24):
    a = 2 * pi * k / 24
    p = WC + Vector((BULB_R * sin(a), 0.2, BULB_R * cos(a)))
    placed(K("Stand_Gold"), lambda b: lathe(b, [(0.05, 0.0), (0.2, 0.0), (0.22, 0.12)], segs=10), lambda co, p=p: p + RX90 @ co)
# the sign arch on top (text drawn by the game on Pivot_Sign)
SG = WC + Vector((0, 0.3, WR + 1.85))
box(K("Stand_Pink"), SG, (5.4, 0.3, 1.25), bevel=0.15)
box(K("Stand_Cream"), SG + Vector((0, -0.12, 0)), (4.9, 0.12, 0.85), bevel=0.06)
tube(K("Stand_Gold"), [SG + Vector(p) for p in ((-2.7, -0.17, -0.62), (2.7, -0.17, -0.62), (2.7, -0.17, 0.62), (-2.7, -0.17, 0.62))], 0.06, segs=6, closed=True)
for s in (1, -1):
    star4(K("Stand_Gold"), SG + Vector((s * 3.05, -0.1, 0.1)), (0, -1, 0), 0.55, thick=0.06)
    # a big bow at each end of the board
    for d in (1, -1):
        ell(K("Stand_Mint"), SG + Vector((s * 2.5 + d * 0.32, -0.25, 0.75)), (0.36, 0.14, 0.22), axes=frame_from((d * 0.5, -1, 0.3)), useg=12, vseg=8)
    ell(K("Stand_Mint"), SG + Vector((s * 2.5, -0.3, 0.75)), (0.13, 0.13, 0.13), useg=10, vseg=8)
gem(K("Stand_Gem"), SG + Vector((0, 0, 1.0)), 0.3, 0.45)
# side decor: stacked gift boxes with ribbons, giant swirl lollipops
for s, (gc, rc) in ((1, ("Stand_Mint", "Stand_Pink")), (-1, ("Stand_Lilac", "Stand_Yellow"))):
    gx = s * 3.7
    for j, (size, dz, rot) in enumerate(((1.1, 0.0, 0.2), (0.8, 1.1, -0.3))):
        c = Vector((gx, -1.6 + j * 0.15, BASE_H + dz + size / 2))
        box(K(gc), c, (size, size, size), bevel=0.06)
        box(K(rc), c, (size + 0.03, 0.18, size + 0.03), bevel=0.0)
        box(K(rc), c, (0.18, size + 0.03, size + 0.03), bevel=0.0)
        for d in (1, -1):
            ell(K(rc), c + Vector((d * 0.18, 0, size / 2 + 0.1)), (0.2, 0.08, 0.13), axes=frame_from((d, 0, 0.6)), useg=10, vseg=6)
    lp = Vector((s * 4.2, 1.2, BASE_H))
    lathe(K("Stand_White"), [(0.09, lp.z), (0.09, lp.z + 4.6)], segs=10, cx=lp.x, cy=lp.y)
    disc(K("Stand_Pink" if s > 0 else "Stand_Sky"), lp + Vector((0, 0, 5.3)), (0, -1, 0), 0.95, 0.28, n=40)
    swirl = [lp + Vector((0, -0.16, 5.3)) + Vector((0.85 * t * cos(9 * pi * t), 0, 0.85 * t * sin(9 * pi * t))) for t in [i / 80 for i in range(1, 81)]]
    tube(K("Stand_White"), swirl, 0.07, segs=6, flat=0.4)
# cotton-candy clouds at the base
for k, (x, y) in enumerate(((-3.4, 2.3), (3.3, 2.4), (-1.6, 2.9), (1.8, 3.0), (0, 3.2))):
    for j in range(3):
        ell(K("Stand_Cloud"), (x + (j - 1) * 0.45, y, BASE_H + 0.35 + 0.15 * (j % 2)), (0.5, 0.45, 0.4), useg=12, vseg=8)

# ============================================================== THE WHEEL (turns about Pivot_Wheel)
SEG_COLS = ["Pink", "Mint", "Yellow", "Lilac", "Pink", "Mint", "Yellow", "Sky"]
N = 8
FRONT = -0.15  # wheel face is a slab between y = FRONT and y = FRONT + 0.3 (relative to WC.y)


def wheel_pt(a, r, dy=0.0):
    """Point on the wheel face: angle a clockwise from the top (seen from the front)."""
    return WC + Vector((r * sin(a), FRONT + dy, r * cos(a)))


for i in range(N):
    a0 = (i - 0.5) * 2 * pi / N
    a1 = (i + 0.5) * 2 * pi / N
    bm = K("Wheel_" + SEG_COLS[i])
    steps = 10
    front = [bm.verts.new(wheel_pt(lerp(a0, a1, k / steps), WR - 0.05)) for k in range(steps + 1)]
    back = [bm.verts.new(wheel_pt(lerp(a0, a1, k / steps), WR - 0.05, 0.3)) for k in range(steps + 1)]
    cf = bm.verts.new(wheel_pt(0, 0, 0))
    cb = bm.verts.new(wheel_pt(0, 0, 0.3))
    for k in range(steps):
        bm.faces.new((cf, front[k + 1], front[k]))
        bm.faces.new((cb, back[k], back[k + 1]))
        bm.faces.new((front[k], front[k + 1], back[k + 1], back[k]))
    bm.faces.new((cf, front[0], back[0], cb))
    bm.faces.new((cf, cb, back[-1], front[-1]))
    # a raised inner panel, lighter, for the prize picture to sit on
    am = (a0 + a1) / 2
    ell(K("Wheel_White"), wheel_pt(am, WR * 0.62, -0.02), (0.62, 0.05, 0.62), axes=(Vector((cos(am), 0, -sin(am))), Vector((0, 1, 0)), Vector((sin(am), 0, cos(am)))), useg=20, vseg=6)
    # white separator ridge + gold peg at the rim between segments
    sep = [wheel_pt(a0, r, -0.04) for r in (0.9, WR - 0.1)]
    tube(K("Wheel_White"), sep, 0.07, segs=6, flat=0.6)
    pg = wheel_pt(a0, WR - 0.25, -0.05)
    placed(K("Wheel_Gold"), lambda b: lathe(b, [(0.1, 0.0), (0.1, 0.32), (0.14, 0.36), (0.02, 0.42)], segs=10), lambda co, pg=pg: pg + RX90 @ co)
# gold rim + inner gold ring, the hub (pink dome with a gold star)
ring(K("Wheel_Gold"), wheel_pt(0, 0, 0.15), (0, -1, 0), WR, 0.2, n=96, segs=10)
ring(K("Wheel_Gold"), wheel_pt(0, 0, -0.03), (0, -1, 0), 0.95, 0.07, n=40, segs=6)
ell(K("Wheel_Pink"), wheel_pt(0, 0, -0.05), (0.85, 0.35, 0.85), useg=24, vseg=10, post=lambda co: (co.x, min(co.y, WC.y + FRONT - 0.05), co.z))
star4(K("Wheel_Gold"), wheel_pt(0, 0, -0.42), (0, -1, 0), 0.7, thick=0.08)
gem(K("Wheel_Gem"), wheel_pt(0, 0, -0.5), 0.18, 0.25, axis=(0, -1, 0))

# ============================================================== THE POINTER (flapper at the top)
PT = WC + Vector((0, FRONT - 0.45, WR + 0.55))  # hinge
ell(K("Pointer_Gold"), PT, (0.25, 0.25, 0.25), useg=14, vseg=10)
drop = []
for k in range(13):
    t = k / 12
    w = 0.42 * sin(pi * min(1.0, t * 1.15)) ** 0.7 * (1 - 0.15 * t)
    drop.append((t, w))
bmp = K("Pointer_Pink")
L_ = 1.25
rings_ = []
for t, w in drop:
    z = PT.z - 0.1 - L_ * t
    rr = max(w, 0.02)
    rings_.append([bmp.verts.new(Vector((PT.x + rr * cos(2 * pi * j / 14), PT.y + rr * 0.45 * sin(2 * pi * j / 14), z))) for j in range(14)])
for a_, b_ in zip(rings_, rings_[1:]):
    for j in range(14):
        bmp.faces.new((a_[j], a_[(j + 1) % 14], b_[(j + 1) % 14], b_[j]))
bmp.faces.new(list(reversed(rings_[0])))
bmp.faces.new(rings_[-1])
tube(K("Pointer_Gold"), [Vector((PT.x, PT.y - 0.1, PT.z - 0.15 - L_ * t)) for t in (0.1, 0.85)], 0.04, segs=6)
star4(K("Pointer_Gold"), PT + Vector((0, -0.27, 0)), (0, -1, 0), 0.3, thick=0.03)

# ============================================================== THE GUMBALL (dispenser prize)
GB = Vector((7.5, 0, 1.0))
ell(K("Gumball_Shell"), GB, (0.5, 0.5, 0.5), useg=28, vseg=18)
for k in range(3):  # three white swirl bands
    a = 2 * pi * k / 3
    pts = [GB + Vector((0.505 * sin(v) * cos(a + 1.4 * v), 0.505 * sin(v) * sin(a + 1.4 * v), 0.505 * cos(v))) for v in [pi * i / 30 for i in range(31)]]
    tube(K("Gumball_White"), pts, 0.07, segs=6, flat=0.35)
ell(K("Gumball_White"), GB + Vector((-0.18, -0.25, 0.25)), (0.1, 0.06, 0.08), useg=10, vseg=6)  # a shine

for name, p in {"Origin": (0, 0, 0), "Wheel": tuple(WC), "Pointer": tuple(PT), "Sign": tuple(SG + Vector((0, -0.19, 0))), "Bulbs": tuple(WC + Vector((0, 0.1, 0))), "Gumball": tuple(GB)}.items():
    K.pivot(name, p)

# ============================================================== UI ICONS (rendered, not exported)
I = Kit("BonusIcons")
# Sugar Rush: a wrapped candy with a lightning bolt
CI = Vector((20, 0, 0))
ell(I("Sugar_Pink"), CI, (0.95, 0.75, 0.75), useg=32, vseg=20)
for s in (1, -1):
    # the twisted wrapper ends: a flared cone along +-X
    placed(I("Sugar_Pink"), lambda b: lathe(b, [(0.02, 0.0), (0.35, 0.25), (0.7, 0.62), (0.62, 0.7)], segs=8),
           lambda co, s=s: CI + Vector((s * 0.85, 0, 0)) + Matrix.Rotation(s * pi / 2, 3, "Y") @ co)
for k in (0, 4):  # candy stripes either side of the bolt
    x = -0.6 + 0.3 * k
    tube(I("Sugar_White"), [CI + Vector((x - 0.12, -0.74, -0.45)), CI + Vector((x + 0.12, -0.74, 0.45))], 0.07, segs=6, flat=0.4)
# a chunky lightning bolt: a zigzag ribbon standing proud of the candy
zig = [(-0.22, 0.62), (0.12, 0.08), (-0.1, 0.02), (0.2, -0.62)]
tube(I("Sugar_Gold"), [CI + Vector((x, -0.86, z)) for x, z in zig], 0.12, segs=8, flat=0.45)
ell(I("Sugar_Gold"), CI + Vector((0.2, -0.86, -0.64)), (0.1, 0.06, 0.1), useg=10, vseg=6)
# Coin Magnet: a candy-striped horseshoe magnet with silver tips and sparkles
MI = Vector((24, 0, 0))
arc = [MI + Vector((0.6 * cos(a), 0, 0.6 * sin(a) + 0.2)) for a in [pi * i / 24 for i in range(25)]]
legs = [[MI + Vector((s * 0.6, 0, 0.2 - 0.7 * t)) for t in (0, 1)] for s in (1, -1)]
tube(I("Magnet_Red"), legs[0][::-1] + arc + legs[1], 0.24, segs=16)
for s in (1, -1):
    lathe(I("Magnet_Silver"), [(0.25, -0.5), (0.25, -0.85)], segs=16, cx=MI.x + s * 0.6, cy=MI.y)
    star4(I("Magnet_Gold"), MI + Vector((s * 0.95, -0.2, -0.75)), (0, -1, 0), 0.22, thick=0.03)
for k in range(6):
    t = (k + 0.5) / 6
    p = arc[int(t * 24)] + Vector((0, -0.24, 0))
    ell(I("Magnet_White"), p, (0.06, 0.03, 0.09), useg=8, vseg=6)
lathe(I("Magnet_Gold"), [(0.02, -1.25), (0.32, -1.25), (0.32, -1.15), (0.02, -1.15)], segs=24, cx=MI.x, cy=MI.y - 0.1)
# Bonus spin: a mini wheel
SI = Vector((28, 0, 0))
for i in range(8):
    a0, a1 = (i - 0.5) * pi / 4, (i + 0.5) * pi / 4
    bmw = I("Spin_" + SEG_COLS[i])
    cf = bmw.verts.new(SI + Vector((0, -0.1, 0)))
    arcv = [bmw.verts.new(SI + Vector((0.95 * sin(lerp(a0, a1, k / 6)), -0.1, 0.95 * cos(lerp(a0, a1, k / 6))))) for k in range(7)]
    for k in range(6):
        bmw.faces.new((cf, arcv[k + 1], arcv[k]))
ring(I("Spin_Gold"), SI + Vector((0, -0.1, 0)), (0, -1, 0), 0.97, 0.08, n=48, segs=6)
ell(I("Spin_Gold"), SI + Vector((0, -0.18, 0)), (0.18, 0.08, 0.18), useg=12, vseg=6)
ell(I("Spin_Pink"), SI + Vector((0, -0.2, 1.08)), (0.13, 0.1, 0.18), useg=10, vseg=6)
# Gumball icon reuses the kit gumball (rendered alone below)

K.build(flat_suffixes=("_Gem",))
I.build(flat_suffixes=())
K.export(os.path.join(ART, "WheelKit.glb"))

PAL = {
    "Cream": (255, 246, 236), "Pink": (255, 120, 178), "Mint": (130, 228, 190), "Yellow": (255, 214, 90), "Lilac": (190, 150, 255),
    "Sky": (120, 196, 255), "White": (255, 255, 255), "Gold": (240, 190, 80), "Gem": (255, 110, 190), "Cloud": (255, 214, 236),
    "Shell": (255, 110, 170), "Red": (255, 92, 120), "Silver": (225, 230, 240),
}
K.paint(PAL, emissive=("Gem",))
I.paint(PAL)
shoot = render_rig(6.0)
kobjs = [o for n, o in K.objs.items() if not n.startswith("Gumball")]
shoot((0.35, -1, 0.25), (0, 0, 6.0), 13.5, os.path.join(PREVIEW, "wheel_stand.png"), res=(720, 760), show=kobjs)
shoot((0.0, -1, 0.0), tuple(WC), 10.5, os.path.join(PREVIEW, "wheel_front.png"), res=(640, 640), show=kobjs)
gobjs = [o for n, o in K.objs.items() if n.startswith("Gumball")]
shoot((0.3, -1, 0.35), tuple(GB), 1.45, os.path.join(UI, "bonus_gumball.png"), res=(256, 256), show=gobjs)
for key, center, scale in (("Sugar", CI, 3.4), ("Magnet", MI, 2.9), ("Spin", SI, 2.5)):
    objs = [o for n, o in I.objs.items() if n.startswith(key + "_")]
    shoot((0.25, -1, 0.2), tuple(center), scale, os.path.join(UI, f"bonus_{key.lower()}.png"), res=(256, 256), show=objs)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "WheelKit.blend"))
print("ALL_DONE")
