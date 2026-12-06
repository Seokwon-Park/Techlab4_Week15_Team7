"""Restore the four authored NEST planting surfaces and seat their vegetation."""

from collections import Counter
from copy import deepcopy
import json
from math import atan, ceil, cos, degrees, floor, hypot, sin, sqrt
from pathlib import Path
import re
from statistics import median
import struct

from check_foundation import Surface
from check_interiors import local_rotation
from hitori_scene import MODELS, actor, cross, scene_component, sub, unit, vec
from verify_scene import PROJECT, asset_path, read_json
from fit_railing_collision import SCENES, dump


FOLDER = "Site/Connect Garden/NEST"
SUFFIX = "_NestRestored"
COLLISION_DEPTH = .16
# Authored origins from site_ground.residence_garden, before the scene Z edits.
ORIGINAL_CLUMP_Z = (-.1288, -.9753, -.4370, -1.6981)
AXES = "XYZ"
MODEL_DIR = PROJECT / MODELS
BED = re.compile(r"Garden_Bed_(\d+)_(Plant|Tree)_(\d+)")
MARGIN = re.compile(r"Garden_Margin_Plant_(\d+)")
SIDE = Path(".bodysetup")


def read_mesh(path):
    rows = path.read_text(encoding="ascii").splitlines()
    vertices = [tuple(map(float, line.split()[1:4])) for line in rows if line.startswith("v ")]
    return rows, vertices


def average(points):
    return tuple(sum(part)/len(points) for part in zip(*points))


def center_axis(values):
    return (max(values)+min(values))/2


def plan(vertex, origin):
    u, v, w = vertex
    return u+origin[1], origin[0]-w, v+origin[2]


def mesh(actor):
    return next(c for c in actor["Components"] if c["Class"] == "UStaticMeshComponent")


def location(actor):
    return actor["Components"][0]["Properties"]["Transform"]["Location"]


def native_origin(actor):
    tr = actor["Components"][0]["Properties"]["Transform"]
    assert not any(tr["Rotation"].values()) and all(v == 1 for v in tr["Scale"].values()), actor["Name"]
    child = mesh(actor)["Properties"]["Transform"]
    assert not any(child["Location"].values()) and not any(child["Rotation"].values()), actor["Name"]
    assert all(v == 1 for v in child["Scale"].values()), actor["Name"]
    return tuple(tr["Location"][axis] for axis in AXES)


def mesh_path(a):
    return asset_path(mesh(a)["Properties"]["StaticMesh"])


def sidecar(path):
    return path.with_suffix(path.suffix + str(SIDE))


def remap(rows, vertices):
    points = iter(vertices)
    return ["v %.6f %.6f %.6f" % next(points) if line.startswith("v ") else line for line in rows]


def triangles(rows, vertices):
    for row in rows:
        if row.startswith("f "):
            points = [vertices[int(k.split('/')[0])-1] for k in row.split()[1:]]
            yield from ((points[0], a, b) for a,b in zip(points[1:], points[2:]))


def soil_setup(boxes):
    return {"Properties": {}, "BoneName": "", "PhysicsType": 0, "bOverrideMass": False,
            "MassInKgOverride": 0, "Friction": .5, "Restitution": .1,
            "BoxElems": boxes, "SphereElems": [], "SphylElems": []}


def floor_boxes(surface, vertices, origin):
    # Fit only cells lying within the concave planting outline. The coping
    # already supports the narrow perimeter left outside these cells.
    step = .60
    x0, y0 = (min(part) for part in tuple(zip(*vertices))[:2])
    x1, y1 = (max(part) for part in tuple(zip(*vertices))[:2])
    def patch(x,y,size):
        def split():
            if size>.08:
                for i in (-1,1):
                    for j in (-1,1):
                        yield from patch(x+i*size/4,y+j*size/4,size/2)

        h = size/2
        samples = [(dx*h,dy*h) for dx in (-1,0,1) for dy in (-1,0,1)]
        values = [surface.height(x+dx,y+dy) for dx,dy in samples]
        if None in values:
            if any(value is not None for value in values):
                yield from split()
            return
        gx,gy = (values[5]-values[3])/size,(values[7]-values[1])/size
        pitch,roll = -atan(gx),atan(gy/sqrt(1+gx*gx))
        rotation = local_rotation(pitch,0,roll)
        length,width = size/cos(pitch),size/cos(roll)
        # Tilted boxes can shear in plan. Check their actual top rectangle.
        projected = [tuple(row[0]*u*length/2+row[1]*v*width/2 for row in rotation)
                     for u in (-1,-.5,0,.5,1) for v in (-1,-.5,0,.5,1)]
        residuals = []
        for dy,dx,dz in projected:
            ground = surface.height(x+dx,y+dy)
            if ground is None:
                yield from split()
                return
            residuals.append(ground-dz)
        if max(residuals)-min(residuals)>.027 and size>.08:
            yield from split()
            return
        top = min(residuals)-.006
        center = tuple(v-row[2]*COLLISION_DEPTH/2 for v,row in zip((y-origin[0],x-origin[1],top-origin[2]),rotation))
        yield {"Center": vec(center), "Rotation": vec((degrees(pitch),0,degrees(roll)),("Pitch","Yaw","Roll")),
               **vec((length,width,COLLISION_DEPTH))}

    for j in range(ceil((y1-y0)/step)):
        for i in range(ceil((x1-x0)/step)):
            yield from patch(x0+(i+.5)*step,y0+(j+.5)*step,step)


def restore_soil(n, actors, tile_scale):
    tag = f"Garden_Bed_{n}"
    coping = actors[tag+"_coping"]
    cp = native_origin(coping)
    _, points = read_mesh(mesh_path(coping))
    half = len(points)//2
    inner = [plan(p, cp) for p in points[half:]]
    ring = [average((plan(a,cp),b)) for a,b in zip(points[:half],inner)]
    source = MODEL_DIR/f"{tag}_Soil.obj"
    rows, vertices = read_mesh(source)
    local = [plan(p,(0,0,0)) for p in vertices]
    offsets_xy = [center_axis(a)-center_axis(b) for a,b in zip(zip(*ring),zip(*local))]
    x,y = offsets_xy[:2]
    offsets = []
    for rx,ry,rz in ring:
        u,v,w = min(local,key=lambda p: hypot(rx-p[0]-x,ry-p[1]-y))
        assert hypot(rx-u-x,ry-v-y)<.0002, tag
        offsets.append(rz-w-.071)
    assert max(offsets)-min(offsets)<.0002, tag
    origin = y,x,median(offsets)
    world = [plan(p,origin) for p in vertices]
    surface = Surface()
    surface.add(triangles(rows,world))
    path = MODEL_DIR/f"{tag}_Soil{SUFFIX}.obj"
    uv = [f"vt {py*tile_scale:.6f} {-px*tile_scale:.6f}" for px,py,_ in world]
    first_normal = next(i for i,line in enumerate(rows) if line.startswith("vn "))
    rows[first_normal:first_normal] = uv
    rows[0] = "mtllib Residence_border_1_soil_SurfaceFinish.mtl"
    rows = ["usemtl Paint_00_Soil" if line.startswith("usemtl ") else line for line in rows]
    rows = ["f " + " ".join(f"{v}/{v}/{normal}" for v,_,normal in (p.split('/') for p in line.split()[1:]))
            if line.startswith("f ") else line for line in rows]
    boxes = list(floor_boxes(surface,world,origin))
    assert boxes, tag
    return path, rows, soil_setup(boxes), origin, surface


def terrain_height(scene):
    land = next(a for a in scene.values() if a["Class"]=="ALandscape")
    p = land["Properties"]
    grid = p["Coordinates"]
    origin = location(land)
    width, spacing, scale = grid["SizeX"],grid["CellSize"]/100,grid["ZScale"]/12800
    raw = asset_path(p["HeightmapPath"]).read_bytes()

    def height(x,y):
        u,v = (y-origin["X"])/spacing,(x-origin["Y"])/spacing
        i,j = floor(u),floor(v)
        a,b = u-i,v-j

        def read(col,row):
            return (struct.unpack_from("<H",raw,2*(row*width+col))[0]-32768)*scale

        h00,h10,h01,h11 = read(i,j),read(i+1,j),read(i,j+1),read(i+1,j+1)
        return origin["Z"]+((1-a)*h00+(a-b)*h10+b*h11 if a>=b else (1-b)*h00+(b-a)*h01+a*h11)

    return height


def add_canopy_layers(rows, vertices, trunk):
    # Reuse individual leaf sprays and UVs, placing a smaller rotated layer
    # between successive whorls. Keep the existing tip and outer silhouette.
    per_whorl = 27*5
    assert len(vertices)==12*per_whorl
    first_face = next(i for i,line in enumerate(rows) if line.startswith("f "))
    geometry, faces, normals = [], [], []
    base_normals = sum(line.startswith("vn ") for line in rows)
    for level in range(11):
        start = level*per_whorl
        gap = vertices[start+per_whorl][1]-vertices[start][1]
        angle = (.29 if level%2 else -.32)
        c,s = cos(angle)*.77,sin(angle)*.77
        offset = len(vertices)+len(geometry)-start
        for u,v,w in vertices[start:start+per_whorl]:
            x,y = u-trunk[0],w-trunk[1]
            geometry.append((trunk[0]+c*x-s*y,v+gap*.50,trunk[1]+s*x+c*y))
        for line in rows[first_face:]:
            words = line.split()
            if not words or words[0]!="f":
                continue
            entries = [token.split('/') for token in words[1:]]
            if not start<int(entries[0][0])<=start+per_whorl:
                continue
            a,b,c = (geometry[int(v)+offset-len(vertices)-1] for v,_,_ in entries[:3])
            normals.append("vn %.6f %.6f %.6f" % unit(cross(sub(b,a),sub(c,a))))
            faces.append("f " + " ".join(f"{int(v)+offset}/{uv}/{base_normals+len(normals)}"
                                         for v,uv,_ in entries))
    index = next(i for i,line in enumerate(rows) if line.startswith('vt '))
    material = next(i for i,line in enumerate(rows) if line.startswith("usemtl "))
    return rows[:index]+["v %.6f %.6f %.6f" % p for p in geometry]+rows[index:material]+normals+rows[material:]+faces


def plant_key(name):
    match = BED.match(name) or MARGIN.match(name)
    if match:
        return match[0]
    stake = re.match(r"Garden_Bed_(\d+)_Stake_(\d+)_",name)
    if stake:
        return f"{stake[1]}:{stake[2]}"
    return None


def classify_foliage(index, scene):
    batches = {}
    for row in index["rows"]:
        if row[2]==FOLDER and "NEST_Detail" in row[0] and row[0] in scene:
            batches[row[0]] = [(index["labels"][p[0]],p[3]-1,p[4]) for p in row[6]]
    return batches


def main():
    # Compute all edits before writing so a changed asset layout fails safely.
    scenes = {name:read_json(PROJECT/f"Content/Scenes/Test_C_Campus_{name}.scene") for name in SCENES}
    by_scene = {name:{a["Name"]:a for a in d["World"]["PersistentLevel"]["Actors"]} for name,d in scenes.items()}
    survey = by_scene["Survey"]
    assert "Garden_Bed_1_soil" not in survey, "Already restored"
    assets, props, counts = {}, {}, Counter()
    index = (PROJECT/"Previews/Campus-Object-Index.html").read_text(encoding="utf-8")
    index = json.loads(re.search(r'<script id="payload" type="application/json">(.*?)</script>',index,re.S)[1])
    land = next(a for a in survey.values() if a["Class"]=="ALandscape")
    tile = land["Properties"]["Material"]["TileScale"]
    gardens = {n:restore_soil(n,survey,tile) for n in range(1,5)}
    for path,rows,setup,_,_ in gardens.values():
        assets[path] = rows,setup
    height = terrain_height(by_scene["Stage06"])

    def ground(x,y):
        return max((z for *_,surf in gardens.values() if (z:=surf.height(x,y)) is not None), default=height(x,y))

    batches = classify_foliage(index,survey)
    stems = {}
    meshdata = {}

    def data(name):
        if name not in meshdata:
            a = survey[name]
            path = mesh_path(a)
            meshdata[name] = path,*read_mesh(path),native_origin(a)
        return meshdata[name]

    for name, parts in batches.items():
        _,_,verts,origin = data(name)
        for label,start,stop in parts:
            if label.endswith("_Stem"):
                stem = [plan(v,origin) for v in verts[start:stop]]
                stems[plant_key(label)] = (*average(stem)[:2],min(v[2] for v in stem))
    for name in survey:
        if BED.match(name) and name.endswith("_branches"):
            _,_,verts,origin = data(name)
            stems[plant_key(name)] = average([plan(v,origin) for v in verts[:6]])

    deltas = {key:ground(x,y)-.055-z for key,(x,y,z) in stems.items()}
    assert all(abs(delta)<1 for delta in deltas.values())
    for key,delta in list(deltas.items()):
        match = BED.match(key)
        if match:
            deltas[f"{match[1]}:{match[3]}"] = delta

    def output(name,rows,setup=None):
        source = mesh_path(survey[name])
        target = source.with_stem(source.stem+SUFFIX)
        assets[target] = rows,setup
        props[name] = source,target

    for name,parts in batches.items():
        path,rows,verts,origin = data(name)
        stake_moves, stem_moves = [], []
        for label,start,stop in parts:
            amount = deltas.get(plant_key(label),0)
            if not amount:
                continue
            if "_Stake_" in label:
                u,v,w = average(verts[start:stop]); stake_moves.append(((-w,u,v),amount))
            if label.endswith("_Stem"):
                u,_,w = average(verts[start:stop])
                stem_moves.append(((-w,u),amount))
            verts[start:stop] = [(u,v+amount,w) for u,v,w in verts[start:stop]]
        setup = read_json(sidecar(path)) if sidecar(path).is_file() else None
        if setup:
            boxes = setup["BoxElems"]
            # The former soil-fill generator used a distinctive 62 cm depth.
            # These four batches also contain furniture and tree supports.
            setup["BoxElems"] = [b for b in boxes if abs(b["Z"]-.62)>.00001]
            counts["removed stale soil boxes"] += len(boxes)-len(setup["BoxElems"])
            for box in setup["BoxElems"]:
                center = box["Center"]
                for old,amount in stake_moves:
                    if sum((center[k]-p)**2 for k,p in zip(AXES,old))<.0025:
                        center["Z"] += amount
                        break
            for capsule in setup.get("SphylElems", []):
                center = capsule["Center"]
                for (x,y),amount in stem_moves:
                    if hypot(center["X"]-x,center["Y"]-y)<.03:
                        center["Z"] += amount
                        break
        output(name,remap(rows,verts),setup)

    for n in range(1,5):
        name = f"Garden_Bed_{n}_inner_lip"
        _,rows,verts,origin = data(name)
        half = len(verts)//2
        upper = max(verts[:half],key=lambda p:p[1])[1]
        assert upper > max(p[1] for p in verts[half:])+.09
        verts[half:] = [(u,v-.59,w) for u,v,w in verts[half:]]
        output(name,remap(rows,verts))

    for name in survey:
        if name.endswith("_evergreen_sprays") and BED.match(name):
            path,rows,verts,origin = data(name)
            x,y,_=stems[plant_key(name)]
            output(name,add_canopy_layers(rows,verts,(x-origin[1],origin[0]-y)))
            counts["filled tree crowns"]+=1

    for name,scene in by_scene.items():
        for n,z in enumerate(ORIGINAL_CLUMP_Z,1):
            location(scene[f"Residence_border_planting_{n}"])["Z"] = z
        for key,a in scene.items():
            if key in props:
                original,target=props[key]
                assert mesh_path(a)==original,(name,key)
                mesh(a)["Properties"]["StaticMesh"]=target.relative_to(PROJECT).as_posix()
            if (amount:=deltas.get(plant_key(key))) is not None and key not in batches:
                location(a)["Z"]=round(location(a)["Z"]+amount,6)
        bindings=scene["Residence_border_1_soil"]["Components"][-1]["OverrideMaterials"]
        for n,(path,_,_,origin,_) in gardens.items():
            surface=scene_component("UStaticMeshComponent","UStaticMeshComponent",parent="DefaultSceneRoot",
                                    StaticMesh=path.relative_to(PROJECT).as_posix(),bBlockComponent=True,
                                    bCastShadow=False,bReceiveShadow=True,bGenerateOverlapEvents=False,
                                    bSimulatePhysics=False)
            surface["OverrideMaterials"]=deepcopy(bindings)
            scenes[name]["World"]["PersistentLevel"]["Actors"].append(actor(
                "AStaticMeshActor",f"Garden_Bed_{n}_soil",FOLDER,
                [scene_component("USceneComponent","DefaultSceneRoot",origin),surface],True))

    for path,(rows,setup) in assets.items():
        path.write_text("\n".join(rows)+"\n",encoding="ascii",newline="\n")
        if setup:
            dump(sidecar(path),setup)
    for name,scene in scenes.items():
        dump(PROJECT/f"Content/Scenes/Test_C_Campus_{name}.scene",scene)
    print(dict(counts),"| new soil boxes",[len(v[2]["BoxElems"]) for v in gardens.values()],"| worlds",len(scenes))


if __name__=="__main__":
    main()
