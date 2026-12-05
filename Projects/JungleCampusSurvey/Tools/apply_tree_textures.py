"""Retexture tree slots in the saved survey scene, including mixed mesh batches."""

from collections import Counter
from hashlib import blake2b
import json
import os
from pathlib import Path
from statistics import median
import sys

from PIL import Image

from apply_finishes import (PROJECT, SCENE, SUPPLIED_TEXTURES, VARIANT, ground_finish_kind, material_asset,
                            material_blocks, obj_point, obj_uv, relative_asset, texture_fields, vegetation_kind)
from hitori_scene import vec


def fields(block):
    return dict(line.split(maxsplit=1) for line in block)


def tree_finish_kind(name, folder, rgb):
    if ground_finish_kind(name, folder, rgb):
        return None
    return vegetation_kind(name, folder, rgb)


def retile(lines, slots, origin, terrain):
    vertices = [obj_point(line) for line in lines if line.startswith("v ")]
    normals = [obj_point(line) for line in lines if line.startswith("vn ")]
    uv_count = sum(line.startswith("vt ") for line in lines)
    texcoords = {}
    role = None
    for i, line in enumerate(lines):
        if line.startswith("usemtl "):
            role, mapped = slots.get(line.split()[1], (None, None))
            if mapped:
                lines[i] = "usemtl " + mapped
        elif role and line.startswith("f "):
            corners = [word.split("/") for word in line.split()[1:]]
            face = []
            for vertex, _, normal in corners:
                uv = obj_uv(vertices[int(vertex)-1], normals[int(normal)-1], role, origin, terrain)
                uv = tuple(round(value, 7) for value in uv)
                index = texcoords.setdefault(uv, uv_count+len(texcoords)+1)
                face.append(f"{vertex}/{index}/{normal}")
            lines[i] = "f " + " ".join(face)
    if len(texcoords) < 3:
        raise ValueError("Selected vegetation material has no mappable faces")
    first_normal = next(i for i, line in enumerate(lines) if line.startswith("vn "))
    lines[first_normal:first_normal] = [f"vt {u:.7f} {v:.7f}" for u,v in texcoords]
    return "\n".join(lines)+"\n"


def retile_mesh(actor, component, obj, terrain, cache, counts, classify):
    source = obj.with_stem(obj.stem.removesuffix(VARIANT))
    blocks = material_blocks(obj.with_suffix(".mtl"))
    colors = {block["newmtl"]: tuple(map(float, block["Kd"].split()))
              for block in map(fields, material_blocks(source.with_suffix(".mtl")))}
    slots = {}
    for i, block in enumerate(blocks, 1):
        material = fields(block)
        key = material["newmtl"]
        prefix = "_".join(key.split("_")[:2])
        rgb = colors.get(prefix, tuple(map(float, material["Kd"].split())))
        role = classify(actor["Name"], actor["Properties"]["FolderPath"], rgb)
        if not role:
            continue
        asset, albedo, normal, tint = material_asset(role, rgb, terrain, cache)
        mapped = prefix+"_"+role
        color_map, normal_map = (Path(os.path.relpath(PROJECT / file, obj.parent)).as_posix()
                                 for file in (albedo, normal))
        blocks[i-1] = [f"newmtl {mapped}", "Kd "+" ".join(map(str,tint)), "d 1",
                       f"map_Kd {color_map}", f"map_bump {normal_map}"]
        overrides = component.setdefault("OverrideMaterials", [])
        while len(overrides)<=i:
            overrides.append({})
        overrides[i] = {"Asset":asset}
        slots[key] = (role,mapped)
        counts[role] += 1
    if not slots:
        return None
    lines = obj.read_text(encoding="ascii").splitlines()
    origin = actor["Components"][0]["Properties"]["Transform"]["Location"]
    return retile(lines, slots, origin, terrain), "\n\n".join("\n".join(b) for b in blocks)+"\n"


def soil_only(name, folder, rgb):
    return "Soil" if ground_finish_kind(name, folder, rgb) == "Soil" else None


def plant_palette(actors, terrain):
    texture_roles = {texture_fields(role,(1.,1.,1.),terrain)[0]: role
                     for role in ("Groundcover","Foliage","Terrain0")}
    materials, selected, reference = {}, [], {"Groundcover":[],"Foliage":[]}
    for actor in actors:
        folder = actor["Properties"].get("FolderPath","")
        if not folder.startswith("Site/"):
            continue
        for component in actor["Components"]:
            for i, binding in enumerate(component.get("OverrideMaterials", [])):
                asset = binding.get("Asset",binding.get("Base",""))
                if "/Finishes/" not in asset:
                    continue
                if asset not in materials:
                    materials[asset] = json.loads((PROJECT/asset).read_bytes())
                material = materials[asset]
                role = texture_roles.get(material["Textures"][0])
                if not role:
                    continue
                color = tuple(material["BaseColor"][axis] for axis in "XYZ")
                if folder.startswith("Site/Connect Garden/NEST") and role in reference:
                    reference[role].append(color)
                selected.append((actor, component, i, asset, role))
    palettes = {role: tuple(median(channel) for channel in zip(*colors))
                for role, colors in reference.items()}
    if not all(palettes.values()):
        raise ValueError("Missing residence planting reference palette")
    palettes["Terrain0"] = (.978,.978,.978)
    counts = Counter()
    for actor, component, slot, asset, role in selected:
        seed = f'{actor["Name"]}/{component["Name"]}'.encode()
        brightness, warmth = blake2b(seed,digest_size=2).digest()
        light = (brightness/255-.5)*(.26 if role=="Terrain0" else .90)
        cast = (warmth/255-.5)*(.14 if role=="Terrain0" else .40)
        rgb = [round(min(1., channel*(1.+light)+offset*cast),5)
               for channel,offset in zip(palettes[role],(1,.2,-.75))]
        component["OverrideMaterials"][slot] = {
            "Base": asset,
            "Overrides": {"VectorParameterValues": [{"Name":"BaseColor","Value":vec((*rgb,1.),"XYZW")}],
                          "ScalarParameterValues":[], "TextureParameterValues":[]},
        }
        counts[role] += 1
    return counts


def main():
    path = PROJECT / SCENE
    before = path.read_bytes()
    scene = json.loads(before)
    actors = scene["World"]["PersistentLevel"]["Actors"]
    terrain = next(a["Properties"]["Material"] for a in actors if a["Class"] == "ALandscape")
    palette = "--garden-palette" in sys.argv[1:]
    ground_only = "--ground" in sys.argv[1:]
    if palette:
        kinds, classify = ("Soil",), soil_only
    elif ground_only:
        kinds, classify = ("Groundcover","Soil"), ground_finish_kind
    else:
        kinds, classify = ("Bark","Foliage"), tree_finish_kind
    for kind in kinds:
        for texture in texture_fields(kind,(1.,1.,1.),terrain)[:2]:
            with Image.open(PROJECT / texture) as image:
                image.verify()
    updates, cache, counts = {}, {}, Counter()
    for actor in actors:
        if (not actor["Properties"].get("FolderPath","").startswith("Site/")
                or not actor["Components"][0]["Properties"].get("bVisible")):
            continue
        for component in actor["Components"]:
            props = component["Properties"]
            mesh = props.get("StaticMesh", "")
            if component["Class"]!="UStaticMeshComponent" or not props.get("bVisible") or not mesh.endswith(VARIANT+".obj"):
                continue
            obj = PROJECT / relative_asset(mesh)
            result = retile_mesh(actor, component, obj, terrain, cache, counts, classify)
            if result:
                updates[obj] = result
    if not all(counts[kind] for kind in kinds):
        raise ValueError(f"Missing vegetation material slots: {counts}")
    variations = plant_palette(actors,terrain) if palette else None
    if path.read_bytes()!=before:
        raise ValueError("The editor saved the scene during the texture pass. Reapply to the latest scene.")
    for obj,(geometry,materials) in updates.items():
        obj.write_text(geometry,encoding="ascii")
        obj.with_suffix(".mtl").write_text(materials,encoding="ascii")
        obj.with_suffix(".obj.bin").unlink(missing_ok=True)
    staged = path.with_suffix(".scene.staged")
    staged.write_text(json.dumps(scene,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    staged.replace(path)
    print(f"{len(updates)} vegetation meshes updated: {dict(counts)}")
    if variations:
        print(f"Component BaseColor overrides: {dict(variations)}")


if __name__ == "__main__":
    main()
