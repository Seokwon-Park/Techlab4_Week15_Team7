"""Add the registered circulation cores to the finished Survey and mesh stages."""
from copy import deepcopy
from dataclasses import dataclass
from math import ceil
from pathlib import Path
from shutil import copyfile

import base
import nest
from bind_mesh_collision import IDENTITY, actor_transform
from build_stage_worlds import PROFILES, STAGES, write_json
from hitori_scene import BOX_FACES, Campus, engine_point, rgba, vec
from verify_scene import PROJECT, SCENE_PATH, asset_path, read_json


@dataclass(frozen=True)
class Stair:
    name: str
    axis: int
    entrance: float
    direction: int
    span: tuple
    run: float
    first: int
    lower_lane: int = 0
    landing: float = 1.25

    def rect(self, start, stop, cross=None):
        a, b = sorted(self.entrance + self.direction * t for t in (start, stop))
        c, d = self.span if cross is None else cross
        return (a, b, c, d) if self.axis == 0 else (c, d, a, b)

    @property
    def void(self):
        return self.rect(self.landing, self.run + 2 * self.landing)

    @property
    def lanes(self):
        a, b = self.span
        mid = (a + b) / 2
        return ((a + .04, mid - .055), (mid + .055, b - .04))


# EEP B1–4, registered to the outside walls and courtyard corners.
# The ground entry edge uses the corridor shown on each diagram.
BASE_STAIRS = (
    Stair("Street East", 1, -47.15, -1, (28.75, 32.63), 4.10, 0),
    Stair("Street West", 1, -44.30, -1, (-32.62, -29.06), 3.55, 0, 1),
    Stair("Garden East", 1, -12.85, 1, (28.40, 32.55), 3.90, 1, 1),
    Stair("Garden West", 0, -23.25, -1, (-4.92, -.61), 4.15, 1),
)
BASE_LIFTS = (
    ("Street East", (29.18, 32.25, -46.85, -44.40), (0, -1)),
    ("Street West", (-28.79, -26.18, -50.26, -47.44), (1, 1)),
)

# The furnished NEST plan puts the rear flights beside the lifts with
# treads parallel to the long wings. The wing-end rooms are perpendicular
# to the hall as shown on the upper EEPs, unlike the old copied orientation.
NEST_STAIRS = (
    Stair("Wing A End", 0, 25.30, 1, (11.10, 14.45), 4.15, 0, 1),
    Stair("Wing C End", 0, -25.32, -1, (11.10, 14.45), 4.15, 0),
    Stair("Wing A Rear", 0, 25.30, 1, (57.62, 60.98), 4.15, 0, 1),
    Stair("Wing C Rear", 0, -25.32, -1, (57.62, 60.98), 4.15, 0),
)
NEST_LIFTS = (
    ("Wing A Rear", (29.70, 32.00, 61.25, 63.37), (0, -1)),
    ("Wing C Rear", (-32.00, -29.70, 61.25, 63.37), (0, 1)),
)

CONCRETE = rgba("#C5C1B8")
TRIM = rgba("#828682")
SLAB = rgba("#BBBFB7")
FLOOR = rgba("#D4CEC2")


def prism(bounds, bottom, top):
    x0, x1, y0, y1 = bounds
    vertices = [(x, y, z) for z in (bottom, top)
                for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
    return vertices, BOX_FACES


def rectangle(cell):
    x, y = zip(*cell)
    return min(x), max(x), min(y), max(y)


def holes_at(wing, stairs, lifts, level):
    holes = [core.void for core in stairs if core.first < level]
    holes.extend(bounds for _,bounds,_ in lifts if wing=="Nest" or level>0)
    return holes


def component(actor):
    return next(comp for comp in actor["Components"] if comp["Class"] == "UStaticMeshComponent")


def write_body(actor, volumes):
    comp = component(actor)
    origin, _, _ = actor_transform(actor, comp)
    elements = []
    for (x0, x1, y0, y1), bottom, top in volumes:
        size = engine_point((x1-x0, y1-y0, top-bottom))
        if min(size) < .0001:
            raise ValueError(f"Invalid collision in {actor['Name']}: {size}")
        center = engine_point(((x0+x1)/2, (y0+y1)/2, (bottom+top)/2))
        elements.append({
            "Center": vec(tuple(a-b for a,b in zip(center,origin))),
            "Rotation": {"Pitch":0, "Yaw":0, "Roll":0},
            **vec(size),
        })
    path = Path(comp["Properties"]["StaticMesh"] + ".bodysetup")
    write_json(path, {"Properties": {}, "BoneName": "", "PhysicsType": 0,
                      "bOverrideMass": False, "MassInKgOverride": 0, "Friction": .60,
                      "Restitution": 0, "BoxElems": elements, "SphereElems": [], "SphylElems": []})


def slab(campus, name, folder, rectangles, holes, z, depth):
    cells = tuple(base.rectangular_union(rectangles, holes))
    points = list(dict.fromkeys(p for cell in cells for p in cell))
    ids = {point:i for i,point in enumerate(points)}
    faces = [tuple(ids[p] for p in reversed(cell)) for cell in cells]
    verts = [(x,y,z-depth) for x,y in points]
    uvs = [(x/2.2,y/2.2) for x,y in points]
    for a,b in base.boundary_edges(cells):
        off = len(verts)
        verts.extend([(*a,z-depth),(*b,z-depth),(*b,z),(*a,z)])
        length = ((a[0]-b[0])**2+(a[1]-b[1])**2)**.5
        uvs.extend(((0,0),(length/2.2,0),(length/2.2,depth/2.2),(0,depth/2.2)))
        faces.append((off,off+1,off+2,off+3))
    top = [(x,y,z) for x,y in points]
    cap = [tuple(ids[p] for p in cell) for cell in cells]
    campus._mesh_actor(name, [(verts,faces,SLAB),(top,cap,FLOOR)], folder, True, True,
                       uvs=uvs+[(x/2.2,y/2.2) for x,y in points])
    entry = campus.actors[-1]
    write_body(entry, [(rectangle(cell),z-depth,z) for cell in cells])
    # Hole and floor use the same conforming tiles for render and collision.
    for x0,x1,y0,y1 in holes:
        interior = ((x0+x1)/2,(y0+y1)/2)
        if any(a < interior[0] < b and c < interior[1] < d
               for a,b,c,d in map(rectangle,cells)):
            raise ValueError(f"Slab did not clear a shaft in {name}")
    return entry


def assemble(campus, name, folder, pieces):
    shapes, volumes, uvs = [], [], []
    for bounds, bottom, top, tint, block in pieces:
        verts, faces = prism(bounds,bottom,top)
        shapes.append((verts,faces,tint))
        uvs.extend(((x+y*.39)/1.8,(z+y*.72)/1.8) for x,y,z in verts)
        if block:
            volumes.append((bounds,bottom,top))
    campus._mesh_actor(name, shapes, folder, True, True, uvs=uvs)
    entry = campus.actors[-1]
    write_body(entry, volumes)
    return entry


def opening_guard(core, z):
    a,b = core.span
    land, end = core.landing, core.run + 2 * core.landing
    return [(core.rect(land,end,(a-.065,a)),z,z+1.05,TRIM,True),
            (core.rect(land,end,(b,b+.065)),z,z+1.05,TRIM,True),
            (core.rect(end,end+.065),z,z+1.05,TRIM,True)]


def stair_story(campus, wing, core, label, z, above, has_below):
    pieces = opening_guard(core,z) if has_below else []
    land, run = core.landing, core.run
    mid = z + (above-z)/2
    step_count = ceil((mid-z)/.177)
    lane_ascending = core.lanes[core.lower_lane]
    lane_return = core.lanes[1-core.lower_lane]
    for level, (lane, start, sign, top) in enumerate((
            (lane_ascending, land, 1, mid), (lane_return, land+run, -1, above))):
        low = z if level == 0 else mid
        for i in range(step_count):
            a = start + sign*run*i/step_count
            b = start + sign*run*(i+1)/step_count
            tread_z = low + (top-low)*(i+1)/step_count
            pieces.append((core.rect(min(a,b),max(a,b),lane),tread_z-.19,tread_z,CONCRETE,True))
    pieces.append((core.rect(land+run,land+run+land),mid-.20,mid,CONCRETE,True))
    # A narrow center barrier prevents falling from the return flight onto
    # the lower one without reducing either lane below capsule clearance.
    center = sum(core.span)/2
    for i in range(step_count):
        a = land + run*i/step_count
        b = land + run*(i+1)/step_count
        handrail_z = above - (above-mid)*(i+.5)/step_count + .95
        lower = above - (above-mid)*(i+1)/step_count - .15
        pieces.append((core.rect(a,b,(center-.028,center+.028)),lower,handrail_z,TRIM,True))
    return assemble(campus, f"{wing} Stair {core.name} {label}",
                    f"{wing} Camp/{label}/Vertical circulation/Stairs",pieces)


def stair_guard(campus, wing, core, label, z):
    a,b = core.lanes[core.lower_lane]
    land = core.landing
    return assemble(campus, f"{wing} Stair {core.name} upper guard {label}",
                    f"{wing} Camp/{label}/Vertical circulation/Stairs",
                    [*opening_guard(core,z),(core.rect(land-.10,land-.01,(a,b)),z,z+1.05,TRIM,True)])


def shaft(campus, wing, name, bounds, door, label, z, next_z):
    x0,x1,y0,y1 = bounds
    walls = [(x0-.16,x0,y0-.16,y1+.16),(x1,x1+.16,y0-.16,y1+.16),
             (x0,x1,y0-.16,y0),(x0,x1,y1,y1+.16)]
    axis,direction = door
    index = axis*2 + int(direction>0)
    panel = list(walls.pop(index))
    center = (x0+x1)/2 if axis == 1 else (y0+y1)/2
    cross = 2 if axis == 0 else 0
    width = 1.15
    lo,hi = panel.copy(),panel.copy()
    lo[cross+1],hi[cross] = center-width/2,center+width/2
    walls.extend((lo,hi))
    panel[cross:cross+2] = (center-width/2,center+width/2)
    pieces = [(r,z-.26,next_z,CONCRETE,True) for r in walls]
    pieces.append((tuple(panel),z+2.14,next_z,CONCRETE,True))
    # The split front remains solid over the shaft opening.
    left,right = panel.copy(),panel.copy()
    left[cross+1],right[cross] = center-.008,center+.008
    pieces.extend((tuple(r),z-.025,z+2.14,TRIM,True) for r in (left,right))
    return assemble(campus,f"{wing} Lift {name} {label}",
                    f"{wing} Camp/{label}/Vertical circulation/Lifts",pieces)


BUILDINGS = (
    ("Base",BASE_STAIRS,BASE_LIFTS,(base.B1_Z,0,3.55,7.10,10.65),base.LABELS[:5]),
    ("Nest",NEST_STAIRS,NEST_LIFTS,nest.HEIGHTS,("01 1F","02 2F","03 3F","04 4F")),
)


def layout():
    campus = Campus()
    for wing, stairs, lifts, elevations, labels in BUILDINGS:
        slabs, structures = {}, []
        for level,(label,z) in enumerate(zip(labels,elevations)):
            holes = holes_at(wing,stairs,lifts,level)
            if (wing=="Base" and level>0) or wing=="Nest":
                if wing=="Base":
                    old = f"Structural_floor_{level}F"
                    rectangles = tuple(map(rectangle,base.structural_floor_cells(level)))
                    depth, section = .27, "Slabs"
                else:
                    old = f"Nest_{label.replace(' ','_')}_floor_plate"
                    inset = .38 if level==0 else .17
                    # Existing NEST exterior and courtyard seats.
                    rectangles = tuple(map(rectangle,base.rectangular_union(
                        ((nest.LEFT+inset,nest.RIGHT-inset,nest.MOUTH+inset,nest.REAR-inset),),
                        ((nest.COURT_LEFT-inset,nest.COURT_RIGHT+inset,nest.MOUTH+inset,nest.COURT_REAR+inset),))))
                    depth, section = .24, "Floor Plates"
                entry=slab(campus,old+" Circulation",f"{wing} Camp/{label}/{section}",rectangles,holes,z,depth)
                slabs[old]=entry
            for core in stairs:
                if level >= core.first:
                    if level+1 < len(elevations):
                        structures.append(stair_story(campus,wing,core,label,z,elevations[level+1],core.first<level))
                    else:
                        structures.append(stair_guard(campus,wing,core,label,z))
            for name,bounds,door in lifts:
                ceiling=elevations[level+1] if level+1<len(elevations) else z+3.20
                structures.append(shaft(campus,wing,name,bounds,door,label,z,ceiling))
        yield slabs,structures


def touches(first, second):
    return min(first[1],second[1])-max(first[0],second[0])>.002 and min(first[3],second[3])-max(first[2],second[2])>.002


def clip_duplicate_slab_bodies(actors, slabs):
    # The legacy collision migration attached some duplicate slab boxes to
    # nearby ceilings and interior finishes. Clear the shafts in those too.
    cuts = {wing: [(z,holes_at(wing,stairs,lifts,i))
                  for i,z in enumerate(elevations) if i or wing=="Nest"]
            for wing,stairs,lifts,elevations,_ in BUILDINGS}
    for entry in actors:
        if entry["Name"] in slabs:
            continue
        folder = entry["Properties"]["FolderPath"]
        wing = folder.split(" Camp/")[0]
        if wing not in cuts or "/Vertical circulation/" in folder or folder.endswith("/Interior/Stairs"):
            continue
        for comp in entry["Components"]:
            props = comp["Properties"]
            path = props.get("StaticMesh","")
            if not path.endswith(".obj") or not props.get("bBlockComponent") or path.endswith("_ShaftClear.obj"):
                continue
            origin, axes, scale = actor_transform(entry,comp)
            if axes!=IDENTITY or scale!=(1,1,1):
                continue
            mesh = asset_path(path)
            sidecar = Path(str(mesh)+".bodysetup")
            if not sidecar.is_file():
                continue
            setup = read_json(sidecar)
            kept,changed = [],False
            for shape in setup.get("BoxElems",()):
                x,y,z = engine_point(tuple(origin[i]+shape["Center"][a] for i,a in enumerate("XYZ")))
                thickness = .27 if wing=="Base" else .24
                holes = next((h for level,h in cuts[wing] if abs(level-z-thickness/2)<.004),())
                angle = shape["Rotation"]
                yaw = round(angle["Yaw"]/90)
                if (not holes or abs(shape["Z"]-thickness)>.004 or abs(angle["Yaw"]-yaw*90)>.01
                        or abs(angle["Roll"])+abs(angle["Pitch"])>.01):
                    kept.append(shape)
                    continue
                xsize,ysize = ((shape["X"],shape["Y"]) if yaw%2 else (shape["Y"],shape["X"]))
                rect = (x-xsize/2,x+xsize/2,y-ysize/2,y+ysize/2)
                local_holes = [h for h in holes if touches(rect,h)]
                if not local_holes:
                    kept.append(shape)
                    continue
                changed = True
                for cell in base.rectangular_union((rect,),local_holes):
                    a,b,c,d = rectangle(cell)
                    at = engine_point(((a+b)/2,(c+d)/2,z))
                    kept.append(dict(shape, Center=vec(tuple(p-q for p,q in zip(at,origin))),
                                     Rotation={"Pitch":0,"Yaw":0,"Roll":0}, X=d-c,Y=b-a))
            if changed:
                setup["BoxElems"] = kept
                version = mesh.with_stem(mesh.stem+"_ShaftClear")
                copyfile(mesh,version)
                if mesh.with_suffix(".mtl").is_file():
                    copyfile(mesh.with_suffix(".mtl"),version.with_suffix(".mtl"))
                write_json(Path(str(version)+".bodysetup").relative_to(PROJECT),setup)
                props["StaticMesh"] = version.relative_to(PROJECT).as_posix()


def main():
    slabs, additions = {}, []
    for replacements, structures in layout():
        slabs.update(replacements)
        additions.extend(structures)
    paths=[SCENE_PATH,*(PROJECT/STAGES/f"Test_C_Campus_{name}.scene" for name,*_ in PROFILES[4:])]
    new_names={a["Name"] for a in additions}
    for path in paths:
        data=read_json(path)
        actors=data["World"]["PersistentLevel"]["Actors"]
        clip_duplicate_slab_bodies(actors,slabs)
        by_name={a["Name"]: a for a in actors}
        for name, replacement in slabs.items():
            previous=by_name[name]
            current=component(previous)
            mesh=component(replacement)
            previous["Components"][0]["Properties"]["Transform"] = deepcopy(
                replacement["Components"][0]["Properties"]["Transform"])
            current["Properties"]["StaticMesh"]=mesh["Properties"]["StaticMesh"]
            current["Properties"]["bBlockComponent"]=True
            previous["Properties"]["bActorEnableCollision"]=True
        keep=[a for a in actors if a["Name"] not in new_names and not (
              a["Properties"]["FolderPath"].startswith("Nest Camp/")
              and a["Properties"]["FolderPath"].endswith("/Interior/Stairs"))]
        concrete=component(by_name["Structural_floor_1F"]).get("OverrideMaterials", [])
        for a in deepcopy(additions):
            if concrete and len(concrete)>1:
                component(a)["OverrideMaterials"]=[{},deepcopy(concrete[1]),{}]
            keep.append(a)
        actors[:]=keep
        write_json(path.relative_to(PROJECT),data)
        print(path.name, f"{len(slabs)} cut slabs and {len(additions)} stair/lift actors")


if __name__ == "__main__":
    main()
