"""Check the generated test scenes and the feature boundaries in their saved data."""

import json
import math

import numpy as np

from apply_finishes import relative_asset
from build_stage_worlds import ANIMATION, MAGE, MAGE_SCALE, MODELS, PROFILES, PROJECT, SOUND, STAGES, WIND
from check_interiors import world_transform


def load_actors(suffix):
    path = PROJECT / STAGES / f"Test_C_Campus_{suffix}.scene"
    return json.loads(path.read_bytes())["World"]["PersistentLevel"]["Actors"]


def structure_collision(actors):
    shapes = {}
    for actor in actors:
        if actor["Class"] in ("ACharacter", "AMyCharacter", "APlayerStart", "ALandscape"):
            continue
        if not actor["Properties"].get("bActorEnableCollision"):
            continue
        entries = {c["Name"]: c for c in actor["Components"]}
        cache = {}
        for entry in entries.values():
            props = entry["Properties"]
            if not props.get("bBlockComponent"):
                continue
            origin, orientation, scale = world_transform(entry, entries, cache)
            shape = tuple(props.get(field) for field in ("StaticMesh", "BoxExtent", "CollisionProfileName"))
            key = actor["Name"], entry["Name"], entry["Class"]
            shapes[key] = shape, (*origin, *(v for row in orientation for v in row), *scale)
    return shapes


def verify_structure_collision():
    primitive = structure_collision(load_actors("Primitive"))
    survey_actors = load_actors("Survey")
    survey = structure_collision(survey_actors)
    for index, (suffix, *_) in enumerate(PROFILES):
        actors = load_actors(suffix)
        reference = primitive if index < 4 else survey
        actual = structure_collision(actors)
        assert actual.keys() == reference.keys(), (suffix, actual.keys() ^ reference.keys())
        for key, (shape, transform) in actual.items():
            source_shape, source_transform = reference[key]
            assert shape == source_shape and all(
                math.isclose(a, b, abs_tol=1e-4) for a, b in zip(transform, source_transform)
            ), (suffix, key)
    print(f"Structure collision: {len(primitive):,} Primitive and {len(survey):,} Survey components match their derived worlds")
    assert_landscape_collision(survey_actors, "Survey")


def assert_landscape_collision(actors, label):
    landscapes = [actor for actor in actors if actor["Class"] == "ALandscape"]
    assert len(landscapes) == 1, label
    actor = landscapes[0]
    assert actor["Properties"]["bActorEnableCollision"] and any(
        c["Class"] == "ULandscapeCollisionComponent" and c["Properties"]["bBlockComponent"]
        for c in actor["Components"]), label
    return actor["Properties"]


def verify():
    verify_structure_collision()
    files, material_cache = set(), {}

    def asset(ref):
        if not ref or "/" not in ref or ref.startswith("Engine/"):
            return
        file = PROJECT / relative_asset(ref)
        if file not in files:
            if not file.is_file():
                raise FileNotFoundError(file)
            files.add(file)

    camera = None
    for stage,(suffix,*_) in enumerate(PROFILES[4:], start=4):
        name=f"Test_C_Campus_{suffix}.scene"
        data=json.loads((PROJECT/STAGES/name).read_bytes())
        actors=data["World"]["PersistentLevel"]["Actors"]
        first_pawn=next(actor for actor in actors if actor["Class"] in ("AMyCharacter","ACharacter"))
        assert (first_pawn["Class"],first_pawn["Name"])==("AMyCharacter","CampusStage_Player"), name
        names={actor["Name"] for actor in actors}
        assert len(actors)==len(names) and {"CampusStage_View","CampusStage_Test"}<=names, name
        assert "CampusStage_SkeletalDemo" not in names, name
        mesh=next(c for c in first_pawn["Components"] if c["Class"]=="USkeletalMeshComponent")
        scale=mesh["Properties"]["Transform"]["Scale"]
        assert tuple(scale[axis] for axis in "XYZ")==MAGE_SCALE, (name,scale)
        view=next(a for a in actors if a["Name"]=="CampusStage_View")["Components"][0]["Properties"]["Transform"]
        if camera is None:
            camera=view
        assert view==camera,name
        props=assert_landscape_collision(actors, name)
        assert ("Unraised" in props["HeightmapPath"])==(stage<9), name
        asset(props["HeightmapPath"])
        asset(props["Material"]["SplatMap"])
        for actor in actors:
            asset(actor["Properties"].get("ScriptPath"))
            for component in actor["Components"]:
                props=component["Properties"]
                asset(props.get("StaticMesh"))
                asset(props.get("SkeletalMesh"))
                if stage<7:
                    assert not (props.get("bCastShadow") or props.get("bCastShadows")),name
                for override in component.get("OverrideMaterials",[]):
                    ref=override.get("Asset",override.get("Base",""))
                    asset(ref)
                    if not ref.endswith(".mat"):
                        continue
                    if ref not in material_cache:
                        material_cache[ref]=json.loads((PROJECT/ref).read_bytes())
                    material=material_cache[ref]
                    if stage<6 and props.get("bVisible",True):
                        assert material["ShadingModel"]=="Unlit",(name,ref)
                    for texture in material.get("Textures",[]):
                        asset(texture)
        print(f"Evo.Stage={stage} {name} {len(actors):,} actors")
    for ref in (MAGE,ANIMATION,SOUND,WIND):
        asset(ref)
    low=np.fromfile(PROJECT/MODELS/"CampusStage_Unraised.r16",dtype="<u2").astype(int)
    high=np.fromfile(PROJECT/MODELS/"CampusStage_Raised.r16",dtype="<u2").astype(int)
    rise=(high-low).max()/128
    assert 3.5<rise<5.5,rise
    print(f"PASS: {len(PROFILES)-4} stage scenes, {len(files):,} referenced assets, maximum rise {rise:.2f} m")


if __name__=="__main__":
    verify()
