"""Apply roof-edge and paving finishes to the saved, editable primitive scene."""

from datetime import datetime
import json
from pathlib import Path
from shutil import copy2

from build_primitive_campus import ASSETS, SCENE
from build_stage_worlds import write_json
from hitori_scene import BOX_FACES, Campus, PROJECT, actor, scene_component, vec


SURFACE_MATERIALS = {
    "Roof": ("Concrete", "Content/Terrain/concrete-sidewalk_1k_color.jpg"),
    "Paving": ("Paving", "Content/Terrain/grey-concrete-blocks_1k_color.jpg"),
}
OUTPUT = ASSETS / "RoofAndPaving"


def make_materials():
    concrete=json.loads((PROJECT/ASSETS/"Concrete.mat").read_bytes())
    for name,(source,texture) in SURFACE_MATERIALS.items():
        path=OUTPUT/f"{name}.mat"
        data=json.loads((PROJECT/ASSETS/f"{source}.mat").read_bytes())
        data["BaseColor"]=concrete["BaseColor"]
        data["Textures"]=[texture, ""]
        data["SamplerState"]="LinearWrap"
        write_json(path,data)


def metric_box(comp, name, material, tile_m, parent=None):
    props=comp["Properties"]
    t=props["Transform"]
    # The generated mesh owns dimensions. Keep the actor/component location and
    # use that location to phase the UVs consistently along adjoining slabs.
    sx,sy,sz=(t["Scale"][axis] for axis in "XYZ")
    x0,y0,z0=(t["Location"][axis] for axis in "XYZ")
    px,py,pz=(1,1,1)
    if parent:
        px,py,pz=(parent["Scale"][axis] for axis in "XYZ")
        x0,y0,z0=(v*scale+parent["Location"][axis] for v,scale,axis in
                  zip((x0,y0,z0),(px,py,pz),"XYZ"))
    corners=[(i*sy/2,j*sx/2,k*sz/2) for k in (-1,1)
             for i,j in ((-1,-1),(1,-1),(1,1),(-1,1))]
    points=[]
    uvs=[]
    for face in BOX_FACES:
        face_points=[corners[i] for i in face]
        flat_axis=next(i for i in range(3) if all(v[i]==face_points[0][i] for v in face_points))
        for x,y,z in face_points:
            points.append((x,y,z))
            u,v=((x*py+y0 if flat_axis==1 else y*px+x0),z*pz+z0) if flat_axis!=2 else (y*px+x0,x*py+y0)
            uvs.append((u/tile_m,v/tile_m))
    scene=Campus()
    scene.mesh(name,points,[tuple(range(i,i+4)) for i in range(0,24,4)],
               "#FFFFFF","Campus finishes",uvs=uvs)
    mesh=scene.actors[0]["Components"][1]["Properties"]["StaticMesh"]
    props["StaticMesh"]=mesh
    t["Scale"]=vec((1,1,1))
    comp["OverrideMaterials"]=[{"Asset":(OUTPUT/f"{material}.mat").as_posix()}]*2


def roof_bars(include_outer):
    roof=14.38
    dorm=13.58
    specs=[]
    def add_ring(prefix, z, bounds, open_south=False):
        x0,x1,y0,y1=bounds
        width=.82
        for side,center,size in (
            ("west",(x0,(y0+y1)/2),(width,y1-y0)),
            ("east",(x1,(y0+y1)/2),(width,y1-y0)),
            ("north",((x0+x1)/2,y1),(x1-x0-width,width)),
            ("south",((x0+x1)/2,y0),(x1-x0-width,width)),
        ):
            if open_south and side=="south":
                continue
            # End the horizontal bars at the inner side edges so the top faces
            # meet without overlapping in the corners.
            if side in ("west","east"):
                size=(size[0],size[1]+width)
            specs.append((f"{prefix} {side}",center,size,z))
    if include_outer:
        add_ring("Education outer",roof,(-33,33,-56,0))
        add_ring("Residence outer",dorm,(-33,33,10.7,70.7),open_south=True)
    add_ring("Education inner",roof,(-20,20,-43.1,-12.9))
    add_ring("Residence inner",dorm,(-17.8,17.8,10.7,56.6),open_south=True)
    for name,(x,y),(w,d),z in specs:
        tag="Roof_bar_"+name.replace(" ","_")
        component=scene_component("UStaticMeshComponent","Roof cap",(y,x,z+.072),
                                  scale=(d,w,.144),parent="DefaultSceneRoot",StaticMesh="Cube",
                                  bBlockComponent=False,bGenerateOverlapEvents=False,bCastShadow=False)
        metric_box(component,tag,"Roof",2.5)
        yield actor("AActor",tag,"02 Buildings/Roof edge bars",
                    [scene_component("USceneComponent","DefaultSceneRoot"),component])


def main():
    scene_path=PROJECT/SCENE
    doc=json.loads(scene_path.read_bytes())
    actors=doc["World"]["PersistentLevel"]["Actors"]
    backup=PROJECT.parent/"Cache"/datetime.now().strftime("PrimitiveRoof-%Y%m%d-%H%M%S-%f")/scene_path.name
    backup.parent.mkdir(parents=True)
    copy2(scene_path,backup)
    make_materials()
    actors[:]=[entry for entry in actors if not entry["Name"].startswith("Roof_bar_")
               or entry["Name"].startswith("Roof_bar_reference_")]
    known_bars=set()
    for entry in actors[:]:
        if entry["Name"].startswith("Roof_bar_reference_"):
            known_bars.add(entry["Name"])
            continue
        if not entry["Name"].startswith("AStaticMeshActor_") or len(entry["Components"])!=2:
            continue
        root,comp=entry["Components"]
        t=root["Properties"]["Transform"]
        if comp["Properties"].get("StaticMesh")!="Cube" or t["Location"]["Z"]<13:
            continue
        key=tuple(t[part][axis] for part in ("Location","Scale") for axis in "XYZ")
        if key in known_bars:
            actors.remove(entry)
            continue
        known_bars.add(key)
        entry["Name"]="Roof_bar_reference_"+entry["Name"].rsplit("_",1)[-1]
        entry["Properties"]["FolderPath"]="02 Buildings/Roof edge bars"
        entry["Properties"]["bActorEnableCollision"]=False
        comp["Properties"].update(bBlockComponent=False,bGenerateOverlapEvents=False,bCastShadow=False)
        comp["Properties"]["Transform"]["Scale"]=t["Scale"]
        t["Scale"]=vec((1,1,1))
        metric_box(comp,entry["Name"],"Roof",2.5,t)
    for entry in actors:
        for comp in entry["Components"]:
            if comp["Properties"].get("StaticMesh")!="Cube":
                continue
            name=comp["Name"]
            t=comp["Properties"].get("Transform",{})
            if entry["Name"].startswith("Perimeter_walk_") and name=="Paving":
                parent=entry["Components"][0]["Properties"]["Transform"]
                side="west" if t["Location"]["Y"]<0 else "east"
                metric_box(comp,"Walk_metric_"+side,"Paving",3,parent)
            if (entry["Name"]=="Forecourt" and name=="Surface") or (
                    entry["Name"]=="Main_entrance_outdoor_lobby" and name=="Stone floor"):
                metric_box(comp,"Paving_metric_"+entry["Name"],"Paving",3)
            if name in ("Roof cap","Roof edge"):
                metric_box(comp,"Roof_metric_"+entry["Name"],"Roof",2.5)
    actors.extend(roof_bars(include_outer=not known_bars))
    write_json(SCENE,doc)
    print(f"{len(actors)} actors. Backup: {backup}")


if __name__ == "__main__":
    main()
