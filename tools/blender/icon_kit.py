# Steal a Peptide: UI icons that were still plain emoji (task / gift cards, coat icons, fold shapes).
# Writes art/ui/icon_<name>.png (256 px, transparent, same look as the other UI icons) and
# art/IconKit.blend. Runs headless:
#   blender -b --factory-startup -P tools/blender/icon_kit.py -- <project folder> <preview folder> [names...]
# Each icon is built from simple primitives (kitlib), painted glossy candy plastic, framed
# automatically with an ortho camera, rendered in Cycles and post-processed (saturation + alpha bleed).
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix
from math import sin, cos, pi

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from kitlib import lathe, tube, ell, frame_from, star4, box, smoothstep, lerp, gem

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = argv[0] if argv else os.path.abspath(os.path.join(HERE, "..", ".."))
PREVIEW = argv[1] if len(argv) > 1 else os.path.join(ROOT, "art")
ONLY = set(argv[2:])
ART = os.path.join(ROOT, "art")
os.makedirs(PREVIEW, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
FWD = Vector((0, -1, 0))  # the side the camera sees; faces point this way

# ------------------------------------------------------------------ palette
PAL = {
    "Ink": ((40, 25, 60), 0.30),
    "White": ((255, 255, 255), 0.30),
    "Cheek": ((255, 140, 185), 0.45),
    "PepBlue": ((150, 210, 255), 0.30),
    "Cream": ((255, 244, 214), 0.35),
    "EggSpot": ((255, 170, 205), 0.35),
    "Glove": ((255, 244, 190), 0.35),
    "Cuff": ((255, 120, 185), 0.30),
    "Gold": ((255, 205, 70), 0.22),
    "Mask": ((95, 60, 150), 0.30),
    "Rope": ((236, 196, 130), 0.55),
    "RopeDark": ((205, 155, 95), 0.55),
    "Flag": ((240, 70, 95), 0.35),
    "Ice": ((140, 205, 255), 0.20),
    "IceWhite": ((235, 250, 255), 0.20),
    "Rock": ((150, 110, 160), 0.50),
    "RockDark": ((115, 80, 130), 0.50),
    "Lava": ((255, 110, 45), 0.30),
    "LavaHot": ((255, 215, 80), 0.30),
    "Planet": ((165, 120, 255), 0.30),
    "PlanetBand": ((215, 180, 255), 0.30),
    "Ring": ((255, 175, 215), 0.30),
    "Cloud": ((248, 246, 255), 0.35),
    "Crab": ((255, 120, 110), 0.30),
    "CrabLight": ((255, 175, 160), 0.30),
    "Jelly": ((255, 150, 215), 0.25),
    "JellyLight": ((255, 205, 240), 0.25),
    "Robot": ((205, 210, 240), 0.30),
    "Screen": ((55, 55, 105), 0.25),
    "Cyan": ((110, 245, 255), 0.25),
    "Red": ((255, 85, 110), 0.30),
    "Dragon": ((120, 220, 150), 0.30),
    "DragonBelly": ((210, 250, 190), 0.30),
    "Horn": ((255, 235, 170), 0.30),
    "Gem": ((255, 90, 170), 0.15),
    "GemBlue": ((90, 170, 255), 0.15),
    "Velvet": ((170, 90, 220), 0.55),
    "Shell": ((255, 140, 190), 0.30),
    "ShellLight": ((255, 205, 225), 0.30),
    "Slug": ((195, 235, 140), 0.30),
    "Wing": ((255, 160, 210), 0.30),
    "WingLight": ((200, 175, 255), 0.30),
    "Body": ((140, 95, 200), 0.30),
    "Octo": ((190, 130, 255), 0.30),
    "OctoLight": ((225, 195, 255), 0.30),
    "Saucer": ((255, 175, 220), 0.25),
    "SaucerDark": ((185, 140, 235), 0.25),
    "Glass": ((175, 240, 255), 0.05),
    "Light": ((255, 230, 120), 0.30),
}
EMIT = {"Lava": 0.9, "LavaHot": 2.0, "Cyan": 1.4, "Light": 1.6}
METAL = {"Gold": 0.55}
GLASS = {"Glass": 0.3}

MATS = {}


def mat(key):
    if key in MATS:
        return MATS[key]
    rgb, rough = PAL[key]
    m = bpy.data.materials.new("I_" + key)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    col = tuple((c / 255.0) ** 2.2 for c in rgb) + (1.0,)

    def put(name, v):
        if name in p.inputs:
            p.inputs[name].default_value = v

    put("Base Color", col)
    put("Roughness", rough)
    put("Metallic", METAL.get(key, 0.0))
    put("Coat Weight", 0.0 if key in METAL else 0.45)
    put("Coat Roughness", 0.15)
    if key in EMIT:
        put("Emission Color", col)
        put("Emission Strength", EMIT[key])
    if key in GLASS:
        put("Alpha", GLASS[key])
        if hasattr(m, "blend_method"):
            m.blend_method = "BLEND"
    MATS[key] = m
    return m


# ------------------------------------------------------------------ icon builder
class Icon:
    def __init__(self, name):
        self.name = name
        self.bms = {}

    def __call__(self, key):
        if key not in self.bms:
            self.bms[key] = bmesh.new()
        return self.bms[key]

    def build(self):
        coll = bpy.data.collections.new("Icon_" + self.name)
        scene.collection.children.link(coll)
        objs = []
        for key, bm in self.bms.items():
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            me = bpy.data.meshes.new(self.name + "_" + key)
            bm.to_mesh(me)
            bm.free()
            for poly in me.polygons:
                poly.use_smooth = True
            me.materials.append(mat(key))
            ob = bpy.data.objects.new(self.name + "_" + key, me)
            coll.objects.link(ob)
            objs.append(ob)
        self.bms = {}
        return objs


def mark(bm):
    bm.verts.ensure_lookup_table()
    return len(bm.verts)


def xf(bm, start, M):
    """Apply matrix M to every vertex created since `start` (see mark)."""
    bm.verts.ensure_lookup_table()
    for v in bm.verts[start:]:
        v.co = M @ v.co


def sphere(bm, c, r, useg=24, vseg=14):
    ell(bm, c, (r, r, r), useg=useg, vseg=vseg)


def on_sphere(c, r, d, k=1.0):
    return Vector(c) + Vector(d).normalized() * r * k


def face(I, c, r, fwd=FWD, up=Z, spread=0.36, h=0.10, eye=0.20, cheeks=True, smile=True, eye_key="Ink"):
    """The Peps' face: two glossy bead eyes with a highlight, blush and a little smile."""
    fwd, up = Vector(fwd).normalized(), Vector(up).normalized()
    right = up.cross(fwd).normalized()
    for s in (-1, 1):
        d = fwd * 0.92 + right * (s * spread) + up * h
        p = on_sphere(c, r, d, 0.96)
        n = d.normalized()
        er = eye * r
        ell(I(eye_key), p, (er * 0.78, er * 0.95, er), axes=(right, n, up), useg=16, vseg=10)
        hl = p + n * er * 0.55 + up * er * 0.38 - right * er * 0.22
        sphere(I("White"), hl, er * 0.28, 10, 6)
        if cheeks:
            dc = fwd * 0.9 + right * (s * (spread + 0.26)) - up * 0.16
            pc = on_sphere(c, r, dc, 0.985)
            nc = dc.normalized()
            ax = up.cross(nc).normalized()
            ell(I("Cheek"), pc, (r * 0.14, r * 0.035, r * 0.09), axes=(ax, nc, nc.cross(ax)), useg=14, vseg=8)
    if smile:
        pts = []
        for i in range(9):
            t = -0.5 + i / 8
            d = fwd * 0.95 + right * (t * 0.32) + up * (-0.16 - 0.10 * (1 - (2 * t) ** 2))
            pts.append(on_sphere(c, r, d, 1.0))
        tube(I(eye_key), pts, r * 0.035, segs=8)


def pep_head(I, c, r, key="PepBlue", **kw):
    sphere(I(key), c, r, 32, 18)
    face(I, c, r, **kw)


# ------------------------------------------------------------------ icons
def icon_egg():
    I = Icon("egg")
    # lower shell with a zig-zag crack along the top
    bm = I("Cream")
    segs = 32
    prof = []
    for i in range(13):
        t = i / 12
        z = -1.05 + t * 1.15
        rr = 0.82 * math.sqrt(max(0.0, 1 - ((z + 0.15) / 0.95) ** 2)) * (1.0 - 0.08 * max(0, z))
        prof.append((max(rr, 0.02), z))
    rings = []
    for k, (rr, z) in enumerate(prof):
        ring = []
        for i in range(segs):
            a = 2 * pi * i / segs
            zz = z + (0.12 * (1 if i % 2 else -1) if k == len(prof) - 1 else 0.0)
            ring.append(bm.verts.new((rr * cos(a), rr * sin(a), zz)))
        rings.append(ring)
    for j in range(len(rings) - 1):
        for i in range(segs):
            bm.faces.new((rings[j][i], rings[j][(i + 1) % segs], rings[j + 1][(i + 1) % segs], rings[j + 1][i]))
    bm.faces.new(list(reversed(rings[0])))
    # spots on the shell
    for a, z, s in [(-1.9, -0.55, 0.16), (-1.2, -0.25, 0.12), (-2.5, -0.15, 0.10), (-0.7, -0.7, 0.11)]:
        d = Vector((cos(a), sin(a), 0.0))
        rr = 0.82 * math.sqrt(max(0.0, 1 - ((z + 0.15) / 0.95) ** 2))
        p = Vector((0, 0, z)) + d * rr * 0.99
        ax = Z.cross(d).normalized()
        ell(I("EggSpot"), p, (s, 0.03, s * 0.85), axes=(ax, d, Z), useg=14, vseg=8)
    # the Pep peeking out
    hc = Vector((0, 0, 0.22))
    pep_head(I, hc, 0.62, h=0.05)
    # the top of the shell, worn like a hat
    st = mark(I("Cream"))
    lathe(I("Cream"), [(0.02, 0.62), (0.32, 0.55), (0.48, 0.42), (0.55, 0.28), (0.56, 0.18)], segs=32)
    xf(I("Cream"), st, Matrix.Translation((0.08, 0.05, 0.5)) @ Matrix.Rotation(math.radians(-24), 4, "Y"))
    star4(I("Gold"), (0.95, -0.2, 0.95), (0.25, -1, 0.3), 0.2, 0.03)
    star4(I("Gold"), (-0.95, -0.2, 0.75), (0.25, -1, 0.3), 0.13, 0.03)
    return I


def icon_glove():
    I = Icon("glove")
    g = I("Glove")
    ell(g, (0, 0, 0.05), (0.6, 0.3, 0.6))
    # four chunky fingers, fanned and overlapping the palm so they read as one hand
    for x, length, ang in [(-0.4, 0.34, 16), (-0.14, 0.42, 5), (0.13, 0.41, -5), (0.39, 0.33, -16)]:
        a = math.radians(ang)
        d = Vector((-sin(a), 0, cos(a)))
        c = Vector((x, -0.02, 0.38)) + d * length
        ax = Vector((cos(a), 0, sin(a)))
        ell(g, c, (0.17, 0.2, length * 0.85), axes=(ax, Y, d))
    # thumb, sticking out to the left
    td = Vector((-0.85, -0.15, 0.5)).normalized()
    ell(g, Vector((-0.5, -0.05, 0.0)) + td * 0.3, (0.18, 0.2, 0.38), axes=(td.cross(Y).normalized(), Y, td))
    # puffy cuff
    cuff = []
    for i in range(33):
        a = 2 * pi * i / 32
        cuff.append((0.5 * cos(a), 0.3 * sin(a), -0.55))
    tube(I("Cuff"), cuff, 0.17, segs=14, closed=True)
    star4(I("Gold"), (1.0, -0.2, 1.05), (0.25, -1, 0.3), 0.2, 0.03)
    star4(I("Gold"), (-0.95, -0.2, 1.15), (0.25, -1, 0.3), 0.14, 0.03)
    return I


def icon_mask():
    I = Icon("mask")
    c, r = Vector((0, 0, 0)), 0.85
    sphere(I("PepBlue"), c, r, 32, 18)
    # the bandit mask: a flattened band round the head at eye height
    band = []
    for i in range(49):
        a = 2 * pi * i / 48
        band.append((r * 1.0 * cos(a), r * 1.0 * sin(a), 0.12 + 0.03 * sin(2 * a)))
    tube(I("Mask"), band, 0.21, segs=16, closed=True, flat=0.35)
    # eyes over the band (white eye holes, then the bead eyes)
    right = X
    for s in (-1, 1):
        d = FWD * 0.92 + right * (s * 0.36) + Z * 0.14
        p = on_sphere(c, r, d, 1.06)
        n = d.normalized()
        ell(I("White"), p, (0.20, 0.06, 0.15), axes=(right, n, Z))
        ell(I("Ink"), p + n * 0.05, (0.09, 0.06, 0.11), axes=(right, n, Z))
        sphere(I("White"), p + n * 0.1 + Z * 0.04 - right * 0.03, 0.03, 8, 6)
    # sly smile + blush
    face(I, c, r, spread=0.36, h=0.10, eye=0.0001, cheeks=True, smile=True)
    # knot tails at the back
    for s in (-1, 1):
        tube(I("Mask"), [(0.62, 0.55, 0.12), (0.85, 0.85, 0.12 + s * 0.12), (1.05, 1.05, 0.0 + s * 0.28)], 0.09, segs=10, flat=0.4,
             radfn=lambda t: 1.0 - 0.4 * t)
    sphere(I("Mask"), (0.62, 0.58, 0.12), 0.13)
    return I


def icon_rope():
    I = Icon("rope")
    # a thick three-strand rope pulled taut on a diagonal, with a little sag
    n = 80
    path = []
    for i in range(n):
        t = i / (n - 1)
        path.append(Vector((-1.15 + 2.3 * t, 0, -0.6 + 1.2 * t - 0.18 * sin(pi * t))))
    # smooth core with two thin spiral lay lines, so it reads as rope, not as a segmented worm
    tube(I("Rope"), path, 0.17, segs=16)
    for strand in range(2):
        pts = []
        for i, p in enumerate(path):
            tng = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
            nrm = tng.cross(Y).normalized()
            a = i * 0.42 + strand * pi
            pts.append(p + (Y * cos(a) + nrm * sin(a)) * 0.165)
        tube(I("RopeDark"), pts, 0.035, segs=8)
    # pink grip bands near each end, rounded ends
    for t in (0.1, 0.9):
        i = int(t * (n - 1))
        p = path[i]
        tng = (path[i + 1] - path[i - 1]).normalized()
        ax, ay, az = frame_from(tng)
        ring = [p + (ax * cos(2 * pi * k / 24) + ay * sin(2 * pi * k / 24)) * 0.19 for k in range(24)]
        tube(I("Cuff"), ring, 0.08, segs=10, closed=True)
    for p in (path[0], path[-1]):
        sphere(I("Rope"), p, 0.17, 20, 12)
    # the red marker flag tied at the middle, with a white stripe
    mid = path[n // 2]
    bm = I("Flag")
    top = mid + Vector((0, -0.05, -0.12))
    tube(I("White"), [top + Vector((-0.2, -0.08, -0.3)), top + Vector((0.22, -0.08, -0.3))], 0.045, segs=8)
    v = [bm.verts.new(top + Vector((-0.42, 0, 0.0))), bm.verts.new(top + Vector((0.42, 0, 0.0))),
         bm.verts.new(top + Vector((0.04, -0.06, -0.95)))]
    w = [bm.verts.new(p.co + Vector((0, 0.09, 0))) for p in v]
    bm.faces.new(v)
    bm.faces.new(list(reversed(w)))
    for i in range(3):
        j = (i + 1) % 3
        bm.faces.new((v[i], w[i], w[j], v[j]))
    lathe_band = []
    for i in range(25):
        a = 2 * pi * i / 24
        lathe_band.append(mid + Vector((0.0, 0.22 * cos(a), 0.22 * sin(a))))
    tube(I("Flag"), lathe_band, 0.08, segs=10, closed=True)
    star4(I("Gold"), (0.95, -0.2, 1.05), (0.25, -1, 0.3), 0.2, 0.03)
    star4(I("Gold"), (-0.9, -0.2, 1.1), (0.25, -1, 0.3), 0.13, 0.03)
    return I


def icon_frost():
    I = Icon("frost")
    ax, ay, az = frame_from(Vector((0.2, -1, 0.25)))
    for k in range(6):
        a = pi / 2 + 2 * pi * k / 6
        d = ax * cos(a) + ay * sin(a)
        side = ax * cos(a + pi / 2) + ay * sin(a + pi / 2)
        tube(I("Ice"), [d * 0.12, d * 1.05], 0.09, segs=12)
        sphere(I("IceWhite"), d * 1.1, 0.12)
        for t, L in ((0.5, 0.32), (0.78, 0.22)):
            base = d * t
            for s in (-1, 1):
                tip = base + (d * 0.75 + side * s).normalized() * L
                tube(I("Ice"), [base, tip], 0.065, segs=10)
                sphere(I("IceWhite"), tip, 0.075, 12, 8)
    ell(I("IceWhite"), (0, 0, 0), (0.26, 0.26, 0.26), axes=(ax, az, ay))
    return I


def icon_lava():
    I = Icon("lava")
    prof = [(0.02, -0.65), (1.05, -0.65), (1.0, -0.5), (0.72, -0.05), (0.48, 0.35), (0.42, 0.42), (0.30, 0.36)]
    lathe(I("Rock"), prof, segs=40, cap=True, wave=lambda a, z: 0.03 * sin(5 * a + z * 3))
    # lava pool in the crater and drips down the sides
    lathe(I("Lava"), [(0.02, 0.46), (0.33, 0.44), (0.40, 0.38)], segs=32)
    def cone_r(z):
        # outer radius of the rock profile at height z
        for (r0, z0), (r1, z1) in zip(prof[1:-1], prof[2:]):
            if z1 <= z <= z0 or z0 <= z <= z1:
                return lerp(r0, r1, (z - z0) / (z1 - z0))
        return prof[-2][0]

    for a, L in [(-1.85, 0.62), (-1.25, 0.42), (-2.35, 0.48), (-0.75, 0.3)]:
        pts = []
        for i in range(10):
            t = i / 9
            z = 0.36 - t * L
            rr = cone_r(z) - 0.02
            pts.append((rr * cos(a + 0.05 * sin(t * 6)), rr * sin(a + 0.05 * sin(t * 6)), z))
        tube(I("Lava"), pts, 0.1, segs=10, flat=0.55, radfn=lambda t: 1.0 - 0.1 * t)
        sphere(I("Lava"), pts[-1], 0.1, 12, 8)
    # sparks
    for p, s in [((0.0, -0.1, 0.75), 0.13), ((0.32, -0.2, 0.98), 0.09), ((-0.28, -0.1, 1.08), 0.08), ((0.12, 0, 1.25), 0.06)]:
        sphere(I("LavaHot"), p, s, 14, 8)
    # darker rock bumps
    for a, z in [(-1.5, -0.4), (-0.9, -0.25), (-2.2, -0.45)]:
        rr = 0.95 - (z + 0.5) * 0.6
        sphere(I("RockDark"), (rr * cos(a), rr * sin(a), z), 0.13, 12, 8)
    return I


def icon_galaxy():
    I = Icon("galaxy")
    sphere(I("Planet"), (0, 0, 0), 0.72, 40, 22)
    # two soft bands
    for z, w in ((0.22, 0.07), (-0.18, 0.06)):
        rr = math.sqrt(0.72 ** 2 - z ** 2) + 0.005
        pts = [(rr * cos(2 * pi * i / 48), rr * sin(2 * pi * i / 48), z) for i in range(48)]
        tube(I("PlanetBand"), pts, w, segs=10, closed=True, flat=0.25)
    ring = [(1.25 * cos(2 * pi * i / 64), 1.25 * sin(2 * pi * i / 64), 0) for i in range(64)]
    st = mark(I("Ring"))
    tube(I("Ring"), ring, 0.16, segs=12, closed=True, flat=0.18)
    # nearly flat, tipped toward the camera and to one side, Saturn style
    xf(I("Ring"), st, Matrix.Rotation(math.radians(-18), 4, "Y") @ Matrix.Rotation(math.radians(12), 4, "X"))
    face(I, Vector((0, 0, 0)), 0.72, h=0.12)
    for p, s in [((1.05, -0.3, 0.85), 0.2), ((-1.1, -0.3, 0.55), 0.14), ((-0.75, -0.3, -0.95), 0.12)]:
        star4(I("Gold"), p, (0.25, -1, 0.3), s, 0.03)
    return I


def icon_cloud():
    I = Icon("cloud")
    for c, r in [((0, 0, 0.05), 0.68), ((-0.68, 0.05, -0.15), 0.48), ((0.7, 0.05, -0.12), 0.5),
                 ((-0.3, 0.1, 0.42), 0.48), ((0.33, 0.1, 0.38), 0.52), ((0, 0.1, -0.3), 0.55)]:
        sphere(I("Cloud"), c, r, 28, 16)
    face(I, Vector((0, 0, 0.05)), 0.68, h=0.0)
    return I


def icon_crab():
    I = Icon("crab")
    c = Vector((0, 0, 0))
    ell(I("Crab"), c, (0.78, 0.52, 0.48))
    face(I, c, 0.52, h=-0.05, spread=0.42, eye=0.0001)
    # eyes on stalks
    for s in (-1, 1):
        base = Vector((0.28 * s, -0.2, 0.38))
        top = Vector((0.36 * s, -0.25, 0.78))
        tube(I("Crab"), [base, top], 0.07, segs=10)
        sphere(I("White"), top, 0.17)
        sphere(I("Ink"), top + Vector((0, -0.11, 0.02)), 0.09, 12, 8)
        sphere(I("White"), top + Vector((-0.03 * s, -0.18, 0.06)), 0.03, 8, 6)
    # claws
    for s in (-1, 1):
        sh = Vector((0.7 * s, -0.1, 0.05))
        el = Vector((1.0 * s, -0.15, 0.35))
        tube(I("Crab"), [sh, el], 0.1, segs=10)
        cc = Vector((1.05 * s, -0.18, 0.62))
        ell(I("Crab"), cc, (0.22, 0.18, 0.26))
        for k, ang in ((0, 25), (1, -25)):
            a = math.radians(ang * s)
            d = Vector((sin(a), 0, cos(a)))
            ell(I("CrabLight" if k else "Crab"), cc + d * 0.28, (0.09, 0.12, 0.2), axes=(Vector((cos(a), 0, -sin(a))), Y, d))
    # legs
    for s in (-1, 1):
        for k in range(3):
            y = 0.05 + k * 0.17
            tube(I("Crab"), [(0.6 * s, y, -0.15), (0.92 * s, y, -0.32), (1.02 * s, y + 0.02, -0.55)], 0.06, segs=8)
    return I


def icon_jellyfish():
    I = Icon("jellyfish")
    prof = []
    for i in range(14):
        t = i / 13
        a = t * pi / 2
        prof.append((max(0.02, 0.85 * sin(a)), 0.75 * cos(a) - 0.05))
    prof = list(reversed(prof))
    prof = [(r, z) for r, z in reversed(prof)]
    lathe(I("Jelly"), [(0.02, 0.72)] + [(0.85 * sin(i / 12 * pi / 2), 0.72 * cos(i / 12 * pi / 2)) for i in range(1, 13)] + [(0.78, -0.05)],
          segs=48, cap=True, wave=lambda a, z: (0.06 * max(0.0, cos(8 * a)) if z < 0.1 else 0.0))
    face(I, Vector((0, 0, 0.12)), 0.78, h=0.02)
    # tentacles
    for k, (x, y) in enumerate([(-0.48, -0.15), (-0.18, -0.35), (0.16, -0.35), (0.46, -0.15), (0.0, 0.25)]):
        pts = []
        for i in range(14):
            t = i / 13
            pts.append((x + 0.12 * sin(t * 7 + k), y, -0.05 - t * 1.05))
        tube(I("JellyLight"), pts, 0.08, segs=10, radfn=lambda t: 1.0 - 0.6 * t)
    for p in [(0.9, -0.2, 0.75), (-0.95, -0.2, 0.35)]:
        sphere(I("JellyLight"), p, 0.09, 12, 8)
    return I


def icon_robot():
    I = Icon("robot")
    box(I("Robot"), (0, 0, 0), (1.5, 1.1, 1.15), bevel=0.28)
    box(I("Screen"), (0, -0.52, 0.0), (1.1, 0.12, 0.72), bevel=0.14)
    for s in (-1, 1):
        ell(I("Cyan"), (0.27 * s, -0.6, 0.08), (0.13, 0.05, 0.17))
        lathe(I("Cuff"), [(0.02, -0.12), (0.2, -0.12), (0.2, 0.12), (0.02, 0.12)], segs=24)
    # the side bolts were lathed round the origin: move them out to the ears
    bm = I("Cuff")
    bm.verts.ensure_lookup_table()
    half = len(bm.verts) // 2
    for i, v in enumerate(bm.verts):
        co = v.co.copy()
        s = -1 if i < half else 1
        v.co = Vector((0.8 * s + co.z, co.y, co.x))
    tube(I("Cyan"), [(-0.18, -0.6, -0.2), (-0.06, -0.62, -0.26), (0.06, -0.62, -0.26), (0.18, -0.6, -0.2)], 0.035, segs=8)
    tube(I("Robot"), [(0, 0, 0.55), (0, 0, 0.9)], 0.05, segs=10)
    sphere(I("Red"), (0, 0, 0.98), 0.13)
    for s in (-1, 1):
        ell(I("Cheek"), (0.5 * s, -0.56, -0.12), (0.1, 0.03, 0.06))
    return I


def icon_dragon():
    I = Icon("dragon")
    c, r = Vector((0, 0.05, 0.1)), 0.72
    sphere(I("Dragon"), c, r, 32, 18)
    face(I, c, r, h=0.18, spread=0.34, smile=False)
    # snout
    sc = Vector((0, -0.55, -0.2))
    ell(I("DragonBelly"), sc, (0.48, 0.32, 0.3))
    for s in (-1, 1):
        ell(I("Ink"), sc + Vector((0.16 * s, -0.28, 0.08)), (0.05, 0.03, 0.035))
    tube(I("Ink"), [(-0.12, -0.84, -0.3), (0, -0.86, -0.34), (0.12, -0.84, -0.3)], 0.022, segs=8)
    ell(I("White"), (0.1, -0.83, -0.38), (0.035, 0.02, 0.06))
    # horns
    for s in (-1, 1):
        st = mark(I("Horn"))
        lathe(I("Horn"), [(0.13, 0.0), (0.1, 0.18), (0.06, 0.34), (0.01, 0.45)], segs=16)
        xf(I("Horn"), st, Matrix.Translation(c + Vector((0.36 * s, 0.15, 0.48))) @ Matrix.Rotation(math.radians(28 * s), 4, "Y") @ Matrix.Rotation(math.radians(20), 4, "X"))
    # ear fins
    for s in (-1, 1):
        ell(I("DragonBelly"), c + Vector((0.72 * s, 0.1, 0.12)), (0.07, 0.18, 0.26), axes=(X, Y, (Z + X * s * 0.6).normalized()))
    # back spikes
    for k, (y, z) in enumerate([(0.55, 0.62), (0.75, 0.35), (0.82, 0.02)]):
        st = mark(I("Horn"))
        lathe(I("Horn"), [(0.11, 0.0), (0.05, 0.14), (0.01, 0.22)], segs=12)
        n = Vector((0, y, z)).normalized()
        q = Z.rotation_difference(n).to_matrix().to_4x4()
        xf(I("Horn"), st, Matrix.Translation(c + n * 0.68) @ q)
    return I


def icon_crown():
    I = Icon("crown")
    g = I("Gold")
    lathe(g, [(0.78, -0.42), (0.82, -0.38), (0.82, 0.05), (0.78, 0.1), (0.7, 0.1), (0.7, -0.42)], segs=48)
    ell(I("Velvet"), (0, 0, -0.12), (0.7, 0.7, 0.42))
    for k in range(5):
        a = -pi / 2 + 2 * pi * k / 5
        d = Vector((cos(a), sin(a), 0))
        st = mark(g)
        lathe(g, [(0.2, 0.0), (0.12, 0.25), (0.04, 0.45), (0.01, 0.5)], segs=16)
        xf(g, st, Matrix.Translation(d * 0.75 + Vector((0, 0, 0.05))) @ Matrix.Rotation(math.radians(8), 4, Vector((-d.y, d.x, 0))))
        sphere(I("Gem" if k % 2 == 0 else "GemBlue"), d * 0.79 + Vector((0, 0, 0.6)), 0.1, 14, 8)
    for k, key in enumerate(("Gem", "GemBlue", "Gem")):
        a = -pi / 2 + (k - 1) * 0.6
        d = Vector((cos(a), sin(a), 0))
        ell(I(key), d * 0.83 + Vector((0, 0, -0.16)), (0.12, 0.05, 0.15), axes=(Vector((-d.y, d.x, 0)), d, Z))
    star4(I("Gold"), (1.0, -0.3, 0.7), (0.25, -1, 0.3), 0.18, 0.03)
    return I


def icon_snail():
    I = Icon("snail")
    # body: a soft slug along x, head up front (screen left)
    pts = [(1.0, 0, -0.55), (0.4, 0, -0.55), (-0.3, 0, -0.5), (-0.75, 0, -0.3), (-0.9, 0, 0.05)]
    tube(I("Slug"), pts, 0.3, segs=20, radfn=lambda t: 0.25 + 0.6 * smoothstep(0.0, 0.3, t) + 0.3 * smoothstep(0.4, 1.0, t))
    hc = Vector((-0.92, -0.02, 0.12))
    sphere(I("Slug"), hc, 0.4, 28, 16)
    face(I, hc, 0.4, fwd=Vector((-0.45, -1, 0)), spread=0.36, h=0.0, eye=0.24)
    for s in (-1, 1):
        top = hc + Vector((-0.05 + 0.18 * s, 0.0, 0.6))
        tube(I("Slug"), [hc + Vector((0.12 * s, 0, 0.3)), top], 0.05, segs=8)
        sphere(I("Slug"), top, 0.08, 12, 8)
    # spiral shell in the x-z plane (the camera looks at its face)
    sc = Vector((0.25, 0.05, 0.12))
    spiral = []
    n = 90
    for i in range(n):
        t = i / (n - 1)
        a = t * 2.6 * 2 * pi
        rr = 0.68 * (1 - t) ** 1.1 + 0.02
        spiral.append(sc + Vector((rr * cos(a), -0.02 * t, rr * sin(a))))
    tube(I("Shell"), spiral, 0.28, segs=18, radfn=lambda t: max(0.08, (1 - t) ** 1.2))
    sphere(I("ShellLight"), sc + Vector((0, -0.12, 0)), 0.11, 12, 8)
    return I


def icon_butterfly():
    I = Icon("butterfly")
    for s in (-1, 1):
        for (cx, cz, rx, rz, key, ang) in [(0.62, 0.32, 0.6, 0.48, "Wing", 22), (0.48, -0.42, 0.42, 0.34, "WingLight", -24)]:
            a = math.radians(ang * s)
            ax = Vector((cos(a) * s, 0, sin(a)))
            az = Vector((-sin(a) * s, 0, cos(a)))
            wc = Vector((cx * s, 0.05, cz))
            ell(I(key), wc, (rx, 0.06, rz), axes=(ax, Y, az), useg=28, vseg=12)
            # dots on the wing
            ell(I("White" if key == "Wing" else "Gold"), wc + ax * rx * 0.25 + Vector((0, -0.065, 0)), (rx * 0.25, 0.02, rz * 0.25), axes=(ax, Y, az))
    tube(I("Body"), [(0, -0.05, -0.75), (0, -0.05, 0.25)], 0.14, segs=16, radfn=lambda t: 0.75 + 0.3 * sin(pi * t))
    hc = Vector((0, -0.05, 0.45))
    sphere(I("Body"), hc, 0.3, 24, 14)
    face(I, hc, 0.3, spread=0.36, h=0.05, eye=0.26)
    for s in (-1, 1):
        tip = hc + Vector((0.35 * s, -0.05, 0.6))
        tube(I("Body"), [hc + Vector((0.08 * s, 0, 0.25)), hc + Vector((0.2 * s, -0.03, 0.48)), tip], 0.03, segs=8)
        sphere(I("Gem"), tip, 0.08, 12, 8)
    return I


def icon_octopus():
    I = Icon("octopus")
    hc = Vector((0, 0, 0.3))
    ell(I("Octo"), hc, (0.75, 0.72, 0.78), useg=32, vseg=18)
    face(I, hc + Vector((0, 0, -0.1)), 0.73, h=0.0)
    for k in range(8):
        a = -pi / 2 + 2 * pi * k / 8 + 0.2
        d = Vector((cos(a), sin(a), 0))
        side = Vector((-d.y, d.x, 0))
        curl = 1 if k % 2 else -1
        pts = []
        for i in range(20):
            t = i / 19
            out = 0.45 + t * 0.75
            z = -0.25 - 0.45 * math.sin(min(t, 0.7) / 0.7 * pi / 2) + 0.35 * smoothstep(0.7, 1.0, t)
            pts.append(d * out + side * curl * 0.25 * smoothstep(0.55, 1.0, t) + Vector((0, 0, z)))
        tube(I("Octo"), pts, 0.17, segs=12, radfn=lambda t: 1.0 - 0.7 * t)
        for t in (0.35, 0.55):
            idx = int(t * 19)
            p = Vector(pts[idx]) + Vector((0, 0, -0.12 * (1 - t)))
            sphere(I("OctoLight"), p, 0.05, 8, 6)
    sphere(I("OctoLight"), hc + Vector((0.3, -0.35, 0.55)), 0.09, 12, 8)
    sphere(I("OctoLight"), hc + Vector((0.45, -0.25, 0.35)), 0.06, 10, 6)
    return I


def icon_ufo():
    I = Icon("ufo")
    lathe(I("Saucer"), [(0.02, -0.18), (0.55, -0.22), (1.2, -0.05), (1.3, 0.0), (1.2, 0.08), (0.62, 0.18), (0.02, 0.18)], segs=56)
    lathe(I("SaucerDark"), [(0.02, -0.3), (0.42, -0.28), (0.55, -0.18), (0.02, -0.18)], segs=40)
    for k in range(8):
        a = 2 * pi * k / 8 + 0.2
        sphere(I("Light"), (1.18 * cos(a), 1.18 * sin(a), 0.05), 0.09, 12, 8)
    pep_head(I, Vector((0, 0, 0.42)), 0.38, h=0.05, eye=0.24)
    lathe(I("Glass"), [(0.6, 0.15)] + [(0.6 * cos(i / 10 * pi / 2), 0.15 + 0.62 * sin(i / 10 * pi / 2)) for i in range(1, 11)], segs=40, cap=False)
    # tip it toward the camera so the dome and the Pep inside it read
    for bm in I.bms.values():
        xf(bm, 0, Matrix.Rotation(math.radians(16), 4, "X"))
    star4(I("Gold"), (1.15, -0.3, 0.85), (0.25, -1, 0.3), 0.18, 0.03)
    star4(I("Gold"), (-1.2, -0.3, 0.65), (0.25, -1, 0.3), 0.12, 0.03)
    return I


def icon_plate_coin():
    """The coin over the collect plate: a chunky gold candy coin with a Pep bead chain on its face."""
    I = Icon("plate_coin")
    g = I("Gold")
    # lathe around Z, then stand it up so the face looks at the camera (-Y)
    lathe(g, [(0.02, -0.2), (0.96, -0.2), (1.06, -0.13), (1.09, 0.0), (1.06, 0.13), (0.97, 0.2), (0.86, 0.2),
              (0.82, 0.12), (0.02, 0.12)], segs=64)
    xf(g, 0, Matrix.Rotation(math.radians(90), 4, "X"))
    face_y = -0.12  # the recessed front face
    # pink candy ring just inside the rim
    ring = [Vector((0.8 * cos(2 * pi * k / 48), face_y - 0.02, 0.8 * sin(2 * pi * k / 48))) for k in range(48)]
    tube(I("Cuff"), ring, 0.045, segs=10, closed=True)
    # a three-bead Pep chain across the face: bonds first, then beads half sunk into the gold
    beads = [((-0.44, -0.12), 0.21, "Cheek"), ((0.0, 0.1), 0.33, "PepBlue"), ((0.44, -0.12), 0.21, "Slug")]
    pts = [Vector((x, face_y - 0.1, z)) for (x, z), _, _ in beads]
    tube(I("Gold"), pts, 0.07, segs=10)
    for (x, z), r, key in beads:
        c = Vector((x, face_y - r * 0.55, z))
        sphere(I(key), c, r, 28, 16)
        if key == "PepBlue":
            face(I, c, r, spread=0.36, h=0.12, eye=0.24)
    # tip it a little for life
    for bm in I.bms.values():
        xf(bm, 0, Matrix.Rotation(math.radians(-12), 4, "Y") @ Matrix.Rotation(math.radians(-8), 4, "Z"))
    star4(I("Gold"), (1.0, -0.4, 0.95), (0.25, -1, 0.3), 0.22, 0.03)
    star4(I("Gold"), (-1.05, -0.4, -0.75), (0.25, -1, 0.3), 0.15, 0.03)
    return I


# ------------------------------------------------------------------ fishing / trading hub / prompts / hotbar
PAL.update({
    "Wood": ((214, 156, 108), 0.50),
    "WoodDark": ((170, 112, 78), 0.50),
    "Stripe": ((255, 214, 104), 0.30),
    "Steel": ((222, 226, 240), 0.18),
    "Key": ((255, 250, 246), 0.25),
    "KeySide": ((255, 150, 200), 0.30),
    "Token": ((250, 248, 255), 0.25),
})
METAL["Steel"] = 0.6


def piece(bm, build, M):
    """Build a part in its own bmesh, move it by M, merge it into bm. (xf() after a bevelled box moves the
    wrong vertices: bevel adds and reorders them.)"""
    tmp = bmesh.new()
    build(tmp)
    for v in tmp.verts:
        v.co = M @ v.co
    me = bpy.data.meshes.new("tmp_piece")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def icon_stall():
    """A little market stall: a pink-and-yellow striped awning over a wooden counter with Peps on show."""
    I = Icon("stall")
    box(I("WoodDark"), (0, 0, -0.95), (2.3, 1.0, 0.16), bevel=0.05)
    box(I("Wood"), (0, -0.05, -0.45), (2.0, 0.8, 0.9), bevel=0.08)
    for x in (-0.66, 0.0, 0.66):  # pink front panels with gold stars
        box(I("Cuff"), (x, -0.47, -0.45), (0.56, 0.06, 0.62), bevel=0.04)
        star4(I("Gold"), (x, -0.52, -0.45), (0, -1, 0), 0.18, 0.025)
    for x in (-1.0, 1.0):
        tube(I("WoodDark"), [Vector((x, -0.35, -0.9)), Vector((x, -0.35, 0.75))], 0.07, segs=10)
        tube(I("WoodDark"), [Vector((x, 0.35, -0.9)), Vector((x, 0.35, 1.3))], 0.07, segs=10)
    # Peps on show on the counter
    for x, key, r in ((-0.55, "Cheek", 0.2), (0.05, "PepBlue", 0.26), (0.6, "Slug", 0.2)):
        c = Vector((x, -0.15, 0.0 + r))
        sphere(I(key), c, r, 24, 14)
        if key == "PepBlue":
            face(I, c, r, eye=0.24)
    # the striped awning, sloping down toward the front, with scallops
    n = 6
    for k in range(n):
        x0 = -1.25 + 2.5 * k / n
        key = "Cuff" if k % 2 == 0 else "Stripe"
        piece(I(key), lambda b, x0=x0: box(b, (x0 + 1.25 / n, 0.0, 0.0), (2.5 / n + 0.01, 1.3, 0.1), bevel=0.02),
              Matrix.Translation((0, -0.2, 1.05)) @ Matrix.Rotation(math.radians(35), 4, "X"))
        sphere(I(key), (x0 + 1.25 / n, -0.76, 0.6), 0.2, 16, 10)
    star4(I("Gold"), (0.0, 0.0, 1.62), (0, -1, 0.2), 0.22, 0.03)
    return I


def icon_caravan():
    """Lirien's caravan from the side: a striped barrel roof, a cream body, star-spoke wheels, a crystal."""
    I = Icon("caravan")
    box(I("Cream"), (0, 0, 0.0), (2.2, 1.0, 1.0), bevel=0.08)
    box(I("Cuff"), (0, -0.52, -0.42), (2.24, 0.04, 0.14), bevel=0.02)
    # a round window and a pink star banner on the side
    ring_pts = [Vector((-0.45 + 0.22 * cos(2 * pi * k / 24), -0.53, 0.12 + 0.22 * sin(2 * pi * k / 24))) for k in range(24)]
    tube(I("Gold"), ring_pts, 0.035, segs=8, closed=True)
    ell(I("Glass"), (-0.45, -0.52, 0.12), (0.2, 0.02, 0.2), useg=16, vseg=8)
    box(I("Cuff"), (0.45, -0.53, 0.05), (0.36, 0.03, 0.6), bevel=0.02)
    star4(I("Gold"), (0.45, -0.57, 0.12), (0, -1, 0), 0.13, 0.02)
    # barrel roof stripes (half-cylinders along x)
    n = 6
    for k in range(n):
        x0, x1 = -1.25 + 2.5 * k / n, -1.25 + 2.5 * (k + 1) / n
        key = "Cuff" if k % 2 == 0 else "Stripe"
        b = I(key)
        st = mark(b)
        lathe(b, [(0.62, x0), (0.62, x1)], segs=20, cap=True)
        xf(b, st, Matrix.Translation((0, 0, 0.5)) @ Matrix.Rotation(math.radians(90), 4, "Y"))
    # cut the roof's lower half away by covering it with the body: (the body hides the bottom of each lathe)
    for x in (-1.25, 1.25):
        arc = [Vector((x, 0.62 * cos(a), 0.5 + 0.62 * sin(a))) for a in [pi * i / 16 for i in range(17)]]
        tube(I("Gold"), arc, 0.045, segs=8)
    tube(I("Gold"), [Vector((0, 0, 1.1)), Vector((0, 0, 1.35))], 0.05, segs=8)
    gem(I("Gem"), (0, 0, 1.6), 0.13, 0.26)
    # star-spoke wheels
    for x, r in ((-0.75, 0.42), (0.8, 0.5)):
        c = Vector((x, -0.6, -0.55 + (r - 0.42) * 0.3))
        rim = [c + Vector((r * cos(2 * pi * k / 32), 0, r * sin(2 * pi * k / 32))) for k in range(32)]
        tube(I("WoodDark"), rim, 0.07, segs=10, closed=True)
        for k in range(8):
            a = 2 * pi * k / 8
            tube(I("Gold"), [c, c + Vector((r * 0.9 * cos(a), 0, r * 0.9 * sin(a)))], 0.035, segs=6)
        sphere(I("Gold"), c - Vector((0, 0.04, 0)), 0.1, 12, 8)
    return I


def icon_tag():
    """A price tag: a cream tag with a pink rim, a hole and a twisty string, a gold coin stamped on it."""
    I = Icon("tag")

    def outline(inset=0.0):
        # a tag shape in the XZ plane: rounded right end, pointed left end
        pts = []
        R = 0.5 - inset
        for k in range(13):  # right end: a half-round
            a = -pi / 2 + pi * k / 12
            pts.append((0.75 - inset * 0.2 + R * cos(a), R * sin(a)))
        pts.append((-0.7 + inset * 0.6, R))
        pts.append((-1.15 + inset * 1.4, 0.0))
        pts.append((-0.7 + inset * 0.6, -R))
        return pts

    body = I("Cream")
    ring = outline()
    front = [body.verts.new(Vector((x, -0.08, z))) for x, z in ring]
    back = [body.verts.new(Vector((x, 0.08, z))) for x, z in ring]
    body.faces.new(front)
    body.faces.new(list(reversed(back)))
    n = len(ring)
    for i in range(n):
        j = (i + 1) % n
        body.faces.new((front[j], front[i], back[i], back[j]))
    rim = [Vector((x, -0.1, z)) for x, z in outline(0.08)]
    tube(I("Cuff"), rim, 0.045, segs=8, closed=True)
    hole = [Vector((-0.72 + 0.1 * cos(2 * pi * k / 16), -0.1, 0.1 * sin(2 * pi * k / 16))) for k in range(16)]
    tube(I("Gold"), hole, 0.035, segs=6, closed=True)
    string = [Vector((-0.72, -0.12, 0.0)), Vector((-1.1, -0.2, 0.3)), Vector((-1.05, -0.25, 0.72)), Vector((-0.7, -0.2, 0.92))]
    tube(I("Rope"), string, 0.04, segs=8)
    c = Vector((0.4, -0.16, 0.0))
    piece(I("Gold"), lambda b: lathe(b, [(0.02, -0.06), (0.34, -0.06), (0.38, 0.0), (0.34, 0.06), (0.02, 0.06)], segs=32),
          Matrix.Translation(c) @ Matrix.Rotation(math.radians(90), 4, "X"))
    star4(I("Cuff"), c - Vector((0, 0.08, 0)), (0, -1, 0), 0.2, 0.03)
    for bm in I.bms.values():
        xf(bm, 0, Matrix.Rotation(math.radians(-14), 4, "Y"))
    star4(I("Gold"), (1.05, -0.3, 0.75), (0.25, -1, 0.3), 0.16, 0.03)
    return I


def icon_unlock():
    """An open padlock: gold body with a keyhole, the steel shackle popped up and swung open."""
    I = Icon("unlock")
    box(I("Gold"), (0, 0, -0.35), (1.3, 0.55, 1.0), bevel=0.14)
    ell(I("Ink"), (0, -0.29, -0.25), (0.12, 0.03, 0.12), useg=14, vseg=8)
    box(I("Ink"), (0, -0.29, -0.5), (0.09, 0.03, 0.3), bevel=0.02)
    star4(I("Cuff"), (0.42, -0.3, 0.0), (0, -1, 0), 0.12, 0.02)
    # the shackle: a U lifted out of the left hole and turned open
    pts = []
    for k in range(17):
        a = pi * k / 16
        pts.append(Vector((-0.4 + 0.4 * (1 - cos(a)) * 0.98, 0, 0.35 + 0.55 * sin(a) + (0.35 if k > 8 else 0) * (k - 8) / 8)))
    pts = [Vector((-0.4, 0, 0.05))] + pts + [pts[-1] + Vector((0, 0, 0.25))]
    s = I("Steel")
    st = mark(s)
    tube(s, pts, 0.11, segs=12)
    xf(s, st, Matrix.Translation((-0.4, 0, 0)) @ Matrix.Rotation(math.radians(-35), 4, "Z") @ Matrix.Translation((0.4, 0, 0)))
    star4(I("Gold"), (0.95, -0.3, 0.9), (0.25, -1, 0.3), 0.16, 0.03)
    return I


def icon_keycap():
    """A blank candy keycap (the game writes E / F / the button on it): a cream top in a pink skirt."""
    I = Icon("keycap")
    box(I("KeySide"), (0, 0.08, 0), (1.6, 0.5, 1.6), bevel=0.22)
    box(I("Key"), (0, -0.18, 0.06), (1.32, 0.12, 1.3), bevel=0.14)
    return I


def icon_pepfish():
    """The reel game's token: a white Pep bead with little fins and bubbles (the game tints it by rarity)."""
    I = Icon("pepfish")
    c = Vector((0, 0, 0))
    sphere(I("Token"), c, 0.8, 32, 18)
    face(I, c, 0.8, eye=0.22)
    # a tail fin and two side fins
    for s in (-1, 1):
        fb = I("Token")
        st = mark(fb)
        ell(fb, (0, 0, 0), (0.42, 0.08, 0.26), useg=14, vseg=8)
        xf(fb, st, Matrix.Translation((s * 0.82, -0.05, -0.1)) @ Matrix.Rotation(math.radians(s * -30), 4, "Y"))
    tail = I("Token")
    st = mark(tail)
    for s in (-1, 1):
        ell(tail, (0, 0, s * 0.18), (0.12, 0.3, 0.3), useg=12, vseg=8)
    xf(tail, st, Matrix.Translation((0, 0.85, 0.05)) @ Matrix.Rotation(math.radians(20), 4, "X"))
    ell(I("Token"), (0, -0.05, 0.85), (0.1, 0.25, 0.22), useg=12, vseg=8)  # a little dorsal fin
    for k, (x, z, r) in enumerate(((0.9, 0.8, 0.13), (1.15, 1.15, 0.09), (0.98, 1.42, 0.06))):
        sphere(I("Glass"), (x, -0.2, z), r, 14, 8)
    return I


ICONS = {
    "stall": icon_stall, "caravan": icon_caravan, "tag": icon_tag, "unlock": icon_unlock,
    "keycap": icon_keycap, "pepfish": icon_pepfish,
    "egg": icon_egg, "glove": icon_glove, "mask": icon_mask, "rope": icon_rope,
    "frost": icon_frost, "lava": icon_lava, "galaxy": icon_galaxy,
    "cloud": icon_cloud, "crab": icon_crab, "jellyfish": icon_jellyfish, "robot": icon_robot,
    "dragon": icon_dragon, "crown": icon_crown, "snail": icon_snail, "butterfly": icon_butterfly,
    "octopus": icon_octopus, "ufo": icon_ufo,
    "plate_coin": icon_plate_coin,
}

# ------------------------------------------------------------------ render rig (same light as the wand icon)
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 64
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.38
scene.world = world


def area(name, loc, energy, size=3.0):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = energy
    ld.size = size
    lo = bpy.data.objects.new(name, ld)
    scene.collection.objects.link(lo)
    lo.location = loc
    lo.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


area("IKey", (-3.0, -4.0, 3.5), 620)
area("IFill", (4.0, -3.5, 0.5), 170)
area("IRim", (1.0, 4.5, 3.0), 380)

cam_data = bpy.data.cameras.new("Cam")
cam_data.type = "ORTHO"
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
VIEW = Vector((0.28, -1.0, 0.34)).normalized()


def frame(objs):
    q = (-VIEW).to_track_quat("-Z", "Y")
    rot = q.to_matrix()
    right, up = rot @ Vector((1, 0, 0)), rot @ Vector((0, 1, 0))
    xs, ys = [], []
    for o in objs:
        for v in o.data.vertices:
            w = o.matrix_world @ v.co
            xs.append(w.dot(right))
            ys.append(w.dot(up))
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    size = max(max(xs) - min(xs), max(ys) - min(ys))
    cam.location = right * cx + up * cy + VIEW * 30
    cam.rotation_euler = q.to_euler()
    cam_data.ortho_scale = size * 1.1


def post_icon(path):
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
    return out


built = {}
for name, fn in ICONS.items():
    if ONLY and name not in ONLY:
        continue
    built[name] = fn().build()
    print("BUILT", name, sum(len(o.data.polygons) for o in built[name]), "faces")

scene.render.resolution_x = scene.render.resolution_y = 256
sheet = []
for name, objs in built.items():
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in objs
    frame(objs)
    path = os.path.join(ART, "ui", "icon_" + name + ".png")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    sheet.append((name, post_icon(path)))
    print("RENDERED", path)

# contact sheet on the lilac of the icon wells, for review
if sheet:
    cols = 6
    rows = (len(sheet) + cols - 1) // cols
    bg = np.array([226, 214, 250], np.float32) / 255
    S = np.zeros((rows * 256, cols * 256, 4), np.float32)
    S[..., :3] = bg
    S[..., 3] = 1
    for i, (_, px) in enumerate(sheet):
        r, c = i // cols, i % cols
        y0 = (rows - 1 - r) * 256
        al = px[..., 3:4]
        S[y0:y0 + 256, c * 256:c * 256 + 256, :3] = px[..., :3] * al + bg * (1 - al)
    img = bpy.data.images.new("sheet", cols * 256, rows * 256, alpha=True)
    img.pixels.foreach_set(S.ravel())
    img.filepath_raw = os.path.join(PREVIEW, "icon_sheet.png")
    img.file_format = "PNG"
    img.save()
    print("SHEET", img.filepath_raw, [n for n, _ in sheet])

if not ONLY:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "IconKit.blend"))
    print("SAVED", os.path.join(ART, "IconKit.blend"))
