# Star wand + DNA helix shot + wand FX textures for Steal a Peptide.
# Run headless:  blender -b --factory-startup -P tools/blender/wand_kit.py -- <repo>/steal-a-peptide <preview dir>
# Writes art/WandKit.glb, art/HelixKit.glb, art/WandKit.blend, art/fx/fx_wand*.png, art/ui/icon_wand.png
# and preview renders. 1 Blender unit = 1 stud. Every mesh is one colour; the game tints them.
import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Matrix
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = argv[0] if argv else os.getcwd()
PREVIEW = argv[1] if len(argv) > 1 else os.path.join(ROOT, "art")
ART = os.path.join(ROOT, "art")
os.makedirs(os.path.join(ART, "fx"), exist_ok=True)
os.makedirs(os.path.join(ART, "ui"), exist_ok=True)
os.makedirs(PREVIEW, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def coll(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


C_WAND = coll("WandKit")
C_HELIX = coll("HelixKit")


def finish(name, bm, collection, smooth=True, sharp_deg=40.0, mods=None):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    collection.objects.link(ob)
    if mods:
        for kind, props in mods:
            m = ob.modifiers.new(kind, kind)
            for k, v in props.items():
                setattr(m, k, v)
        dg = bpy.context.evaluated_depsgraph_get()
        ev = ob.evaluated_get(dg)
        new = bpy.data.meshes.new_from_object(ev)
        ob.modifiers.clear()
        old = ob.data
        ob.data = new
        bpy.data.meshes.remove(old)
        new.name = name
    me = ob.data
    for p in me.polygons:
        p.use_smooth = smooth
    if smooth and sharp_deg:
        me.set_sharp_from_angle(angle=math.radians(sharp_deg))
    return ob


def lathe(bm, prof, segs=32, cx=0.0, cy=0.0, cap=True):
    rings = []
    for r, z in prof:
        rings.append([bm.verts.new((cx + r * math.cos(2 * math.pi * i / segs), cy + r * math.sin(2 * math.pi * i / segs), z)) for i in range(segs)])
    for j in range(len(rings) - 1):
        for i in range(segs):
            bm.faces.new((rings[j][i], rings[j][(i + 1) % segs], rings[j + 1][(i + 1) % segs], rings[j + 1][i]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def tube(bm, pts, rad, segs=12, closed=False, radfn=None, flat=1.0, cap=True):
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
        ring = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            ring.append(bm.verts.new(pts[i] + nrm * (math.cos(a) * r * flat) + bi * (math.sin(a) * r)))
        rings.append(ring)
    last = n if closed else n - 1
    for j in range(last):
        r0, r1 = rings[j], rings[(j + 1) % n]
        for k in range(segs):
            bm.faces.new((r0[k], r0[(k + 1) % segs], r1[(k + 1) % segs], r1[k]))
    if cap and not closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def ellipsoid(bm, center, axis_x, sx, sy, sz, useg=18, vseg=10):
    """Ellipsoid with its long axis along axis_x (in the XZ plane), thin along Y."""
    res = bmesh.ops.create_uvsphere(bm, u_segments=useg, v_segments=vseg, radius=1.0)
    d = Vector(axis_x).normalized()
    rot = Matrix((d, Vector((0, 1, 0)), d.cross(Vector((0, 1, 0))))).transposed().to_4x4()
    m = Matrix.Translation(center) @ rot @ Matrix.Diagonal((sx, sy, sz, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=res["verts"])


def star_pts(R, r, n=5):
    out = []
    for i in range(2 * n):
        a = math.pi / 2 + math.pi * i / n
        rr = R if i % 2 == 0 else r
        out.append((rr * math.cos(a), rr * math.sin(a)))
    return out


def srgb(r, g, b):
    f = lambda c: (c / 255.0) ** 2.2
    return (f(r), f(g), f(b), 1.0)


def mat(name, rgb, metal=0.0, rough=0.35, coat=0.0, emit=0.0, alpha=1.0, trans=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = srgb(*rgb)
    p.inputs["Metallic"].default_value = metal
    p.inputs["Roughness"].default_value = rough
    if "Coat Weight" in p.inputs:
        p.inputs["Coat Weight"].default_value = coat
    if emit > 0:
        p.inputs["Emission Color"].default_value = srgb(*rgb)
        p.inputs["Emission Strength"].default_value = emit
    if trans > 0 and "Transmission Weight" in p.inputs:
        p.inputs["Transmission Weight"].default_value = trans
    return m


# ---------------------------------------------------------------- the star wand
CZ = 2.6  # star centre height
R_OUT, r_OUT = 0.62, 0.62 * 0.46
FRAME_T = 0.075  # half thickness of the gold frame

# gold star frame: a band between the outer star and an inner star, bevelled round
bm = bmesh.new()
outer = star_pts(R_OUT, r_OUT)
inner = star_pts(R_OUT - 0.21, r_OUT - 0.085)
def ring_verts(pts, y):
    return [bm.verts.new((x, y, z + CZ)) for x, z in pts]
of, ob_, inf, inb = ring_verts(outer, -FRAME_T), ring_verts(outer, FRAME_T), ring_verts(inner, -FRAME_T * 0.8), ring_verts(inner, FRAME_T * 0.8)
N = len(outer)
for i in range(N):
    j = (i + 1) % N
    bm.faces.new((of[i], of[j], inf[j], inf[i]))      # front face
    bm.faces.new((ob_[j], ob_[i], inb[i], inb[j]))    # back face
    bm.faces.new((of[j], of[i], ob_[i], ob_[j]))      # outer wall
    bm.faces.new((inf[i], inf[j], inb[j], inb[i]))    # inner wall
frame = finish("WandFrame", bm, C_WAND, smooth=True, sharp_deg=50,
               mods=[("BEVEL", {"width": 0.028, "segments": 3, "limit_method": "ANGLE"})])

# pink faceted gem filling the frame, domed on both faces
bm = bmesh.new()
g_out = star_pts(R_OUT - 0.18, r_OUT - 0.07)
rim = [bm.verts.new((x, 0, z + CZ)) for x, z in g_out]
for side in (-1, 1):
    mid = [bm.verts.new((x * 0.55, side * 0.10, z * 0.55 + CZ)) for x, z in g_out]
    apex = bm.verts.new((0, side * 0.165, CZ))
    for i in range(N):
        j = (i + 1) % N
        bm.faces.new((rim[i], rim[j], mid[j]) if side < 0 else (rim[j], rim[i], mid[j]))
        bm.faces.new((rim[i], mid[j], mid[i]) if side < 0 else (rim[i], mid[i], mid[j]))
        bm.faces.new((mid[i], mid[j], apex) if side < 0 else (mid[j], mid[i], apex))
gem = finish("WandGem", bm, C_WAND, smooth=False)

# white feathered wings behind the side points
bm = bmesh.new()
for s in (-1, 1):
    root = Vector((s * 0.5, 0.03, CZ + 0.1))
    feathers = [(0.78, 0.26, 42), (0.7, 0.24, 22), (0.58, 0.22, 4), (0.44, 0.19, -14)]
    for k, (ln, wd, ang) in enumerate(feathers):
        a = math.radians(ang)
        d = Vector((s * math.cos(a), 0, math.sin(a)))
        c = root + d * (ln * 0.5) + Vector((0, 0.012 * k, 0))
        ellipsoid(bm, c, d, ln * 0.5, 0.045 - 0.004 * k, wd * 0.5)
    # a soft shoulder that hides where the feathers meet
    ellipsoid(bm, root + Vector((s * 0.06, 0, 0.02)), Vector((s, 0, 0.4)), 0.2, 0.06, 0.15)
wings = finish("WandWings", bm, C_WAND, smooth=True, sharp_deg=0)

# pink ribbon bow under the star: two looped ribbons and two tails
BZ = CZ - 0.48
bm = bmesh.new()
for s in (-1, 1):
    loop = []
    for i in range(28):
        t = 2 * math.pi * i / 28
        x, z = 0.25 * (1 - math.cos(t)), 0.15 * math.sin(t)
        tilt = math.radians(24)
        loop.append((s * (x * math.cos(tilt)), 0.0, BZ + z + x * math.sin(tilt)))
    tube(bm, loop, 0.07, segs=10, closed=True, flat=0.5)
    tail = [(s * 0.03 + s * 0.2 * u, 0.0, BZ - 0.02 - 0.4 * u) for u in [i / 8 for i in range(9)]]
    tube(bm, tail, 0.07, segs=8, flat=0.4, radfn=lambda u: 1.0 - 0.2 * u)
bow = finish("WandBow", bm, C_WAND, smooth=True, sharp_deg=0)

# gold knot gem in the middle of the bow
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.1, matrix=Matrix.Translation((0, 0, BZ)) @ Matrix.Diagonal((1.0, 0.75, 1.0, 1.0)))
bowgem = finish("WandBowGem", bm, C_WAND, smooth=False)

# pink shaft
bm = bmesh.new()
lathe(bm, [(0.072, 0.30), (0.084, 0.34), (0.086, 1.0), (0.078, 1.95), (0.074, 2.0)], segs=24)
shaft = finish("WandShaft", bm, C_WAND, smooth=True, sharp_deg=60)

# gold spiral wrapped around the shaft
bm = bmesh.new()
pts = []
Z0, Z1, TURNS = 0.42, 1.88, 4.5
for i in range(181):
    u = i / 180
    a = 2 * math.pi * TURNS * u
    z = Z0 + (Z1 - Z0) * u
    rr = 0.084 + 0.004 * (1 - u) + 0.012
    pts.append((rr * math.cos(a), rr * math.sin(a), z))
tube(bm, pts, 0.024, segs=8, radfn=lambda u: max(0.35, min(1.0, u / 0.03, (1 - u) / 0.03)))
spiral = finish("WandSpiral", bm, C_WAND, smooth=True, sharp_deg=0)

# gold collars: a flared cup at the top holding the bow, a ring above the pommel
bm = bmesh.new()
lathe(bm, [(0.06, 1.90), (0.098, 1.92), (0.108, 1.97), (0.092, 2.0), (0.112, 2.04), (0.14, 2.09), (0.125, 2.12), (0.07, 2.13)], segs=28)
lathe(bm, [(0.07, 0.33), (0.1, 0.34), (0.108, 0.38), (0.1, 0.42), (0.07, 0.43)], segs=24)
collar = finish("WandCollar", bm, C_WAND, smooth=True, sharp_deg=55)

# gold pommel cup with a pink gem at the bottom
bm = bmesh.new()
lathe(bm, [(0.07, 0.33), (0.105, 0.31), (0.118, 0.27), (0.09, 0.23), (0.115, 0.19), (0.14, 0.13), (0.13, 0.08), (0.09, 0.05)], segs=28)
pommel = finish("WandPommel", bm, C_WAND, smooth=True, sharp_deg=55)
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.105, matrix=Matrix.Translation((0, 0, 0.02)) @ Matrix.Diagonal((1.0, 1.0, 1.15, 1.0)))
pgem = finish("WandPommelGem", bm, C_WAND, smooth=False)

# ---------------------------------------------------------------- the DNA helix shot
L, HR, HT = 2.8, 0.42, 1.25  # length, radius, turns; built along Z, centred on the origin
def strand(phase):
    out = []
    for i in range(121):
        u = i / 120
        a = 2 * math.pi * HT * u + phase
        out.append((HR * math.cos(a), HR * math.sin(a), -L / 2 + L * u))
    return out
taper = lambda u: max(0.25, min(1.0, u / 0.07, (1 - u) / 0.07))
bm = bmesh.new()
tube(bm, strand(0.0), 0.085, segs=12, radfn=taper)
hA = finish("HelixStrandA", bm, C_HELIX, smooth=True, sharp_deg=0)
bm = bmesh.new()
tube(bm, strand(math.pi), 0.085, segs=12, radfn=taper)
hB = finish("HelixStrandB", bm, C_HELIX, smooth=True, sharp_deg=0)
bm = bmesh.new()
RUNGS = 9
for k in range(RUNGS):
    u = (k + 0.5) / RUNGS
    a = 2 * math.pi * HT * u
    z = -L / 2 + L * u
    p0 = Vector((HR * math.cos(a), HR * math.sin(a), z))
    p1 = Vector((-HR * math.cos(a), -HR * math.sin(a), z))
    tube(bm, [p0.lerp(p1, t / 4) for t in range(5)], 0.038, segs=8)
    for t in (0.3, 0.7):  # a bead on each half of the rung
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.075, matrix=Matrix.Translation(p0.lerp(p1, t)))
rungs = finish("HelixRungs", bm, C_HELIX, smooth=True, sharp_deg=0)

# ---------------------------------------------------------------- export
def export(collection, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in collection.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = collection.objects[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_materials="NONE", export_yup=True)
    print("EXPORTED", path, os.path.getsize(path))

export(C_WAND, os.path.join(ART, "WandKit.glb"))
export(C_HELIX, os.path.join(ART, "HelixKit.glb"))

# ---------------------------------------------------------------- preview materials + render rig
GOLD = mat("Gold", (255, 196, 84), metal=0.75, rough=0.28)
PINK = mat("Pink", (255, 140, 195), rough=0.32, coat=0.6)
GEMM = mat("PinkGem", (255, 120, 200), rough=0.08, coat=1.0, emit=0.35)
WHITE = mat("Feather", (226, 218, 248), rough=0.6)
CREAM = mat("Rung", (255, 236, 246), rough=0.4, coat=0.4)
for ob, m in [(frame, GOLD), (gem, GEMM), (wings, WHITE), (bow, PINK), (bowgem, GOLD), (shaft, PINK),
              (spiral, GOLD), (collar, GOLD), (pommel, GOLD), (pgem, GEMM), (hA, PINK), (hB, GOLD), (rungs, CREAM)]:
    ob.data.materials.append(m)

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 96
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
    lo.rotation_euler = (Vector((0, 0, 1.4)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    return lo

area("IKey", (-3.0, -4.0, 4.5), 620)
area("IFill", (4.0, -3.5, 1.5), 170)
area("IRim", (1.0, 4.5, 4.0), 380)

cam_data = bpy.data.cameras.new("Cam")
cam_data.type = "ORTHO"
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

def shoot(target, scale, roll_deg, path, res, show):
    for o in list(C_WAND.objects) + list(C_HELIX.objects):
        o.hide_render = o not in show
    d = Vector((0.28, -1.0, 0.34)).normalized()
    cam.location = Vector(target) + d * 12
    q = (-d).to_track_quat("-Z", "Y")
    cam.rotation_euler = (q.to_matrix().to_4x4() @ Matrix.Rotation(math.radians(roll_deg), 4, "Z")).to_euler()
    cam_data.ortho_scale = scale
    scene.render.resolution_x = scene.render.resolution_y = res
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)

wand_objs = list(C_WAND.objects)
helix_objs = list(C_HELIX.objects)
shoot((0, 0, 1.6), 3.7, 0, os.path.join(PREVIEW, "wand_front.png"), 512, wand_objs)
shoot((0.12, 0, 1.75), 3.75, -36, os.path.join(ART, "ui", "icon_wand.png"), 256, wand_objs)
shoot((0, 0, 0), 3.3, -60, os.path.join(PREVIEW, "helix.png"), 384, helix_objs)
# close-up of the star for checking the gem, frame, wings and bow
shoot((0, 0, CZ - 0.1), 1.9, 0, os.path.join(PREVIEW, "wand_star.png"), 512, wand_objs)

# icon post: saturation boost + alpha bleed (same as the other UI icons)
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
        acc = np.zeros_like(col); cnt = np.zeros(filled.shape, np.float32)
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

post_icon(os.path.join(ART, "ui", "icon_wand.png"))

# ---------------------------------------------------------------- FX textures (white; tinted in game)
def save_png(name, arr):
    h, w, _ = arr.shape
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(np.ascontiguousarray(arr[::-1]).astype(np.float32).ravel())
    path = os.path.join(ART, "fx", name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    print("FX", path)

def grid(n):
    v = (np.arange(n) + 0.5) / n * 2 - 1
    x, y = np.meshgrid(v, -v)
    return x, y

def star_alpha(x, y, R, r, px):
    rho = np.hypot(x, y)
    th = np.arctan2(y, x) - math.pi / 2
    sector = 2 * math.pi / 5
    phi = np.abs(((th + sector / 2) % sector) - sector / 2)
    T = np.array([R, 0.0]); Np = np.array([r * math.cos(sector / 2), r * math.sin(sector / 2)])
    e = Np - T
    n = np.array([-e[1], e[0]])
    bound = (n @ T) / (n[0] * np.cos(phi) + n[1] * np.sin(phi))
    return np.clip((bound - rho) / px + 0.5, 0, 1), rho

S = 256
x, y = grid(S)
px = 2.0 / S
# 1. a fat glowing star (sparkle particles + muzzle flash)
core, rho = star_alpha(x, y, 0.62, 0.62 * 0.46, px * 1.5)
glow = 0.55 * np.exp(-rho / 0.2) + 0.25 * np.exp(-rho / 0.45)
a = np.clip(np.maximum(core * (0.82 + 0.18 * np.exp(-rho / 0.25)), glow), 0, 1)
save_png("fx_wandstar", np.dstack([np.ones_like(a)] * 3 + [a]))
# 2. a four-ray glint (twinkles on the helix and at the tip)
rays = np.exp(-np.abs(x) * 34) * np.exp(-np.abs(y) * 2.6) + np.exp(-np.abs(y) * 34) * np.exp(-np.abs(x) * 2.6)
a = np.clip(rays + 0.9 * np.exp(-rho / 0.07) + 0.25 * np.exp(-rho / 0.25), 0, 1)
save_png("fx_wandglint", np.dstack([np.ones_like(a)] * 3 + [a]))
# 3. shockwave ring with a faint fill (muzzle + impact)
ring = np.exp(-((rho - 0.8) / 0.055) ** 2)
fill = 0.2 * np.clip((rho - 0.25) / 0.55, 0, 1) * (rho < 0.8)
a = np.clip(ring + fill, 0, 1) * (rho < 0.98)
save_png("fx_wandring", np.dstack([np.ones_like(a)] * 3 + [a]))
# 4. trail: a soft band sprinkled with sparkles (U = along the trail)
TW, TH = 256, 64
u = (np.arange(TW) + 0.5) / TW
v = (np.arange(TH) + 0.5) / TH
U, V = np.meshgrid(u, v)
band = 0.5 * np.exp(-((V - 0.5) / 0.2) ** 2) + 0.35 * np.exp(-((V - 0.5) / 0.07) ** 2)
rng = random.Random(7)
dots = np.zeros_like(U)
for _ in range(46):
    cu, cv, rr = rng.random(), 0.15 + 0.7 * rng.random(), 1.2 + 2.6 * rng.random()
    du = (U - cu) * TW; dv = (V - cv) * TH
    d = np.hypot(du, dv)
    dots = np.maximum(dots, np.exp(-(d / rr) ** 2) + 0.6 * np.exp(-np.abs(du) / 0.8) * np.exp(-np.abs(dv) / (rr * 1.6)) + 0.6 * np.exp(-np.abs(dv) / 0.8) * np.exp(-np.abs(du) / (rr * 1.6)))
a = np.clip(band + dots, 0, 1)
save_png("fx_wandtrail", np.dstack([np.ones_like(a)] * 3 + [a]))

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "WandKit.blend"))
print("ALL_DONE")
