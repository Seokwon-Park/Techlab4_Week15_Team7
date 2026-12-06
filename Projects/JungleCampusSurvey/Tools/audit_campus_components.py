"""Inventory the live scene assets, their mesh islands and collision ownership."""

from collections import Counter
import json
import sys

from restore_nest_planting import PROJECT, SCENES, read_json, sidecar
from verify_scene import asset_path


def inventory(name):
    return {a['Name']: a for a in read_json(PROJECT/f'Content/Scenes/Test_C_Campus_{name}.scene')
            ['World']['PersistentLevel']['Actors']}


def signature(a):
    return (a['Properties'].get('bActorEnableCollision'), tuple(
        (c['Class'],c['Properties'].get('StaticMesh'),c['Properties'].get('bBlockComponent'),
         c['Properties'].get('bSimulatePhysics'),c['Properties'].get('Transform'),c['Properties'].get('BoxExtent'))
        for c in a['Components']))


def islands(path):
    verts,parents,faces=[],[],[]
    material=''
    def root(i):
        while parents[i]!=i:
            parents[i]=parents[parents[i]]
            i=parents[i]
        return i
    with path.open(encoding='ascii') as stream:
        for row in stream:
            if row.startswith('v '):
                y,z,nx=map(float,row.split()[1:4]); verts.append((-nx,y,z));parents.append(len(parents))
            elif row.startswith('usemtl '):
                material=row.split()[1]
            elif row.startswith('f '):
                ids=[int(v.split('/')[0]) for v in row.split()[1:]]
                ids=[v-1 if v>0 else len(verts)+v for v in ids]
                r=root(ids[0])
                for n in ids[1:]:parents[root(n)]=r
                faces.append((ids[0],material))
    groups={}
    for vertex,mat in faces:
        groups.setdefault(root(vertex),[[],set()])[1].add(mat)
    for i,v in enumerate(verts):
        r=root(i)
        if r in groups:groups[r][0].append(v)
    return [{'bounds':[(min(r),max(r)) for r in zip(*v)],'materials':sorted(m),'vertices':len(v)} for v,m in groups.values()]


def main():
    survey=inventory('Survey'); all_meshes={}; actors={}; differences={}
    scope=(*SCENES,'Primitive','Stage01','Stage02','Stage03','Stage04') if '--compare-scenes' in sys.argv else ('Survey',)
    for scene in scope:
        world=survey if scene=='Survey' else inventory(scene)
        differences[scene]={'scene_only':sorted(world.keys()-survey.keys()),'survey_only':sorted(survey.keys()-world.keys()),
                            'changed':sorted(n for n in world.keys()&survey.keys() if signature(survey[n])!=signature(world[n]))}
        if scene=='Survey' or scene=='Primitive':
            actors[scene]={}
        for name,a in world.items():
            references=[]
            for c in a['Components']:
                p=c['Properties']; ref=p.get('StaticMesh') or p.get('SkeletalMesh')
                if ref and ref.lower().endswith('.obj'):
                    path=asset_path(ref); key=path.relative_to(PROJECT).as_posix()
                    if key not in all_meshes:
                        f=sidecar(path); body=read_json(f) if f.exists() else {}
                        all_meshes[key]={'islands':islands(path),'shapes':{k:len(body.get(k,[])) for k in ('BoxElems','SphereElems','SphylElems','ConvexElems')}}
                    references.append((key,p.get('bVisible',True),p.get('bBlockComponent',False)))
                elif ref:
                    references.append((ref,p.get('bVisible',True),p.get('bBlockComponent',False)))
            if scene in actors:
                actors[scene][name]={'class':a['Class'],'folder':a['Properties'].get('FolderPath',''),'references':references,
                                     'actor_collision':a['Properties'].get('bActorEnableCollision'),
                                     'explicit_boxes':sum(c['Class']=='UBoxComponent' for c in a['Components'])}
        diff=differences[scene];print(scene,len(world),{k:len(v) for k,v in diff.items()})
    report=PROJECT.parent/'Cache/CampusSemanticInventory.json'
    report.write_text(json.dumps({'actors':actors,'meshes':all_meshes,'differences':differences},ensure_ascii=False,separators=(',',':')),encoding='utf-8')
    print('OBJ meshes',len(all_meshes),'connected islands',sum(len(m['islands']) for m in all_meshes.values()))
    for scene,records in actors.items():
        print(scene,Counter(a['class'] for a in records.values()).most_common())
    print(report)


if __name__=='__main__':
    main()
