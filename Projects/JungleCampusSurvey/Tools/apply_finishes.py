"""Apply meter-scaled finishes to the saved editor scene without rebuilding its layout."""

from collections import Counter
import json
from math import sqrt
import os
from pathlib import Path
import re

import numpy as np
from PIL import Image

from hitori_scene import BOX_FACES, MODELS, PROJECT, SCENE, vec


VARIANT = "_SurfaceFinish"
FINISHES = MODELS / "Finishes"
SUPPLIED_TEXTURES = {
    "Tile": ("Content/Materials/tile.jpg", ""),
    "Concrete": ("Content/Materials/light-grey-marble-1k.jpg", ""),
    "Bark": ("Content/Materials/oak-bark_1k_color.jpg", "Content/Materials/oak-bark_1k_normaldx.jpg"),
    "Foliage": ("Content/Materials/green-tree-leaves_1k_color.jpg", "Content/Materials/green-tree-leaves_1k_normaldx.jpg"),
    "Groundcover": ("Content/Materials/ivy-ground-cover_1k_color.jpg", "Content/Materials/ivy-ground-cover_1k_normaldx.jpg"),
}
# Repeat size in meters, roughness, metallic value.
SPECS = {
    "Concrete": (1.60, .80, 0.), "Stone": (.90, .75, 0.),
    "Metal": (.85, .37, .50), "CoatedMetal": (.90, .53, .18),
    "Wood": (1.30, .68, 0.), "Bark": (.78, .91, 0.),
    "Foliage": (.60, .85, 0.), "Soil": (.85, .94, 0.),
    "Groundcover": (.60, .85, 0.),
    "Paint": (.70, .72, 0.), "Plaster": (1.30, .84, 0.),
    "Tile": (1.20, .42, 0.), "Fabric": (.44, .90, 0.),
    "SportsCoating": (.85, .83, 0.),
}


def relative_asset(path):
    return Path(path) if path.startswith("Content/") else Path("Content") / path


def hex_rgb(rgb):
    return "".join(f"{round(c * 255):02X}" for c in rgb)


def ground_finish_kind(name, folder, rgb):
    if not folder.startswith("Site/"):
        return None
    name = name.casefold().replace(" ", "_")
    if name.startswith(("stone_landing_shrub_", "west_step_shrub_")):
        return None
    if (any(tag in name for tag in ("shrub", "border_foliage", "facade_mixed_border",
                                    "residence_border_planting", "planted_groundcover", "south_corner_hedge"))
            or re.fullmatch(r"(?:garden_bed_\d+_plant|garden_margin_plant|parking_island_plant)_\d+",name)):
        return "Groundcover"
    if name.endswith("_soil") or "planting_opening" in name or "traffic_island_tree_pit" in name:
        return "Soil"
    return None


def vegetation_kind(name, folder, rgb):
    if not folder.startswith("Site/"):
        return None
    item = name.casefold().replace(" ", "_")
    code = hex_rgb(rgb)
    if item.startswith(("rear_tree_strip_", "rear_planted_bank_edge_")):
        return None
    # The survey generator uses Leaf colors on canopy meshes, including
    # the central leader. Plant stems and small lateral branches are batched.
    if code in {"667D47", "819254", "5B7444", "486840", "76824B", "668054"}:
        return "Foliage"
    if code in {"625647", "695D4E", "584D3E"} or any(
            word in item for word in ("_stem", "_trunk", "_branch")):
        return "Bark"
    if any(word in item for word in ("_leader", "_lateral", "foliage", "leaves", "sprays",
                                    "crown", "shrub", "hedge", "facade_mixed_border",
                                    "residence_border_planting", "garden_margin_plant_",
                                    "crossing_planter_")):
        if "planter_" in item and not "_tree_" in item:
            return None
        return "Foliage"
    return None


def finish_kind(name, folder, rgb):
    r, g, b = rgb
    code = hex_rgb(rgb)
    item = name.casefold()
    ground = ground_finish_kind(name, folder, rgb)
    if ground:
        return ground
    vegetation = vegetation_kind(name, folder, rgb)
    if vegetation:
        return vegetation
    if "asphalt" in item or "tarmac" in item:
        return "Terrain2"
    if "lawn" in item or "turf" in item or "grass" in item:
        return "Terrain0"
    if "soil" in item:
        return "Soil"
    if any(word in item for word in ("branch", "bark", "trunk", "leader")):
        return "Bark"
    if any(word in item for word in ("foliage", "leaves", "sprays", "crown", "shrub")):
        return "Foliage"
    if "sports court" in folder.casefold():
        if any(word in item for word in ("strand", "mesh", "post", "fence", "hoop")):
            return "Metal"
        return "SportsCoating" if b > r + .035 else "Paint"
    if name.startswith(("Public_Stone_Stair_", "Courtyard_Paved_Landing_", "Garden_steps_",
                        "Public_stair_stone_", "Low_bay_paving", "Road_arrival_stone")):
        return "Stone"
    if folder.startswith("Site/Arrival Plaza") and any(word in item for word in ("paving", "walk", "apron", "sidewalk")):
        return "Terrain1"
    if folder.startswith("Site/Connect Garden"):
        if r - b > .12 and r < .65 and g < .58:
            return "Soil"
    if code in {"AE8864", "B89873", "D1B590"} or any(word in item for word in ("timber", "wooden")):
        return "Wood"
    if code in {"414B50", "303B3F", "59605A", "989898"} or any(
            word in item for word in ("handrail", "standing_seam", "metal_roof", "mullion", "steel")):
        return "Metal"
    if "roof" in folder.casefold() and "slab" not in folder.casefold():
        return "CoatedMetal"
    if "/Interior" in folder or "cafeteria" in folder.casefold():
        if any(word in item for word in ("washer", "faucet", "drain", "hinge")):
            return "CoatedMetal"
        if any(word in item for word in ("bedding", "mattress", "blanket", "pillow", "curtain")):
            return "Fabric"
        if any(word in item for word in ("desk", "wardrobe", "table", "cabinet", "laminate")) or r-b > .19:
            return "Wood"
        if code in {"D9D5C9", "DED8CB", "CEBBA4", "D5D0C2", "DFDED6", "DBDDD6"}:
            return "Plaster"
        return "Paint"
    if r-g > .11 and r-b > .20:
        return "CoatedMetal"
    if b > r and r < .47:
        return "Metal"
    return "Paint" if folder.startswith("Lighting") else "Concrete"


def texture_fields(kind, rgb, terrain):
    if kind == "Soil":
        kind = "Terrain0"
    if kind.startswith("Terrain"):
        layer = kind[-1]
        return terrain["Albedo"+layer], terrain.get("Normal"+layer, ""), (1., 1., 1.), .88, 0.
    _, roughness, metallic = SPECS[kind]
    albedo, normal = SUPPLIED_TEXTURES.get(kind, ((FINISHES / f"{kind}.png").as_posix(), ""))
    color = tuple(round(.82+.18*c,4) for c in rgb) if kind in {"Foliage","Bark","Groundcover","Soil"} else rgb
    return albedo, normal, color, roughness, metallic


def build_swatch(kind, index):
    size = 256
    rng = np.random.default_rng(1243 + index)
    y, x = np.indices((size, size))
    grain = rng.normal(0, 1, (size, size))
    u, v = x * (2*np.pi/size), y * (2*np.pi/size)
    mottling = np.cos(3*u + 2*v) + np.sin(5*v - 2*u) + .5*np.sin(8*u+3*v)
    if kind in {"Wood", "Bark"}:
        ridges = np.sin(30*u + .8*np.sin(v) + .65*np.sin(2*v+7*u))
        value = 229 + ridges*(15 if kind == "Bark" else 8) + 5*mottling + grain*3
    elif kind in {"Fabric", "Metal"}:
        threads = np.sin((64 if kind == "Fabric" else 58)*u) + .45*np.sin(64*v)
        value = 241 + threads*4 + mottling*1.6 + grain*1.8
    elif kind == "Tile":
        joints = np.minimum(x % 64, y % 64)
        value = 247 + mottling*1.5 + grain*1.7 - 19*(joints == 0) - 8*(joints == 1)
    else:
        amplitude = {"Soil": 11, "Foliage": 9, "Stone": 6, "Concrete": 4,
                     "Plaster": 2, "Paint": 2, "CoatedMetal": 2, "SportsCoating": 4}[kind]
        value = 246 - amplitude*.6 + amplitude*(.55*mottling + grain)
    return Image.fromarray(value.clip(0, 255).round().astype("uint8")).convert("RGB")


def material_asset(kind, rgb, terrain, cache):
    albedo, normal, color, roughness, metallic = texture_fields(kind, rgb, terrain)
    key = (kind, color)
    if key not in cache:
        path = FINISHES / f"{kind}_{hex_rgb(color)}.mat"
        source = {
            "Properties": {"bRenderBeforeDOF": False, "bTwoSided": False},
            "MaterialDomain": "Surface", "BlendMode": "Opaque", "ShadingModel": "DefaultLit",
            "BaseColor": vec((*color, 1.), "XYZW"), "SpecularColor": vec((.6,.6,.6)),
            "Shininess": 16, "UVScrollSpeed": vec((0,0), "XY"), "FlipNormalY": False,
            "Metallic": metallic, "Roughness": roughness, "EmissiveIntensity": 0,
            "SamplerState": "LinearWrap", "BlendState": "Opaque", "PSOType": 0,
            "Textures": [albedo, normal],
        }
        (PROJECT / path).write_text(json.dumps(source, indent=2), encoding="ascii")
        cache[key] = path.as_posix()
    return cache[key], albedo, normal, color


def obj_uv(point, normal, kind, origin, terrain):
    if kind == "Soil":
        kind = "Terrain0"
    x,y,z = point
    nx,ny,nz = normal
    if kind.startswith("Terrain") and abs(nz) >= .55:
        scale = terrain["TileScale"]
        return (y+origin["X"])*scale, -(x+origin["Y"])*scale
    scale = terrain["TileScale"] if kind.startswith("Terrain") else 1./SPECS[kind][0]
    horizontal = sqrt(nx*nx + ny*ny)
    if abs(nz) >= .88 or horizontal < 1e-7:
        return (y+origin["X"])*scale, -(x+origin["Y"])*scale
    # Orthonormal basis on the face. V follows height, including sloped panels.
    x += origin["Y"]
    y += origin["X"]
    z += origin["Z"]
    return (-ny*x + nx*y)*scale/horizontal, (
        horizontal*z - nz*(nx*x+ny*y)/horizontal
    )*scale


def material_blocks(path):
    return [("newmtl "+block).strip().splitlines()
            for block in path.read_text(encoding="ascii").split("newmtl ")[1:]]


def rewrite_mesh(source, component, actor, terrain, cache, counts):
    original = source.with_suffix(".mtl")
    lines = source.read_text(encoding="ascii").splitlines()
    definitions = material_blocks(original)
    paints = {}
    overrides = list(component.get("OverrideMaterials", []))
    if not overrides:
        overrides = [{} for _ in range(len(definitions)+1)]
    for index, block in enumerate(definitions, 1):
        fields = dict(line.split(maxsplit=1) for line in block if line.strip())
        name = fields["newmtl"]
        # This island was tinted with a color-only editor override. It is part
        # of the same meadow surface and uses the landscape layers directly.
        island_grass = actor["Name"] == "Parking_Approach_Island_Grass"
        if fields.get("map_Kd") or float(fields.get("d", "1")) < 1. or (
                index < len(overrides) and overrides[index] and not island_grass):
            counts["protected slots"] += 1
            continue
        paints[name] = tuple(map(float, fields["Kd"].split()))
    if not paints:
        return False
    while len(overrides) < len(definitions)+1:
        overrides.append({})
    name = actor["Name"].removesuffix(VARIANT)
    folder = actor["Properties"].get("FolderPath", "")
    origin = actor["Components"][0]["Properties"]["Transform"]["Location"]
    cropped = []
    materials = {}
    vertices = [obj_point(line) for line in lines if line.startswith("v ")]
    normals = [obj_point(line) for line in lines if line.startswith("vn ")]
    uv_count = sum(line.startswith("vt ") for line in lines)
    texcoords = {}
    slot = active = None
    floor = "Floor Plates" in folder or "/Slabs" in folder
    variant = source.with_stem(source.stem+VARIANT)

    for line in lines:
        if line.startswith("mtllib "):
            line = "mtllib " + variant.with_suffix(".mtl").name
        elif line.startswith("usemtl "):
            slot = line.split()[1]
            continue
        elif line.startswith("f "):
            material = slot
            if slot in paints:
                corners = [word.split("/") for word in line.split()[1:]]
                normal = normals[int(corners[0][2])-1]
                kind = finish_kind(name, folder, paints[slot])
                if floor and normal[2] > .9:
                    kind = "Stone" if "/05 Roof/" in folder else "Tile"
                key = (slot, kind)
                if key not in materials:
                    materials[key] = f"{slot}_{kind}"
                material = materials[key]
                face = []
                for vertex, _, normal_index in corners:
                    coord = obj_uv(vertices[int(vertex)-1], normal, kind, origin, terrain)
                    uv = tuple(round(value, 7) for value in coord)
                    index = texcoords.setdefault(uv, uv_count+len(texcoords)+1)
                    face.append(f"{vertex}/{index}/{normal_index}")
                line = "f " + " ".join(face)
            if active != material:
                cropped.append("usemtl " + material)
                active = material
        cropped.append(line)

    first_normal = next(i for i,line in enumerate(cropped) if line.startswith("vn "))
    cropped[first_normal:first_normal] = [f"vt {u:.7f} {v:.7f}" for u,v in texcoords]
    # Replace each authored slot in place. Additional styles for the same slot (such
    # as a horizontal tile floor with concrete slab edges) append their own slot.
    for index, block in enumerate(definitions[:], 1):
        slot = block[0].split()[1]
        for added, ((_,kind), material) in enumerate((key, value) for key,value in materials.items() if key[0] == slot):
            asset, albedo, normal, rgb = material_asset(kind, paints[slot], terrain, cache)
            relative = Path(os.path.relpath(PROJECT / albedo, variant.parent)).as_posix()
            definition = [f"newmtl {material}", "Kd " + " ".join(map(str, rgb)), "d 1", f"map_Kd {relative}"]
            if normal:
                definition.append("map_bump " + Path(os.path.relpath(PROJECT / normal, variant.parent)).as_posix())
            if not added:
                definitions[index-1] = definition
                overrides[index] = {"Asset": asset}
            else:
                definitions.append(definition)
                overrides.append({"Asset": asset})
            counts[kind] += 1
    destination = variant.with_suffix(".mtl")
    destination.write_text("\n\n".join("\n".join(block) for block in definitions)+"\n", encoding="ascii")
    variant.write_text("\n".join(cropped)+"\n", encoding="ascii")
    variant.with_suffix(".obj.bin").unlink(missing_ok=True)
    component["Properties"]["StaticMesh"] = variant.relative_to(PROJECT).as_posix()
    component["OverrideMaterials"] = overrides
    counts["meshes"] += 1
    return True


def obj_point(line):
    x, z, ny = map(float, line.split()[1:4])
    return x, -ny, z


def soil_box(name):
    path = PROJECT / MODELS / f"{name}_BuiltInCube.obj"
    lines = [f"mtllib {path.with_suffix('.mtl').name}", f"o {name}"]
    points = [(x,y,z) for z in (-.5,.5) for x,y in ((-.5,-.5),(.5,-.5),(.5,.5),(-.5,.5))]
    lines.extend(f"v {y} {z} {-x}" for x,y,z in points)
    lines.extend(f"vn {y} {z} {-x}" for x,y,z in ((0,0,-1),(0,0,1),(0,-1,0),(1,0,0),(0,1,0),(-1,0,0)))
    lines.append("usemtl Soil")
    lines.extend("f "+" ".join(f"{vertex+1}//{i}" for vertex in face)
                 for i,face in enumerate(BOX_FACES, 1))
    path.write_text("\n".join(lines)+"\n", encoding="ascii")
    path.with_suffix(".mtl").write_text("newmtl Soil\nKd 0.36 0.29 0.21\nd 1\n", encoding="ascii")
    return path


def main():
    path = PROJECT / SCENE
    source_bytes = path.read_bytes()
    scene = json.loads(source_bytes)
    actors = scene["World"]["PersistentLevel"]["Actors"]
    terrain = next(actor["Properties"]["Material"] for actor in actors if actor["Class"] == "ALandscape"
                   and actor["Components"][0]["Properties"]["bVisible"])
    for layer in range(3):
        for field in (f"Albedo{layer}", f"Normal{layer}"):
            if terrain.get(field) and not (PROJECT / terrain[field]).is_file():
                raise ValueError(f"Missing saved landscape texture {terrain[field]}")
    if any(VARIANT+".obj" in c["Properties"].get("StaticMesh", "")
           for actor in actors for c in actor["Components"]):
        raise ValueError("A finish pass is already present in this scene")
    directory = PROJECT / FINISHES
    directory.mkdir(exist_ok=True)
    for index, kind in enumerate(SPECS):
        if kind not in SUPPLIED_TEXTURES:
            build_swatch(kind, index).save(directory / f"{kind}.png")
    cache, counts = {}, Counter()
    for actor in actors:
        if not actor["Components"][0]["Properties"].get("bVisible"):
            continue
        for component in actor["Components"]:
            props = component["Properties"]
            if component["Class"] != "UStaticMeshComponent" or not props.get("bVisible"):
                continue
            asset = props["StaticMesh"]
            if asset == "Arrow":
                continue
            source = soil_box(actor["Name"]) if asset == "Cube" else PROJECT / relative_asset(asset)
            if not source.is_file():
                raise ValueError(f"Missing source mesh {source}")
            rewrite_mesh(source, component, actor, terrain, cache, counts)
    if path.read_bytes() != source_bytes:
        raise ValueError("The editor saved the scene during the finish pass. Reapply to its latest save.")
    backup = directory / f"{path.stem}.before-finishes"
    backup.write_bytes(source_bytes)
    staged = path.with_suffix(".scene.staged")
    staged.write_text(json.dumps(scene, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    staged.replace(path)
    print(dict(counts))


if __name__ == "__main__":
    main()
