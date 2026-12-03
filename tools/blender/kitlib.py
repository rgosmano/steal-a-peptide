# Shared Blender helpers for the Steal a Peptide art kits (merchant_kit.py and friends).
# Primitives build into bmesh objects; Kit collects meshes named <Group>_<Colour>, exports a GLB
# without materials (the game tints by the colour suffix) and renders previews with a palette.
import bpy, bmesh, math, os
from mathutils import Vector, Matrix
from math import sin, cos, pi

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


class Kit:
    """A set of single-colour meshes exported together as one GLB."""

    def __init__(self, name):
        self.name = name
        self.bms = {}
        self.coll = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(self.coll)
        self.objs = {}

    def __call__(self, name):
        if name not in self.bms:
            self.bms[name] = bmesh.new()
        return self.bms[name]

    def pivot(self, name, p, size=0.06):
        box(self("Pivot_" + name), p, (size, size, size), bevel=0)

    def build(self, flat_suffixes=("_Gem",)):
        for name, bm in self.bms.items():
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            me = bpy.data.meshes.new(name)
            bm.to_mesh(me)
            bm.free()
            ob = bpy.data.objects.new(name, me)
            self.coll.objects.link(ob)
            flat = name.endswith(tuple(flat_suffixes))
            for p in me.polygons:
                p.use_smooth = not flat
            if not flat:
                me.set_sharp_from_angle(angle=math.radians(65))
            self.objs[name] = ob
        self.bms = {}
        tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in self.objs.values())
        print("KIT", self.name, "PARTS", len(self.objs), "TRIS", tris)

    def export(self, path):
        # two kits in one scene can share a name (e.g. Pivot_Origin) and Blender renames the
        # second to "Pivot_Origin.001": give ours the plain names while exporting
        swapped = []
        for want, o in self.objs.items():
            if o.name != want:
                other = bpy.data.objects.get(want)
                if other is not None:
                    other.name = want + "__away"  # the other kit was already exported
                    swapped.append((other, want))
                o.name = want
        bpy.ops.object.select_all(action="DESELECT")
        for o in self.objs.values():
            o.select_set(True)
        bpy.context.view_layer.objects.active = next(iter(self.objs.values()))
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                                  export_materials="NONE", export_yup=True)
        print("EXPORTED", path, os.path.getsize(path), "renamed", [w for _, w in swapped])

    def paint(self, palette, emissive=(), glass=()):
        mats = {}
        for key, rgb in palette.items():
            m = bpy.data.materials.get("K_" + key) or bpy.data.materials.new("K_" + key)
            m.use_nodes = True
            p = m.node_tree.nodes.get("Principled BSDF")
            col = tuple((c / 255.0) ** 2.2 for c in rgb) + (1.0,)
            p.inputs["Base Color"].default_value = col
            p.inputs["Roughness"].default_value = 0.25 if key in ("Gold", "Gem") else 0.55
            p.inputs["Metallic"].default_value = 0.7 if key == "Gold" else 0.0
            if key in emissive:
                p.inputs["Emission Color"].default_value = col
                p.inputs["Emission Strength"].default_value = 1.5 if key == "Glow" else 0.4
            if key in glass:
                p.inputs["Alpha"].default_value = 0.35
            mats[key] = m
        for name, ob in self.objs.items():
            if name.startswith("Pivot_"):
                ob.hide_render = True
                continue
            key = name.split("_")[-1]
            if key in mats:
                ob.data.materials.append(mats[key])
            elif key in ("Shut",):
                ob.hide_render = True


def render_rig(target_z=3.35):
    scene = bpy.context.scene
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
        lo.rotation_euler = (Vector((0, 0, target_z)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    cd = bpy.data.cameras.new("Cam")
    cd.type = "ORTHO"
    cam = bpy.data.objects.new("Cam", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam

    def shoot(direction, target, scale, path, res=(420, 640), show=None):
        if show is not None:
            for o in bpy.data.objects:
                if o.type == "MESH":
                    o.hide_render = (o not in show) or o.name.startswith("Pivot_") or o.name.endswith("_Shut")
        d = Vector(direction).normalized()
        cam.location = Vector(target) + d * 30
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        cd.ortho_scale = scale
        scene.render.resolution_x, scene.render.resolution_y = res
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        print("RENDERED", path)

    return shoot