"""Build a render-only static counterpart to each current landscape profile."""

import numpy as np
from PIL import Image

from apply_crossing_surface import bake, material
from build_stage_worlds import PROFILES, STAGES, material_without_light, write_json
from hitori_scene import MODELS
from verify_scene import PROJECT, SCENE_PATH, asset_path, read_json


ALTERNATE = "Terrain_StaticMesh_Alternate"
LEGACY = "Terrain_StaticMesh_180cm"
TILE = 8
# Inserting stitched edge vertices can at most double the original
# piecewise-linear approximation error. Keep the final bound below 2.4 cm.
PRE_STITCH_ERROR = .012
TEXTURE_SIZE = (4096,3072)


def variants():
    yield "Survey", SCENE_PATH, False, "Terrain_StaticSurface"
    for index,(suffix,*_) in enumerate(PROFILES[4:],start=4):
        profile = "Raised" if index==9 else "Unraised"
        texture = "Terrain_StaticSurface_Final" if index==9 else "Terrain_StaticSurface"
        yield profile, PROJECT/STAGES/f"Test_C_Campus_{suffix}.scene", index<6, texture


def load_heightfield(landscape):
    props = landscape["Properties"]
    size = props["Coordinates"]
    cell = size["CellSize"]/100
    raw = np.fromfile(asset_path(props["HeightmapPath"]),dtype="<u2")
    heights = (raw.reshape(size["SizeY"],size["SizeX"]).astype(np.float32)-32768)*(size["ZScale"]/12800)
    origin = landscape["Components"][0]["Properties"]["Transform"]["Location"]
    return heights, cell, origin


def tile_steps(profiles):
    rows,columns = profiles[0].shape
    tile_shape = (rows-1)//TILE,(columns-1)//TILE
    steps = np.ones(tile_shape,dtype=np.uint8)
    for s in (2,4,TILE):
        y,x = np.arange(rows)[:,None],np.arange(columns)
        a,b = np.minimum(y//s*s,rows-1-s),np.minimum(x//s*s,columns-1-s)
        u,v = (y-a)/s,(x-b)/s
        allowed = np.ones(tile_shape,dtype=bool)
        for heights in profiles:
            interpolated = (heights[a,b]*(1-np.maximum(u,v))
                            + heights[a+s,b]*np.maximum(u-v,0)
                            + heights[a,b+s]*np.maximum(v-u,0)
                            + heights[a+s,b+s]*np.minimum(u,v))
            errors = np.abs(heights-interpolated)
            windows = np.lib.stride_tricks.sliding_window_view(errors,(TILE+1,TILE+1))
            allowed &= windows[::TILE,::TILE].max(axis=(-2,-1)) <= PRE_STITCH_ERROR
        steps[allowed] = s
    return steps


def topology(steps):
    vertices, faces = {}, []

    def triangles(*points):
        faces.append(tuple(vertices.setdefault(p,len(vertices)+1) for p in points))

    for (i,j), value in np.ndenumerate(steps):
        step = int(value)
        start_x,start_y = i*TILE,j*TILE
        end_x,end_y = start_x+TILE,start_y+TILE
        west = min(step,int(steps[i-1,j])) if i else step
        east = min(step,int(steps[i+1,j])) if i+1<steps.shape[0] else step
        south = min(step,int(steps[i,j-1])) if j else step
        north = min(step,int(steps[i,j+1])) if j+1<steps.shape[1] else step
        for x in range(start_x,end_x,step):
            for y in range(start_y,end_y,step):
                a,b = (x,y),(x+step,y)
                c,d = (x+step,y+step),(x,y+step)
                bottom = south if y==start_y else step
                right = east if x+step==end_x else step
                top = north if y+step==end_y else step
                left = west if x==start_x else step
                if bottom==right==top==left==step:
                    triangles(a,b,c)
                    triangles(a,c,d)
                    continue
                border = ([(x+k,y) for k in range(0,step,bottom)]
                          + [(x+step,y+k) for k in range(0,step,right)]
                          + [(x+step-k,y+step) for k in range(0,step,top)]
                          + [(x,y+step-k) for k in range(0,step,left)])
                center = (x+step//2,y+step//2)
                for first,second in zip(border,border[1:]+border[:1]):
                    triangles(center,first,second)
    return tuple(vertices),faces


def write_mesh(profile, heights, cell, mesh, texture):
    name = f"Terrain_StaticMesh_{profile}"
    file = PROJECT/MODELS/(name+".obj")
    rows,columns = heights.shape
    vertices,faces = mesh
    slope_x,slope_y = np.gradient(heights,cell)
    with file.open("w",encoding="ascii",newline="\n") as out:
        out.write(f"mtllib {name}.mtl\no {name}\n")
        out.writelines(f"v {x*cell:.5f} {heights[x,y]:.7f} {-y*cell:.5f}\n" for x,y in vertices)
        out.writelines(f"vt {y/(columns-1):.9f} {1-x/(rows-1):.9f}\n" for x,y in vertices)
        for x,y in vertices:
            dx,dy = float(slope_x[x,y]),float(slope_y[x,y])
            scale = (1+dx*dx+dy*dy)**-.5
            out.write(f"vn {-dx*scale:.7f} {scale:.7f} {dy*scale:.7f}\n")
        out.write("usemtl Ground\n")
        out.writelines(f"f {a}/{a}/{a} {b}/{b}/{b} {c}/{c}/{c}\n" for a,b,c in faces)
    file.with_suffix(".mtl").write_text(f"newmtl Ground\nKd 1 1 1\nd 1\nmap_Kd {texture}.png\n"
                                        f"map_bump {texture}_Normal.png\n",encoding="ascii")
    file.with_suffix(".obj.bin").unlink(missing_ok=True)
    return file.relative_to(PROJECT).as_posix()


def write_surface(landscape, heightfield, name):
    heights,cell,origin = heightfield
    rows,columns = heights.shape
    bounds = (origin["Y"],origin["X"],origin["Y"]+cell*(rows-1),origin["X"]+cell*(columns-1))
    terrain = landscape["Properties"]["Material"]
    with Image.open(asset_path(terrain["SplatMap"])) as source:
        weights = np.array(source.convert("RGBA"))
    color,normal = bake(weights,terrain,bounds,bounds,TEXTURE_SIZE)
    for filename, pixels in ((name,color),(name+"_Normal",normal)):
        Image.fromarray(pixels).save(PROJECT/MODELS/(filename+".png"),compress_level=2)
    path = MODELS/(name+".mat")
    write_json(path,material(name,None,None,"LinearClamp"))
    return path.as_posix()


def main():
    scenes, heightfields = [], {}
    for profile,path,unlit,texture in variants():
        data = read_json(path)
        actors = data["World"]["PersistentLevel"]["Actors"]
        landscape = next(a for a in actors if a["Class"]=="ALandscape")
        alternate = next(a for a in actors if a["Name"] in (ALTERNATE,LEGACY))
        if profile not in heightfields:
            heightfields[profile] = load_heightfield(landscape)
        scenes.append((profile,path,unlit,texture,data,landscape,alternate))

    mesh = topology(tile_steps([data[0] for data in heightfields.values()]))
    materials, meshes, clones = {}, {}, {}
    for profile,path,unlit,texture,data,landscape,alternate in scenes:
        heightfield = heightfields[profile]
        if texture not in materials:
            materials[texture] = write_surface(landscape,heightfield,texture)
        if profile not in meshes:
            meshes[profile] = write_mesh(profile,*heightfield[:2],mesh,texture)
            print(f"{profile}: {len(mesh[0]):,} vertices, {len(mesh[1]):,} triangles",flush=True)
        alternate["Name"] = ALTERNATE
        root = alternate["Components"][0]["Properties"]
        root["Transform"]["Location"] = heightfield[2].copy()
        render = next(c for c in alternate["Components"] if c["Class"]=="UStaticMeshComponent")
        render["Properties"]["StaticMesh"] = meshes[profile]
        asset = materials[texture]
        if unlit:
            asset = material_without_light(asset,clones)
        render["OverrideMaterials"] = [{},{"Asset":asset}]
        write_json(path.relative_to(PROJECT),data)


if __name__ == "__main__":
    main()
