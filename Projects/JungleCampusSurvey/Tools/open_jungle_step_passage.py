"""Open the Jungle Step lower landing into B1 and carry over the Survey wall deletion."""

import json
import re

from hitori_scene import cross, sub, unit, vec
from restore_nest_planting import (PROJECT, SCENES, dump, mesh, mesh_path, native_origin,
                                   plan, read_json, read_mesh, sidecar)


WALL_BATCHES = ("00_B1_Jungle_Step_Detail_-1_-3", "00_B1_Jungle_Step_Detail__0_-3")
DELETED = {"Timber_Hall_Approach_Wall", "01_1F_Interior_Detail_-1_-3", "Interior_Door_trim_Detail_-1_-3_02"}
SHELVES = ("Full-height shelf wall", "Timber niche upright", "Timber niche shelf", "Flush oak niche panel")
OPENING_X = (2.46, 4.48)
OPENING_Z = (-5.151, -2.80)
EPSILON = .00005
SUFFIX = "_B1Passage"
CUBE_FACES = ((0,4,6,2), (1,3,7,5), (0,1,5,4), (2,6,7,3), (0,2,3,1), (4,5,7,6))


def limits(points):
    return [(min(values),max(values)) for values in zip(*points)]


def remove_opening(bounds):
    (x0,x1), depth, (z0,z1) = bounds
    a,b = max(x0,OPENING_X[0]),min(x1,OPENING_X[1])
    c,d = max(z0,OPENING_Z[0]),min(z1,OPENING_Z[1])
    if b-a <= EPSILON or d-c <= EPSILON:
        return [bounds]
    pieces = [((x0,a),depth,(z0,z1)), ((b,x1),depth,(z0,z1)),
              ((a,b),depth,(z0,c)), ((a,b),depth,(d,z1))]
    return [p for p in pieces if all(hi-lo>EPSILON for lo,hi in p)]


def material_geometry(rows, vertices, origin, parts):
    # Preserve the other faces and original static-mesh material slot order.
    # Each edited shelf piece is an axis-aligned cuboid in the exported OBJ.
    replacement={}
    count=0
    for label,start,stop in parts:
        if label not in SHELVES:
            continue
        box=limits([plan(p,origin) for p in vertices[start-1:stop]])
        pieces=remove_opening(box)
        if pieces!=[box]:
            replacement[(start,stop)]=pieces
            count+=1

    new_vertices,new_uvs,new_normals=[],[],[]
    face_rows=[]
    emitted=set()
    uv_offset=sum(line.startswith("vt ") for line in rows)
    normal_offset=sum(line.startswith("vn ") for line in rows)
    for row in rows:
        if not row.startswith("f "):
            if row.startswith("usemtl "):
                face_rows.append(row)
            continue
        indices=[int(word.split('/')[0]) for word in row.split()[1:]]
        target=next((key for key in replacement if all(key[0]<=i<=key[1] for i in indices)),None)
        if target is None:
            face_rows.append(row)
        elif target not in emitted:
            emitted.add(target)
            for box in replacement[target]:
                first=len(vertices)+len(new_vertices)+1
                xyz=[(x,y,z) for z in box[2] for y in box[1] for x in box[0]]
                obj=[(x-origin[1],z-origin[2],origin[0]-y) for x,y,z in xyz]
                new_vertices.extend("v %.6f %.6f %.6f" % point for point in obj)
                for face in CUBE_FACES:
                    a,b,c=(obj[i] for i in face[:3])
                    normal=unit(cross(sub(b,a),sub(c,a)))
                    new_normals.append("vn %.6f %.6f %.6f" % normal)
                    normal_id=normal_offset+len(new_normals)
                    axis=max(range(3),key=lambda i:abs(normal[i]))
                    ground_axes=((1,2),(0,2),(0,1))[axis]
                    tokens=[]
                    for k in face:
                        new_uvs.append("vt %.6f %.6f" % tuple(obj[k][i]*.8 for i in ground_axes))
                        tokens.append(f"{first+k}/{uv_offset+len(new_uvs)}/{normal_id}")
                    face_rows.append("f "+" ".join(tokens))
    assert set(replacement)==emitted
    header=[row for row in rows if not row.startswith(("f ","usemtl "))]
    i=next(i for i,row in enumerate(header) if row.startswith("vt "))
    return header[:i]+new_vertices+header[i:]+new_uvs+new_normals+face_rows,count


def clip_collision(setup, origin):
    final=[]
    edited=0
    for shape in setup["BoxElems"]:
        c=shape["Center"]
        x,y,z=c["Y"]+origin[1],c["X"]+origin[0],c["Z"]+origin[2]
        if not (-49.0<y<-48.63 and shape["X"]<.32 and z+shape["Z"]/2>-5.11):
            final.append(shape)
            continue
        box=[(p-shape[k]/2,p+shape[k]/2) for p,k in zip((x,y,z),"YXZ")]
        pieces=remove_opening(box)
        if pieces==[box]:
            final.append(shape)
            continue
        assert not any(abs(v)>EPSILON for v in shape["Rotation"].values()),shape
        edited+=1
        for (a,b),(c,d),(e,f) in pieces:
            final.append({**shape,"Center":vec(((c+d)/2-origin[0],(a+b)/2-origin[1],(e+f)/2-origin[2])),
                          **vec((d-c,b-a,f-e))})
    setup["BoxElems"]=final
    return edited


def main():
    docs={name:read_json(PROJECT/f"Content/Scenes/Test_C_Campus_{name}.scene") for name in SCENES}
    survey={a["Name"]:a for a in docs["Survey"]["World"]["PersistentLevel"]["Actors"]}
    assert not DELETED.intersection(survey), "Expected saved Survey wall deletion"
    h=(PROJECT/"Previews/Campus-Object-Index.html").read_text(encoding="utf-8")
    index=json.loads(re.search(r'<script id="payload" type="application/json">(.*?)</script>',h,re.S)[1])
    models={}
    for name in WALL_BATCHES:
        a=survey[name]
        source=mesh_path(a)
        target=source.with_stem(source.stem+SUFFIX)
        row=next(r for r in index["rows"] if r[0]==name)
        rows,verts=read_mesh(source)
        origin=native_origin(a)
        output,count=material_geometry(rows,verts,origin,[(index["labels"][p[0]],p[3],p[4]) for p in row[6]])
        body=read_json(sidecar(source))
        edits=clip_collision(body,origin)
        assert count and (name!=WALL_BATCHES[0] or edits),name
        models[name]=source,target,output,body
        print(name,count,"mesh parts and",edits,"boxes cut")

    for name,doc in docs.items():
        level=doc["World"]["PersistentLevel"]
        actors=level["Actors"]
        for a in actors:
            if a["Name"] in models:
                source,target,_,_=models[a["Name"]]
                assert mesh_path(a)==source,(name,a["Name"])
                mesh(a)["Properties"]["StaticMesh"]=target.relative_to(PROJECT).as_posix()
        level["Actors"]=[a for a in actors if a["Name"] not in DELETED]
        print(name,len(actors)-len(level["Actors"]),"Survey deletions mirrored")

    for _,target,rows,setup in models.values():
        target.write_text("\n".join(rows)+"\n",encoding="ascii",newline="\n")
        dump(sidecar(target),setup)
    for name,doc in docs.items():
        dump(PROJECT/f"Content/Scenes/Test_C_Campus_{name}.scene",doc)


if __name__=="__main__":
    main()
