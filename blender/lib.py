"""Modelling helpers for the ELECTROVERSE asset pipeline (runs inside Blender).

Geometry is described in millimetres with Godot axes (x right, y up, z towards
the viewer) and converted to Blender metres (x, -z, y) when it is stored.
An Asset consists of named nodes; nodes called dyn_* are animated by the game."""
import bpy, bmesh, json, math, os, glob
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.normpath(os.path.join(HERE, ".."))
MATS = json.load(open(os.path.join(ROOT, "data/world/materials.json"), encoding="utf8"))
COMP = {}
for f in sorted(glob.glob(os.path.join(ROOT, "data/components/*.json"))):
    for d in json.load(open(f, encoding="utf8")): COMP[d["id"]] = d
M = 0.001


def pins(cid):
    d = COMP[cid]; out = [(p["n"], *p["p"]) for p in d.get("pins", [])]
    for r in d.get("pinrows", []):
        for k, n in enumerate(r["names"]): out.append((n, r["at"][0] + k * r["step"][0], r["at"][1], r["at"][2] + k * r["step"][1]))
    return out


def srgb(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c]


def material(name):
    """Principled material. T_<dir>/<image> maps a printed surface, all others come from materials.json."""
    m = bpy.data.materials.get(name)
    if m: return m
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    if name.startswith("T_"):
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(os.path.join(ROOT, "assets/textures", name[2:] + ".png"), check_existing=True)
        nt.links.new(t.outputs[0], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = 0.45; return m
    d = MATS[name]; col = srgb(d["color"]); b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = d["rough"]; b.inputs["Metallic"].default_value = d.get("metal", 0)
    m.diffuse_color = (*col, d.get("alpha", 1)); m.metallic = d.get("metal", 0); m.roughness = d["rough"]
    if "alpha" in d: b.inputs["Alpha"].default_value = d["alpha"]
    if "emit" in d: b.inputs["Emission Color"].default_value = (*srgb(d["emit_color"]), 1); b.inputs["Emission Strength"].default_value = d["emit"]
    if "tex" in d:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(os.path.join(ROOT, f"assets/textures/pbr/{d['tex']}_albedo.png"), check_existing=True)
        mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (d["scale"],) * 3; uv = nt.nodes.new("ShaderNodeTexCoord")
        mul = nt.nodes.new("ShaderNodeMixRGB"); mul.blend_type = "MULTIPLY"; mul.inputs[0].default_value = 1; mul.inputs[2].default_value = (*col, 1)
        nt.links.new(uv.outputs["UV"], mp.inputs[0]); nt.links.new(mp.outputs[0], t.inputs[0]); nt.links.new(t.outputs[0], mul.inputs[1]); nt.links.new(mul.outputs[0], b.inputs["Base Color"])
    return m


def bl(p): return Vector((p[0] * M, -p[2] * M, p[1] * M))


AX = {"y": Matrix.Identity(3), "x": Matrix.Rotation(math.pi / 2, 3, "Y"), "z": Matrix.Rotation(math.pi / 2, 3, "X")}


class Asset:
    def __init__(s, name, group="components"):
        s.name, s.group, s.nodes, s.cols = name, group, {}, []; s.node("body")

    def node(s, name, origin=(0, 0, 0)):
        if name not in s.nodes:
            bm = bmesh.new(); s.nodes[name] = dict(bm=bm, o=bl(origin), mats=[], uv=bm.loops.layers.uv.new("UVMap"), done=bm.faces.layers.int.new("uvset"))
        s.n = s.nodes[name]; return s

    def _mi(s, mat):
        if mat not in s.n["mats"]: s.n["mats"].append(mat)
        return s.n["mats"].index(mat)

    def _finish(s, faces, mat, smooth=True):
        i = s._mi(mat)
        for f in faces: f.material_index = i; f.smooth = smooth

    def _fresh(s): s.n["bm"].faces.ensure_lookup_table(); return set(s.n["bm"].faces)

    # --- solids -------------------------------------------------------------
    def box(s, c, size, mat, bevel=0.0, seg=1, rot=None):
        """c = centre, size = (w, h, d); rot = (axis, degrees) about the centre."""
        bm = s.n["bm"]; old = s._fresh(); mx = Matrix.Translation(bl(c) - s.n["o"])
        if rot: mx = mx @ Matrix.Rotation(math.radians(rot[1]), 4, {"x": Vector((1, 0, 0)), "y": Vector((0, 0, 1)), "z": Vector((0, -1, 0))}[rot[0]])
        mx = mx @ Matrix.Diagonal((size[0] * M, size[2] * M, size[1] * M, 1))
        vs = bmesh.ops.create_cube(bm, size=1, matrix=mx)["verts"]
        if bevel > 0:
            es = list({e for v in vs for e in v.link_edges}); bmesh.ops.bevel(bm, geom=es, offset=min(bevel, min(size) * 0.45) * M, segments=seg, profile=0.5, affect="EDGES")
        s._finish([f for f in bm.faces if f not in old], mat); return s

    def cyl(s, c, r, h, mat, axis="y", seg=20, r2=None, bevel=0.0):
        """c = centre, h along the axis; r2 = radius at the + end."""
        bm = s.n["bm"]; old = s._fresh(); mx = Matrix.Translation(bl(c) - s.n["o"]) @ AX[axis].to_4x4(); r2 = r if r2 is None else r2
        vs = bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=max(r, 1e-4) * M, radius2=max(r2, 1e-4) * M, depth=h * M, matrix=mx)["verts"]
        if bevel > 0:
            es = [e for e in {e for v in vs for e in v.link_edges} if any(len(f.verts) > 4 for f in e.link_faces)]
            bmesh.ops.bevel(bm, geom=es, offset=min(bevel, h * 0.45, r * 0.6) * M, segments=2, profile=0.5, affect="EDGES")
        s._finish([f for f in bm.faces if f not in old], mat); return s

    def lathe(s, c, prof, mat, axis="y", seg=24):
        """Revolves [(radius, height), ...] around an axis through c."""
        bm = s.n["bm"]; o = bl(c) - s.n["o"]; rot = AX[axis]; rings = []
        for r, h in prof:
            if r < 1e-6: rings.append([bm.verts.new(rot @ Vector((0, 0, h * M)) + o)])
            else: rings.append([bm.verts.new(rot @ Vector((r * M * math.cos(2 * math.pi * k / seg), r * M * math.sin(2 * math.pi * k / seg), h * M)) + o) for k in range(seg)])
        fs = []
        for a, b in zip(rings, rings[1:]):
            for k in range(seg):
                j = (k + 1) % seg; q = [a[k % len(a)], a[j % len(a)], b[j % len(b)], b[k % len(b)]]; q = [v for i, v in enumerate(q) if v not in q[:i]]
                if len(q) > 2: fs.append(bm.faces.new(q))
        for e, flip in ((rings[0], True), (rings[-1], False)):
            if len(e) > 2: fs.append(bm.faces.new(e[::-1] if flip else e))
        s._finish(fs, mat); return s

    def sphere(s, c, r, mat, seg=16, sy=1.0):
        n = max(6, seg // 2); return s.lathe(c, [(r * math.sin(math.pi * k / n), -r * sy * math.cos(math.pi * k / n)) for k in range(n + 1)], mat, seg=seg)

    def tube(s, pts, r, mat, seg=8, smooth_path=0):
        """Round bar through points; smooth_path subdivides with Catmull-Rom."""
        P = [Vector(p) for p in pts]
        if smooth_path and len(P) > 2:
            Q = []; E = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
            for i in range(1, len(E) - 2):
                a, b, c, d = E[i - 1:i + 3]
                for k in range(smooth_path): t = k / smooth_path; Q.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3))
            P = Q + [P[-1]]
        P = [bl(p) - s.n["o"] for p in P]; bm = s.n["bm"]; up = None; rings = []
        for i, p in enumerate(P):
            t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
            if up is None: up = t.orthogonal().normalized()
            up = (up - t * up.dot(t)).normalized(); sd = t.cross(up)
            rings.append([bm.verts.new(p + (up * math.cos(2 * math.pi * k / seg) + sd * math.sin(2 * math.pi * k / seg)) * r * M) for k in range(seg)])
        fs = [bm.faces.new([a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]]) for a, b in zip(rings, rings[1:]) for k in range(seg)]
        fs += [bm.faces.new(rings[0][::-1]), bm.faces.new(rings[-1])]; s._finish(fs, mat); return s

    def prism(s, poly, a, b, mat, axis="y", bevel=0.0):
        """Extrudes a polygon. axis y: (x, z) from height a to b; z: (x, y) from z a to b; x: (z, y)."""
        f3 = {"y": lambda u, v, t: (u, t, v), "z": lambda u, v, t: (u, v, t), "x": lambda u, v, t: (t, v, u)}[axis]; bm = s.n["bm"]; old = s._fresh()
        A = [bm.verts.new(bl(f3(u, v, a)) - s.n["o"]) for u, v in poly]; B = [bm.verts.new(bl(f3(u, v, b)) - s.n["o"]) for u, v in poly]; n = len(poly)
        fs = [bm.faces.new(A), bm.faces.new(B[::-1])] + [bm.faces.new([A[k], B[k], B[(k + 1) % n], A[(k + 1) % n]]) for k in range(n)]
        bmesh.ops.recalc_face_normals(bm, faces=fs)
        if bevel > 0: bmesh.ops.bevel(bm, geom=list({e for f in fs for e in f.edges}), offset=bevel * M, segments=1, profile=0.5, affect="EDGES")
        s._finish([f for f in bm.faces if f not in old], mat); return s

    def quad(s, c, w, h, mat, facing="y"):
        """Textured rectangle with 0..1 UVs. facing y: lies flat, top edge at -z; z: faces the viewer."""
        x, y, z = c; bm = s.n["bm"]
        P = [(x - w / 2, y, z + h / 2), (x + w / 2, y, z + h / 2), (x + w / 2, y, z - h / 2), (x - w / 2, y, z - h / 2)] if facing == "y" else [(x - w / 2, y - h / 2, z), (x + w / 2, y - h / 2, z), (x + w / 2, y + h / 2, z), (x - w / 2, y + h / 2, z)]
        f = bm.faces.new([bm.verts.new(bl(p) - s.n["o"]) for p in P]); f[s.n["done"]] = 1
        for l, uv in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))): l[s.n["uv"]].uv = uv
        s._finish([f], mat, False); return s

    # --- repeated electrical details ------------------------------------------
    def legs(s, pts, y=-5.5, top=1.0, r=0.3, mat="solder"):
        for x, z in pts: s.box((x, (y + top) / 2, z), (r * 2, top - y, r * 2), mat)
        return s

    def chip(s, c, w, d, h, n=0, mat="silicon"):
        x, y, z = c; s.box((x, y + h / 2 + 0.2, z), (w, h, d), mat, 0.15); s.cyl((x - w / 2 + 1.0, y + h + 0.21, z + d / 2 - 1.0), 0.35, 0.04, "plastic_dark", seg=10)
        for k in range(n):
            px = x + (k - (n - 1) / 2) * (w - 1.4) / max(n - 1, 1)
            for sg in (-1, 1): s.box((px, y + h * 0.3, z + sg * (d / 2 + 0.55)), (0.42, 0.18, 1.1), "solder"); s.box((px, y + 0.15, z + sg * (d / 2 + 1.0)), (0.42, 0.3, 0.7), "solder")
        return s

    def smd(s, x, y, z, kind="r", rot=0):
        w, d = (1.6, 0.8) if not rot else (0.8, 1.6); s.box((x, y + 0.3, z), (w, 0.55, d), {"r": "silicon", "c": "cap_ceramic"}[kind])
        for sg in (-1, 1): s.box((x + (sg * 0.8 if not rot else 0), y + 0.3, z + (sg * 0.8 if rot else 0)), (0.35 if not rot else 0.82, 0.6, 0.82 if not rot else 0.35), "solder")
        return s

    def header(s, pts, y, h=8.5, female=False):
        """Pin header strip on given (x, z) positions."""
        xs, zs = [p[0] for p in pts], [p[1] for p in pts]; w, d = max(xs) - min(xs) + 2.5, max(zs) - min(zs) + 2.5; cx, cz = (max(xs) + min(xs)) / 2, (max(zs) + min(zs)) / 2
        if female:
            s.box((cx, y + h / 2, cz), (w, h, d), "plastic_black", 0.15)
            for x, z in pts: s.box((x, y + h + 0.02, z), (1.0, 0.06, 1.0), "steel_dark"); s.box((x, y + h + 0.05, z), (0.6, 0.05, 0.6), "ferrite")
        else:
            s.box((cx, y + 1.25, cz), (w, 2.5, d), "plastic_black", 0.2)
            for x, z in pts: s.box((x, y + h / 2, z), (0.64, h, 0.64), "gold", 0.1)
        return s

    def screw(s, x, y, z, r=3.0, slot=True):
        s.cyl((x, y, z), r, 1.6, "chrome", seg=16, bevel=0.3)
        if slot: s.box((x, y + 0.82, z), (r * 1.7, 0.12, r * 0.28), "steel_dark"); s.box((x, y + 0.82, z), (r * 0.28, 0.12, r * 1.7), "steel_dark")
        return s

    def post(s, x, y, z, col, r=6.5):
        """4 mm binding post / safety socket pointing towards +z."""
        s.cyl((x, y, z + 1.5), r, 3, col, "z", 24, bevel=0.5); s.lathe((x, y, z + 3), [(r * 0.86, 0), (r * 0.86, 9), (r * 0.7, 10), (r * 0.35, 10), (r * 0.35, 4)], col, "z", 20); s.cyl((x, y, z + 7), r * 0.3, 9, "brass", "z", 12); return s

    def knob(s, name, c, r, h, axis="z", mat="plastic_black", cap="plastic_grey"):
        s.node("dyn_knob_" + name, c); s.lathe(c, [(r, 0), (r, h * 0.55), (r * 0.9, h * 0.6), (r * 0.84, h), (r * 0.76, h + 0.4)], mat, axis, 24)
        for k in range(12):
            a = 2 * math.pi * k / 12; u, v = r * math.cos(a), r * math.sin(a)
            s.cyl({"z": (c[0] + u, c[1] + v, c[2] + h * 0.28), "y": (c[0] + u, c[1] + h * 0.28, c[2] + v)}[axis], r * 0.07, h * 0.5, mat, axis, 6)
        s.cyl({"z": (c[0], c[1], c[2] + h + 0.45), "y": (c[0], c[1] + h + 0.45, c[2])}[axis], r * 0.72, 0.5, cap, axis, 24)
        s.box({"z": (c[0], c[1] + r * 0.45, c[2] + h + 0.75), "y": (c[0], c[1] + h + 0.75, c[2] - r * 0.45)}[axis], {"z": (r * 0.14, r * 0.62, 0.3), "y": (r * 0.14, 0.3, r * 0.62)}[axis], "plastic_white"); s.node("body"); return s

    def col(s, c, size): s.cols.append((c, size)); return s

    # --- output ---------------------------------------------------------------
    def build(s, coll):
        root = bpy.data.objects.new(s.name, None); coll.objects.link(root); objs = [root]; tris = 0
        for nm, n in s.nodes.items():
            bm = n["bm"]
            if not bm.faces: bm.free(); continue
            uv, done = n["uv"], n["done"]
            for f in bm.faces:                       # box projection in metres
                if f[done]: continue
                a = max(range(3), key=lambda i: abs(f.normal[i]))
                for l in f.loops: p = l.vert.co + n["o"]; l[uv].uv = {0: (p.y, p.z), 1: (p.x, p.z), 2: (p.x, p.y)}[a]
            me = bpy.data.meshes.new(f"{s.name}_{nm}"); bm.to_mesh(me); tris += sum(len(f.verts) - 2 for f in bm.faces); bm.free()
            for m in n["mats"]: me.materials.append(material(m))
            me.set_sharp_from_angle(angle=math.radians(38)); ob = bpy.data.objects.new(nm if nm != "body" else s.name + "_body", me); ob.location = n["o"]; ob.parent = root; coll.objects.link(ob); objs.append(ob)
        for k, (c, sz) in enumerate(s.cols):
            bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Diagonal((sz[0] * M, sz[2] * M, sz[1] * M, 1))); me = bpy.data.meshes.new(f"{s.name}_col{k}"); bm.to_mesh(me); bm.free()
            ob = bpy.data.objects.new(f"box{k}-convcolonly", me); ob.location = bl(c); ob.parent = root; ob.display_type = "WIRE"; coll.objects.link(ob); objs.append(ob)
        return objs, tris


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.context.scene.unit_settings.system = "METRIC"


def finish(assets, blend, spacing=0.25):
    """Builds all assets, exports one glb each and saves the .blend source."""
    total = 0; placed = []; os.makedirs(os.path.join(ROOT, "assets/models", assets[0].group), exist_ok=True)
    for a in assets:
        coll = bpy.data.collections.new(a.name); bpy.context.scene.collection.children.link(coll); objs, tris = a.build(coll); total += tris; placed.append((objs[0], tris))
        for o in bpy.context.selected_objects: o.select_set(False)
        names = {}
        for o in objs: o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        for o in objs[1:]:                           # plain node names inside the glb even if Blender appended .001
            if "." in o.name:
                want = o.name.rsplit(".", 1)[0]; other = bpy.data.objects.get(want)
                if other: other.name = "_tmp_" + want; names[other] = want
                o.name = want
        bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "assets/models", a.group, a.name + ".glb"), export_format="GLB", use_selection=True, export_apply=False, export_image_format="NONE", export_animations=False, export_yup=True)
    for r, _ in placed:
        for o in r.children: o.name = f"{r.name}/{o.name.replace('_tmp_', '').rsplit('.', 1)[0]}"
    side = math.ceil(math.sqrt(len(placed)))         # lay the source out as a grid
    for k, (r, _) in enumerate(placed): r.location = ((k % side) * spacing, (k // side) * spacing, 0)
    os.makedirs(os.path.join(HERE, "src"), exist_ok=True); bpy.data.libraries.write(os.path.join(HERE, "src", blend), {bpy.context.scene}, path_remap="RELATIVE", compress=True)   # without UI data, which contains private folder names
    print(f"ASSETS {blend}: {len(assets)} assets, {total} triangles; largest " + ", ".join(f"{o.name} {t}" for o, t in sorted(placed, key=lambda q: -q[1])[:4]))
