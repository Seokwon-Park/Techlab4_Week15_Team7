"""Consolidate floor collision and deepen the concealed side of basement walls."""

from pathlib import Path

from build_stage_worlds import PROFILES, STAGES, write_json
from check_interiors import world_transform
from hitori_scene import vec
from verify_scene import PROJECT, SCENE_PATH, asset_path, read_json


FLOORS = {
    "Structural_floor_B1": ("Base_collision_000", .60),
    "Structural_floor_1F": ("Base_collision_006", .45),
    "Nest_01_1F_floor_plate": ("Nest_Collision_Floor_1", .45),
}
BURIED_WALL_DEPTH = .90
SUFFIX = "_Reinforced"


def mesh_record(actor):
    return next(c for c in actor["Components"] if c["Class"] == "UStaticMeshComponent")


def mesh_origin(actor, entry):
    entries = {c["Name"]:c for c in actor["Components"]}
    origin, axes, scale = world_transform(entry,entries,{})
    assert axes == ((1,0,0),(0,1,0),(0,0,1)) and scale == (1,1,1), actor["Name"]
    return origin


def body_box(center, size):
    return {"Center":vec(center),"Rotation":vec((0,0,0),("Pitch","Yaw","Roll")),**vec(size)}


def install_setup(document, path, shapes):
    write_json(Path(str(path)+".bodysetup").relative_to(PROJECT),{
        "Properties":{}, "BoneName":"", "PhysicsType":0, "bOverrideMass":False,
        "MassInKgOverride":0, "Friction":.5, "Restitution":.1,
        "BoxElems":shapes, "SphereElems":[], "SphylElems":[],
    })
    document["Properties"]["bActorEnableCollision"] = True
    entry = mesh_record(document)
    entry["Properties"]["StaticMesh"] = path.relative_to(PROJECT).as_posix()
    entry["Properties"]["bBlockComponent"] = True


def modify_vertices(source, change):
    updated = source.with_stem(source.stem+SUFFIX)
    lines = source.read_text(encoding="ascii").splitlines()
    points = [tuple(map(float,line.split()[1:4])) for line in lines if line.startswith("v ")]
    vertices = iter(change(points))
    for index,line in enumerate(lines):
        if line.startswith("v "):
            lines[index] = "v " + " ".join(f"{v:.6f}" for v in next(vertices))
    updated.write_text("\n".join(lines)+"\n",encoding="ascii")
    Path(str(updated)+".bin").unlink(missing_ok=True)
    return updated


def expand_wall(actor):
    entry = mesh_record(actor)
    source = asset_path(entry["Properties"]["StaticMesh"])
    origin = mesh_origin(actor,entry)
    expanded = []

    def change(points):
        # OBJ X is the plan's X; OBJ Z is the negative plan Y.
        limits = [(min(v),max(v)) for v in zip(*points)]
        axis = min((0,2),key=lambda i:limits[i][1]-limits[i][0])
        lo,hi = limits[axis]
        extent = hi-lo
        assert abs(extent-.30)<.002,(actor["Name"],extent)
        if axis == 0:
            inward_is_low = origin[1] > 0
        else:
            inward_is_low = origin[0] < -50
        old = lo if inward_is_low else hi
        sign = -1 if inward_is_low else 1
        distance = BURIED_WALL_DEPTH-extent
        expanded.extend(tuple(p+sign*distance if i==axis and abs(p-old)<.001 else p
                              for i,p in enumerate(point)) for point in points)
        return expanded

    result = modify_vertices(source,change)
    native = [(-w,u,v) for u,v,w in expanded]
    ranges = [(min(v),max(v)) for v in zip(*native)]
    shapes = [body_box(tuple((a+b)*.5 for a,b in ranges),tuple(b-a for a,b in ranges))]
    install_setup(actor,result,shapes)
    return result,shapes


def weld_floor_rectangles(rectangles):
    # Join rectangles along coincident edges while keeping the stairwell and
    # courtyard omissions. The basement's angled strip boxes stay separate.
    for along in (0,1,0):
        across = 1-along
        strips = {}
        for rect in rectangles:
            strips.setdefault(rect[2*across:2*across+2]+rect[4:],[]).append(rect)
        joined = []
        for strip in strips.values():
            strip.sort(key=lambda r:r[2*along])
            current = list(strip[0])
            for rect in strip[1:]:
                if rect[2*along] <= current[2*along+1]+.0005:
                    current[2*along+1] = max(current[2*along+1],rect[2*along+1])
                else:
                    joined.append(tuple(current))
                    current = list(rect)
            joined.append(tuple(current))
        rectangles = joined
    return rectangles


def floor_setup(actor, proxy, selected, thickness):
    entry = mesh_record(actor)
    source = asset_path(entry["Properties"]["StaticMesh"])
    origin = mesh_origin(actor,entry)
    workspace = {c["Name"]:c for c in proxy["Components"]}
    rectangles = []
    for c in selected:
        center, orientation, scale = world_transform(c,workspace,{})
        assert orientation == ((1,0,0),(0,1,0),(0,0,1)) and scale == (1,1,1), c["Name"]
        a,b,z = (center[i]-origin[i] for i in range(3))
        e = c["Properties"]["BoxExtent"]
        top = round(z+e["Z"],5)
        rectangles.append(tuple(round(v,5) for v in (a-e["X"],a+e["X"],b-e["Y"],b+e["Y"],top-thickness,top)))
    assert rectangles, actor["Name"]
    shapes = [body_box(((a+b)*.5,(c+d)*.5,(lo+hi)*.5),(b-a,d-c,hi-lo))
              for a,b,c,d,lo,hi in weld_floor_rectangles(rectangles)]
    if actor["Name"]=="Structural_floor_B1":
        def deepen(points):
            top = max(v for _,v,_ in points)
            old_bottom = min(v for _,v,_ in points)
            return [(u,top-thickness if abs(v-old_bottom)<.001 else v,w) for u,v,w in points]

        source = modify_vertices(source,deepen)
    install_setup(actor,source,shapes)
    return source,shapes


def close_east_sill_gap(actors):
    exterior = actors.get("Base_collision_010")
    if exterior is None:
        return
    sill = next(c for c in exterior["Components"] if c["Name"]=="Box_0093")
    props = sill["Properties"]
    transform = props["Transform"]
    extent = props["BoxExtent"]
    top = transform["Location"]["Z"]+extent["Z"]
    if top < .35:
        extra = (.35-top)/2
        transform["Location"]["Z"] += extra
        extent["Z"] += extra


def main():
    paths = [SCENE_PATH, *(PROJECT/STAGES/f"Test_C_Campus_{n}.scene" for n,*_ in PROFILES[4:])]
    floor_assets,wall_assets = {},{}
    for path in paths:
        data = read_json(path)
        entries = data["World"]["PersistentLevel"]["Actors"]
        actors = {a["Name"]:a for a in entries}
        for name,(proxy_name,thickness) in FLOORS.items():
            actor = actors[name]
            proxy = actors.get(proxy_name)
            if name in floor_assets:
                install_setup(actor,*floor_assets[name])
            elif proxy is not None:
                picked = [c for c in proxy["Components"] if c["Class"]=="UBoxComponent"
                          and (not name.startswith("Nest_") or c["Name"].startswith("Floor slab "))]
                floor_assets[name] = floor_setup(actor,proxy,picked,thickness)
            if proxy is not None:
                if name.startswith("Nest_"):
                    proxy["Components"] = [c for c in proxy["Components"] if not c["Name"].startswith("Floor slab ")]
                else:
                    entries.remove(proxy)
        for name,actor in actors.items():
            if not name.startswith("00_B1_Foundation_Detail_"):
                continue
            if name in wall_assets:
                install_setup(actor,*wall_assets[name])
            elif SUFFIX not in mesh_record(actor)["Properties"]["StaticMesh"]:
                wall_assets[name] = expand_wall(actor)
        if "Base_collision_001" in actors:
            entries.remove(actors["Base_collision_001"])
        close_east_sill_gap(actors)
        write_json(path.relative_to(PROJECT),data)
        print(path.name,flush=True)


if __name__ == "__main__":
    main()
