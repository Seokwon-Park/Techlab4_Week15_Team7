"""Build independent campus fixtures from the saved survey and the remote evolution contract."""

from copy import deepcopy
import json
from pathlib import Path
import subprocess

import numpy as np
from PIL import Image

from hitori_scene import Campus, MODELS, PROJECT, SCENE, actor, engine_point, look_rotation, scene_component, vec
from apply_finishes import material_blocks, relative_asset


ROOT = PROJECT.parents[1]
STAGES = Path("Content/Scenes")
SCRIPTS = Path("Content/Scripts")
MATERIALS = Path("Content/Materials/CampusStage")
FOLDER = "Campus Stage Preview"
SOUND = "Content/Sounds/SFX/SFX_HiddenPath.wav"
WIND = "Content/Evo/Effects/FieldGimmick/PS_FieldWind.particle"
MAGE = "Content/FBX/Hero_MageMale/Hero_MageMale.fbx.bin"
ANIMATION = "Content/FBX/Anim_StandingIdle03Examine/Anim_StandingIdle03Examine.anim.bin"
# The same site, camera and test position in every world. The suffixes
# retain the filenames used by the original preview project.
FEATURES = ("None","Texture","3D","Audio","StaticMesh","Animation","Light","Shadow","Particle","Terrain")
ANCHOR = ((40.,-18.,-.25),(45.,-30.,10.5),(44.,-13.,2.0),103.)
PROFILES = tuple((f"Stage{i+1:02d}" if i<9 else "Final", f"Evo {i:02d}", feature, *ANCHOR)
                 for i,feature in enumerate(FEATURES))


def write(path, content):
    path = PROJECT/path
    path.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(content, bytes):
        path.write_bytes(content)
    else:
        path.write_text(content, encoding="utf-8")


def write_json(path, document):
    write(path,json.dumps(document,ensure_ascii=False,indent=2)+"\n")


def export_asset(path):
    result=subprocess.check_output(["git","show",f"origin/main:HitoriProject/{path}"],cwd=ROOT)
    if not result or result.startswith(b"version https://git-lfs.github.com"):
        raise ValueError(f"Missing Git asset contents: {path}")
    write(Path(path),result)


def assets():
    for path in (SOUND,WIND,"Content/Evo/Effects/Parry/T_ParryAirFluid.png",
                 "Content/Evo/Effects/Evolution/T_EvoStar.png",MAGE,ANIMATION,
                 "Content/FBX/Hero_MageMale/Textures/Material_Pbr_Diffuse.png",
                 "Content/FBX/Hero_MageMale/Textures/Material_Pbr_Normal.png"):
        export_asset(path)


def primitive_scene(number):
    scene=Campus()
    def box(label,a,b,c,sx,sy,sz,color,texture):
        if number==1:
            scene.box(label,(a,b,c),(sx,sy,sz),color,FOLDER)
        else:
            # The textured version still has the same primitive form.
            vertices=[(a+i*sx/2,b+j*sy/2,c+k*sz/2) for k in (-1,1)
                      for i,j in ((-1,-1),(1,-1),(1,1),(-1,1))]
            from hitori_scene import BOX_FACES
            points=[vertices[i] for face in BOX_FACES for i in face]
            faces=[tuple(range(i,i+4)) for i in range(0,len(points),4)]
            scene.mesh(label,points,faces,color,FOLDER,texture=texture,
                       uvs=[(0,0),(1,0),(1,1),(0,1)]*len(faces))
    stone="../../Terrain/grey-concrete-blocks_1k_color.jpg"
    # Simplified envelopes of the same surveyed buildings, paths and lawn.
    wall="../../Materials/light-grey-marble-1k.jpg"
    box("CampusStage_Ground",7,-19,-.43,149,176,.36,"#82915C","../../Terrain/wild-meadow-grass_1k_color.jpg")
    for name,x,y,sx,sy in (("BaseWest",-27,-28,12,56),("BaseEast",27,-28,12,56),
                            ("BaseSouth",0,-50,42,12),("BaseNorth",0,-6,42,12),
                            ("NestWest",-26,40.65,14,60),("NestEast",26,40.65,14,60),
                            ("NestNorth",0,64.65,38,12)):
        box(name,x,y,7.,sx,sy,14.5,"#C1C9C6",wall)
    box("CrossCampusPath",0,5.35,-.23,66,5,.04,"#A2A4A3",stone)
    box("EastApproach",58,-14,-.23,47,2.5,.04,"#A2A4A3",stone)
    for (folder,collision,region,_), shapes in scene.batches.items():
        scene._mesh_actor(f"CampusStage_Blocks_{region[0]}_{region[1]}",shapes,folder,True,collision)
    return scene.actors


def material_without_light(path, cache):
    if path not in cache:
        data=json.loads((PROJECT/relative_asset(path)).read_bytes())
        data["ShadingModel"]="Unlit"
        if len(data.get("Textures",[]))>1:
            data["Textures"][1]=""
        out=MATERIALS / ("Unlit_"+Path(path).name)
        write_json(out,data)
        cache[path]=out.as_posix()
    return cache[path]


def bare_material(color, texture, cache):
    key=(color,texture)
    if key not in cache:
        out=MATERIALS / f"Primitive_{len(cache)}.mat"
        write_json(out,{
            "Properties":{"bTwoSided":False,"bRenderBeforeDOF":False},
            "MaterialDomain":"Surface","BlendMode":"Opaque","ShadingModel":"Unlit",
            "BaseColor":vec((*color,1.),"XYZW"),"SpecularColor":vec((0,0,0)),
            "Shininess":1,"Metallic":0,"Roughness":1,"EmissiveIntensity":0,
            "SamplerState":"LinearClamp","BlendState":"Opaque","PSOType":0,
            "Textures":[texture,""],
        })
        cache[key]=out.as_posix()
    return cache[key]


def terrain_variants(landscape):
    props=landscape["Properties"]; grid=props["Coordinates"]
    origin=landscape["Components"][0]["Properties"]["Transform"]["Location"]
    width,height=grid["SizeX"],grid["SizeY"]
    step=grid["CellSize"]/100
    y,x=np.meshgrid(origin["X"]+np.arange(width)*step,origin["Y"]+np.arange(height)*step)
    high=np.frombuffer((PROJECT/relative_asset(props["HeightmapPath"])).read_bytes(),dtype="<u2").reshape(height,width)
    # Reserve the outer east approach for the final unlock. Local courtyard grades
    # and the surveyed building foundations stay shared.
    t=np.clip((x-43)/22,0,1)*np.clip(1-abs(y+14)/30,0,1)
    low=np.rint(high*(1-t)+32736*t).astype("<u2")
    low_path=MODELS/"CampusStage_Unraised.r16"
    high_path=MODELS/"CampusStage_Raised.r16"
    mask_path=MODELS/"CampusStage_RaisedWeights.png"
    write(low_path,low.tobytes())
    def smooth(value):
        value=np.clip(value,0,1)
        return value*value*(3-2*value)
    # Add the unlocked ridge only in the open east extension of the survey.
    hill=4.4*smooth((x-40)/34)*smooth((103-x)/15)*np.exp(-((y+14)/16)**2)
    final=np.rint(np.clip(high.astype(float)+128*hill,0,65535)).astype("<u2")
    write(high_path,final.tobytes())
    weights=Image.open(PROJECT/relative_asset(props["Material"]["SplatMap"])).convert("RGBA")
    rgba=np.array(weights)
    rows,cols=rgba.shape[:2]
    mask_y,mask_x=np.meshgrid(origin["X"]+(np.arange(cols)+.5)*(width-1)*step/cols,
                              origin["Y"]+(np.arange(rows)+.5)*(height-1)*step/rows)
    centerline=-14+2.1*np.sin((mask_x-40)/8)
    path=(mask_x>=39)&(mask_x<=94)&(abs(mask_y-centerline)<1.32)
    rgba[path]=(0,255,0,0)
    Image.fromarray(rgba).save(PROJECT/mask_path)
    return low_path.as_posix(),high_path.as_posix(),mask_path.as_posix()


def make_stage(source, index, terrain, cache):
    suffix,label,feature,center,eye,aim,width=PROFILES[index]
    document=deepcopy(source)
    level=document["World"]["PersistentLevel"]
    early=index<4
    if early:
        level["Actors"]=primitive_scene(index+1)
    actors=level["Actors"]
    for entry in actors:
        if entry["Class"]=="ALandscape":
            entry["Properties"]["HeightmapPath"]=terrain[0 if index<9 else 1]
            if index==9:
                entry["Properties"]["Material"]["SplatMap"]=terrain[2]
                entry["Properties"]["bActorEnableCollision"]=True
                for comp in entry["Components"]:
                    if comp["Class"]=="ULandscapeCollisionComponent":
                        comp["Properties"]["bBlockComponent"]=True
        for comp in entry["Components"]:
            props=comp["Properties"]
            if index<7:
                for key in ("bCastShadow","bCastShadows"):
                    if key in props:
                        props[key]=False
            if index>=6 or comp["Class"]!="UStaticMeshComponent" or not props.get("bVisible",True):
                continue
            raw=props.get("StaticMesh","")
            if not raw.endswith(".obj"):
                continue
            obj=PROJECT/relative_asset(raw)
            blocks=material_blocks(obj.with_suffix(".mtl"))
            overrides=comp.setdefault("OverrideMaterials",[])
            overrides.extend({} for _ in range(max(0,len(blocks)+1-len(overrides))))
            for i,block in enumerate(blocks,1):
                override=overrides[i]
                path=override.get("Asset",override.get("Base",""))
                if path.endswith(".mat"):
                    cloned=material_without_light(path,cache)
                    if "Base" in override:
                        override["Base"]=cloned
                    else:
                        override["Asset"]=cloned
                    continue
                fields=dict(line.split(maxsplit=1) for line in block)
                texture=(obj.parent/fields["map_Kd"]).resolve().relative_to(PROJECT).as_posix() if "map_Kd" in fields else ""
                overrides[i]={"Asset":bare_material(tuple(map(float,fields["Kd"].split())),texture,cache)}
    demo=Campus()
    demo.camera("CampusStage_View",eye,aim,63)
    spawn=demo.actors[-1]["Components"][0]["Properties"]["Transform"]
    start=deepcopy(spawn)
    # In 3D, Tab returns to the ordinary editor pawn at the same viewpoint.
    actors[:]=[a for a in actors if a["Class"]!="APlayerStart"]
    capsule=scene_component("UCapsuleComponent","CapsuleComponent")
    capsule["Properties"]["Transform"]=start
    actors += demo.actors
    actors.append(actor("APlayerStart","CampusStage_Start",FOLDER,[capsule]))
    origin=engine_point(center)
    folder=FOLDER+"/"+label
    driver=scene_component("USceneComponent","DefaultSceneRoot",origin)
    actors.append(actor("AActor","CampusStage_Test",folder,[driver],
                        ScriptPath=f"Content/Scripts/CampusStages/{suffix}.lua"))
    if index>=5:
        pos=engine_point((center[0],center[1],center[2]+.88))
        actors.append(actor("ACharacter","CampusStage_SkeletalDemo",folder,[
            scene_component("UCapsuleComponent","CapsuleComponent",pos,bBlockComponent=False),
            scene_component("USkeletalMeshComponent","SkeletalMeshComponent",
                            location=(0,0,-.88),parent="CapsuleComponent",bCastShadow=False,
                            SkeletalMesh=MAGE,bBlockComponent=False)]))
    path=STAGES/f"Test_C_Campus_{suffix}.scene"
    write_json(path,document)


def script_profiles():
    rows=[]
    files=[f"Test_C_Campus_{record[0]}" for record in PROFILES[4:]]
    for i,(suffix,label,feature,center,eye,aim,width) in enumerate(PROFILES[4:], start=4):
        x,y,z=engine_point(center)
        ax,ay,az=engine_point(aim)
        ex,ey,ez=engine_point(eye)
        pitch,yaw,_=look_rotation((ex,ey,ez),(ax,ay,az))
        position=i-4
        prev=json.dumps(files[position-1]) if position else "nil"
        nxt=json.dumps(files[position+1]) if position+1<len(files) else "nil"
        rows.append(f'    [{i+1}] = {{ stage={i}, name="{label}", feature="{feature}", x={x}, y={y}, z={z}, '
                    f'eyeX={ex}, eyeY={ey}, eyeZ={ez}, pitch={pitch:.5f}, yaw={yaw:.5f}, '
                    f'width={width}, prev={prev}, next={nxt} }},')
        write(SCRIPTS/"CampusStages"/f"{suffix}.lua",
              'local driver = require("campus_stage_preview")\n'
              f'function BeginPlay() driver.Begin({i+1}) end\n'
              'function Tick(dt) driver.Tick(dt) end\n')
    write(SCRIPTS/"campus_stage_profiles.lua","return {\n"+"\n".join(rows)+"\n}\n")


def main():
    source=json.loads((PROJECT/SCENE).read_bytes())
    landscape=next(a for a in source["World"]["PersistentLevel"]["Actors"] if a["Class"]=="ALandscape")
    assets()
    script_profiles()
    terrain=terrain_variants(landscape)
    cache={}
    for i in range(4,len(PROFILES)):
        make_stage(source,i,terrain,cache)
    print(f"Built {len(PROFILES)-4} independently loadable campus scenes")


if __name__=="__main__":
    main()
