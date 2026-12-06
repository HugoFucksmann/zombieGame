import sys
import bpy
import bmesh
from mathutils import Vector


def make_palette_image():
    # 4x2 palette texture (8 crisp swatches, nearest-neighbor safe with UV center sampling)
    img = bpy.data.images.new("human_base_palette", width=8, height=2, alpha=False)
    # Row 0 (y=0, v=0.25): Skin, SkinShadow, Eyes, Shorts
    # Row 1 (y=1, v=0.75): HairDark, ShirtMuted, BootDark, Accent
    swatches = [
        (0.76, 0.57, 0.45, 1.0),  # 0: Human Skin (u=0.0625, v=0.25)
        (0.56, 0.39, 0.30, 1.0),  # 1: Brow / Subtle Shadow (u=0.1875, v=0.25)
        (0.09, 0.08, 0.09, 1.0),  # 2: Eyes (u=0.3125, v=0.25)
        (0.13, 0.14, 0.17, 1.0),  # 3: Tactical Shorts / Pants (u=0.4375, v=0.25)
        (0.16, 0.12, 0.10, 1.0),  # 4: Hair Dark (u=0.5625, v=0.25)
        (0.24, 0.28, 0.33, 1.0),  # 5: Shirt Muted (u=0.6875, v=0.25)
        (0.10, 0.09, 0.09, 1.0),  # 6: Boots (u=0.8125, v=0.25)
        (0.68, 0.20, 0.18, 1.0),  # 7: Accent (u=0.9375, v=0.25)
        # Row 1 duplicate for safe v sampling
        (0.76, 0.57, 0.45, 1.0),
        (0.56, 0.39, 0.30, 1.0),
        (0.09, 0.08, 0.09, 1.0),
        (0.13, 0.14, 0.17, 1.0),
        (0.16, 0.12, 0.10, 1.0),
        (0.24, 0.28, 0.33, 1.0),
        (0.10, 0.09, 0.09, 1.0),
        (0.68, 0.20, 0.18, 1.0),
    ]
    flat = []
    for c in swatches:
        flat.extend(c)
    img.pixels = flat
    img.pack()
    return img


def swatch_uv(idx):
    return ((idx + 0.5) / 8.0, 0.25)


def build_human_base(rigged_zombie_glb, out_glb):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=rigged_zombie_glb)

    arm_obj = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    mesh_obj = next((o for o in bpy.data.objects if o.type == "MESH"), None)
    if arm_obj is None or mesh_obj is None:
        raise RuntimeError("Missing armature or mesh in rigged_zombie_glb")

    mesh_obj.name = "HumanBase"
    mesh = mesh_obj.data

    # Read original palette image to classify polygons
    orig_mat = mesh.materials[0]
    orig_img = None
    for node in orig_mat.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.image:
            orig_img = node.image
            break
    if orig_img is None:
        raise RuntimeError("Original palette image not found")

    w, h = orig_img.size[0], orig_img.size[1]
    px = list(orig_img.pixels)
    uv_layer = mesh.uv_layers.active.data

    def sample_orig_rgb(u, v):
        x = max(0, min(w - 1, int((u % 1.0) * w)))
        y = max(0, min(h - 1, int((v % 1.0) * h)))
        idx = (y * w + x) * 4
        return (px[idx], px[idx + 1], px[idx + 2])

    wound_vert_indices = set()
    poly_swatch = []

    for poly in mesh.polygons:
        us = [uv_layer[li].uv.x for li in poly.loop_indices]
        vs = [uv_layer[li].uv.y for li in poly.loop_indices]
        cu = sum(us) / len(us)
        cv = sum(vs) / len(vs)
        r, g, b = sample_orig_rgb(cu, cv)
        cz = poly.center.z

        # Classify original zombie palette colors:
        # 1) Red blood wounds: r > g + 0.10
        if r > g + 0.10:
            poly_swatch.append(0)  # Clean skin
            for vi in poly.vertices:
                wound_vert_indices.add(vi)
        # 2) Pale zombie eyes: bright neutral grey (r > 0.53 and abs(r-b) < 0.05)
        elif r > 0.53 and abs(r - b) < 0.05 and cz > 1.50:
            poly_swatch.append(2)  # Clean dark human eyes
        # 3) Dark shorts: very dark cool grey (r < 0.18 and b >= r)
        elif r < 0.18 and b >= r and cz < 1.10:
            poly_swatch.append(3)  # Clean tactical shorts
        # 4) Dark brown zombie jaw/wound markings: (r < 0.30 and r > b + 0.05)
        elif r < 0.30 and r > b + 0.05:
            if cz > 1.60:
                poly_swatch.append(1)  # Subtle brow/eye socket shadow
            else:
                poly_swatch.append(0)  # Clean skin (remove zombie jaw/body wounds)
                if cz < 1.48:
                    for vi in poly.vertices:
                        wound_vert_indices.add(vi)
        else:
            poly_swatch.append(0)  # Clean human skin

    # Smooth out concave wound cavities on chest/ribs/arms using bmesh
    if wound_vert_indices:
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.verts.ensure_lookup_table()
        for _ in range(3):
            updates = {}
            for vi in wound_vert_indices:
                v = bm.verts[vi]
                if not v.link_edges:
                    continue
                avg = Vector((0.0, 0.0, 0.0))
                for e in v.link_edges:
                    avg += e.other_vert(v).co
                avg /= len(v.link_edges)
                updates[vi] = v.co.lerp(avg, 0.55)
            for vi, new_co in updates.items():
                bm.verts[vi].co = new_co
        bm.to_mesh(mesh)
        bm.free()

    # Create clean human palette material
    human_img = make_palette_image()
    mat = bpy.data.materials.new(name="HumanBasePalette")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.86
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = human_img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])

    mesh.materials.clear()
    mesh.materials.append(mat)

    uv_layer = mesh.uv_layers.active.data
    for poly_idx, poly in enumerate(mesh.polygons):
        poly.use_smooth = False
        u, v = swatch_uv(poly_swatch[poly_idx])
        for li in poly.loop_indices:
            uv_layer[li].uv = (u, v)

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=False,
        export_apply=False,
    )
    print(f"Exported clean human base to: {out_glb} (smoothed {len(wound_vert_indices)} wound verts)")


if __name__ == "__main__":
    argv = sys.argv
    if "--" not in argv:
        raise SystemExit("Usage: blender --background --python make_human_base_from_lowpoly.py -- <rigged_zombie.glb> <out_human.glb>")
    args = argv[argv.index("--") + 1 :]
    build_human_base(args[0], args[1])
