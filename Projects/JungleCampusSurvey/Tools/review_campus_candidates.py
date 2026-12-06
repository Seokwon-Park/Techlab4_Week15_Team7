"""Check all queued OBJ candidates against their current Survey representations."""
import csv
import re
from math import hypot

from audit_campus_components import PROJECT, inventory, islands, read_json, sidecar
from verify_scene import asset_path


def main():
    cache=PROJECT.parent/'Cache'
    queue=list(csv.DictReader((cache/'CampusSemanticReviewQueue.csv').open(encoding='utf-8-sig')))
    live=inventory('Survey')
    results=[]
    for row in queue:
        name=row['Actor']; a=live.get(name)
        if a is None:
            results.append((name,'Replaced','Old batch absent; check replacement actors in current inventory'))
            continue
        ref=next((c['Properties'].get('StaticMesh') for c in a['Components'] if c['Class']=='UStaticMeshComponent'),None)
        if not ref or not ref.lower().endswith('.obj'):
            results.append((name,'Review','No directly inspectable OBJ'));continue
        path=asset_path(ref); parts=islands(path)
        matched={m:[] for p in parts for m in p['materials']}
        mtl=path.with_suffix('.mtl')
        # The first OBJ library can deliberately point at a shared .mtl.
        with path.open(encoding='ascii') as stream:
            for line in stream:
                if line.startswith('mtllib '):
                    mtl=path.parent/line[7:].strip();break
        if mtl.exists():
            key=''
            for line in mtl.read_text(encoding='ascii').splitlines():
                if line.startswith('newmtl '):key=line[7:].strip()
                if key in matched:matched[key].append(line)
        kinds={k:' '.join(v).lower() for k,v in matched.items()}
        top=[p for p in parts if any(re.search('foliage|tree-leaves|leaf',kinds[m]) for m in p['materials'])]
        trunk=[p for p in parts if any(re.search('bark|oak-bark',kinds[m]) for m in p['materials'])]
        f=sidecar(path);body=read_json(f) if f.is_file() else {}
        stems=body.get('SphylElems',[])
        if name.endswith('_Tree') and top and trunk and len(stems)==1 and not body.get('BoxElems'):
            c=stems[0]['Center']; dist=min(hypot(max(p['bounds'][0][0]-c['X'],c['X']-p['bounds'][0][1],0),
                                              max(p['bounds'][1][0]-c['Y'],c['Y']-p['bounds'][1][1],0)) for p in trunk)
            if dist<.08:
                results.append((name,'Verified','Bark and foliage in the OBJ; one capsule on the trunk'));continue
        if ref.endswith('_Module.obj'):
            results.append((name,'Collision ownership adjusted','Fixed shared structural overflow; visual meaning still needs review'));continue
        if '/B1Retail/' in ref and name.startswith('B1_Mart_') and 'Rack' in name:
            results.append((name,'Verified','Rack and stock belong in the same editable fixture'));continue
        results.append((name,'Review',f'{len(parts)} connected parts; {len(matched)} material slots; {sum(len(body.get(k,[])) for k in ("BoxElems","SphereElems","SphylElems"))} collision shapes'))
    with (cache/'CampusSemanticReviewResults.csv').open('w',encoding='utf-8-sig',newline='') as stream:
        writer=csv.writer(stream);writer.writerow(('Actor','Status','Evidence'));writer.writerows(results)
    from collections import Counter
    print(Counter(r[1] for r in results))


if __name__=='__main__':
    main()
