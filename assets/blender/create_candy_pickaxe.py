"""
Procedural generator for a candy, low-poly Roblox pickaxe (Pet Simulator 99 style).
Run inside Blender's Scripting tab or headlessly via:
    /Applications/Blender.app/Contents/MacOS/blender --background --python assets/blender/create_candy_pickaxe.py
"""

import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector


# ---------------------------------------------------------------------------
# Output paths (relative to repo root when run from workspace, or script dir)
# ---------------------------------------------------------------------------
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ASSETS_DIR = os.path.dirname(SCRIPT_DIR)
MODELS_DIR = os.path.join(ASSETS_DIR, "models")
os.makedirs(MODELS_DIR, exist_ok=True)

GLB_OUTPUT_PATH = os.path.join(MODELS_DIR, "candy_pickaxe.glb")
BLEND_OUTPUT_PATH = os.path.join(SCRIPT_DIR, "candy_pickaxe.blend")


# ---------------------------------------------------------------------------
# Scene cleanup
# ---------------------------------------------------------------------------
def clear_scene():
    """Remove default Cube, Camera, Light and all remaining objects/orphan data."""
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

    for block_collection in (
        bpy.data.meshes,
        bpy.data.materials,
        bpy.data.cameras,
        bpy.data.lights,
    ):
        for block in list(block_collection):
            if block.users == 0:
                block_collection.remove(block)


# ---------------------------------------------------------------------------
# Materials (Principled BSDF - Blender 4.x compatible)
# ---------------------------------------------------------------------------
def create_principled_material(
    name: str,
    base_color: tuple[float, float, float, float],
    metallic: float = 0.0,
    roughness: float = 0.25,
    coat_weight: float = 0.35,
    coat_roughness: float = 0.08,
    emission_color: tuple[float, float, float, float] | None = None,
    emission_strength: float = 0.0,
):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nodes.new(type="ShaderNodeBsdfPrincipled")

    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness

    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat_weight
    if "Coat Roughness" in bsdf.inputs:
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness

    if emission_color is not None and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission_color
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength

    # Also set viewport display color so it looks vibrant in Solid mode
    mat.diffuse_color = base_color
    return mat


def build_materials():
    return {
        "handle_wood": create_principled_material(
            name="Mat_CandyHandle",
            base_color=(0.56, 0.22, 0.09, 1.0),  # Warm candy caramel wood
            metallic=0.0,
            roughness=0.35,
            coat_weight=0.30,
        ),
        "grip_band": create_principled_material(
            name="Mat_BerryGrip",
            base_color=(0.35, 0.08, 0.48, 1.0),  # Deep candy plum grip
            metallic=0.05,
            roughness=0.40,
            coat_weight=0.25,
        ),
        "purple_head": create_principled_material(
            name="Mat_ShinyPurple",
            base_color=(0.42, 0.07, 0.85, 1.0),  # Vivid glossy royal purple
            metallic=0.45,
            roughness=0.18,
            coat_weight=0.80,
            coat_roughness=0.05,
        ),
        "gold_trim": create_principled_material(
            name="Mat_ShinyGold",
            base_color=(1.0, 0.72, 0.08, 1.0),  # Bright cartoon gold
            metallic=0.88,
            roughness=0.18,
            coat_weight=0.60,
            coat_roughness=0.05,
        ),
        "crystal": create_principled_material(
            name="Mat_GlowCrystal",
            base_color=(0.12, 0.92, 1.0, 1.0),  # Electric aqua/diamond crystal
            metallic=0.10,
            roughness=0.06,
            coat_weight=1.0,
            coat_roughness=0.02,
            emission_color=(0.15, 0.88, 1.0, 1.0),
            emission_strength=1.2,
        ),
    }


# ---------------------------------------------------------------------------
# Mesh helpers
# ---------------------------------------------------------------------------
def set_shading(obj, smooth: bool = True):
    mesh = obj.data
    for poly in mesh.polygons:
        poly.use_smooth = smooth


def assign_material(obj, mat):
    if len(obj.data.materials) == 0:
        obj.data.materials.append(mat)
    else:
        obj.data.materials[0] = mat


def add_bevel_and_apply(obj, width: float = 0.04, segments: int = 2):
    mod = obj.modifiers.new(name="Bevel", type="BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(30)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)


def create_mesh_object(name: str, bm: bmesh.types.BMesh, mat, smooth: bool = True):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    assign_material(obj, mat)
    set_shading(obj, smooth=smooth)
    return obj


# ---------------------------------------------------------------------------
# Pickaxe Parts
# ---------------------------------------------------------------------------
def create_handle(materials):
    """Chunky rounded capsule-like handle with subtle taper + pommel + grip rings."""
    objects = []

    # 1. Main rounded shaft (lathed profile along Z from -1.85 to +1.05)
    bm = bmesh.new()
    segs = 14
    profile = [
        (-1.88, 0.001),
        (-1.84, 0.14),
        (-1.72, 0.21),
        (-1.45, 0.19),
        (-0.80, 0.165),
        (0.20, 0.155),
        (0.95, 0.175),
        (1.08, 0.16),
    ]
    rings = []
    for z, r in profile:
        ring = []
        for i in range(segs):
            ang = 2.0 * math.pi * i / segs
            v = bm.verts.new((r * math.cos(ang), r * math.sin(ang), z))
            ring.append(v)
        rings.append(ring)

    for idx in range(len(rings) - 1):
        r1, r2 = rings[idx], rings[idx + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new((r1[i], r1[ni], r2[ni], r2[i]))

    bm.faces.new(rings[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    handle_obj = create_mesh_object("Pickaxe_Handle", bm, materials["handle_wood"], smooth=True)
    objects.append(handle_obj)

    # 2. Gold pommel cap at bottom of handle
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=14,
        ring_count=10,
        radius=0.23,
        location=(0.0, 0.0, -1.78),
    )
    pommel = bpy.context.active_object
    pommel.name = "Pickaxe_Pommel"
    pommel.scale = (1.0, 1.0, 0.82)
    bpy.ops.object.transform_apply(scale=True)
    assign_material(pommel, materials["gold_trim"])
    set_shading(pommel, smooth=True)
    objects.append(pommel)

    # 3. Candy grip wrap bands along lower handle
    for idx, z_pos in enumerate((-1.32, -1.04, -0.76)):
        bpy.ops.mesh.primitive_torus_add(
            major_segments=16,
            minor_segments=8,
            major_radius=0.175,
            minor_radius=0.045,
            location=(0.0, 0.0, z_pos),
        )
        band = bpy.context.active_object
        band.name = f"Pickaxe_GripBand_{idx + 1}"
        band.scale = (1.0, 1.0, 1.35)
        bpy.ops.object.transform_apply(scale=True)
        assign_material(band, materials["grip_band"])
        set_shading(band, smooth=True)
        objects.append(band)

    # 4. Chunky gold collar below the head
    bpy.ops.mesh.primitive_torus_add(
        major_segments=16,
        minor_segments=10,
        major_radius=0.22,
        minor_radius=0.085,
        location=(0.0, 0.0, 0.88),
    )
    collar = bpy.context.active_object
    collar.name = "Pickaxe_GoldCollar"
    collar.scale = (1.05, 1.05, 1.15)
    bpy.ops.object.transform_apply(scale=True)
    assign_material(collar, materials["gold_trim"])
    set_shading(collar, smooth=True)
    objects.append(collar)

    return objects


def create_head_hub(materials):
    """Chunky rounded purple-and-gold central hub + top gold crown finial."""
    objects = []
    hub_z = 1.28

    # 1. Main purple hub block (chunky beveled cube)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, hub_z))
    hub = bpy.context.active_object
    hub.name = "Pickaxe_HeadHub_Purple"
    hub.scale = (0.76, 0.56, 0.68)
    bpy.ops.object.transform_apply(scale=True)
    add_bevel_and_apply(hub, width=0.11, segments=2)
    assign_material(hub, materials["purple_head"])
    set_shading(hub, smooth=True)
    objects.append(hub)

    # 2. Gold side collar bands where the blades emerge (+X and -X)
    for side_name, sign in (("Right", 1.0), ("Left", -1.0)):
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=12,
            radius=0.28,
            depth=0.16,
            location=(sign * 0.42, 0.0, hub_z),
            rotation=(0.0, math.radians(90.0), 0.0),
        )
        band = bpy.context.active_object
        band.name = f"Pickaxe_BladeCollar_{side_name}"
        band.scale = (1.0, 0.92, 1.12)
        bpy.ops.object.transform_apply(scale=True)
        add_bevel_and_apply(band, width=0.035, segments=2)
        assign_material(band, materials["gold_trim"])
        set_shading(band, smooth=True)
        objects.append(band)

    # 3. Gold top cap / finial on top of the head
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=12,
        radius=0.22,
        depth=0.16,
        location=(0.0, 0.0, hub_z + 0.40),
    )
    cap = bpy.context.active_object
    cap.name = "Pickaxe_TopCap_Gold"
    add_bevel_and_apply(cap, width=0.045, segments=2)
    assign_material(cap, materials["gold_trim"])
    set_shading(cap, smooth=True)
    objects.append(cap)

    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=12,
        ring_count=8,
        radius=0.15,
        location=(0.0, 0.0, hub_z + 0.52),
    )
    orb = bpy.context.active_object
    orb.name = "Pickaxe_TopOrb_Gold"
    orb.scale = (1.0, 1.0, 0.85)
    bpy.ops.object.transform_apply(scale=True)
    assign_material(orb, materials["gold_trim"])
    set_shading(orb, smooth=True)
    objects.append(orb)

    return objects


def build_curved_blade_mesh(name: str, sign: float, mat):
    """
    Build a chunky, curved, candy low-poly pickaxe blade extending along sign * X.
    Uses a lofted 8-sided chamfered diamond cross-section that curves downward
    and tapers to a playful rounded tip.
    """
    bm = bmesh.new()
    hub_z = 1.28

    # Cross-section stations: (x_dist, z_offset, half_y, half_z, tilt_deg)
    stations = [
        (0.42, 0.00, 0.21, 0.26, 0.0),
        (0.75, -0.04, 0.22, 0.27, -8.0),
        (1.12, -0.14, 0.18, 0.23, -18.0),
        (1.45, -0.32, 0.13, 0.16, -28.0),
        (1.70, -0.52, 0.07, 0.09, -36.0),
        (1.82, -0.64, 0.025, 0.03, -40.0),
    ]

    # Chamfered diamond profile (8 vertices in local YZ plane)
    unit_profile = [
        (0.0, 1.0),
        (0.68, 0.58),
        (1.0, 0.0),
        (0.68, -0.58),
        (0.0, -1.0),
        (-0.68, -0.58),
        (-1.0, 0.0),
        (-0.68, 0.58),
    ]

    rings = []
    for x_d, z_off, hy, hz, tilt_deg in stations:
        tilt = math.radians(tilt_deg) * sign
        cos_t = math.cos(tilt)
        sin_t = math.sin(tilt)

        ring = []
        for py, pz in unit_profile:
            ly = py * hy
            lz = pz * hz
            # Rotate cross-section slightly along blade curve (around Y axis)
            wx = sign * x_d + lz * sin_t
            wy = ly
            wz = hub_z + z_off + lz * cos_t
            ring.append(bm.verts.new((wx, wy, wz)))
        rings.append(ring)

    n = len(unit_profile)
    for idx in range(len(rings) - 1):
        r1, r2 = rings[idx], rings[idx + 1]
        for i in range(n):
            ni = (i + 1) % n
            if sign > 0:
                bm.faces.new((r1[i], r1[ni], r2[ni], r2[i]))
            else:
                bm.faces.new((r1[ni], r1[i], r2[i], r2[ni]))

    # Cap root and tip
    if sign > 0:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    else:
        bm.faces.new(rings[0])
        bm.faces.new(list(reversed(rings[-1])))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return create_mesh_object(name, bm, mat, smooth=True)


def build_gold_blade_spine(name: str, sign: float, mat):
    """Shiny gold dorsal trim ridge running along the top of each purple blade."""
    bm = bmesh.new()
    hub_z = 1.28

    stations = [
        (0.46, 0.25, 0.09, 0.06),
        (0.78, 0.22, 0.10, 0.065),
        (1.12, 0.09, 0.08, 0.055),
        (1.42, -0.15, 0.055, 0.04),
        (1.64, -0.39, 0.025, 0.02),
    ]

    unit_profile = [
        (0.0, 1.0),
        (1.0, 0.2),
        (0.7, -0.8),
        (-0.7, -0.8),
        (-1.0, 0.2),
    ]

    rings = []
    for x_d, z_off, hy, hz in stations:
        ring = []
        for py, pz in unit_profile:
            ring.append(bm.verts.new((sign * x_d, py * hy, hub_z + z_off + pz * hz)))
        rings.append(ring)

    n = len(unit_profile)
    for idx in range(len(rings) - 1):
        r1, r2 = rings[idx], rings[idx + 1]
        for i in range(n):
            ni = (i + 1) % n
            if sign > 0:
                bm.faces.new((r1[i], r1[ni], r2[ni], r2[i]))
            else:
                bm.faces.new((r1[ni], r1[i], r2[i], r2[ni]))

    bm.faces.new(list(reversed(rings[0])) if sign > 0 else rings[0])
    bm.faces.new(rings[-1] if sign > 0 else list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return create_mesh_object(name, bm, mat, smooth=True)


def create_blades(materials):
    objects = []
    for side_name, sign in (("Right", 1.0), ("Left", -1.0)):
        blade = build_curved_blade_mesh(
            f"Pickaxe_Blade_{side_name}", sign, materials["purple_head"]
        )
        spine = build_gold_blade_spine(
            f"Pickaxe_BladeGoldTrim_{side_name}", sign, materials["gold_trim"]
        )
        objects.extend([blade, spine])
    return objects


def create_center_crystal(materials):
    """Faceted glowing crystal embedded in the center of the head with gold bezels."""
    objects = []
    hub_z = 1.28

    # 1. Gold bezel frames on front (-Y) and back (+Y) of the head hub
    for side_name, y_sign in (("Front", -1.0), ("Back", 1.0)):
        bpy.ops.mesh.primitive_torus_add(
            major_segments=8,  # Octagonal stylized frame
            minor_segments=8,
            major_radius=0.22,
            minor_radius=0.055,
            location=(0.0, y_sign * 0.28, hub_z),
            rotation=(math.radians(90.0), 0.0, 0.0),
        )
        bezel = bpy.context.active_object
        bezel.name = f"Pickaxe_CrystalBezel_{side_name}"
        bezel.scale = (0.95, 1.0, 1.18)
        bpy.ops.object.transform_apply(scale=True)
        assign_material(bezel, materials["gold_trim"])
        set_shading(bezel, smooth=False)
        objects.append(bezel)

    # 2. Faceted hexagonal gem protruding cleanly through both sides of the hub
    bm = bmesh.new()
    segs = 6
    # Built along Y axis (front/back), slightly taller along Z for diamond silhouette
    rx, rz = 0.19, 0.25
    mid_y = 0.27
    tip_y = 0.43

    ring_front = []
    ring_back = []
    for i in range(segs):
        ang = 2.0 * math.pi * i / segs + math.pi / 6.0
        x = rx * math.cos(ang)
        z = hub_z + rz * math.sin(ang)
        ring_front.append(bm.verts.new((x, -mid_y, z)))
        ring_back.append(bm.verts.new((x, mid_y, z)))

    tip_front = bm.verts.new((0.0, -tip_y, hub_z))
    tip_back = bm.verts.new((0.0, tip_y, hub_z))

    for i in range(segs):
        ni = (i + 1) % segs
        # Side belt
        bm.faces.new((ring_front[i], ring_front[ni], ring_back[ni], ring_back[i]))
        # Front pyramid facets
        bm.faces.new((ring_front[ni], ring_front[i], tip_front))
        # Back pyramid facets
        bm.faces.new((ring_back[i], ring_back[ni], tip_back))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    crystal = create_mesh_object("Pickaxe_CenterCrystal", bm, materials["crystal"], smooth=False)
    objects.append(crystal)

    return objects


# ---------------------------------------------------------------------------
# Centering & Export
# ---------------------------------------------------------------------------
def center_all_objects_at_origin(objects):
    """Center the combined bounding box of all pickaxe objects at (0, 0, 0)."""
    bpy.context.view_layer.update()

    min_co = Vector((float("inf"), float("inf"), float("inf")))
    max_co = Vector((float("-inf"), float("-inf"), float("-inf")))

    for obj in objects:
        for corner in obj.bound_box:
            world_corner = obj.matrix_world @ Vector(corner)
            min_co.x = min(min_co.x, world_corner.x)
            min_co.y = min(min_co.y, world_corner.y)
            min_co.z = min(min_co.z, world_corner.z)
            max_co.x = max(max_co.x, world_corner.x)
            max_co.y = max(max_co.y, world_corner.y)
            max_co.z = max(max_co.z, world_corner.z)

    center = (min_co + max_co) * 0.5
    size = max_co - min_co

    for obj in objects:
        obj.location -= center

    # Apply transforms so every object's origin is at (0, 0, 0) for clean Roblox import
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    return center, size


def export_assets():
    # Save .blend file for optional editing in Blender
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUTPUT_PATH)

    # Export .glb (glTF Binary) configured for Roblox Studio (Y-up, PBR materials)
    bpy.ops.export_scene.gltf(
        filepath=GLB_OUTPUT_PATH,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
    )


def main():
    clear_scene()
    materials = build_materials()

    all_objects = []
    all_objects.extend(create_handle(materials))
    all_objects.extend(create_head_hub(materials))
    all_objects.extend(create_blades(materials))
    all_objects.extend(create_center_crystal(materials))

    old_center, size = center_all_objects_at_origin(all_objects)
    export_assets()

    total_verts = sum(len(o.data.vertices) for o in all_objects)
    total_faces = sum(len(o.data.polygons) for o in all_objects)
    print("=== Candy Low-Poly Pickaxe Generated ===")
    print(f"Objects:     {len(all_objects)}")
    print(f"Vertices:    {total_verts}")
    print(f"Faces:       {total_faces}")
    print(f"Dimensions:  X={size.x:.2f}, Y={size.y:.2f}, Z={size.z:.2f}")
    print(f"Centered by: ({old_center.x:.3f}, {old_center.y:.3f}, {old_center.z:.3f}) -> (0, 0, 0)")
    print(f"GLB saved:   {GLB_OUTPUT_PATH}")
    print(f"BLEND saved: {BLEND_OUTPUT_PATH}")


if __name__ == "__main__":
    main()
