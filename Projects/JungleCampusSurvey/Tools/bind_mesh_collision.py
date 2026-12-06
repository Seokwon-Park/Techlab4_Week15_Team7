"""Bind the survey's authored box shapes to visible static meshes for preview movement."""

from collections import defaultdict
from math import asin, atan2, degrees
from pathlib import Path

from build_stage_worlds import PROFILES, STAGES, write_json
from check_interiors import IDENTITY, world_transform
from hitori_scene import vec
from verify_scene import PROJECT, SCENE_PATH, asset_path, read_json


FLOOR_ANCHORS = {
    "Base_collision_018":"Road_arrival_stone_deck",
    "Base_collision_019":"Upper_court_paving",
    "Base_collision_020":"Court_stair_folded_concrete_flight",
}
ZONES = ("Base Camp", "Nest Camp", "Site")


def boxes(actor):
    if actor["Properties"].get("bActorEnableCollision"):
        return [c for c in actor["Components"] if c["Class"]=="UBoxComponent"
                and c["Properties"].get("bBlockComponent")]
    return []


def actor_transform(actor, entry):
    return world_transform(entry, {c["Name"]:c for c in actor["Components"]}, {})


def mesh_bounds(path, origin):
    low, high = [float("inf")]*3,[float("-inf")]*3
    with path.open(encoding="ascii") as stream:
        for line in stream:
            if line.startswith("v "):
                u,v,w = map(float,line.split()[1:4])
                for i, coordinate in enumerate((-w,u,v)):
                    low[i] = min(low[i], origin[i]+coordinate)
                    high[i] = max(high[i], origin[i]+coordinate)
    return tuple(zip(low,high))


def candidates(actors):
    result = {}
    for a in actors:
        folder = a["Properties"]["FolderPath"]
        if folder.split("/")[0] not in ZONES:
            continue
        visible = [c for c in a["Components"] if c["Class"]=="UStaticMeshComponent"
                   and c["Properties"].get("bVisible",True) and not c["Properties"].get("bHiddenInGame")]
        if len(visible)!=1:
            continue
        mesh = visible[0]
        props = mesh["Properties"]
        if not props.get("StaticMesh","").endswith(".obj") or props.get("bSimulatePhysics"):
            continue
        origin, axes, scale = actor_transform(a,mesh)
        if axes!=IDENTITY or scale!=(1,1,1):
            continue
        path = asset_path(props["StaticMesh"])
        result[a["Name"]] = (folder,origin,path,mesh_bounds(path,origin))
    return result


def source_folder(folder):
    if folder.startswith("Nest Camp/Collision/"):
        section = folder.removeprefix("Nest Camp/Collision/")
        return "Nest Camp" if section=="Envelope" else "Nest Camp/"+section
    return folder.removesuffix("/Collision")


def eligible(folder, anchors):
    while folder.split("/")[0] in ZONES:
        choices = [(name,data) for name,data in anchors.items()
                   if data[0]==folder or data[0].startswith(folder+"/")]
        if choices or "/" not in folder:
            return choices
        folder = folder.rpartition("/")[0]
    return []


def proximity(origin, size, bounds):
    distance, middle = 0.,0.
    for value,half,(low,high) in zip(origin,size,bounds):
        distance += max(low-value-half,value-half-high,0.)**2
        middle += (value-(low+high)*.5)**2
    return distance,middle


def rehome(actors):
    anchors = candidates(actors)
    assigned = defaultdict(list)
    for source in actors:
        folder = source["Properties"]["FolderPath"]
        shapes = boxes(source)
        if not shapes or folder.split("/")[0] not in ZONES:
            continue
        name = source["Name"]
        target = FLOOR_ANCHORS.get(name,name)
        choices = [] if target in anchors else eligible(source_folder(folder),anchors)
        if target not in anchors and not choices:
            raise ValueError(f"No visible static mesh for {name}: {folder}")
        for component in shapes:
            origin, axes, scale = actor_transform(source,component)
            extent = component["Properties"]["BoxExtent"]
            half = tuple(extent[k]*abs(s) for k,s in zip("XYZ",scale))
            if target in anchors:
                dest = target
            else:
                dest,_ = min(choices,key=lambda item:proximity(origin,half,item[1][3]))
            anchor_origin = anchors[dest][1]
            pitch = degrees(asin(max(-1.,min(1.,-axes[2][0]))))
            yaw = degrees(atan2(axes[1][0],axes[0][0]))
            roll = degrees(atan2(axes[2][1],axes[2][2]))
            assigned[dest].append({
                "Center":vec(tuple(a-b for a,b in zip(origin,anchor_origin))),
                "Rotation":vec((pitch,yaw,roll),("Pitch","Yaw","Roll")),
                **vec(tuple(2*v for v in half)),
            })
    return anchors,assigned


def write_setup(path, shapes, shared):
    current = Path(str(path)+".bodysetup")
    if current.is_file():
        setup = read_json(current)
    else:
        setup = {"Properties":{},"BoneName":"","PhysicsType":0,"bOverrideMass":False,
                 "MassInKgOverride":0,"Friction":.5,"Restitution":.1,
                 "BoxElems":[],"SphereElems":[],"SphylElems":[]}
    if shared:
        clone = path.with_stem(path.stem+"_"+shared)
        clone.write_bytes(path.read_bytes())
        path = clone
    if setup.get("ConvexElems"):
        raise ValueError(f"Unsupported convex sidecar: {path}")
    setup["BoxElems"].extend(shapes)
    write_json(Path(str(path)+".bodysetup").relative_to(PROJECT),setup)
    return path.relative_to(PROJECT).as_posix()


def main():
    paths = [SCENE_PATH, *(PROJECT/STAGES/f"Test_C_Campus_{n}.scene" for n,*_ in PROFILES[4:])]
    original = read_json(paths[0])["World"]["PersistentLevel"]["Actors"]
    anchors, assigned = rehome(original)
    if not assigned:
        print("No separate survey boxes to move")
        return
    usage = defaultdict(int)
    for _,_,asset,_ in anchors.values():
        usage[asset] += 1
    updated = {name:write_setup(anchors[name][2],shapes,name if usage[anchors[name][2]]>1 else "")
               for name,shapes in assigned.items()}
    for path in paths:
        data = read_json(path)
        actors = data["World"]["PersistentLevel"]["Actors"]
        retained = []
        for a in actors:
            folder = a["Properties"]["FolderPath"]
            name = a["Name"]
            moved = boxes(a) if folder.split("/")[0] in ZONES else []
            if moved:
                a["Components"] = [c for c in a["Components"] if c not in moved]
                if len(a["Components"])==1 and a["Class"]=="AActor":
                    continue
            if name in updated:
                original_path = anchors[name][2]
                render = next(c for c in a["Components"] if c["Class"]=="UStaticMeshComponent"
                              and asset_path(c["Properties"]["StaticMesh"])==original_path)
                render["Properties"].update(StaticMesh=updated[name],bBlockComponent=True)
                a["Properties"]["bActorEnableCollision"] = True
            retained.append(a)
        actors[:] = retained
        write_json(path.relative_to(PROJECT),data)
        print(path.name, f"{sum(map(len,assigned.values()))} boxes on {len(updated)} meshes",flush=True)


if __name__ == "__main__":
    main()
