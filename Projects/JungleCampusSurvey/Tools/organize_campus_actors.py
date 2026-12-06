"""Separate semantic objects from the detailed campus's indexed OBJ batches."""

from collections import defaultdict
from copy import deepcopy
from dataclasses import dataclass
import json
from math import floor
import os
from pathlib import Path
import re
import sys

from hitori_scene import actor, scene_component, vec
from restore_nest_planting import PROJECT, SCENES, dump, native_origin, read_json, sidecar, soil_setup
from verify_scene import asset_path


MODELS = PROJECT/"Content/Models/CampusSurvey/Editable"
TREE = re.compile(r"^(.+?)[_ ](?:stem|branch_\d+|branches|leader|lateral_\d+|evergreen sprays)$", re.I)
WALL = re.compile(r"wall|partition|divider|(?:bathroom|door) (?:return|head)|glaz|\bglass\b", re.I)
OUTDOOR = re.compile(r"^(B1 (?:outdoor chair \d+ \d+|outdoor table \d+|shared table))"
                     r" (?=seat|inclined back|folded leg|foot|stem|round top|top|leg)", re.I)
GARDEN = re.compile(r"^(Garden_Table_\d+) (top|table leg|chair .+)$", re.I)
NUMBERED_CHAIR = re.compile(r"^B1 outdoor chair \d+ \d+$", re.I)
CHAIR_MASS_KG = 16.0
FAMILIES = {
    "muted green dining chair": ("Dining_Chair", True),
    "muted green chair back": ("Dining_Chair", False),
    "dining chair foot": ("Dining_Chair", False),
    "study chair seat": ("Study_Chair", True),
    "study chair back": ("Study_Chair", False),
    "chair column": ("Study_Chair", False),
    "pale cafeteria table": ("Dining_Table", True),
    "cafeteria table foot": ("Dining_Table", False),
    "study desktop": ("Study_Desk", True),
    "desk cheek": ("Study_Desk", False),
}


def clean(name):
    return re.sub(r"[^A-Za-z0-9_-]+","_",name).strip('_')


def bounds(verts):
    return tuple((min(s),max(s)) for s in zip(*verts))


def center(box):
    return tuple((a+b)/2 for a,b in box)


def world_vertices(values,origin):
    return [(origin[0]-z,origin[1]+x,origin[2]+y) for x,y,z in values]


@dataclass
class Part:
    source: str
    label: str
    first: int
    last: int
    box: tuple
    owner: str = ""


@dataclass
class Source:
    path: Path
    origin: tuple
    vertices: list
    uv: list
    normals: list
    faces: list
    materials: dict


def parse(a):
    component=next(c for c in a["Components"] if c["Class"]=="UStaticMeshComponent")
    path=asset_path(component["Properties"]["StaticMesh"])
    origin=native_origin(a)
    v,uv,n,f=[],[],[],[]
    material=None
    definitions={}
    for row in path.read_text(encoding="ascii").splitlines():
        words=row.split()
        if not words:continue
        kind,items=words[0],words[1:]
        if kind=="v":v.append(tuple(map(float,items[:3])))
        elif kind=="vt":uv.append(row)
        elif kind=="vn":n.append(row)
        elif kind=="usemtl":material=items[0]
        elif kind=="f":f.append((material,[tuple(int(x) if x else 0 for x in t.split('/')) for t in items]))
        elif kind=="mtllib":
            mtl=path.parent/" ".join(items)
            for line in mtl.read_text(encoding="ascii").splitlines():
                key,_,value=line.partition(' ')
                if key=="newmtl":
                    current=[]
                    definitions[value]=current
                elif key and not key.startswith('#'):
                    if key.lower().startswith(("map_","bump")) and (mtl.parent/value).is_file():
                        value=Path(os.path.relpath(mtl.parent/value,MODELS)).as_posix()
                    current.append(f"{key} {value}")
    assert definitions and f and all(key in definitions for key,_ in f),path
    return Source(path,origin,world_vertices(v,origin),uv,n,f,definitions)


def select(label, folder):
    name=label.lower()
    return (bool(TREE.fullmatch(label)) and folder.startswith("Site/")
            or name in FAMILIES or OUTDOOR.match(label) is not None
            or GARDEN.fullmatch(label) is not None
            or folder.startswith(("Base Camp/","Nest Camp/")) and WALL.search(label)
            and not re.search("glazing gasket|trim|recessed window rail|film|joint|cap |casing|floor|roof|seal|sign",name))


def place_parts(survey,index):
    sources,parts={},defaultdict(list)
    for row in index["rows"]:
        name,_,folder,*_=row
        if name not in survey or "Jungle Step" in folder:
            continue
        labels=[(index["labels"][p[0]],p[3],p[4]) for p in row[6]]
        if not any(select(label,folder) for label,_,_ in labels):
            continue
        a=survey[name]
        comps=[c for c in a["Components"] if c["Class"]=="UStaticMeshComponent"]
        if (len(comps)!=1 or not comps[0]["Properties"].get("StaticMesh","").endswith(".obj")
                or not comps[0]["Properties"].get("bVisible",True) or comps[0]["Properties"].get("bHiddenInGame",False)):
            continue
        try:
            source=parse(a)
        except AssertionError:
            # Edited non-unit actors require their own per-scene transform.
            continue
        if len(source.vertices)!=max(last for _,_,last in labels):
            if len(labels)==1 and len(source.vertices)>labels[0][2]:
                labels=[(labels[0][0],1,len(source.vertices))]
            else:
                continue
        sources[name]=source
        for label,first,last in labels:
            parts[name].append(Part(name,label,first,last,bounds(source.vertices[first-1:last])))
    return sources,parts


def wall_section(part):
    x,y,z=center(part.box)
    width,depth,height=(b-a for a,b in part.box)
    if height<.10:
        return ""
    kind="Glass" if re.search(r"glass|glaz",part.label,re.I) else "Wall"
    # Keep components on the same straight wall bay together, even when
    # the original export used separate panels for the sill and transom.
    axis,plane,along=("X",x,y) if width<depth else ("Y",y,x)
    if min(width,depth)>.65:
        return f"{kind}_{clean(part.label)}_{clean(part.source)}_{part.first}"
    return f"{kind}_{clean(part.source)}_{axis}{round(plane/.28):+d}_{floor(along/2.8):+d}".replace('+','p').replace('-','m')


def assign(survey,parts):
    anchors=defaultdict(list)
    seen=set()
    for p in (p for ps in parts.values() for p in ps):
        folder=survey[p.source]["Properties"]["FolderPath"]
        label=p.label.lower()
        tree=TREE.fullmatch(p.label)
        garden=GARDEN.fullmatch(p.label)
        if tree and folder.startswith("Site/") and re.search(r"stem|branches$",label):
            seen.add(clean(tree[1]))
        if label in FAMILIES and FAMILIES[label][1]:
            family=FAMILIES[label][0]
        elif garden and garden[2]=="chair seat":
            family=garden[1]+"_Chair"
        else:
            continue
        group=anchors[folder,family]
        group.append((center(p.box),f"{family}_{clean(p.source)}_{p.first}"))

    for p in (p for ps in parts.values() for p in ps):
        folder=survey[p.source]["Properties"]["FolderPath"]
        tree=TREE.fullmatch(p.label)
        outdoor=OUTDOOR.match(p.label)
        garden=GARDEN.fullmatch(p.label)
        family=FAMILIES.get(p.label.lower(),(None,False))[0]
        if outdoor:
            p.owner=clean(outdoor[1])
        elif tree and clean(tree[1]) in seen and folder.startswith("Site/"):
            p.owner=clean(tree[1])+"_Tree"
        elif garden and not garden[2].startswith("chair"):
            p.owner=garden[1]
        elif family or garden:
            candidates=anchors[folder,family or garden[1]+"_Chair"]
            if candidates:
                point=center(p.box)
                nearest,owner=min(candidates,key=lambda item:sum((a-b)**2 for a,b in zip(point,item[0])))
                if sum((a-b)**2 for a,b in zip(point,nearest))<1.25:
                    p.owner=owner
        elif select(p.label,folder) and folder.startswith(("Base Camp/","Nest Camp/")):
            p.owner=wall_section(p)


def dynamic(name):
    return (name.startswith(("Study_Chair_","Dining_Chair_","B1_outdoor_chair_"))
            or re.match(r"Garden_Table_\d+_Chair_",name) is not None)


def fitted_furniture(name):
    return name.startswith(("Dining_Table_", "Study_Desk_", "B1_outdoor_table_")) or name == "B1_shared_table"


def body_box(box, origin):
    return {"Center":vec(tuple(x-y for x,y in zip(center(box),origin))),
            "Rotation":{"Pitch":0,"Yaw":0,"Roll":0},**vec(tuple(max(.024,b-a) for a,b in box))}


def split(survey,sources,parts):
    owners=defaultdict(list)
    physics=defaultdict(list)
    used=set()
    for name,ps in parts.items():
        if not any(p.owner for p in ps):continue
        used.add(name)
        src=sources[name]
        lookup={i:p for p in ps for i in range(p.first,p.last+1)}
        for key,corners in src.faces:
            part=lookup.get(corners[0][0])
            group=part.owner if part and all(lookup.get(c[0]) is part for c in corners) else ""
            owners[group or name].append((name,key,corners))

        a=survey[name]
        comp=next(c for c in a["Components"] if c["Class"]=="UStaticMeshComponent")
        if not a["Properties"].get("bActorEnableCollision") or not comp["Properties"].get("bBlockComponent"):
            continue
        file=sidecar(src.path)
        setup=read_json(file) if file.is_file() else soil_setup([body_box(bounds(src.vertices),src.origin)])
        for kind in ("BoxElems","SphereElems","SphylElems","ConvexElems"):
            for shape in setup.get(kind,[]):
                assert "Center" in shape,src.path
                pos=tuple(shape["Center"][k]+o for k,o in zip("XYZ",src.origin))
                def cost(p):
                    outside=sum(max(lo-x,x-hi,0.)**2 for x,(lo,hi) in zip(pos,p.box))
                    middle=sum((x-y)**2 for x,y in zip(pos,center(p.box)))
                    return outside,middle
                closest=min(ps,key=cost)
                target=closest.owner or name
                if cost(closest)[0]>.25 and name in owners:
                    target=name
                if not dynamic(target) and not fitted_furniture(target):
                    physics[target].append((kind,shape,pos))
    return used,owners,physics


def export(name,faces,sources):
    all_points=[sources[src].vertices[v-1] for src,_,corners in faces for v,_,_ in corners]
    origin=center(bounds(all_points))
    final=MODELS/f"{name}.obj"
    positions,uvs,normals={}, {}, {}
    positions_rows,uv_rows,normal_rows=[],[],[]
    slots=defaultdict(list)
    for src,material,corners in faces:
        data=sources[src]
        strings=[]
        for v,t,n in corners:
            if (src,v) not in positions:
                positions[src,v]=len(positions)+1
                x,y,z=(a-b for a,b in zip(data.vertices[v-1],origin))
                positions_rows.append(f"v {y:.7f} {z:.7f} {-x:.7f}")
            if t and (src,t) not in uvs:
                uvs[src,t]=len(uvs)+1;uv_rows.append(data.uv[t-1])
            if n and (src,n) not in normals:
                normals[src,n]=len(normals)+1;normal_rows.append(data.normals[n-1])
            strings.append(f"{positions[src,v]}/{uvs.get((src,t),'')}/{normals.get((src,n),'')}")
        slots[src,material].append("f "+" ".join(strings))
    rows=[f"mtllib {final.with_suffix('.mtl').name}",f"o {name}",*positions_rows,*uv_rows,*normal_rows]
    mtl=[]
    for i,((src,material),face_rows) in enumerate(slots.items()):
        slot=f"Finish_{i:03d}"
        rows.extend(("usemtl "+slot,*face_rows))
        mtl.extend(("newmtl "+slot,*sources[src].materials[material],""))
    final.write_text("\n".join(rows)+"\n",encoding="ascii",newline="\n")
    final.with_suffix(".mtl").write_text("\n".join(mtl),encoding="ascii",newline="\n")
    return final,origin,list(slots)


def main():
    documents={n:read_json(PROJECT/f"Content/Scenes/Test_C_Campus_{n}.scene") for n in SCENES}
    scenes={n:{a["Name"]:a for a in doc["World"]["PersistentLevel"]["Actors"]} for n,doc in documents.items()}
    survey=scenes["Survey"]
    html=(PROJECT/"Previews/Campus-Object-Index.html").read_text(encoding="utf-8")
    index=json.loads(re.search(r'<script id="payload" type="application/json">(.*?)</script>',html,re.S)[1])
    sources,parts=place_parts(survey,index)
    assign(survey,parts)
    used,owners,physics=split(survey,sources,parts)
    assert used and len(owners)>len(used)
    assert not (owners.keys() & (survey.keys()-used)), sorted(owners.keys() & (survey.keys()-used))
    for stage,scene in scenes.items():
        for name in used:
            target=next(c for c in scene[name]["Components"] if c["Class"]=="UStaticMeshComponent")
            assert asset_path(target["Properties"]["StaticMesh"])==sources[name].path,(stage,name)
    grouped=defaultdict(list)
    for ps in parts.values():
        for p in ps:
            if p.owner:grouped[p.owner].append(p)
    if "--check" in sys.argv:
        print("source batches",len(used),"editable actors",len(owners),"dynamic chairs",sum(dynamic(n) for n in owners))
        print("tree example",[(n,len(p)) for n,p in grouped.items() if n.startswith("Garden_Bed_2_Tree_1")])
        return
    MODELS.mkdir(parents=True,exist_ok=True)
    assets={}
    for name,faces in owners.items():
        final,origin,slots=export(name,faces,sources)
        moving=dynamic(name)
        setup=soil_setup([])
        if moving or fitted_furniture(name):
            if moving:
                setup.update(bOverrideMass=True,MassInKgOverride=CHAIR_MASS_KG,Friction=.76,Restitution=.02)
            setup["BoxElems"]= [body_box(p.box,origin) for p in grouped[name]]
            if name.startswith("Study_Chair_"):
                x,y,z=origin
                low=min(p.box[2][0] for p in grouped[name])
                setup["BoxElems"].append(body_box(((x-.15,x+.15),(y-.15,y+.15),(low-.075,low-.025)),origin))
        else:
            for kind,spec,pos in physics[name]:
                shape=deepcopy(spec)
                shape["Center"]=vec(tuple(a-b for a,b in zip(pos,origin)))
                setup.setdefault(kind,[]).append(shape)
        blocking=any(setup.get(k) for k in ("BoxElems","SphereElems","SphylElems","ConvexElems"))
        if blocking:dump(sidecar(final),setup)
        assets[name]=final,origin,slots,moving,blocking
    for stage,scene in scenes.items():
        result=[a for name,a in scene.items() if name not in used]
        for name,(path,origin,slots,moving,blocking) in assets.items():
            first=slots[0][0]
            source_actor=scene[first]
            template=next(c for c in source_actor["Components"] if c["Class"]=="UStaticMeshComponent")
            folder=source_actor["Properties"]["FolderPath"]
            entries=[{}]
            for source,material in slots:
                c=next(c for c in scene[source]["Components"] if c["Class"]=="UStaticMeshComponent")
                slot=list(sources[source].materials).index(material)+1
                overrides=c.get("OverrideMaterials",[])
                entries.append(deepcopy(overrides[slot]) if slot<len(overrides) else {})
            static=scene_component("UStaticMeshComponent","UStaticMeshComponent",parent="DefaultSceneRoot",
                                    StaticMesh=path.relative_to(PROJECT).as_posix(),bBlockComponent=blocking,
                                    bGenerateOverlapEvents=False,bSimulatePhysics=moving,bUseCCD=moving,
                                    bCastShadow=template["Properties"].get("bCastShadow",True),bReceiveShadow=True)
            for key in ("bCastHiddenShadow","bReceiveShadow","bReceivesDecals","TranslucencySortPriority"):
                if key in template["Properties"]:
                    static["Properties"][key]=template["Properties"][key]
            static["OverrideMaterials"]=entries
            root=[scene_component("USceneComponent","DefaultSceneRoot",origin)]
            result.append(actor("AStaticMeshActor",name,folder,root+[static],blocking))
        assert len(result)==len({a["Name"] for a in result})
        documents[stage]["World"]["PersistentLevel"]["Actors"]=result
        dump(PROJECT/f"Content/Scenes/Test_C_Campus_{stage}.scene",documents[stage])
        print(stage,"source batches",len(used),"editable actors",len(assets),"dynamic chairs",sum(dynamic(n) for n in assets))


if __name__=="__main__":
    main()
