"""Audit the actual mesh contents and repair dropped furniture collision."""

from collections import defaultdict
from copy import deepcopy
from math import hypot
import re

from organize_campus_actors import (CHAIR_MASS_KG, PROJECT, SCENES, body_box, bounds, center, dynamic,
                                    export, fitted_furniture, parse, soil_setup)
from restore_nest_planting import dump, mesh, mesh_path, native_origin, read_json, sidecar


TREE_PART = re.compile(r"^(.+?)_(Stem|Leader|Branch_\d+|Lateral_\d+|retained_foliage_\d+)$",re.I)


def connected_parts(source):
    parents=list(range(len(source.vertices)))

    def find(i):
        while parents[i]!=i:
            parents[i]=parents[parents[i]]
            i=parents[i]
        return i

    for _,face in source.faces:
        root=find(face[0][0]-1)
        for vertex,_,_ in face[1:]:
            parents[find(vertex-1)]=root
    used={corner[0]-1 for _,face in source.faces for corner in face}
    pieces=defaultdict(list)
    for i in sorted(used):
        pieces[find(i)].append(source.vertices[i])
    return list(pieces.values())


def transfer_body(a,new_origin):
    path=sidecar(mesh_path(a))
    if not path.exists() or not (a["Properties"].get("bActorEnableCollision") and mesh(a)["Properties"].get("bBlockComponent")):
        return soil_setup([])
    setup=read_json(path)
    old_origin=native_origin(a)
    for field in ("BoxElems","SphereElems","SphylElems","ConvexElems"):
        for shape in setup.get(field,[]):
            shape["Center"]={k:shape["Center"][k]+p-q for k,p,q in zip("XYZ",old_origin,new_origin)}
    return setup


def assemble(name,sources,filtered=None):
    meshes={key:parse(a) for key,a in sources.items()}
    faces=[(key,material,corners) for key,src in meshes.items() for material,corners in src.faces
           if not filtered or filtered(material)]
    path,origin,slots=export(name,faces,meshes)
    bindings=[(key,list(meshes[key].materials).index(mat)+1) for key,mat in slots]
    return path,origin,bindings


def audit_trees(survey):
    groups=defaultdict(list)
    for name,a in survey.items():
        if not a["Properties"].get("FolderPath","").startswith("Site/"):
            continue
        match=TREE_PART.fullmatch(name)
        if match:
            groups[match[1]].append(name)
    for key,names in groups.items():
        trunk=key+"_Tree" if key+"_Tree" in survey else next((n for n in names if n.lower().endswith("_stem")),None)
        if not trunk:
            continue
        foliage=[n for n in names if re.search("leader|lateral|foliage",n,re.I)]
        if not foliage:
            continue
        x,y,z=native_origin(survey[trunk])
        for n in foliage:
            u,v,w=native_origin(survey[n])
            assert hypot(u-x,v-y)<3.5 and -1<w-z<9,(trunk,n)
        yield key+"_Tree",list(dict.fromkeys((trunk,*names)))


def main():
    docs={n:read_json(PROJECT/f"Content/Scenes/Test_C_Campus_{n}.scene") for n in SCENES}
    scenes={n:{a["Name"]:a for a in doc["World"]["PersistentLevel"]["Actors"]} for n,doc in docs.items()}
    survey=scenes["Survey"]
    target_tables={}; chair_paths=set(); reports=defaultdict(int)
    assemblies={}; remove=set()
    for key,a in survey.items():
        if dynamic(key):
            chair_paths.add(sidecar(mesh_path(a)))
        if fitted_furniture(key) and key!="B1_shared_table" and not key.endswith("_Tree"):
            target_tables[key]=a

    for key,a in target_tables.items():
        src=parse(a)
        if not key.startswith("B1_outdoor_table_"):
            pieces=connected_parts(src)
            size=[b-a for a,b in bounds(src.vertices)]
            assert .3<size[2]<1.3 and max(size[:2])<2.8 and len(pieces)>=2,key
            boxes=[body_box(bounds(p),src.origin) for p in pieces]
            path=src.path.with_stem(src.path.stem+"_Physical")
            path.write_bytes(src.path.read_bytes())
            dump(sidecar(path),soil_setup(boxes))
            assemblies[key]=(path,src.origin,[(key,i+1) for i in range(len(src.materials))],True)
            reports["fixed desks and dining tables"]+=1
            continue
        stem=key+"_Tree"
        assert stem in survey
        sources={key:a,stem:survey[stem]}
        path,origin,slots=assemble(key+"_Physical",sources)
        pieces=[p for b in sources.values() for p in connected_parts(parse(b))]
        assert len(pieces)==3 and all(max(b-a for a,b in bounds(p))<1 for p in pieces),key
        dump(sidecar(path),soil_setup([body_box(bounds(p),origin) for p in pieces]))
        assemblies[key]=(path,origin,slots,True)
        remove.add(stem)
        reports["table pedestals reunified"]+=1

    key="B1_shared_table"
    a=survey[key]
    source=parse(a)
    floor_materials=set()
    for material in source.materials:
        vertices=[source.vertices[v-1] for mat,face in source.faces if mat==material for v,_,_ in face]
        if max(hi-lo for lo,hi in bounds(vertices)[:2])>3:
            floor_materials.add(material)
    assert len(floor_materials)==2
    for group,is_floor in (("B1_Shared_Table_Court",True),(key,False)):
        path,origin,slots=assemble(group+"_Physical",{key:a},lambda m:(m in floor_materials)==is_floor)
        if is_floor:
            setup=transfer_body(a,origin)
            floor_cut=source.origin[2]-.09
            setup["BoxElems"]=[b for b in setup["BoxElems"] if b["Center"]["Z"]+origin[2]+b["Z"]/2<floor_cut]
            assert len(setup["BoxElems"])>10
        else:
            part=deepcopy(source)
            part.faces=[(m,face) for m,face in part.faces if m not in floor_materials]
            setup=soil_setup([body_box(bounds(p),origin) for p in connected_parts(part)])
            assert len(setup["BoxElems"])==5
        dump(sidecar(path),setup)
        assemblies[group]=(path,origin,slots,True)
    reports["court separated from table"]+=1

    for key,names in audit_trees(survey):
        sources={n:survey[n] for n in names}
        path,origin,slots=assemble(key+"_Organized",sources)
        setup=soil_setup([])
        for a in sources.values():
            physical=transfer_body(a,origin)
            for field in ("BoxElems","SphereElems","SphylElems"):
                setup[field].extend(physical.get(field,[]))
        active=any(setup.values()) and any(setup[k] for k in ("BoxElems","SphereElems","SphylElems"))
        if active:dump(sidecar(path),setup)
        assemblies[key]=(path,origin,slots,active)
        remove.update(n for n in names if n!=key)
        reports["trees with separated crowns or limbs regrouped"]+=1

    for file in chair_paths:
        body=read_json(file)
        assert body["bOverrideMass"] and body["BoxElems"],file
        body["MassInKgOverride"]=CHAIR_MASS_KG
        dump(file,body)
    print(dict(reports),"dynamic chairs adjusted",len(chair_paths))

    for scene_name,scene in scenes.items():
        result=[a for key,a in scene.items() if key not in remove and key not in assemblies]
        for key,(path,origin,slots,active) in assemblies.items():
            a=deepcopy(scene.get(key,scene[slots[0][0]]))
            a["Name"]=key
            a["Properties"]["bActorEnableCollision"]=active
            c=mesh(a)
            c["Properties"].update(StaticMesh=path.relative_to(PROJECT).as_posix(),bBlockComponent=active)
            a["Components"][0]["Properties"]["Transform"]["Location"]=dict(zip("XYZ",origin))
            batch=[{}]
            for name,idx in slots:
                mat=mesh(scene[name]).get("OverrideMaterials",[])
                batch.append(deepcopy(mat[idx]) if idx<len(mat) else {})
            c["OverrideMaterials"]=batch
            result.append(a)
        assert len(result)==len({a['Name'] for a in result})
        docs[scene_name]["World"]["PersistentLevel"]["Actors"]=result
        dump(PROJECT/f"Content/Scenes/Test_C_Campus_{scene_name}.scene",docs[scene_name])


if __name__=="__main__":
    main()
