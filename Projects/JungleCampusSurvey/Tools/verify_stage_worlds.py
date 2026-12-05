"""Check the generated test scenes and the feature boundaries in their saved data."""

import json

import numpy as np

from apply_finishes import relative_asset
from build_stage_worlds import ANIMATION, MAGE, MODELS, PROFILES, PROJECT, SOUND, STAGES, WIND


def verify():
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
        names={actor["Name"] for actor in actors}
        assert len(actors)==len(names) and {"CampusStage_View","CampusStage_Test"}<=names, name
        assert ("CampusStage_SkeletalDemo" in names)==(stage>=5), name
        view=next(a for a in actors if a["Name"]=="CampusStage_View")["Components"][0]["Properties"]["Transform"]
        if camera is None:
            camera=view
        assert view==camera,name
        landscapes=[actor for actor in actors if actor["Class"]=="ALandscape"]
        assert bool(landscapes)==(stage>=4), name
        for landscape in landscapes:
            props=landscape["Properties"]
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
