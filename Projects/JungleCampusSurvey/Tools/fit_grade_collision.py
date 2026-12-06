"""Fit blocking BodySetup assets to visible surfaces over the terrain cut."""

from collections import defaultdict
from math import atan, ceil, cos, degrees, floor, radians, sqrt
from pathlib import Path
import struct

from check_interiors import CollisionIndex, axis_projection, dot, local_rotation, plan_point, world_transform
from hitori_scene import vec
from verify_scene import PROJECT, SCENE_PATH, asset_path, read_json, read_obj
from build_stage_worlds import PROFILES, STAGES, write_json


FLOORS = {"Cross_Garden_Exterior_Grade",
          "West_Gate_Paved_Approach", "East_Gate_Paved_Approach"}
RETAINING_BATCH = "Connect_Garden_Transverse_Public_Court_Detail__0__0"


def panels(mesh):
    """The export shares vertices within each cell, cheek or wall panel."""
    groups = {}
    for ids, _ in mesh.faces:
        touching = {id(groups[i]): groups[i] for i in ids if i in groups}
        if touching:
            group, *others = touching.values()
            for indices, faces in others:
                group[0].update(indices)
                group[1].extend(faces)
        else:
            group = set(), []
        group[0].update(ids)
        group[1].append(ids)
        for i in group[0]:
            groups[i] = group
    return {id(group): group for group in groups.values()}.values()


def box(centre, size, pitch=0., roll=0.):
    return {"Center": vec(centre), "Rotation": vec((pitch, 0., roll), ("Pitch", "Yaw", "Roll")),
            **vec(size)}


def bounds(points):
    return [(min(v), max(v)) for v in zip(*points)]


def surface_boxes(points, faces, mesh_name):
    # The importer maps OBJ (u, v, w) to native (-w, u, v).
    # Slice a clipped cell along native X and keep each box within its footprint.
    (x0, x1), (y0, y1), (z0, z1) = bounds(points)
    selected = [axis_projection(face, 2, "", mesh_name) for face in faces]
    planes = [face for face in selected if face is not None]
    if not planes:
        return
    if z1-z0 < .0001 and all(any(abs(x-v[0])+abs(y-v[1]) < .0001 for v in points)
                              for x in (x0,x1) for y in (y0,y1)):
        yield box(((x0+x1)/2, (y0+y1)/2, z0-.06), (x1-x0, y1-y0, .12))
        return
    edges = {tuple(sorted((a,b))) for face in faces for a,b in zip(face, (*face[1:],face[0]))}
    first = planes[0]
    planar = max(abs(first.origin[2] + first.slope[0]*(x-first.origin[0])
                     + first.slope[1]*(y-first.origin[1])-z) for x,y,z in points) < .016
    cell = .90 if planar else .36
    if max(max(map(abs,p.slope)) for p in planes) > 1.1:
        cell = .22

    def side_range(x):
        ys = [a[1]+(b[1]-a[1])*(x-a[0])/(b[0]-a[0])
              for a,b in edges if a[0] < b[0] and a[0]-.00001 <= x <= b[0]+.00001]
        ys.extend(p[1] for p in points if abs(p[0]-x)<.00001)
        return min(ys), max(ys)

    rows = sorted({p[0] for p in points})
    for row_start, row_end in zip(rows, rows[1:]):
        if row_end-row_start < .002:
            continue
        ends = side_range(row_start), side_range(row_end)
        clipped = max(abs(u-v) for u,v in zip(*ends)) > .001
        n = ceil((row_end-row_start)/(.075 if clipped else cell))
        for i in range(n):
            a,b = (row_start+(row_end-row_start)*j/n for j in (i,i+1))
            lo,hi = side_range((a+b)/2)
            if hi-lo < .002:
                continue
            columns = ceil((hi-lo)/cell)
            for j in range(columns):
                width = (hi-lo)/columns
                x,y = (a+b)/2, lo+(j+.5)*width
                plane = next((p for p in planes if p.intersect(x,y) is not None), None)
                if plane is None:
                    continue
                z = plane.intersect(x,y)
                dx,dy = plane.slope
                pitch = -atan(dx)
                roll = atan(dy/sqrt(1+dx*dx))
                rotation = local_rotation(pitch,0.,roll)
                up = tuple(row[2] for row in rotation)
                thickness = .08
                centre = tuple(v-k*thickness/2 for v,k in zip((x,y,z),up))
                # Correct the projected width and bridge seams between the
                # thin boxes. Clipped edges are sampled in narrower bands.
                reach = min(.012, abs(width/cos(roll)*rotation[0][1]))
                yield box(centre, ((b-a+.002+reach)*sqrt(1+dx*dx),width/cos(roll),thickness),
                          degrees(pitch), degrees(roll))


def fit(actor, path):
    name = actor["Name"]
    mesh = read_obj(path,set(),{})
    vertices = [(-w,u,v) for u,v,w in mesh.vertices]
    pieces = []
    for indices, faces in panels(mesh):
        points = [vertices[i] for i in indices]
        if name in FLOORS:
            pieces.extend(surface_boxes(points, [tuple(vertices[i] for i in face) for face in faces], name))
        else:
            limits = bounds(points)
            sizes = tuple(b-a for a,b in limits)
            # This batch includes planting, rails and furniture. The panel
            # has a 125 mm thickness and the coping has a 36 mm thickness.
            if name == RETAINING_BATCH and not (
                len(points) == 8 and (abs(sizes[0]-.125)<.001 and abs(sizes[1]-.946)<.001
                                      or abs(sizes[2]-.036)<.001 and abs(sizes[1]-7.68)<.001)
            ):
                continue
            if name.startswith("Public_stair_stone_cheek_"):
                # Subdivide the sloping cheek so the top of the wall does
                # not float above the actual slope near either end.
                (a,b),(c,d),_ = limits
                stations = ceil((d-c)/.22)
                low0,high0 = sorted({v[2] for v in points if abs(v[1]-c)<.00001})
                low1,high1 = sorted({v[2] for v in points if abs(v[1]-d)<.00001})
                for i in range(stations):
                    t = (i+.5)/stations
                    top = (1-t)*high0+t*high1
                    bottom = (1-t)*low0+t*low1
                    pieces.append(box(((a+b)/2,c+(d-c)*t,(top+bottom)/2), (b-a,(d-c)/stations,top-bottom)))
            else:
                pieces.append(box(tuple((a+b)/2 for a,b in limits),sizes))
    if not pieces or (name == RETAINING_BATCH and len(pieces) != 9):
        raise ValueError(f"{name}: unexpected number of wall or floor shapes: {len(pieces)}")
    return pieces


def selected(name):
    return (name in FLOORS or name == RETAINING_BATCH
            or name.startswith(("Public_stair_stone_cheek_", "00_B1_Foundation_Detail_")))


def terrain_sampler(actor):
    props = actor["Properties"]
    coordinates = props["Coordinates"]
    origin = actor["Components"][0]["Properties"]["Transform"]["Location"]
    width, height = coordinates["SizeX"], coordinates["SizeY"]
    spacing, unit = coordinates["CellSize"]/100, coordinates["ZScale"]/12800
    samples = struct.unpack(f"<{width*height}H",asset_path(props["HeightmapPath"]).read_bytes())

    def height_at(x,y):
        u,v = (x-origin["X"])/spacing,(y-origin["Y"])/spacing
        i,j = floor(u),floor(v)
        a,b = u-i,v-j
        def read(col,row):
            return origin["Z"]+(samples[row*width+col]-32768)*unit
        if a >= b:
            return read(i,j)*(1-a)+read(i+1,j)*(a-b)+read(i+1,j+1)*b
        return read(i,j)*(1-b)+read(i,j+1)*(b-a)+read(i+1,j+1)*a

    return height_at


def missing_floor_support(a, entry, boxes, terrain):
    folder = a["Properties"]["FolderPath"]
    existing = CollisionIndex([a], {}, (folder,))
    entries = {entry["Name"]:entry for entry in a["Components"]}
    origin, axes, scale = world_transform(entry,entries,{})
    if tuple(scale) != (1,1,1):
        raise ValueError(f"Expected unscaled grade mesh: {a['Name']}")
    result = []
    for shape in boxes:
        pos = tuple(shape["Center"][k] for k in "XYZ")
        angles = shape["Rotation"]
        rotation = local_rotation(*(radians(angles[k]) for k in ("Pitch","Yaw","Roll")))
        for u,v in ((0,0),(-.42,-.42),(-.42,.42),(.42,-.42),(.42,.42)):
            local = tuple(p+dot(axis,(u*shape["X"],v*shape["Y"],.5*shape["Z"]))
                          for p,axis in zip(pos,rotation))
            x,y,z = tuple(p+dot(axis,local) for p,axis in zip(origin,axes))
            if z-terrain(x,y) <= .035:
                continue
            if any(abs(hi-z)<=.035 for _,hi,_ in existing.hits(2, plan_point((x,y,z)),z-.035,z+.035,folder)):
                continue
            result.append(shape)
            break
    return result


def main():
    fit_assets = {}
    written = set()
    paths = [SCENE_PATH, *(PROJECT / STAGES / f"Test_C_Campus_{n}.scene" for n,*_ in PROFILES[4:])]
    for scene_path in paths:
        document = read_json(scene_path)
        actors = document["World"]["PersistentLevel"]["Actors"]
        terrain = terrain_sampler(next(a for a in actors if a["Class"] == "ALandscape"))
        counts = defaultdict(int)
        for a in actors:
            if not selected(a["Name"]):
                continue
            comp = next(c for c in a["Components"] if c["Class"] == "UStaticMeshComponent")
            props = comp["Properties"]
            path = asset_path(props["StaticMesh"])
            if path not in fit_assets:
                shapes = fit(a,path)
                fit_assets[path] = missing_floor_support(a,comp,shapes,terrain) if a["Name"] in FLOORS else shapes
            shapes = fit_assets[path]
            sidecar = Path(str(path)+".bodysetup").relative_to(PROJECT)
            setup = {"Properties": {}, "BoneName": "", "PhysicsType": 0,
                     "bOverrideMass": False, "MassInKgOverride": 0,
                     "Friction": .5, "Restitution": .1, "SphereElems": [],
                     "BoxElems": shapes, "SphylElems": []}
            if path not in written:
                write_json(sidecar, setup)
                written.add(path)
            props["bBlockComponent"] = True
            a["Properties"]["bActorEnableCollision"] = True
            counts["floor" if a["Name"] in FLOORS else "wall"] += len(shapes)
        write_json(scene_path.relative_to(PROJECT), document)
        print(scene_path.name, dict(counts))


if __name__ == "__main__":
    main()
