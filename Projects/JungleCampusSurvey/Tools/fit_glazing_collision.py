"""Give fixed glazing thin box collision without bridging door openings."""

from math import atan2, degrees, hypot
from pathlib import Path

from build_stage_worlds import PROFILES, STAGES, write_json
from check_interiors import CollisionIndex, dot, plan_point, world_transform
from fit_grade_collision import bounds, panels
from hitori_scene import vec
from verify_scene import PROJECT, SCENE_PATH, asset_path, read_json, read_obj


def is_glazing(actor, entry):
    return actor["Properties"].get("FolderPath", "").startswith(("Base Camp/", "Nest Camp/")) and any(
        "/Glazing/" in slot.get("Asset", slot.get("Base", "")) for slot in entry.get("OverrideMaterials", [])
    )


def fit(a, entry, physical, path):
    mesh = read_obj(path, set(), {})
    native = [(-w,u,v) for u,v,w in mesh.vertices]
    origin, axes, scale = world_transform(entry,{c["Name"]:c for c in a["Components"]},{})
    assert scale == (1,1,1), a["Name"]
    folder = a["Properties"]["FolderPath"].split("/")[0]
    shapes = []
    for indices, faces in panels(mesh):
        edges = [(native[j][0]-native[i][0],native[j][1]-native[i][1])
                 for face in faces for i,j in zip(face,(*face[1:],face[0]))]
        x,y = max(edges,key=lambda edge:hypot(*edge))
        length = hypot(x,y)
        if length < .01:
            continue
        tangent, normal = (x/length,y/length,0),(-y/length,x/length,0)
        direction = (tangent,normal,(0,0,1))
        points = [native[i] for i in indices]
        sizes = bounds([tuple(dot(row,p) for row in direction) for p in points])
        if min(hi-lo for lo,hi in sizes) < .001:
            continue
        position = tuple(sum(axis[i]*(lo+hi)*.5 for axis,(lo,hi) in zip(direction,sizes))
                         for i in range(3))
        size = tuple(hi-lo for lo,hi in sizes)
        centre = plan_point(tuple(v+dot(row,position) for v,row in zip(origin,axes)))
        directions = [plan_point(tuple(dot(row,d) for row in axes)) for d in direction]
        across = max(range(2), key=lambda i:abs(directions[1][i]))
        probe_width = .09 + size[1]*.5
        samples = [tuple(v+along*size[0]*axis+up*size[2]*vert
                         for v,axis,vert in zip(centre,directions[0],directions[2]))
                   for along in (-.34,0,.34) for up in (-.30,.30)]
        if all(physical.hits(across,p,p[across]-probe_width,p[across]+probe_width,folder) for p in samples):
            continue
        shapes.append({"Center":vec(position),
                       "Rotation":vec((0,degrees(atan2(y,x)),0),("Pitch","Yaw","Roll")), **vec(size)})
    return shapes


def main():
    paths = [SCENE_PATH, *(PROJECT / STAGES / f"Test_C_Campus_{n}.scene" for n,*_ in PROFILES[4:])]
    assets = {}
    for index, scene_path in enumerate(paths):
        data = read_json(scene_path)
        actors = data["World"]["PersistentLevel"]["Actors"]
        physical = CollisionIndex(actors,{},("Base Camp","Nest Camp")) if index == 0 else None
        added = 0
        for actor in actors:
            for entry in actor["Components"]:
                props = entry["Properties"]
                if entry["Class"] != "UStaticMeshComponent" or not props.get("StaticMesh","").endswith(".obj"):
                    continue
                path = asset_path(props["StaticMesh"])
                if path not in assets:
                    if index != 0 or not is_glazing(actor,entry):
                        continue
                    assets[path] = fit(actor,entry,physical,path)
                    if assets[path]:
                        write_json(Path(str(path)+".bodysetup").relative_to(PROJECT), {
                            "Properties":{}, "BoneName":"", "PhysicsType":0, "bOverrideMass":False,
                            "MassInKgOverride":0, "Friction":.5, "Restitution":.1,
                            "BoxElems":assets[path], "SphereElems":[], "SphylElems":[],
                        })
                if assets[path]:
                    props["bBlockComponent"] = True
                    actor["Properties"]["bActorEnableCollision"] = True
                    added += len(assets[path])
        write_json(scene_path.relative_to(PROJECT),data)
        print(scene_path.name, added, "glazing boxes")


if __name__ == "__main__":
    main()
