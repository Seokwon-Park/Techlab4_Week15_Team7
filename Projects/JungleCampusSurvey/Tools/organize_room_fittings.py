"""Separate remaining dorm fixtures after matching live OBJ geometry to its source parts."""
from collections import Counter, defaultdict
from copy import deepcopy
import json
from math import dist
import re
import sys

from audit_campus_furniture import connected_parts
from organize_campus_actors import PROJECT, SCENES, body_box, bounds, center, export, parse, soil_setup
from restore_nest_planting import dump, mesh, mesh_path, read_json, read_mesh, sidecar

KINDS={"Twin bed plinth":("Bed",True),"Twin mattress":("Bed",False),"Folded duvet":("Bed",False),"Pillow":("Bed",False),
       "Basin cabinet":("Basin",True),"Porcelain basin":("Basin",False),"Toilet":("Toilet",True),"Cistern":("Toilet",False),
       "Laundry appliance":("Washer",True),"Laundry controls":("Washer",False),"Washer loading door":("Washer",False),
       "Folding worktop":("Folding_Table",True),"Folding table support":("Folding_Table",False)}
EQUIPMENT={"Condenser cabinet":("Condenser",True),"Condenser base":("Condenser",False),
           "Condenser coil face":("Condenser",False),"Coil grille slat":("Condenser",False),
           "Fan rim":("Condenser",False),"Fan outlet":("Condenser",False),
           "Plant exhaust stack":("Exhaust_Stack",True),"Exhaust cowl":("Exhaust_Stack",False),
           "Galvanised extract duct":("Extract_Duct",True),
           "Training bench frame":("Training_Bench",True),"Training bench pad":("Training_Bench",False),
           "Weight bench stand":("Training_Bench",False),"Exercise bar":("Training_Bench",False),
           "Weight rack":("Weight_Rack",True),"Rack weight":("Weight_Rack",False),
           "Exercise mat":("Exercise_Mat",True),"Fitness stretching bench":("Stretching_Bench",True)}


def shape_key(points):
    return len(points),tuple(round(b-a,3) for a,b in bounds(points))


def match(src,original_parts):
    live=connected_parts(src)
    matching=defaultdict(list)
    for i,points in enumerate(live):matching[shape_key(points)].append(i)
    cur=[center(bounds(p)) for p in live]
    old=[(label,center(bounds(p)),matching[shape_key(p)]) for label,p in original_parts]
    votes=Counter(tuple(round(a-b,3) for a,b in zip(cur[i],pos)) for _,pos,ids in old for i in ids)
    if not votes:return []
    translation,_=votes.most_common(1)[0]
    verified=[]
    for name,pos,ids in old:
        expected=tuple(a+b for a,b in zip(pos,translation))
        found=[i for i in ids if dist(cur[i],expected)<.003]
        if len(found)==1:verified.append((name,live[found[0]],cur[found[0]]))
    return verified


def main():
    equipment='--equipment' in sys.argv
    kinds=EQUIPMENT if equipment else KINDS
    docs={n:read_json(PROJECT/f'Content/Scenes/Test_C_Campus_{n}.scene') for n in SCENES}
    survey={a['Name']:a for a in docs['Survey']['World']['PersistentLevel']['Actors']}
    html=(PROJECT/'Previews/Campus-Object-Index.html').read_text(encoding='utf-8')
    index=json.loads(re.search(r'<script id="payload" type="application/json">(.*?)</script>',html,re.S)[1])
    groups={};stats=Counter()
    for row in index['rows']:
        name,_,folder=row[:3]
        if name not in survey or not (folder.endswith(('/Roof plant','/Fitness D109')) if equipment else folder.startswith('Nest Camp/')):continue
        labels=[(index['labels'][p[0]],p[3]-1,p[4]) for p in row[6] if index['labels'][p[0]] in kinds]
        if not labels:continue
        raw=PROJECT/f'Content/Models/CampusSurvey/{name}.obj'
        if not raw.exists():continue
        _,points=read_mesh(raw); original=[(-w,u,v) for u,v,w in points]
        src=parse(survey[name]); matches=match(src,[(l,original[a:b]) for l,a,b in labels])
        target={};anchors=defaultdict(list)
        for label,verts,p in matches:
            kind,anchor=kinds[label]
            if anchor:
                identifier=f'{kind}_{name}_{len(anchors[kind])+1}'
                anchors[kind].append((p,identifier))
                target[identifier]=[verts]
        for label,verts,p in matches:
            kind,anchor=kinds[label]
            if anchor or not anchors[kind]:continue
            near,identifier=min(anchors[kind],key=lambda entry:dist(entry[0],p))
            if dist(near,p)<1.25:target[identifier].append(verts)
        if not target:continue
        vmap={v:k for k,parts in target.items() for part in parts for v in part}
        selected=defaultdict(list)
        for material,face in src.faces:
            keys={vmap.get(src.vertices[i-1],name) for i,_,_ in face}
            selected[next(iter(keys)) if len(keys)==1 else name].append((name,material,face))
        a=survey[name];b=sidecar(mesh_path(a));old=read_json(b) if b.exists() else soil_setup([])
        ownership=defaultdict(list)
        for shape in old['BoxElems']:
            pos=tuple(shape['Center'][k]+v for k,v in zip('XYZ',src.origin))
            settled=name
            for key,parts in target.items():
                if any(all(lo-.065<=v<=hi+.065 and shape[axis]<hi-lo+.18
                           for (lo,hi),v,axis in zip(bounds(part),pos,'XYZ')) for part in parts):
                    settled=key;break
            ownership[settled].append(shape)
        outputs=[]
        for key,faces in selected.items():
            f,origin,slots=export(key+'_RoomFixture',faces,{name:src})
            setup=deepcopy(old) if key==name else soil_setup([])
            if key==name:
                setup['BoxElems']=deepcopy(ownership[name])
                for kind in ('BoxElems','SphereElems','SphylElems'):
                    for shape in setup.get(kind,[]):
                        shape['Center']={k:shape['Center'][k]+p-q for k,p,q in zip('XYZ',src.origin,origin)}
            else:
                # Use the fitted parts of this object, not the neighbouring room's proxy.
                pieces=target[key]
                if key.startswith('Exercise_Mat_'):
                    pieces=[]
                elif key.startswith('Condenser_'):
                    pieces=pieces[:1]
                setup['BoxElems']=[body_box(bounds(p),origin) for p in pieces]
                stats[key.split('_'+name)[0]]+=1
            blocking=any(setup.get(k) for k in ('BoxElems','SphereElems','SphylElems','ConvexElems'))
            if blocking:dump(sidecar(f),setup)
            outputs.append((key,f,origin,[list(src.materials).index(m)+1 for _,m in slots],blocking))
        groups[name]=outputs
    for stage,doc in docs.items():
        level=doc['World']['PersistentLevel'];out=[]
        for a in level['Actors']:
            if a['Name'] not in groups:
                out.append(a);continue
            materials=mesh(a).get('OverrideMaterials',[])
            for key,f,origin,slots,blocking in groups[a['Name']]:
                b=deepcopy(a);b['Name']=key
                b['Components'][0]['Properties']['Transform']['Location']=dict(zip('XYZ',origin))
                mesh(b)['Properties'].update(StaticMesh=f.relative_to(PROJECT).as_posix(),bBlockComponent=blocking)
                b['Properties']['bActorEnableCollision']=blocking
                mesh(b)['OverrideMaterials']=[{}]+[deepcopy(materials[i]) if i<len(materials) else {} for i in slots]
                out.append(b)
        assert len(out)==len({a['Name'] for a in out})
        level['Actors']=out
        dump(PROJECT/f'Content/Scenes/Test_C_Campus_{stage}.scene',doc)
    print(dict(stats),'source batches',len(groups))


if __name__=='__main__':
    main()
