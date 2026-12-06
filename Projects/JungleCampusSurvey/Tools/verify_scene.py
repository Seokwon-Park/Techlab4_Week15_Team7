"""Read-only verification of the generated Hitori project and its mesh assets."""

from configparser import ConfigParser
from dataclasses import dataclass
import json
from math import isfinite
from pathlib import Path, PurePosixPath, PureWindowsPath
import struct
import sys
import zlib


PROJECT = Path(__file__).resolve().parents[1]
ENGINE = PROJECT.parents[1] / "EngineResources"
SCENE_PATH = PROJECT / "Content/Scenes/Test_C_Campus_Survey.scene"
ASSET_SUFFIXES = {".obj", ".mtl", ".mat", ".png", ".r16", ".hdr", ".json", ".scene"}
EPSILON = 0.00008


class VerificationError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise VerificationError(message)


def asset_path(text, relative_to=PROJECT):
    posix = PurePosixPath(text)
    windows = PureWindowsPath(text)
    require(posix.parts and not (posix.is_absolute() or windows.drive or windows.root or "\\" in text
                 or ":" in text), f"Nonlocal asset reference: {text}")
    engine = relative_to == PROJECT and posix.parts[0] == "Engine"
    scope = ENGINE if engine else PROJECT
    path = ENGINE.joinpath(*posix.parts[1:]) if engine else relative_to / posix
    if relative_to == PROJECT and not engine and not path.is_file() and posix.parts[0] != "Content":
        path = PROJECT / "Content" / posix
    require(path.resolve().is_relative_to(scope.resolve()), f"Asset escapes its root: {text}")
    require(path.is_file(), f"Missing asset: {text} (relative to {relative_to})")
    return path.resolve()


def scalars(words, size, label):
    values = tuple(float(word) for word in words)
    require(len(values) == size and all(isfinite(x) for x in values), f"Invalid coordinates: {label}")
    return values


def object_pairs(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs), "JSON contains duplicate keys")
    return result


def read_json(path):
    def bad_constant(value):
        raise VerificationError(f"Non-finite JSON number {value} in {path}")

    return json.loads(path.read_text(encoding="utf-8-sig"), object_pairs_hook=object_pairs,
                      parse_constant=bad_constant)


def validate_scene_tree(value, references):
    if isinstance(value, dict):
        for key, item in value.items():
            if key.casefold() == "scriptpath":
                require(item == "", f"Unexpected script attachment: {item}")
            validate_scene_tree(item, references)
    elif isinstance(value, list):
        for item in value:
            validate_scene_tree(item, references)
    elif isinstance(value, float):
        require(isfinite(value), "Non-finite numeric scene property")
    elif isinstance(value, str) and value:
        suffix = PurePosixPath(value).suffix.casefold()
        require(suffix != ".lua", f"Unexpected Lua reference: {value}")
        if suffix in ASSET_SUFFIXES:
            references.add(asset_path(value))


def iter_rows(path):
    for number, line in enumerate(path.read_text(encoding="ascii").splitlines(), 1):
        words = line.partition("#")[0].strip().split()
        if words:
            yield f"{path.name}:{number}", words[0], words[1:]


@dataclass
class Material:
    rgb: tuple | None = None
    alpha: float | None = None
    texture: Path | None = None


def read_materials(path, references):
    materials = {}
    current = None
    for label, directive, values in iter_rows(path):
        if directive == "newmtl":
            require(len(values) == 1 and values[0] not in materials, f"Duplicate or invalid MTL name: {label}")
            current = Material()
            materials[values[0]] = current
        else:
            require(current is not None, f"Material property before newmtl: {label}")
            if directive == "Kd":
                current.rgb = scalars(values, 3, label)
                require(all(0 <= channel <= 1 for channel in current.rgb), f"Invalid diffuse color: {label}")
            elif directive == "d":
                current.alpha, = scalars(values, 1, label)
                require(0 <= current.alpha <= 1, f"Invalid opacity: {label}")
            elif directive == "map_Kd":
                current.texture = asset_path(" ".join(values), path.parent)
                references.add(current.texture)
    require(materials and all(m.rgb is not None and m.alpha is not None for m in materials.values()),
            f"Incomplete material declarations: {path}")
    return materials


def obj_index(text, count, label):
    index = int(text)
    resolved = index - 1 if index > 0 else count + index
    require(index != 0 and 0 <= resolved < count, f"Bad face index {text}: {label}")
    return resolved


def face_area_vector(points):
    vector = [0.0, 0.0, 0.0]
    x0, y0, z0 = points[-1]
    for x1, y1, z1 in points:
        vector[0] += (y0 - y1) * (z0 + z1)
        vector[1] += (z0 - z1) * (x0 + x1)
        vector[2] += (x0 - x1) * (y0 + y1)
        x0, y0, z0 = x1, y1, z1
    return vector


@dataclass
class Mesh:
    vertices: list
    faces: list
    materials: dict
    uv_count: int


def read_obj(path, references, material_cache):
    vertices, normals, uvs, faces = [], [], [], []
    materials, active = {}, None
    for label, directive, values in iter_rows(path):
        if directive == "mtllib":
            mtl = asset_path(" ".join(values), path.parent)
            references.add(mtl)
            if mtl not in material_cache:
                material_cache[mtl] = read_materials(mtl, references)
            require(not (materials.keys() & material_cache[mtl].keys()), f"Ambiguous material library: {label}")
            materials.update(material_cache[mtl])
        elif directive == "v":
            vertices.append(scalars(values, 3, label))
        elif directive == "vt":
            uvs.append(scalars(values, 2, label))
        elif directive == "vn":
            normal = scalars(values, 3, label)
            require(abs(sum(v*v for v in normal) - 1) < 0.001, f"Non-unit normal: {label}")
            normals.append(normal)
        elif directive == "usemtl":
            require(len(values) == 1 and values[0] in materials, f"Unknown material: {label}")
            active = values[0]
        elif directive == "f":
            require(len(values) >= 3 and active is not None, f"Invalid face or material: {label}")
            face = []
            for corner in values:
                fields = corner.split("/")
                require(1 <= len(fields) <= 3, f"Invalid OBJ corner: {label}")
                face.append(obj_index(fields[0], len(vertices), label))
                has_uv = len(fields) >= 2 and fields[1] != ""
                if has_uv:
                    obj_index(fields[1], len(uvs), label)
                require(has_uv or materials[active].texture is None, f"Textured corner missing UV: {label}")
                require(len(fields) == 3 and fields[2] != "", f"Missing OBJ normal: {label}")
                obj_index(fields[2], len(normals), label)
            require(len(set(face)) == len(face), f"Repeated vertex within a face: {label}")
            area = face_area_vector([vertices[i] for i in face])
            require(sum(v*v for v in area) > 1e-16, f"Zero-area face: {label}")
            faces.append((tuple(face), active))
    require(vertices and faces, f"Empty OBJ mesh: {path}")
    return Mesh(vertices, faces, materials, len(uvs))


def validate_png(path):
    data = path.read_bytes()
    require(data[:8] == b"\x89PNG\r\n\x1a\n", f"Bad PNG signature: {path}")
    offset, info, done = 8, None, False
    compressed = bytearray()
    while offset < len(data):
        require(offset + 12 <= len(data), f"Truncated PNG chunk: {path}")
        size, tag = struct.unpack_from(">I4s", data, offset)
        end = offset + 8 + size
        require(end + 4 <= len(data), f"Truncated PNG data: {path}")
        part = data[offset + 8:end]
        stated_crc, = struct.unpack_from(">I", data, end)
        require(zlib.crc32(tag + part) == stated_crc, f"PNG CRC mismatch: {path}")
        offset = end + 4
        if tag == b"IHDR":
            require(info is None and size == 13, f"Invalid PNG header: {path}")
            info = struct.unpack(">IIBBBBB", part)
        elif tag == b"IDAT":
            compressed.extend(part)
        elif tag == b"IEND":
            done = True
            require(size == 0 and offset == len(data), f"Invalid PNG end: {path}")
            break
    require(info is not None and done and compressed, f"Incomplete PNG: {path}")
    width, height, depth, color, compression, filtering, interlace = info
    require(width > 0 and height > 0 and depth == 8 and color in (2, 6)
            and compression == filtering == interlace == 0, f"Unsupported campus PNG format: {path}")
    require(width <= 8192 and height <= 8192, f"Unexpected campus texture dimensions: {path}")
    channels = 4 if color == 6 else 3
    stride = 1 + width * channels
    pixels = zlib.decompress(compressed)
    require(len(pixels) == stride * height and all(pixels[row * stride] <= 4 for row in range(height)),
            f"Wrong PNG raster or filter: {path}")
    return width, height, channels


def component(actor, kind):
    matches = [entry["Properties"] for entry in actor["Components"] if entry["Class"] == kind]
    require(len(matches) == 1, f"Expected one {kind} on {actor['Name']}")
    return matches[0]


def transform_location(transform):
    return tuple(transform["Location"][key] for key in "XYZ")


def verify_native_view_and_lights(actors):
    native_roots = {
        "ADirectionalLightActor": ("UDirectionalLightComponent", "UDirectionalLightComponent"),
        "APointLightActor": ("UPointLightComponent", "UPointLightComponent"),
        "ASkyLightActor": ("USkyLightComponent", "USkyLightComponent"),
        "APlayerStart": ("UCapsuleComponent", "CapsuleComponent"),
    }
    for actor in actors:
        expected = native_roots.get(actor["Class"])
        if expected is not None:
            actual = [(c["Class"], c["Name"]) for c in actor["Components"]
                      if (c["Class"], c["Name"]) != ("USceneComponent", "DefaultSceneRoot")
                      and c["Class"] != "UBillboardComponent"
                      and not (actor["Class"] == "ADirectionalLightActor" and c["Name"] == "UArrowComponent")]
            require(actual == [expected], f"Native root mismatch on {actor['Name']}: {actual}")
    starts = [a for a in actors if a["Class"] == "APlayerStart"]
    portals = [a for a in actors if a["Name"] == "View_Portal"]
    require(len(starts) == len(portals) == 1, "Expected one player start and one portal view")
    start = component(starts[0], "UCapsuleComponent")["Transform"]
    portal = component(portals[0], "UCameraComponent")["Transform"]
    require(start == portal, "The playable entrance does not match its reference camera")


def raw_mesh_to_plan(actor, mesh):
    from check_interiors import dot, plan_point, world_transform

    entries = {entry["Name"]: entry for entry in actor["Components"]}
    render = next(entry for entry in entries.values() if entry["Class"] == "UStaticMeshComponent")
    origin, orientation, scale = world_transform(render, entries, {})
    # The native OBJ import maps (-OBJ.z, OBJ.x, OBJ.y) to Hitori XYZ.
    points = []
    for u, v, w in mesh.vertices:
        local = (-w * scale[0], u * scale[1], v * scale[2])
        points.append(plan_point(tuple(value + dot(axis, local) for value, axis in zip(origin, orientation))))
    return points


def verify_terrain(actors, geometry, png_info):
    native_group = [a for a in actors if a["Class"] == "ALandscape"]
    pair = [a for a in actors if a["Properties"]["FolderPath"] == "Site/Terrain Versions"]
    require(len(native_group) == 1 and len(pair) == 2 and native_group[0] in pair,
            "Expected one landscape and one static mesh in Site/Terrain Versions")
    native = native_group[0]
    static = next(a for a in pair if a is not native)
    require(static["Class"] == "AStaticMeshActor", "The alternate terrain must be a static mesh")
    for actor, expected, kind in ((native, True, "ULandscapeCollisionComponent"),
                                  (static, False, "UStaticMeshComponent")):
        root = component(actor, "USceneComponent")
        payload = component(actor, kind)
        require(root["bVisible"] is expected and payload["bVisible"] is expected,
                f"Wrong default terrain visibility: {actor['Name']}")
        require(actor["Properties"]["bActorEnableCollision"] is expected and payload["bBlockComponent"] is expected,
                f"Wrong default terrain collision: {actor['Name']}")
    props = native["Properties"]
    coords = props["Coordinates"]
    width, height = coords["SizeX"], coords["SizeY"]
    chunk = coords["ChunkQuads"]
    spacing = coords["CellSize"] / 100.0
    height_step = coords["ZScale"] / 12800.0
    require((width, height, chunk) == (1025, 769, 64) and spacing == 0.225 and height_step == 1/128,
            "Unexpected heightfield dimensions or scale")
    raw = asset_path(props["HeightmapPath"]).read_bytes()
    require(len(raw) == width * height * 2, "R16 sample count differs from native dimensions")
    values = struct.unpack(f"<{width * height}H", raw)
    require(min(values) < 32400 and max(values) > 32700, "Native terrain lost its grading range")
    ox, oy, oz = transform_location(component(native, "USceneComponent")["Transform"])
    mesh, points = geometry[static["Name"]]
    require(mesh.uv_count == len(points), "Alternate terrain is missing UVs")
    visited, errors = set(), []
    for x, y, z in points:
        col = round((y - ox) / spacing)
        row = round((x - oy) / spacing)
        require(0 <= col < width and 0 <= row < height,
                f"Alternate terrain vertex outside its heightfield: {(x, y, z)}")
        require(abs(y - ox - col * spacing) <= EPSILON and abs(x - oy - row * spacing) <= EPSILON,
                f"Alternate terrain vertex is off the native grid: {(x, y, z)}")
        require((row, col) not in visited, f"Duplicate alternate terrain grid sample: {(row, col)}")
        visited.add((row, col))
        errors.append(abs(z-oz-(values[row*width+col]-32768)*height_step))
    maximum = max(errors)
    require(maximum < .0001, f"Alternate terrain vertex differs from its native sample by {maximum*1000:.3f} mm")
    mask = asset_path(props["Material"]["SplatMap"])
    textures = {material.texture for material in mesh.materials.values() if material.texture is not None}
    require(png_info[mask][2] == 4 and len(textures) == 1
            and png_info[next(iter(textures))][2] == 3, "Landscape and baked mesh texture channel formats differ from their contracts")
    print(f"Alternate terrain: {len(errors):,} native sample vertices, max difference {maximum*1000:.3f} mm")
    from upgrade_landscape import verify_perimeter
    verify_perimeter(actors)
    from check_landscape import verify_landscape
    verify_landscape(actors,geometry,mask)


def verify_glass_slots(mesh, component_record, references, path):
    from PIL import Image
    overrides = component_record.get("OverrideMaterials",[])
    require(len(overrides)==len(mesh.materials)+1 and overrides[0]=={"Asset":"DefaultMaterial"},
            f"Native glass slot offset is incorrect: {path}")
    for source, override in zip(mesh.materials.values(),overrides[1:],strict=True):
        asset = asset_path(override["Asset"])
        mat = read_json(asset)
        require(mat["BlendMode"]=="Translucent" and mat["PSOType"]==1 and mat["BlendState"]=="AlphaBlend",
                f"Opaque rendering path on glass: {asset}")
        texture = asset_path(mat["Textures"][0])
        references.update((asset,texture))
        expected = tuple(round(c*255) for c in (*source.rgb,source.alpha))
        with Image.open(texture) as pixels:
            require(pixels.mode=="RGBA" and 0<expected[3]<255
                    and all(lo==hi==target for (lo,hi),target in zip(pixels.getextrema(),expected,strict=True)),
                    f"Native shader input does not match glass RGBA: {asset}")


def verify():
    scene = read_json(SCENE_PATH)
    require(scene["Version"] == 4, "Unexpected scene schema version")
    actors = scene["World"]["PersistentLevel"]["Actors"]
    names = [actor["Name"] for actor in actors]
    require(names and len({name.casefold() for name in names}) == len(names), "Empty scene or duplicate actor name")
    verify_native_view_and_lights(actors)
    references, geometry, material_cache = set(), {}, {}
    validate_scene_tree(scene, references)
    validate_scene_tree(read_json(PROJECT / "JungleCampusSurvey.hproject"), references)
    config = ConfigParser(interpolation=None)
    with (PROJECT / "Config/DefaultGame.ini").open(encoding="utf-8") as stream:
        config.read_file(stream)
    validate_scene_tree(dict(config["Game"]), references)
    for key in ("GameDefaultMap", "EditorStartupMap"):
        require(asset_path(config["Game"][key]) == SCENE_PATH, f"{key} does not point at the reviewed scene")
    references.add(asset_path(config["Game"]["SkyPanorama"]))
    for actor in actors:
        if actor["Class"] == "AStaticMeshActor":
            payload = component(actor, "UStaticMeshComponent")
            mesh_path = asset_path(payload["StaticMesh"])
            mesh = read_obj(mesh_path, references, material_cache)
            geometry[actor["Name"]] = (mesh, raw_mesh_to_plan(actor, mesh))
            if any(slot.alpha < 1 for slot in mesh.materials.values()):
                mesh_record=next(c for c in actor["Components"] if c["Class"]=="UStaticMeshComponent")
                verify_glass_slots(mesh,mesh_record,references,mesh_path)
    png_info = {path: validate_png(path) for path in references if path.suffix.casefold() == ".png"}
    verify_terrain(actors, geometry, png_info)
    from check_portal import verify_portal
    verify_portal(actors,geometry)
    from check_interiors import verify_interiors
    verify_interiors(actors,geometry)
    from check_court_stair import verify_court_stair
    verify_court_stair(actors,geometry)
    print(f"PASS: {len(actors)} unique actors, {len(geometry)} valid static meshes, {len(png_info)} valid PNGs, "
          f"{len(references)} local asset references, zero script attachments")


if __name__ == "__main__":
    try:
        verify()
    except (ValueError, OSError, KeyError, TypeError, struct.error, zlib.error) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
