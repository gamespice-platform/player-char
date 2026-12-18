"""Builds addons/gs_player_char/people/view_glove.glb, the first-person hands' glove (a right hand; GSViewHand mirrors it).

    godot --headless --path . --script tools/view_glove_rest.gd -- /tmp/view_glove_rest.json
    blender -b --factory-startup --python tools/build_view_glove.py -- /tmp/view_glove_rest.json addons/gs_player_char/people/view_glove.glb

Modelled here, so it is free to use (CC0, like GSViewHand). The first step dumps GSViewHand's rest skeleton, so the glove is
built on the bones that pose it and the hand's numbers stay in gs_view_hand.gd. What this does, and why:

- Each finger is one tube from inside the palm to its tip through its joints, not a capsule per segment: GSViewHand weights the
  tube across each joint, so a closed finger bends round instead of stacking faceted blocks (FC judge, B5a round 5).
- Under each segment a pad, over each joint a knuckle, the tips rounded and a little flattened: a gloved finger in leather,
  not a sausage. The fingers keep GSViewHand.FINGER_GAP between them, so a closed hand still shows four fingers and a thumb
  (the procedural hand read as a mitten on the revolver and the shotgun).
- The palm is lofted from GSViewHand.PALM with its heel, its pads under the fingers and the thumb's mound; the back carries a
  moulded knuckle guard; the cuff is a flared band with a strap and a tab standing proud of it.
- Everything is unioned by a voxel remesh at 0.8 mm (well under the 4 mm finger gap), smoothed, and decimated to about 7000
  triangles. Exported with Z kept as Z (export_yup off), so the vertices are the hand frame Godot draws in: wrist origin,
  +Y to the fingers, +Z out of the palm, +X to the thumb. No bones, UVs or material: GSViewHand skins it on its own skeleton
  and writes the glove shader's marks (gs_view_hand.gd, _glove_mesh).
"""
import bpy, bmesh, json, math, sys
from mathutils import Vector, Matrix

src, out = sys.argv[sys.argv.index("--") + 1:][:2]
rest = json.load(open(src))
bones = rest["bones"]

AROUND = 28
VOXEL = 0.0008
TARGET_TRIS = 7000

bpy.ops.wm.read_factory_settings(use_empty=True)
parts = []


def frame(b):
    """A bone's global rest as a Matrix (columns x, y, z, origin)."""
    m = Matrix.Identity(4)
    for c, key in enumerate(("x", "y", "z")):
        for r in range(3):
            m[r][c] = b[key][r]
    for r in range(3):
        m[r][3] = b["origin"][r]
    return m


def new_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    parts.append(ob)
    return ob


def tube(name, rings, around=AROUND):
    """A closed tube through `rings`: (centre, x axis, z axis, half width, half depth, exponent) each; ends capped by a pole."""
    bm = bmesh.new()
    loops = []
    for centre, ax, az, hx, hz, e in rings:
        loop = []
        for a in range(around):
            t = math.tau * a / around
            c, s = math.cos(t), math.sin(t)
            x = math.copysign(abs(c) ** e, c) * hx
            z = math.copysign(abs(s) ** e, s) * hz
            loop.append(bm.verts.new(centre + ax * x + az * z))
        loops.append(loop)
    for k in range(len(loops) - 1):
        for a in range(around):
            b = (a + 1) % around
            bm.faces.new((loops[k][a], loops[k][b], loops[k + 1][b], loops[k + 1][a]))
    for loop, centre in ((loops[0], rings[0][0]), (loops[-1], rings[-1][0])):
        pole = bm.verts.new(centre)
        for a in range(around):
            bm.faces.new((loop[a], loop[(a + 1) % around], pole))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_object(name, bm)


def ellipsoid(name, centre, half, m=Matrix.Identity(3)):
    """An ellipsoid of half sizes `half` (local x, y, z) round `centre`, turned by the 3x3 `m`."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=14, radius=1.0)
    for v in bm.verts:
        v.co = centre + m @ Vector((v.co.x * half[0], v.co.y * half[1], v.co.z * half[2]))
    return new_object(name, bm)


def smooth_step(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# The fingers: one tube per finger along its three bones, then pads, knuckles and the tip.
for f in range(5):
    chain = [b for b in bones if b.get("finger") == f]
    thumb = f == 0
    frames = [frame(b) for b in chain]
    rings = []
    # Start inside the palm so the finger grows out of it, not off its surface.
    base = frames[0]
    ax0, ay0, az0 = (base.to_3x3() @ Vector(v) for v in ((1, 0, 0), (0, 1, 0), (0, 0, 1)))
    o0 = base.to_translation()
    start = -0.018 if not thumb else -0.012
    total = sum(b["length"] for b in chain)
    steps = 26
    for k in range(steps + 1):
        s = start + (total - start) * k / steps
        # Which segment s falls in, and where along it.
        along, j = 0.0, 0
        while j < 2 and s > along + chain[j]["length"]:
            along += chain[j]["length"]
            j += 1
        b = chain[j]
        t = (s - along) / b["length"]
        m = frames[j]
        o = m.to_translation() + (m.to_3x3() @ Vector((0, 1, 0))) * (s - along)
        ax = m.to_3x3() @ Vector((1, 0, 0))
        az = m.to_3x3() @ Vector((0, 0, 1))
        r = b["r0"] + (b["r1"] - b["r0"]) * max(0.0, min(1.0, t))
        if s < 0.0:
            # Narrowing into the palm, so its buried end cannot stand out of the palm's edge as a flange.
            r = chain[0]["r0"] * (1.0 - 0.4 * (s / start))
        # A crease at each joint past the first (the skin folds there) and a little swell between.
        swell = 1.0 + 0.05 * math.sin(math.pi * max(0.0, min(1.0, t))) if s >= 0.0 else 1.0
        # Leather fingers are a little wider than deep; the thumb rounder.
        hx = r * (0.97 if not thumb else 1.0) * swell
        hz = r * (0.9 if not thumb else 0.95) * swell
        rings.append((o, ax, az, hx, hz, 0.92))
    # The tip: rings closing over a flattened dome, a little toward the back like a real fingertip under leather.
    last = chain[2]
    m = frames[2]
    tip_r = last["r1"]
    ay = m.to_3x3() @ Vector((0, 1, 0))
    ax = m.to_3x3() @ Vector((1, 0, 0))
    az = m.to_3x3() @ Vector((0, 0, 1))
    end = m.to_translation() + ay * last["length"]
    for k in range(1, 7):
        a = k / 7 * math.pi * 0.5
        rings.append((end + ay * math.sin(a) * tip_r * 0.95 - az * (1 - math.cos(a)) * tip_r * 0.12,
                      ax, az, tip_r * 0.97 * max(math.cos(a), 0.18), tip_r * 0.88 * max(math.cos(a), 0.18), 0.92))
    tube("finger%d" % f, rings)
    for j, b in enumerate(chain):
        m = frames[j]
        rot = m.to_3x3()
        L, r0, r1 = b["length"], b["r0"], b["r1"]
        rm = (r0 + r1) * 0.5
        # The pad under the segment, on the palm side: the fleshy part a glove's leather wraps.
        ellipsoid("pad%d%d" % (f, j), m.to_translation() + rot @ Vector((0, L * 0.5, rm * 0.32)),
                  (rm * 0.86, L * 0.42, rm * 0.62), rot)
        if j > 0:
            # The knuckle over the joint below this segment: on the back, its width the finger's.
            ellipsoid("knuckle%d%d" % (f, j), m.to_translation() + rot @ Vector((0, 0.0, -r0 * 0.42)),
                      (r0 * 0.78, r0 * 0.62, r0 * 0.6), rot)

# The palm: lofted through GSViewHand.PALM from the strap up, flat on both faces and round at the edges.
palm_rings = []
for y, hw, ht in rest["palm"]:
    if y < rest["cuff_y"] + 0.003:
        continue
    # Narrower toward the knuckles, so the palm's edge stays inside the outer fingers rather than standing out as a flange.
    narrow = 1.0 - 0.12 * smooth_step(0.05, 0.097, y)
    palm_rings.append((Vector((0, y, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), hw * 0.97 * narrow, ht * 0.95, 0.75))
# Closed over the knuckles by a low dome, not a flat lid with a rim.
top_y, top_w, top_t = palm_rings[-1][0].y, palm_rings[-1][3], palm_rings[-1][4]
for k in range(1, 5):
    a = k / 5 * math.pi * 0.5
    palm_rings.append((Vector((0, top_y + math.sin(a) * 0.008, -0.001 * k)), Vector((1, 0, 0)), Vector((0, 0, 1)),
                       top_w * max(math.cos(a), 0.3), top_t * max(math.cos(a), 0.3), 0.75))
tube("palm", palm_rings, around=36)
# The heel of the hand (pinky side) and the pads under the fingers, on the palm face.
ellipsoid("heel", Vector((-0.022, 0.012, 0.008)), (0.018, 0.032, 0.012))
ellipsoid("palm_pads", Vector((0.0, 0.08, 0.004)), (0.038, 0.011, 0.011))
# The thumb's mound, from the base of the thumb into the palm.
th = frame([b for b in bones if b.get("finger") == 0][0])
ellipsoid("thenar", th.to_translation() * 0.55 + Vector((0.006, 0.006, 0.007)), (0.019, 0.03, 0.015),
          Matrix.Rotation(math.radians(-25), 3, "Z"))
# The knuckle guard on the back: the four knuckle heads and a moulded bar over them.
for k, kn in enumerate(rest["knuckles"]):
    c = Vector(kn["centre"])
    h = kn["half"]
    ellipsoid("guard%d" % k, c + Vector((0, 0, -0.002)), (h[0] * 1.05, h[1] * 1.15, h[2] * 1.15))
xs = [kn["centre"][0] for kn in rest["knuckles"]]
gy = sum(kn["centre"][1] for kn in rest["knuckles"]) / 4 - 0.004
ellipsoid("guard_bar", Vector(((max(xs) + min(xs)) / 2, gy, -0.017)), ((max(xs) - min(xs)) / 2 + 0.008, 0.01, 0.006))

# The cuff: the glove's own band, flared over the sleeve, a strap proud of it and the strap's tab on the back.
cuff = []
for y, hw, ht in rest["palm"]:
    if y >= rest["cuff_y"] + 0.003:
        break
    cuff.append((Vector((0, y, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), hw, ht, 0.85))
cuff.append((Vector((0, rest["cuff_y"] + 0.006, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), 0.029, 0.022, 0.8))
tube("cuff", cuff, around=36)
strap_y = rest["cuff_y"] - 0.004
tube("strap", [(Vector((0, strap_y - 0.004, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), 0.0305, 0.0255, 0.8),
               (Vector((0, strap_y + 0.004, 0)), Vector((1, 0, 0)), Vector((0, 0, 1)), 0.0305, 0.0255, 0.8)], around=36)
ellipsoid("tab", Vector((0.012, strap_y, -0.025)), (0.014, 0.0055, 0.003))

# One surface: union by a voxel remesh, smoothed, decimated.
bpy.ops.object.select_all(action="DESELECT")
for ob in parts:
    ob.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
glove = bpy.context.view_layer.objects.active
glove.name = "view_glove"
glove.data.remesh_voxel_size = VOXEL
glove.data.remesh_voxel_adaptivity = 0.0
bpy.ops.object.voxel_remesh()
smooth = glove.modifiers.new("smooth", "CORRECTIVE_SMOOTH")
smooth.factor = 0.5
smooth.iterations = 6
smooth.use_only_smooth = True
smooth.rest_source = "ORCO"
bpy.ops.object.modifier_apply(modifier="smooth")
tris = sum(len(p.vertices) - 2 for p in glove.data.polygons)
dec = glove.modifiers.new("decimate", "DECIMATE")
dec.ratio = min(1.0, TARGET_TRIS / max(tris, 1))
dec.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier="decimate")
bpy.ops.object.shade_smooth()
tris = sum(len(p.vertices) - 2 for p in glove.data.polygons)
lo = [min(v.co[i] for v in glove.data.vertices) for i in range(3)]
hi = [max(v.co[i] for v in glove.data.vertices) for i in range(3)]
print("view_glove: %d triangles, bounds %s to %s" % (tris, [round(x, 4) for x in lo], [round(x, 4) for x in hi]))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=False,
                          export_texcoords=False, export_materials="NONE", export_normals=True, export_apply=True)
