"""Import the visible Hitori scene, save an editable Blender study, and render chosen views."""
import argparse
import hashlib
import json
import math
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("project", type=Path)
parser.add_argument("views", nargs="*")
parser.add_argument("--save-review", type=Path)
parser.add_argument("--output", type=Path, help="Preview image directory")
parser.add_argument("--gpu", action="store_true", help="Render the requested previews with OptiX when available")
args = parser.parse_intermixed_args(sys.argv[sys.argv.index("--") + 1:])
project = args.project.resolve()
source = project/"Content/Scenes/Test_C_Campus_Survey.scene"
sys.path.insert(0,str(Path(__file__).resolve().parent))
from review_camera import cameras, audit_cameras
from court_stair import HEAD, TOP_Z
scene_bytes = source.read_bytes()
actors = json.loads(scene_bytes)["World"]["PersistentLevel"]["Actors"]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = "Jungle Campus Survey"
scene.unit_settings.system = "METRIC"
scene["Hitori scene"] = source.relative_to(project).as_posix()
scene["Hitori scene SHA256"] = hashlib.sha256(scene_bytes).hexdigest()
materials = {}
collections = {"":scene.collection}


def dx_normal(nodes, links, socket, shader):
    invert = nodes.new("ShaderNodeRGBCurve")
    curve = invert.mapping.curves[1]
    curve.points[0].location = (0.,1.)
    curve.points[1].location = (1.,0.)
    invert.mapping.update()
    normal = nodes.new("ShaderNodeNormalMap")
    links.new(socket,invert.inputs["Color"])
    links.new(invert.outputs["Color"],normal.inputs["Color"])
    links.new(normal.outputs["Normal"],shader.inputs["Normal"])


def collection(path):
    if path not in collections:
        parent, _, label = path.rpartition("/")
        group = bpy.data.collections.new(label)
        group["Hitori folder"] = path
        collection(parent).children.link(group)
        collections[path] = group
    return collections[path]


def material(rgb, alpha=1.0, texture=None, normal=None, finish=None):
    key = (*rgb, alpha, texture, normal, finish)
    if key in materials:
        return materials[key]
    tint = "".join(f"{round(v*255):02X}" for v in (*rgb, alpha))
    mat = bpy.data.materials.new(texture.stem if texture else f"Finish {tint}")
    mat.use_nodes = True
    shader = next(node for node in mat.node_tree.nodes if node.type=="BSDF_PRINCIPLED")
    linear = [((v + 0.055) / 1.055)**2.4 if v > 0.04045 else v/12.92 for v in rgb]
    shader.inputs["Base Color"].default_value = (*linear, 1)
    mat.diffuse_color = (*linear,alpha)
    if texture:
        tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(texture.resolve()),check_existing=True)
        color = tex.outputs["Color"]
        if finish:
            tint_node = mat.node_tree.nodes.new("ShaderNodeVectorMath")
            tint_node.operation = "MULTIPLY"
            tint_node.inputs[1].default_value = linear
            mat.node_tree.links.new(color,tint_node.inputs[0])
            color = tint_node.outputs[0]
        mat.node_tree.links.new(color,shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = 0.78 if alpha == 1 else 0.20
    if finish:
        roughness, metallic = finish
        shader.inputs["Roughness"].default_value = roughness
        shader.inputs["Metallic"].default_value = metallic
    if normal:
        tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(normal.resolve()),check_existing=True)
        tex.image.colorspace_settings.name = "Non-Color"
        dx_normal(mat.node_tree.nodes,mat.node_tree.links,tex.outputs["Color"],shader)
    shader.inputs["Alpha"].default_value = alpha
    materials[key] = mat
    return mat


def make_object(name, vertices, faces, slots, face_slots, origin, group):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    group.objects.link(obj)
    obj.location = origin
    for slot in slots:
        mesh.materials.append(slot)
    if len(slots) > 1:
        mesh.polygons.foreach_set("material_index", face_slots)
    return obj


for actor in actors:
    if actor["Class"] not in ("ALandscape","APointLightActor","AStaticMeshActor"):
        continue
    components = actor["Components"]
    root = components[0]["Properties"]
    if not root["bVisible"]:
        continue
    origin = tuple(root["Transform"]["Location"][k] for k in "YXZ")
    group = collection(actor["Properties"]["FolderPath"])
    if actor["Class"] == "ALandscape":
        properties = actor["Properties"]
        grid = properties["Coordinates"]
        w, h = grid["SizeX"], grid["SizeY"]
        step = grid["CellSize"]/100
        height = struct.unpack(f"<{w*h}H", (project/properties["HeightmapPath"]).read_bytes())
        vertices = [(y*step,x*step,(height[y*w+x]-32768)/128) for y in range(h) for x in range(w)]
        faces = []
        for y in range(h-1):
            for x in range(w-1):
                a = y*w+x
                faces.extend(((a,a+w,a+w+1),(a,a+w+1,a+1)))
        settings = properties["Material"]
        shader_mat = bpy.data.materials.new("Native landscape layers")
        shader_mat.use_nodes = True
        nodes, links = shader_mat.node_tree.nodes, shader_mat.node_tree.links
        def tex(file):
            node = nodes.new("ShaderNodeTexImage")
            node.image = bpy.data.images.load(str(project/file),check_existing=True)
            return node
        splat = tex(settings["SplatMap"])
        splat.extension = "EXTEND"
        splat.image.colorspace_settings.name = "Non-Color"
        splat.image.alpha_mode = "CHANNEL_PACKED"
        split = nodes.new("ShaderNodeSeparateColor")
        links.new(splat.outputs["Color"],split.inputs["Color"])
        geometry = nodes.new("ShaderNodeNewGeometry")
        axes = nodes.new("ShaderNodeSeparateXYZ")
        links.new(geometry.outputs["Position"],axes.inputs[0])
        world_uv = nodes.new("ShaderNodeCombineXYZ")
        for output, channel, mult in (("Y","X",1),("X","Y",-1)):
            scale = nodes.new("ShaderNodeMath")
            scale.operation = "MULTIPLY"
            scale.inputs[1].default_value = mult*settings["TileScale"]
            links.new(axes.outputs[output],scale.inputs[0])
            links.new(scale.outputs[0],world_uv.inputs[channel])
        weighted_colors, weighted_normals = [], []
        weights = [split.outputs[channel] for channel in ("Red", "Green", "Blue")] + [splat.outputs["Alpha"]]
        for i, weight in enumerate(weights):
            tile = tex(settings[f"Albedo{i}"])
            links.new(world_uv.outputs[0],tile.inputs["Vector"])
            weighted = nodes.new("ShaderNodeVectorMath")
            weighted.operation = "SCALE"
            links.new(tile.outputs["Color"],weighted.inputs[0])
            links.new(weight,weighted.inputs["Scale"])
            weighted_colors.append(weighted.outputs["Vector"])
            relief = nodes.new("ShaderNodeVectorMath")
            relief.operation = "SCALE"
            relief.inputs[0].default_value = (.5,.5,1.)
            if settings.get(f"Normal{i}"):
                normal_tile = tex(settings[f"Normal{i}"])
                normal_tile.image.colorspace_settings.name = "Non-Color"
                links.new(world_uv.outputs[0],normal_tile.inputs["Vector"])
                links.new(normal_tile.outputs["Color"],relief.inputs[0])
            links.new(weight,relief.inputs["Scale"])
            weighted_normals.append(relief.outputs["Vector"])
        def add_layers(sockets):
            combined = sockets[0]
            for socket in sockets[1:]:
                add = nodes.new("ShaderNodeVectorMath")
                add.operation = "ADD"
                links.new(combined,add.inputs[0])
                links.new(socket,add.inputs[1])
                combined = add.outputs["Vector"]
            return combined
        shader = next(node for node in nodes if node.type=="BSDF_PRINCIPLED")
        shader.inputs["Roughness"].default_value = 0.9
        links.new(add_layers(weighted_colors),shader.inputs["Base Color"])
        if any(settings.get(f"Normal{i}") for i in range(4)):
            dx_normal(nodes,links,add_layers(weighted_normals),shader)
        obj = make_object(actor["Name"], vertices, faces, [shader_mat], [], origin,group)
        # Hitori's FLandscapeCoordinates::ComputeNormal uses central differences.
        normals = []
        for y in range(h):
            low, high = max(0,y-1), min(h-1,y+1)
            for x in range(w):
                left, right = max(0,x-1), min(w-1,x+1)
                dx = (height[y*w+right]-height[y*w+left])/(128*step*(right-left))
                dy = (height[high*w+x]-height[low*w+x])/(128*step*(high-low))
                normals.append(Vector((-dy,-dx,1)).normalized())
        for face in obj.data.polygons:
            face.use_smooth = True
        obj.data.normals_split_custom_set_from_vertices(normals)
        uv = obj.data.uv_layers.new(name="Native grid")
        values = []
        for loop in obj.data.loops:
            row,col = divmod(loop.vertex_index,w)
            values.extend((col/(w-1),1-row/(h-1)))
        uv.data.foreach_set("uv",values)
    elif actor["Class"] == "APointLightActor":
        props = next(c["Properties"] for c in components if c["Class"]=="UPointLightComponent")
        fill = bpy.data.lights.new(actor["Name"], "POINT")
        fill.energy = 265*props["Intensity"]
        fill.shadow_soft_size = props["SourceRadius"]
        packed = props["LightColor"]
        fill.color = tuple(((packed >> (8*i)) & 255)/255 for i in range(3))
        fixture = bpy.data.objects.new(actor["Name"],fill)
        group.objects.link(fixture)
        fixture.location = origin
    elif actor["Class"] == "AStaticMeshActor":
        mesh_component = next(c for c in components if c["Class"] == "UStaticMeshComponent")
        component = mesh_component["Properties"]
        if not component["bVisible"]:
            continue
        asset = component["StaticMesh"]
        if asset == "Arrow":
            continue
        objfile = project / (asset if asset.startswith("Content/") else "Content/" + asset)
        slot_index, slots, idx = {}, [], -1
        tag = None
        for line in [*objfile.with_suffix(".mtl").read_text().splitlines(),"newmtl"]:
            words = line.split()
            if not words:
                continue
            if words[0] == "newmtl":
                if tag is not None:
                    slot_index[tag] = len(slots)
                    overrides = mesh_component.get("OverrideMaterials", [])
                    index = len(slots)+1
                    binding = overrides[index] if index < len(overrides) else {}
                    override = binding.get("Asset", binding.get("Base", ""))
                    for param in binding.get("Overrides", {}).get("VectorParameterValues", []):
                        if param["Name"]=="BaseColor":
                            rgb = tuple(param["Value"][axis] for axis in "XYZ")
                            break
                    finish = None
                    if "/Finishes/" in override or override.rsplit("/",1)[-1] in {
                            "Garden_Surface.mat","Crossing_Surface.mat","Crossing_Gate_Surface.mat"}:
                        props = json.loads((project/override).read_bytes())
                        finish = props["Roughness"], props["Metallic"]
                    slots.append(material(rgb, alpha, texture, normal, finish))
                if len(words)==1:
                    break
                tag, rgb, alpha, texture, normal = words[1], (1,1,1), 1., None, None
            elif words[0] == "Kd":
                rgb = tuple(map(float,words[1:]))
            elif words[0] == "d":
                alpha = float(words[1])
            elif words[0] == "map_Kd":
                texture = objfile.parent / " ".join(words[1:])
            elif words[0] == "map_bump":
                normal = objfile.parent / " ".join(words[1:])
        vertices, faces, face_slots = [], [], []
        texcoords, loop_uvs = [], []
        for line in objfile.read_text().splitlines():
            if line.startswith("v "):
                y,z,mx = map(float,line.split()[1:])
                vertices.append((y,-mx,z))
            elif line.startswith("vt "):
                texcoords.append(tuple(map(float,line.split()[1:3])))
            elif line.startswith("usemtl "):
                idx = slot_index[line.split()[1]]
            elif line.startswith("f "):
                corners = [word.split("/") for word in line.split()[1:]]
                indices = [int(corner[0])-1 for corner in corners]
                if texcoords:
                    for corner in corners:
                        loop_uvs.extend(texcoords[int(corner[1])-1])
                faces.append(indices)
                face_slots.append(idx)
        obj = make_object(actor["Name"], vertices, faces, slots, face_slots, origin,group)
        for record in (root, component):
            transform = record["Transform"]
            scale = transform["Scale"]
            obj.scale = tuple(a*scale[k] for a,k in zip(obj.scale,"YXZ"))
            rotation = transform["Rotation"]
            obj.rotation_euler.z -= math.radians(rotation["Yaw"])
        if all(slot.diffuse_color[3] < 1 for slot in slots):
            obj.show_transparent = True
        if loop_uvs:
            obj.data.uv_layers.new(name="Surface UV").data.foreach_set("uv",loop_uvs)

scene.world = bpy.data.worlds.new("Sky")
scene.world.use_nodes = True
background = next(node for node in scene.world.node_tree.nodes if node.type=="BACKGROUND")
background.inputs["Color"].default_value = (0.72,0.80,0.90,1)
background.inputs["Strength"].default_value = 0.75
sun = bpy.data.lights.new("Afternoon light", "SUN")
sun.energy, sun.angle = 3.2, math.radians(7)
lamp = bpy.data.objects.new(sun.name, sun)
collection("Lighting").objects.link(lamp)
lamp.rotation_euler = Vector((0.7,0.4,-1.4)).to_track_quat("-Z","Y").to_euler()
scene.render.engine = "CYCLES"
scene.cycles.samples = 16
scene.cycles.use_denoising = True
scene.render.resolution_x,scene.render.resolution_y = 1280,720
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = "AgX"
review_views = {}

def make_view(name,pose):
    camera = bpy.data.cameras.new(name)
    camera.clip_start,camera.clip_end = .045,700
    camera.sensor_fit,camera.sensor_width = "HORIZONTAL",36
    camera.display_size = .28
    view = bpy.data.objects.new("View_"+name,camera)
    collection("00 Reference Cameras").objects.link(view)
    view.location = pose["position"]
    view.rotation_euler = Matrix((Vector(pose["right"]),Vector(pose["up"]),-Vector(pose["forward"]))).transposed().to_euler()
    width,height = pose["resolution"]
    camera.lens = 36 * pose["focal"] / width
    review_views[name] = view

for name,pose in cameras.items():
    make_view(name,pose)

output = (args.output or project/"Previews").resolve()
output.mkdir(exist_ok=True,parents=True)
if args.save_review:
    view = review_views["StairTop"]
    scene.camera = view
    scene.render.filepath = "//Previews/StairTop.png"
    pose = cameras["StairTop"]
    distance = (Vector(pose["position"])-Vector((*HEAD,TOP_Z))).length
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                space = area.spaces.active
                space.shading.color_type = "MATERIAL"
                space.shading.show_cavity = True
                space.overlay.show_extras = False
                space.overlay.show_cursor = False
                space.overlay.show_floor = False
                space.overlay.show_axis_x = space.overlay.show_axis_y = False
                space.lens = view.data.lens
                space.clip_start,space.clip_end = .045,700
                space.region_3d.view_rotation = view.rotation_euler.to_quaternion()
                space.region_3d.view_distance = distance
                space.region_3d.view_location = view.location+Vector(pose["forward"])*distance
                space.camera = view
                space.region_3d.view_camera_offset = (0,0)
                space.region_3d.view_camera_zoom = 18
                space.region_3d.view_perspective = "CAMERA"
                if screen == bpy.context.window.screen:
                    space.shading.type = "MATERIAL"
    for asset in bpy.data.images:
        if asset.source=="FILE" and asset.filepath:
            asset.pack()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.save_review.resolve()),compress=True)

for name in args.views:
    if name in audit_cameras:
        make_view(name,audit_cameras[name])

if args.gpu and args.views:
    cycles = bpy.context.preferences.addons["cycles"].preferences
    cycles.refresh_devices()
    if any(device.type=="OPTIX" for device in cycles.devices):
        cycles.compute_device_type = "OPTIX"
        for device in cycles.devices:
            device.use = device.type=="OPTIX"
        scene.cycles.device = "GPU"

for name in args.views:
    scene.camera = review_views[name]
    pose = cameras.get(name) or audit_cameras[name]
    scene.render.resolution_x,scene.render.resolution_y = pose["resolution"]
    scene.render.filepath = str(output/(name+".png"))
    bpy.ops.render.render(write_still=True)
