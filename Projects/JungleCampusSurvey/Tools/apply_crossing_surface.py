"""Repaint the saved Base–Nest crossing and bake its surveyed floor overlays."""

from collections import Counter
import json
import shutil

import numpy as np
from PIL import Image

from apply_finishes import VARIANT, relative_asset, rewrite_mesh
from hitori_scene import MODELS, PROJECT, SCENE, vec
import crossing_paving


BAKED_SURFACES = {
    "Garden_Surface": (4096, 3072),
    "Crossing_Surface": (4096, 3072),
}
CROSS_BOUNDS = (-42., -44., 35.5, 15.65)
GATE_BOUNDS = (-42., -.10, 33.1, 10.80)

# Coordinates use the survey plan (x across the passage, y towards the
# residence). The marked grass stops at the foot of each stair.
COURT_STONE = (
    (7.2,-4.4),(4.2,-1.05),(-7.0,-.85),(-10.35,-3.45),(-10.0,2.7),
    (-10.0,8.15),(-8.2,10.65),(-8.0,8.65),(-6.8,7.55),(-4.4,7.25),
    (-4.1,9.5),(-3.9,14.75),(-1.6,15.3),(-1.6,10.3),(.65,10.15),
    (.85,7.75),(6.95,7.25),(7.42,8.22),(7.55,10.6),(7.25,15.35),
    (9.65,15.1),(9.75,10.65),(9.65,8.05),(9.38,6.52),(9.33,1.42),
)
VERGES = (
    ((13.55,9.5),(12.15,6.86),(10.18,7.06),(10.03,8.55),
     (10.12,10.85),(10.26,13.45),(10.72,13.39),(10.78,10.38),(10.99,9.6)),
    ((-10.44,7.05),(-14.47,6.68),(-17.35,7.01),(-17.25,9.95),(-14.86,10.77),
     (-13.55,10.88),(-13.77,13.33),(-12.72,13.78),(-11.43,15.48),
     (-10.45,15.56),(-10.53,13.76),(-10.44,10.89)),
)


def inside(x, y, polygon):
    result = np.zeros(np.broadcast_shapes(x.shape, y.shape), dtype=bool)
    for (ax,ay),(bx,by) in zip(polygon, (*polygon[1:],polygon[0])):
        if ay != by:
            result ^= ((y>=min(ay,by)) & (y<max(ay,by))
                       & (x < ax+(bx-ax)*(y-ay)/(by-ay)))
    return result


def grid(bounds, size, first, last):
    x0,y0,x1,y1 = bounds
    width,height = size
    return (x0+(np.arange(first,last)[:,None]+.5)*(x1-x0)/height,
            y0+(np.arange(width)+.5)*(y1-y0)/width)


def paint_mask(original, bounds):
    weights = original.copy()
    height,width = weights.shape[:2]
    x,y = grid(bounds,(width,height),0,height)
    roi = (x>=-17.6)&(x<=13.8)&(y>=-6.)&(y<=17.)
    # Any old buff tiles within the connecting paths now use gray blocks.
    buff = np.where((abs(x)<=11.50)&(y>=-5.7)&(y<=16.85),weights[:,:,3],0)
    weights[:,:,1] += buff
    weights[:,:,3] -= buff
    grass = np.zeros((height,width), dtype=np.float32)
    stone = np.zeros_like(grass)
    for dx in (-.055,.055):
        for dy in (-.055,.055):
            planted = inside(x+dx,y+dy,VERGES[0]) | inside(x+dx,y+dy,VERGES[1])
            grass += planted*.25
            stone += (inside(x+dx,y+dy,COURT_STONE)&~planted)*.25
    mixed = (weights.astype(np.float32)*(1-grass-stone)[...,None])
    mixed[:,:,0] += 255*grass
    mixed[:,:,1] += 255*stone
    weights[roi] = np.rint(mixed)[roi].astype(np.uint8)
    return weights


def lookup(image, u, v, wrap):
    h,w = image.shape[:2]
    u = u*w-.5
    v = v*h-.5
    if not wrap:
        u = np.clip(u,0,w-1)
        v = np.clip(v,0,h-1)
    i,j = np.floor(u).astype(int), np.floor(v).astype(int)
    a,b = (u-i)[...,None],(v-j)[...,None]
    def pixel(dx,dy):
        return image[(j+dy)%h,(i+dx)%w]
    return (1-b)*((1-a)*pixel(0,0)+a*pixel(1,0))+b*((1-a)*pixel(0,1)+a*pixel(1,1))


def image_array(path):
    with Image.open(path) as image:
        return np.asarray(image.convert("RGB"), dtype=np.float32)/255.


def gate_bake(color, normal, size):
    """Keep the existing dark brick on the unmarked upper entrance aprons."""
    brick = image_array(PROJECT / MODELS / crossing_paving.PROMENADE)
    width,height = size
    gate_color,gate_normal = (np.empty((height,width,3),dtype=np.uint8) for _ in range(2))
    x0,y0,x1,y1 = CROSS_BOUNDS
    for first in range(0,height,96):
        last=min(first+96,height)
        x,y=grid(GATE_BOUNDS,size,first,last)
        u,v=(y-y0)/(y1-y0),(x-x0)/(x1-x0)
        blend = np.zeros((last-first,width), dtype=np.float32)
        for dx in (-.045,.045):
            for dy in (-.045,.045):
                blend += (inside(x+dx,y+dy,COURT_STONE) | inside(x+dx,y+dy,VERGES[0])
                          | inside(x+dx,y+dy,VERGES[1]))*.25
        blend = blend[...,None]
        brick_u=(x-crossing_paving.X0)/(crossing_paving.X1-crossing_paving.X0)
        brick_v=(y-crossing_paving.Y0)/(crossing_paving.Y1-crossing_paving.Y0)
        source = lookup(brick,brick_u,brick_v,False)
        common = lookup(color,u,v,False)/255.
        result = (source**2.2*(1.-blend)+common**2.2*blend)**(1./2.2)
        gate_color[first:last] = np.rint(result*255.).astype(np.uint8)
        relief = (lookup(normal,u,v,False)/127.5-1.)*blend + np.array((0.,0.,1.))*(1.-blend)
        relief /= np.maximum(np.linalg.norm(relief,axis=2,keepdims=True),1.e-6)
        gate_normal[first:last] = np.rint(np.clip(relief*.5+.5,0,1)*255.).astype(np.uint8)
    return gate_color,gate_normal


def bake(mask, terrain, full_bounds, bounds, size):
    scale = terrain["TileScale"]
    albedos = [image_array(PROJECT/terrain[f"Albedo{i}"]) for i in range(4)]
    normals = [image_array(PROJECT/terrain[f"Normal{i}"])*2-1 if terrain.get(f"Normal{i}") else None
               for i in range(4)]
    width,height = size
    color, normal = (np.empty((height,width,3),dtype=np.uint8) for _ in range(2))
    x0,y0,x1,y1 = full_bounds
    for first in range(0,height,96):
        last = min(first+96,height)
        x,y = grid(bounds,size,first,last)
        weights = lookup(mask,(y-y0)/(y1-y0),(x-x0)/(x1-x0),False)
        weights /= np.maximum(weights.sum(axis=2,keepdims=True),1.e-6)
        u,v = y*scale%1.,x*scale%1.
        linear, relief = (np.zeros((last-first,width,3), dtype=np.float32) for _ in range(2))
        for layer in range(4):
            weight = weights[:,:,layer:layer+1]
            if np.any(weight):
                linear += lookup(albedos[layer],u,v,True)**2.2 * weight
                if normals[layer] is None:
                    relief[:,:,2] += weight[:,:,0]
                else:
                    relief += lookup(normals[layer],u,v,True)*weight
        relief /= np.maximum(np.linalg.norm(relief,axis=2,keepdims=True),1.e-6)
        color[first:last] = np.rint(np.clip(linear,0,1)**(1./2.2)*255.).astype(np.uint8)
        normal[first:last] = np.rint(np.clip(relief*.5+.5,0,1)*255.).astype(np.uint8)
    return color,normal


def material(asset, albedo, normal, sampler):
    return {
        "Properties": {"bRenderBeforeDOF":False,"bTwoSided":False},
        "MaterialDomain":"Surface", "BlendMode":"Opaque", "ShadingModel":"DefaultLit",
        "BaseColor":vec((1.,1.,1.,1.),"XYZW"), "SpecularColor":vec((1.,1.,1.)),
        "Shininess":16, "UVScrollSpeed":vec((0,0),"XY"), "FlipNormalY":False,
        "Metallic":0., "Roughness":.9, "EmissiveIntensity":0.,
        "SamplerState":sampler, "BlendState":"Opaque", "PSOType":0,
        "Textures":[albedo or (MODELS/f"{asset}.png").as_posix(),
                    normal or (MODELS/f"{asset}_Normal.png").as_posix()],
    }


def rebind(actor, record, source, label):
    # The static meshes span the same grade as the landscape. Keep all
    # positions and normals and remap the UVs from the saved world positions.
    out = source.with_stem(source.stem.removesuffix("_Repainted")+"_Repainted")
    lines = source.read_text(encoding="ascii").splitlines()
    if label != "Garden_Surface":
        left,south,right,north = GATE_BOUNDS if label == "Crossing_Gate_Surface" else CROSS_BOUNDS
        origin = actor["Components"][0]["Properties"]["Transform"]["Location"]
        coords = []
        for line in lines:
            if line.startswith("v "):
                x,_,minus_y = map(float,line.split()[1:])
                x,y = origin["Y"]+x,origin["X"]-minus_y
                u,v = (y-south)/(north-south),1-(x-left)/(right-left)
                if not (-1.e-6<=u<=1.+1.e-6 and -1.e-6<=v<=1.+1.e-6):
                    raise ValueError(f"{actor['Name']}: vertex beyond crossing texture: {(x,y)}")
                coords.append(f"vt {u:.9f} {v:.9f}")
        lines = [line for line in lines if not line.startswith("vt ")]
        index = next(i for i,line in enumerate(lines) if line.startswith("vn "))
        lines[index:index] = coords
        for i,line in enumerate(lines):
            if line.startswith("f "):
                corners = [corner.split("/") for corner in line.split()[1:]]
                lines[i] = "f " + " ".join(f"{vertex}/{vertex}/{normal}" for vertex,_,normal in corners)
    lines[0] = "mtllib " + out.with_suffix(".mtl").name
    if len({line for line in lines if line.startswith("usemtl ")}) != 1:
        raise ValueError(f"Unexpected material sections in {source}")
    slot = next(line.split()[1] for line in lines if line.startswith("usemtl "))
    out.write_text("\n".join(lines)+"\n",encoding="ascii")
    out.with_suffix(".mtl").write_text(
        f"newmtl {slot}\nKd 1 1 1\nd 1\nmap_Kd {label}.png\nmap_bump {label}_Normal.png\n",encoding="ascii")
    out.with_suffix(".obj.bin").unlink(missing_ok=True)
    record["Properties"]["StaticMesh"] = out.relative_to(PROJECT).as_posix()
    record["OverrideMaterials"] = [{},{"Asset":(MODELS/f"{label}.mat").as_posix()}]


def main():
    path = PROJECT / SCENE
    original = path.read_bytes()
    scene = json.loads(original)
    actors = scene["World"]["PersistentLevel"]["Actors"]
    landscapes = [a for a in actors if a["Class"]=="ALandscape"]
    landscape = next(a for a in landscapes if a["Components"][0]["Properties"]["bVisible"])
    props = landscape["Properties"]
    terrain = props["Material"]
    loc = landscape["Components"][0]["Properties"]["Transform"]["Location"]
    grid_size = props["Coordinates"]
    cell = grid_size["CellSize"]/100
    bounds=(loc["Y"],loc["X"],loc["Y"]+(grid_size["SizeY"]-1)*cell,loc["X"]+(grid_size["SizeX"]-1)*cell)
    assets = PROJECT / MODELS
    backup = assets / "Crossing_Source"
    backup.mkdir(exist_ok=True)
    mask_asset = PROJECT / terrain["SplatMap"]
    if mask_asset.name == "Crossing_Weights.png" and (backup/"Garden_Weights.png").is_file():
        mask_asset = backup/"Garden_Weights.png"
    mask_original = Image.open(mask_asset).convert("RGBA")
    weights = paint_mask(np.asarray(mask_original),bounds)
    counts = Counter()
    cache = {}
    for actor in actors:
        name=actor["Name"]
        if name in {"Cross_Garden_Exterior_Grade","West_Gate_Paved_Approach","East_Gate_Paved_Approach",
                    "Terrain_StaticMesh_180cm"}:
            record=next(c for c in actor["Components"] if c["Class"]=="UStaticMeshComponent")
            source=PROJECT/relative_asset(record["Properties"]["StaticMesh"])
            label = "Garden_Surface"
            if name == "Cross_Garden_Exterior_Grade":
                label = "Crossing_Surface"
            elif name.endswith("_Gate_Paved_Approach"):
                label = "Crossing_Gate_Surface"
            rebind(actor, record, source, label)
            counts[name] += 1
        # Retile standalone meshes that use a landscape channel. Their saved
        # local model axes differ from the landscape's engine XY axes.
        for record in actor["Components"]:
            if record["Class"] == "UStaticMeshComponent" and any(
                    "/Finishes/Terrain" in entry.get("Asset","") for entry in record.get("OverrideMaterials",[])):
                source = PROJECT / relative_asset(record["Properties"]["StaticMesh"])
                source = source.with_stem(source.stem.removesuffix(VARIANT))
                record["OverrideMaterials"] = []
                if not rewrite_mesh(source, record, actor, terrain, cache, Counter()):
                    raise ValueError(f"Could not retile {name}")
    expected = 3 if any(a["Name"]=="Terrain_StaticMesh_Alternate" for a in actors) else 4
    if len(counts)!=expected:
        raise ValueError(f"Missing ground surface actors: {counts}")
    def stage(label,color,normal):
        for suffix, data in (("",color),("_Normal",normal)):
            Image.fromarray(data).save(assets / f"{label}{suffix}.staged.png",compress_level=2)
        (assets / f"{label}.mat").write_text(json.dumps(material(label,None,None,"LinearClamp"),indent=2),encoding="ascii")
    for label,size in BAKED_SURFACES.items():
        color, normal = bake(weights, terrain, bounds, bounds if label=="Garden_Surface" else CROSS_BOUNDS, size)
        stage(label,color,normal)
        if label == "Crossing_Surface":
            stage("Crossing_Gate_Surface",*gate_bake(color,normal,(1024,4096)))
    weight_asset = assets / "Crossing_Weights.png"
    Image.fromarray(weights).save(weight_asset)
    for actor in landscapes:
        actor["Properties"]["Material"]["SplatMap"] = weight_asset.relative_to(PROJECT).as_posix()
    if path.read_bytes() != original:
        raise ValueError("The editor saved during the repaint. Run against the latest saved scene.")
    for file in (path,assets/"Garden_Surface.png",mask_asset):
        saved=backup/file.name
        if not saved.exists():
            shutil.copy2(file,saved)
    for label in (*BAKED_SURFACES,"Crossing_Gate_Surface"):
        for suffix in ("","_Normal"):
            (assets/f"{label}{suffix}.staged.png").replace(assets/f"{label}{suffix}.png")
    staged=path.with_suffix(".scene.staged")
    staged.write_text(json.dumps(scene,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    staged.replace(path)
    print(f"Repainted {len(counts)} static ground meshes, {len(landscapes)} landscape, color and DX normal atlases")


if __name__=="__main__":
    main()
