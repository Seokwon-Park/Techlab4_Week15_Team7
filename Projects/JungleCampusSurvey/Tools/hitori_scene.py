"""Hitori scene and OBJ serialization for a standalone architectural project."""

from array import array
from collections import defaultdict
from configparser import ConfigParser
import json
from math import atan2, cos, degrees, floor, hypot, isfinite, pi, sin, sqrt
from pathlib import Path
import re
import struct
import sys
import zlib


PROJECT = Path(__file__).resolve().parents[1]
MODELS = Path("Content/Models/CampusSurvey")
SCENE = Path("Content/Scenes/Test_C_Campus_Survey.scene")
IDENTITY = (1.0, 1.0, 1.0)
ZERO = (0.0, 0.0, 0.0)


def vec(value, axes="XYZ"):
    if not all(isfinite(x) for x in value):
        raise ValueError(f"non-finite coordinates {value}")
    return {axis: round(x, 6) for axis, x in zip(axes, value, strict=True)}


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b, strict=True))


def engine_point(point):
    # The site drawing uses right/up axes. Hitori uses forward/right.
    right, forward, height = point
    return forward, right, height


def look_rotation(location, target):
    dx, dy, dz = sub(target, location)
    return (degrees(atan2(-dz, hypot(dx, dy))), degrees(atan2(dy, dx)), 0)


def write_viewport_settings():
    path = PROJECT / "editor.ini"
    config = ConfigParser(interpolation=None)
    config.optionxform = str
    config.read(path, encoding="utf-8")
    view = "MultipleViewports"
    if not config.has_section(view):
        config.add_section(view)
    config.set(view, "Arrangement", "OnePane")
    config.set(view, "Layout", "Single")
    config.set(view, "SingleViewIndex", "0")
    # View 0 looks along native local +X. Both camera properties must exist
    # in the INI or the editor falls back to the perspective camera at origin.
    from review_camera import NATIVE_POSITION, NATIVE_QUATERNION
    eye, rotation = NATIVE_POSITION, NATIVE_QUATERNION
    for axis, number in zip("XYZ", eye):
        config.set(view, "View0Location" + axis, str(number))
    for axis, number in zip("XYZW", rotation):
        config.set(view, "View0Rotation" + axis, str(number))
    config.set(view, "View0Fov", "62")
    config.set(view, "View0Preset", "-1")
    config["Rendering"] = {"ShowFlag.Grid":"0", "ShowFlag.Collision":"0"}
    with path.open("w", encoding="utf-8") as settings_file:
        config.write(settings_file, space_around_delimiters=False)


def cross(a, b):
    return (a[1]*b[2] - a[2]*b[1], a[2]*b[0] - a[0]*b[2], a[0]*b[1] - a[1]*b[0])


def unit(a):
    length = sqrt(sum(v*v for v in a))
    if length < 1e-9:
        raise ValueError(f"degenerate vector {a}")
    return tuple(v/length for v in a)


def scene_component(kind, name, location=ZERO, rotation=ZERO, scale=IDENTITY,
                    parent="", visible=True, **properties):
    return {
        "Class": kind, "Name": name, "Parent": parent, "ParentActor": "",
        "Properties": {
            "Transform": {"Location": vec(location), "Rotation": vec(rotation, ("Pitch", "Yaw", "Roll")),
                          "Scale": vec(scale)},
            "bAutoActivate": True, "bVisible": visible, "bHiddenInGame": False, **properties,
        },
    }


def actor(kind, name, folder, components, collision=False, **properties):
    return {"Class": kind, "Name": name, "Components": components,
            "Properties": {"FolderPath": folder, "ScriptPath": "",
                           "bActorEnableCollision": collision, **properties}}


def rgba(color):
    if isinstance(color, str):
        value = color.removeprefix("#")
        if len(value) not in (6, 8):
            raise ValueError(f"expected RRGGBB or RRGGBBAA, got {color!r}")
        color = tuple(int(value[i:i+2], 16) / 255 for i in range(0, len(value), 2))
    color = tuple(color)
    if len(color) == 3:
        color += (1.0,)
    if len(color) != 4 or not all(0 <= v <= 1 for v in color):
        raise ValueError(f"invalid color {color!r}")
    return tuple(round(v, 4) for v in color)


def write_png(path, width, height, pixels, *, channels=3):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    stride = width * channels
    rows = b"".join(b"\0" + pixels[i:i + stride] for i in range(0, len(pixels), stride))
    header = struct.pack(">IIBBBBB", width, height, 8, 6 if channels == 4 else 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                     + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


BOX_FACES = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5),
             (2, 3, 7, 6), (3, 0, 4, 7)]


class Campus:
    def __init__(self):
        self.actors = []
        self.batches = defaultdict(list)
        self.counts = defaultdict(int)
        self.placed = defaultdict(list)
        self.asset_dir = PROJECT / MODELS
        self.asset_dir.mkdir(parents=True, exist_ok=True)
        self.glass_materials = {}
        self.name_usage = defaultdict(int)

    def _name(self, original):
        key = re.sub(r"[^a-zA-Z0-9_-]+", "_", original).strip("_") or "Object"
        self.name_usage[key] += 1
        if self.name_usage[key] > 1:
            return f"{key}_{self.name_usage[key]:02}"
        return key

    def _shape(self, name, center, vertices, faces, color, folder, collision):
        material = rgba(color)
        region = (floor(center[0] / 18), floor(center[1] / 18))
        self.batches[(folder, collision, region, material[3] < 1)].append((vertices, faces, material))
        area = folder.split("/")[0]
        self.counts[area] += 1
        self.placed[area].append(name)

    def glass_asset(self, tint):
        color = tuple(round(channel*255) for channel in tint)
        if color in self.glass_materials:
            return self.glass_materials[color]
        folder = Path("Content/Materials/Glazing")
        (PROJECT/folder).mkdir(parents=True,exist_ok=True)
        stem = "Glass_" + bytes(color).hex().upper()
        texture = folder / (stem + ".png")
        material = folder / (stem + ".mat")
        # The translucent static-mesh shader samples RGBA from texture slot 0.
        # Setting only the OBJ dissolve or the constant color leaves this path opaque.
        write_png(PROJECT/texture,2,2,bytes(color)*4,channels=4)
        settings = {
            "Properties":{"bRenderBeforeDOF":False,"bTwoSided":False},
            "MaterialDomain":"Surface","BlendMode":"Translucent","ShadingModel":"DefaultLit",
            "BaseColor":vec((1,1,1,1),"XYZW"),"SpecularColor":vec((1,1,1)),
            "Shininess":32,"UVScrollSpeed":vec((0,0),"XY"),"FlipNormalY":False,
            "Metallic":0,"Roughness":.2,"EmissiveIntensity":0,
            "SamplerState":"LinearClamp","BlendState":"AlphaBlend","PSOType":1,
            "Textures":[texture.as_posix(),""],
        }
        (PROJECT/material).write_text(json.dumps(settings,indent=2),encoding="ascii")
        self.glass_materials[color] = material.as_posix()
        return material.as_posix()

    def box(self, name, center_xyz, size_xyz, color, folder, yaw=0, *, collision=True):
        if any(not isfinite(v) or v <= 0 for v in size_xyz):
            raise ValueError(f"invalid box dimensions for {name}: {size_xyz}")
        x, y, z = (value / 2 for value in size_xyz)
        cx, cy, cz = center_xyz
        angle = yaw * pi / 180
        c, s = cos(angle), sin(angle)
        corners = [(-x, -y), (x, -y), (x, y), (-x, y)]
        vertices = [(cx + dx*c - dy*s, cy + dx*s + dy*c, cz + dz)
                    for dz in (-z, z) for dx, dy in corners]
        self._shape(name, center_xyz, vertices, BOX_FACES, color, folder, collision)

    def cyl(self, name, center_xyz, size_xyz, color, folder, yaw=0, *, collision=True):
        if any(not isfinite(v) or v <= 0 for v in size_xyz):
            raise ValueError(f"invalid cylinder dimensions for {name}: {size_xyz}")
        cx, cy, cz = center_xyz
        rx, ry, half = (value / 2 for value in size_xyz)
        sides = 12 if max(rx, ry) < 0.35 else 20
        angles = [2*pi*i/sides + yaw*pi/180 for i in range(sides)]
        vertices = [(cx + rx*cos(a), cy + ry*sin(a), cz + dz) for dz in (-half, half) for a in angles]
        faces = [tuple(reversed(range(sides))), tuple(range(sides, 2*sides))]
        faces.extend((i, (i+1) % sides, (i+1) % sides + sides, i+sides) for i in range(sides))
        self._shape(name, center_xyz, vertices, faces, color, folder, collision)

    def beam(self, name, start_xyz, end_xyz, width, color, folder, *, collision=True):
        axis = unit(sub(end_xyz, start_xyz))
        tangent = unit(cross((0, 0, 1) if abs(axis[2]) < 0.94 else (0, 1, 0), axis))
        normal = cross(axis, tangent)
        half = width / 2
        vertices = [tuple(p + half*(sx*t + sy*n) for p, t, n in zip(end, tangent, normal))
                    for end in (start_xyz, end_xyz) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        center = tuple((a+b)/2 for a, b in zip(start_xyz, end_xyz))
        self._shape(name, center, vertices, BOX_FACES, color, folder, collision)

    def label(self, name, text, center_xyz, folder, yaw=0, size=0.4):
        sign = scene_component("UTextRenderComponent", "Text", rotation=(0, 90-yaw, 0),
                               parent="DefaultSceneRoot", Font="Engine/Fonts/CookieRun.json",
                               Text=text, TextSize=size, bCastShadow=False, bBlockComponent=False)
        self.actors.append(actor("AActor", self._name(name), folder,
                                [scene_component("USceneComponent", "DefaultSceneRoot", engine_point(center_xyz)), sign]))

    def camera(self, name, location, target, fov=65):
        location, target = engine_point(location), engine_point(target)
        component = scene_component("UCameraComponent", "CameraComponent", location, look_rotation(location, target),
                                    FieldOfView=fov, bUsePawnControlRotation=False, bExternalInputManaged=True)
        self.actors.append(actor("ACameraActor", self._name(name), "00 Reference Cameras", [component]))

    def mesh(self, name, vertices, faces, color, folder, *, visible=True, collision=True, texture=None, uvs=None):
        self._mesh_actor(name, [(vertices, faces, rgba(color))], folder, visible, collision, texture, uvs)

    def terrain(self, name, columns, rows, heights_m_flat, location_xyz, cell_m, folder, *,
                material, visible=True, collision=False):
        if (columns-1) % 64 or (rows-1) % 64 or columns <= 1 or rows <= 1:
            raise ValueError("terrain dimensions must be 64n+1")
        if len(heights_m_flat) != columns*rows:
            raise ValueError("terrain sample count does not match dimensions")
        packed = array("H", (round(heights_m_flat[y*columns+x]*128 + 32768)
                             for x in range(columns) for y in range(rows)))
        if sys.byteorder != "little":
            packed.byteswap()
        name = self._name(name)
        rel_data = MODELS / f"{name}.r16"
        (PROJECT / rel_data).write_bytes(packed.tobytes())
        root = scene_component("USceneComponent", "DefaultSceneRoot", engine_point(location_xyz), visible=visible)
        collider = scene_component("ULandscapeCollisionComponent", "CollisionComponent",
                                   parent="DefaultSceneRoot", visible=visible, bBlockComponent=collision)
        self.actors.append(actor("ALandscape", name, folder, [root, collider], collision,
                                Coordinates={"CellSize": cell_m*100, "ChunkQuads": 64,
                                             "SizeX": rows, "SizeY": columns, "ZScale": 100.0},
                                HeightmapPath=rel_data.as_posix(), Material=material, LODDistanceScale=1.2))
        self.counts["Terrain variants"] += 1

    def _mesh_actor(self, name, shapes, folder, visible, collision, texture=None, uvs=None):
        name = self._name(name)
        all_vertices = [v for vertices, _, _ in shapes for v in vertices]
        origin = tuple(round((min(v[i] for v in all_vertices) + max(v[i] for v in all_vertices))/2, 4)
                       for i in range(3))
        rel_obj = MODELS / f"{name}.obj"
        mtl_name = f"{name}.mtl"
        obj_lines = [f"mtllib {mtl_name}", f"o {name}"]
        groups = defaultdict(list)
        face_normals = {}
        normal_lines = []
        offset = 1
        for vertices, faces, mat in shapes:
            for vertex in vertices:
                x, y, z = engine_point(sub(vertex, origin))
                # Inverse of the native OBJ import: engine (-obj.z, obj.x, obj.y).
                obj_lines.append(f"v {y:.5f} {z:.5f} {-x:.5f}")
            for face in faces:
                a, b, c = (vertices[i] for i in face[:3])
                normal = tuple(round(v, 5) for v in unit(cross(sub(b, a), sub(c, a))))
                if normal not in face_normals:
                    face_normals[normal] = len(normal_lines)+1
                    nx, ny, nz = engine_point(normal)
                    normal_lines.append(f"vn {ny:.5f} {nz:.5f} {-nx:.5f}")
                # The plan-to-engine and engine-to-OBJ reflections cancel.
                groups[mat].append("f " + " ".join(
                    f"{i+offset}/{i+offset if uvs is not None else ''}/{face_normals[normal]}" for i in face))
            offset += len(vertices)
        mtl_lines = []
        if uvs is not None:
            if len(uvs) != len(all_vertices):
                raise ValueError(f"{name}: UV count must match vertices")
            obj_lines.extend(f"vt {u:.8f} {1-v:.8f}" for u,v in uvs)
        obj_lines.extend(normal_lines)
        for i, (mat, face_lines) in enumerate(groups.items()):
            material = f"Paint_{i:02}"
            r, g, b, a = mat
            mtl_lines.extend((f"newmtl {material}", f"Kd {r} {g} {b}", f"d {a}"))
            if texture:
                mtl_lines.append(f"map_Kd {texture}")
            mtl_lines.append("")
            obj_lines.append(f"usemtl {material}")
            obj_lines.extend(face_lines)
        obj_path = PROJECT / rel_obj
        mtl_path = self.asset_dir / mtl_name
        obj_source = "\n".join(obj_lines) + "\n"
        mtl_source = "\n".join(mtl_lines)
        if (not obj_path.is_file() or obj_path.read_text(encoding="ascii") != obj_source or
                not mtl_path.is_file() or mtl_path.read_text(encoding="ascii") != mtl_source):
            obj_path.with_suffix(".obj.bin").unlink(missing_ok=True)
            obj_path.write_text(obj_source, encoding="ascii")
            mtl_path.write_text(mtl_source, encoding="ascii")
        root = scene_component("USceneComponent", "DefaultSceneRoot", engine_point(origin), visible=visible)
        component = scene_component("UStaticMeshComponent", "UStaticMeshComponent", parent="DefaultSceneRoot",
                                    visible=visible, StaticMesh=rel_obj.as_posix(), bBlockComponent=collision,
                                    bCastShadow=all(m[3] == 1 for m in groups), bReceiveShadow=True,
                                    bGenerateOverlapEvents=False, bSimulatePhysics=False)
        if any(mat[3]<1 for mat in groups):
            if not all(mat[3]<1 for mat in groups):
                raise ValueError(f"Glass must be batched separately from opaque framing: {name}")
            # Native OBJ import reserves slot 0 for Default before the MTL entries.
            # MeshComponent serializes this array on its record, alongside Properties.
            component["OverrideMaterials"] = [
                {"Asset":"DefaultMaterial"}, *({"Asset":self.glass_asset(mat)} for mat in groups)]
        self.actors.append(actor("AStaticMeshActor", name, folder, [root, component], collision))

    def finish(self):
        for key, shapes in sorted(self.batches.items()):
            folder, collision, (x, y), translucent = key
            folder_name = "_".join(part.strip() for part in folder.split("/")[-2:])
            layer = "Glass" if translucent else "Structure" if collision else "Detail"
            self._mesh_actor(f"{folder_name}_{layer}_{x:+d}_{y:+d}", shapes, folder, True, collision)
        self.batches.clear()
        names = [obj["Name"] for obj in self.actors]
        if len(names) != len(set(names)):
            raise ValueError("duplicate scene actor names")
        full_scene = PROJECT / SCENE
        full_scene.parent.mkdir(parents=True, exist_ok=True)
        world = {"Properties": {"GameModeOverride": "AGameModeBase"},
                 "PersistentLevel": {"Actors": self.actors}}
        full_scene.write_text(json.dumps({"Version": 4, "World": world}, ensure_ascii=False, indent=2), encoding="utf-8")
        payload = {"FileVersion": 1, "Name": "Campus Survey", "Description": "Krafton Jungle Campus architectural study"}
        (PROJECT / "JungleCampusSurvey.hproject").write_text(json.dumps(payload, indent=2), encoding="utf-8")
        config = PROJECT / "Config"
        config.mkdir(exist_ok=True)
        (config / "DefaultGame.ini").write_text(
            f"[Game]\nGameDefaultMap={SCENE.as_posix()}\nEditorStartupMap={SCENE.as_posix()}\n"
            "SkyPanorama=Engine/SkySphere/Sky.hdr\n", encoding="ascii")
        if not (PROJECT / "editor.ini").exists():
            write_viewport_settings()
        print(f"{len(names)} Hitori actors. Authored primitives: {dict(self.counts)}")
        print(str(full_scene))


