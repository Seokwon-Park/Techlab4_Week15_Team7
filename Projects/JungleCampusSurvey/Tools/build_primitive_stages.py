"""Copy the editable primitive campus into four evolution test scenes."""

from copy import deepcopy
from datetime import datetime
import json
from pathlib import Path
from shutil import copy2

from build_primitive_campus import ASSETS, Layout, SCENE
from build_stage_worlds import SCRIPTS, STAGES, write, write_json
from hitori_scene import PROJECT, engine_point, scene_component

TOP_DOWN_INPUT = "Content/Input/IMC_PrimitiveTopDown.inputcontext"


def copy_input_assets():
    source = PROJECT.parents[1] / "HitoriProject/Content/Input"
    target = PROJECT / "Content/Input"
    target.mkdir(exist_ok=True)
    for name in ("IMC_Default", "IMC_Character", "IMC_Debug"):
        context = source / f"{name}.inputcontext"
        paths = [PROJECT / mapping["Action"] for mapping in json.loads(context.read_bytes())["Mappings"]]
        for path in [target / context.name, *paths]:
            if not path.exists():
                copy2(source / path.name, path)
    mapping = json.loads((target / "IMC_Default.inputcontext").read_bytes())
    mapping["Mappings"] = [entry for entry in mapping["Mappings"]
                           if entry["Action"] == "Content/Input/IA_Move.inputaction"]
    write_json(Path(TOP_DOWN_INPUT), mapping)


def player():
    layout = Layout()
    pawn = layout.object("Primitive player", "00 Player")
    pawn["Class"] = "AMyCharacter"
    pawn["Properties"]["bActorEnableCollision"] = True
    pawn["Components"][0] = scene_component(
        "UCapsuleComponent", "CapsuleComponent", engine_point((8.5,-61,1.1)),
        bBlockComponent=True)
    for name, center, size, color, mesh in (
        ("Body", (0,0,-.08), (.68,.49,.88), "Red", "Cube"),
        ("Head", (0,0,.55), (.56,.56,.56), "White", "Sphere"),
        ("Face", (0,.23,.56), (.34,.11,.19), "Glass", "Cube"),
    ):
        layout.part(pawn,name,center,size,color,mesh=mesh)
        pawn["Components"][-1]["Parent"] = "CapsuleComponent"
    return pawn


def remove_textures(actors):
    replacements = {}
    for entry in actors:
        for component in entry["Components"]:
            for slot in component.get("OverrideMaterials", ()):
                ref = slot["Asset"]
                if ref not in replacements:
                    material = json.loads((PROJECT / ref).read_bytes())
                    replacements[ref] = ref
                    if any(material["Textures"]):
                        # The parking decal contains the background color too.
                        if Path(ref).stem == "AccessibleBay":
                            material["BaseColor"] = {"X":.259,"Y":.553,"Z":.725,"W":1}
                        material["Textures"] = ["", ""]
                        source_path = Path(ref).relative_to("Content")
                        if source_path.parent.name=="RoofAndPaving":
                            source_path=source_path.with_name("SharedBaseColor.mat")
                        path = ASSETS / "NoTexture" / source_path
                        write_json(path, material)
                        replacements[ref] = path.as_posix()
                slot["Asset"] = replacements[ref]


def driver(stage):
    lines = ["function BeginPlay()", f'    SetGameValue("Evo.Stage", {stage-1})',
             "    local pawn = GetPlayerPawn()", "    if not (pawn and pawn:IsValid()) then return end",
             f"    SetMouseCursorVisible({'true' if stage <= 2 else 'false'})"]
    if stage <= 2:
        lines.append("    SetTopDownView{Mix=1, Focus=pawn, Yaw=0, Width=50, Height=30}")
    else:
        lines.append("    SetTopDownView{Mix=0, Focus=false, Yaw=false}")
    lines.append("end")
    if stage == 4:
        lines.extend(("", "function Tick(dt)", '    if IsKeyPressed("F") then',
                      '        PlaySoundAtLocation("Sounds/SFX/SFX_HiddenPath.wav", FVector(-59, 8.5, 1.1), 0.8, 1.0)',
                      "    end", "end"))
    return "\n".join(lines)+"\n"


def main():
    copy_input_assets()
    document = json.loads((PROJECT / SCENE).read_bytes())
    backup_dir = PROJECT.parent / "Cache" / datetime.now().strftime("PrimitiveStages-%Y%m%d-%H%M%S-%f")
    for stage in range(1,5):
        world = deepcopy(document)
        actors = world["World"]["PersistentLevel"]["Actors"]
        actors[:] = [entry for entry in actors if entry["Class"] != "APlayerStart"]
        pawn = player()
        actors.append(pawn)
        filename = f"Stage{stage:02d}"
        script = SCRIPTS / "PrimitiveStages" / f"{filename}.lua"
        pawn["Properties"]["ScriptPath"] = script.as_posix()
        if stage == 1:
            remove_textures(actors)
        if stage <= 2:
            pawn["Properties"]["DefaultMappingContextPath"] = TOP_DOWN_INPUT
        write(script, driver(stage))
        scene = STAGES / f"Test_C_Campus_{filename}.scene"
        target = PROJECT / scene
        if target.exists() and json.loads(target.read_bytes()) != world:
            backup_dir.mkdir(parents=True, exist_ok=True)
            copy2(target, backup_dir / target.name)
            print(f"Backup: {backup_dir / target.name}")
        write_json(scene, world)
        print(f"{scene}: {len(actors)} actors")


if __name__ == "__main__":
    main()
