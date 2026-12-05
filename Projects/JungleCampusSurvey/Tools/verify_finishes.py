"""Verify the material-only edit against the editor's original scene."""

from copy import deepcopy
import json
from math import isfinite
from pathlib import Path

from PIL import Image

from apply_finishes import FINISHES, PROJECT, SCENE, VARIANT, material_blocks, relative_asset


def actors(path):
    return json.loads(path.read_bytes())["World"]["PersistentLevel"]["Actors"]


def mesh_rows(path):
    rows = path.read_text(encoding="ascii").splitlines()
    points = [tuple(map(float, line.split()[1:])) for line in rows if line.startswith("vt ")]
    shapes = tuple(line for line in rows if line.startswith(("v ", "vn ")))
    faces = []
    slot = None
    for line in rows:
        if line.startswith("usemtl "):
            slot = line.split()[1]
        elif line.startswith("f "):
            faces.append((slot, [word.split("/") for word in line.split()[1:]]))
    return shapes, points, faces


def verify():
    previous = actors(PROJECT / FINISHES / f"{SCENE.stem}.before-finishes")
    current = actors(PROJECT / SCENE)
    assert len(previous) == len(current)
    terrain = next(a["Properties"]["Material"] for a in current if a["Class"] == "ALandscape")
    checked_images = set()
    shared = set()
    meshes = faces = 0
    for original, updated in zip(previous, current):
        assert original["Name"] == updated["Name"]
        compare = deepcopy(updated)
        for old, new in zip(original["Components"], compare["Components"]):
            if old["Class"] != "UStaticMeshComponent":
                continue
            old_path = old["Properties"]["StaticMesh"]
            new_path = new["Properties"]["StaticMesh"]
            if (updated["Components"][0]["Properties"].get("bVisible")
                    and new["Properties"].get("bVisible") and new_path != "Arrow"):
                blocks = material_blocks((PROJECT / relative_asset(new_path)).with_suffix(".mtl"))
                for block in blocks:
                    values = dict(line.split(maxsplit=1) for line in block)
                    if float(values["d"]) == 1:
                        assert "map_Kd" in values, (new_path, values["newmtl"])
            if old_path == new_path:
                continue
            new["Properties"]["StaticMesh"] = old_path
            new["OverrideMaterials"] = old.get("OverrideMaterials", [])
            path = PROJECT / relative_asset(new_path)
            source = PROJECT / relative_asset(old_path) if old_path != "Cube" else path.with_stem(path.stem.removesuffix(VARIANT))
            vertices, _, previous_faces = mesh_rows(source)
            new_vertices, uv, new_faces = mesh_rows(path)
            assert vertices == new_vertices and len(previous_faces) == len(new_faces), path
            records = next(c for c in updated["Components"] if c["Class"]=="UStaticMeshComponent")
            overrides = records["OverrideMaterials"]
            slots = {}
            for slot, block in enumerate(material_blocks(path.with_suffix(".mtl")), 1):
                fields = dict(line.split(maxsplit=1) for line in block)
                override = overrides[slot].get("Asset", "")
                if "/Finishes/" not in override:
                    continue
                mat = json.loads((PROJECT / override).read_bytes())
                assert mat["SamplerState"] == "LinearWrap", path
                assert (path.parent / fields["map_Kd"]).resolve() == (PROJECT / mat["Textures"][0]).resolve()
                if mat["Textures"][1]:
                    assert (path.parent / fields["map_bump"]).resolve() == (PROJECT / mat["Textures"][1]).resolve()
                for file in filter(None, mat["Textures"]):
                    if file not in checked_images:
                        with Image.open(PROJECT / file) as image:
                            image.verify()
                        checked_images.add(file)
                if Path(override).stem.startswith("Terrain"):
                    layer = Path(override).stem[len("Terrain")]
                    assert mat["Textures"] == [terrain["Albedo"+layer], terrain["Normal"+layer]]
                    shared.add(layer)
                slots[fields["newmtl"]] = mat
            for (old_slot, before), (slot, after) in zip(previous_faces, new_faces):
                assert [(c[0],c[2]) for c in before] == [(c[0],c[2]) for c in after], path
                if slot == old_slot:
                    assert before == after, path
                    continue
                assert slot in slots, path
                loop = [uv[int(c[1])-1] for c in after if 1 <= int(c[1]) <= len(uv)]
                assert len(loop) == len(after) and all(isfinite(v) for p in loop for v in p), path
                assert len(set(loop)) > 2, path
                faces += 1
            meshes += 1
        assert original == compare, original["Name"]
    assert shared == {"0","1","2"}, shared
    print(f"{meshes:,} edited meshes, {faces:,} UV-mapped faces, {len(checked_images)} valid image files; all saved transforms and terrain data preserved")


if __name__ == "__main__":
    verify()
