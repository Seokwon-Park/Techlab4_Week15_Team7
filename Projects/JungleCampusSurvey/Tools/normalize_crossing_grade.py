"""Move the broad Base–Nest ground overlays into the native landscape."""

import argparse
from dataclasses import dataclass
from math import ceil, floor
import struct

from check_foundation import Surface
from hitori_scene import cross, sub, unit
from restore_nest_planting import (PROJECT, SCENES, dump, location, mesh, mesh_path,
                                   native_origin, plan, read_json, read_mesh, sidecar, triangles)


COVERS = {
    "Cross_Garden_Exterior_Grade": (-42., -44., 35.5, 15.65),
    "West_Gate_Paved_Approach": (-42., -.10, 33.1, 10.80),
    "East_Gate_Paved_Approach": (-42., -.10, 33.1, 10.80),
}
SUFFIX = "_FoundationSeam"
HEIGHT_SUFFIX = "_CrossingGrade"
# The courtyard wall runs from site_ground.EAST_COURT_EDGE; the other
# courtyard walls are the west wall at x=-17 and south wall at y=-43.1.
EAST = ((-43.1, 5.), (-39., 9.5), (-15.5, 13.5), (-8.5, 7.5), (0., 10.5))
STRIP = .55


def inside_wall_bedding(x,y):
    # Keep the first part of the heightfield transition inside the foundation.
    # The neighbouring exterior samples then reach finished grade within a cell.
    if y < 0:
        if y < -42.98 or x < -16.88:
            return True
        for (a,left),(b,right) in zip(EAST,EAST[1:]):
            if a <= y <= b:
                return x > left+(right-left)*(y-a)/(b-a)-.12
    return 0 <= y < .12 and (x < -17 or x > 10.5)


def clip(poly, plane):
    if not poly:
        return []
    output = []
    a = poly[-1]
    da = plane(*a[:2])
    for b in poly:
        db = plane(*b[:2])
        if (da >= 0) != (db >= 0):
            t = da/(da-db)
            output.append(tuple(u+(v-u)*t for u,v in zip(a,b)))
        if db >= 0:
            output.append(b)
        a,da = b,db
    return output


def clipped_triangles(source):
    # Keep separate strips. Partition at their joins so render faces never
    # overlap at a courtyard corner or extend across a circulation opening.
    boundaries = [
        (lambda x,y:y+43.1, lambda x,y:-43.1+STRIP-y),
        (lambda x,y:y+43.1-STRIP, lambda x,y:-y, lambda x,y:-17.+STRIP-x),
        (lambda x,y:y, lambda x,y:.36-y, lambda x,y:-17.-x),
        (lambda x,y:y, lambda x,y:.36-y, lambda x,y:x-10.5),
    ]
    for (a,x0),(b,x1) in zip(EAST,EAST[1:]):
        slope = (x1-x0)/(b-a)
        boundaries.append((lambda x,y,a=a:y-max(a,-43.1+STRIP), lambda x,y,b=b:b-y,
                           lambda x,y,a=a,x0=x0,slope=slope:x-x0-(y-a)*slope+STRIP))
    for tri in source:
        for planes in boundaries:
            poly = list(tri)
            for plane in planes:
                poly = clip(poly,plane)
            for b,c in zip(poly[1:],poly[2:]):
                a = poly[0]
                if cross(sub(b,a),sub(c,a))[2] > .0000004:
                    yield a,b,c


def area(tris):
    return sum(cross(sub(b,a),sub(c,a))[2]/2 for a,b,c in tris)


def write_cover(path,source,origin,bounds,tris):
    mtl = next(line for line in source if line.startswith("mtllib "))
    material = next(line for line in source if line.startswith("usemtl "))
    left,south,right,north = bounds
    vertices, uv, normals, faces = [],[],[],[]
    for face in tris:
        start = len(vertices)+1
        # The visible seam is a small trim over the physical landscape. A
        # one-centimetre offset keeps its coplanar join from flickering.
        local = [(x-origin[1],z-origin[2]+.01,origin[0]-y) for x,y,z in face]
        vertices.extend("v %.6f %.6f %.6f" % v for v in local)
        uv.extend(f"vt {(y-south)/(north-south):.9f} {1-(x-left)/(right-left):.9f}" for x,y,z in face)
        a,b,c = local
        normals.append("vn %.6f %.6f %.6f" % unit(cross(sub(b,a),sub(c,a))))
        faces.append("f " + " ".join(f"{i}/{i}/{len(normals)}" for i in range(start,start+3)))
    rows = [mtl,"o "+path.stem,*vertices,*uv,*normals,material,*faces]
    path.write_text("\n".join(rows)+"\n",encoding="ascii",newline="\n")


@dataclass
class Heightfield:
    origin: dict
    step: float
    scale: float
    width: int
    height: int
    raw: bytearray

    @classmethod
    def read(cls, actor, path):
        size=actor["Properties"]["Coordinates"]
        return cls(location(actor),size["CellSize"]/100,size["ZScale"]/12800,size["SizeX"],size["SizeY"],
                   bytearray(path.read_bytes()))

    def height_at(self,i,j):
        value,=struct.unpack_from("<H",self.raw,2*(j*self.width+i))
        return self.origin["Z"]+(value-32768)*self.scale

    def set_height(self,i,j,z):
        q=round((z-self.origin["Z"])/self.scale)+32768
        assert 0<=q<=65535
        struct.pack_into("<H",self.raw,2*(j*self.width+i),q)

    def sample(self,x,y):
        u,v=(y-self.origin["X"])/self.step,(x-self.origin["Y"])/self.step
        i,j=floor(u),floor(v)
        a,b=u-i,v-j
        z00,z10,z01,z11=(self.height_at(col,row) for col,row in ((i,j),(i+1,j),(i,j+1),(i+1,j+1)))
        return ((1-a)*z00+(a-b)*z10+b*z11 if a>=b else (1-b)*z00+(b-a)*z01+a*z11)

    def transfer(self, finish, steps=None):
        count=0
        for j in range(max(0,floor((-34.3-self.origin["Y"])/self.step)),
                       min(self.height,ceil((34.3-self.origin["Y"])/self.step))):
            x=self.origin["Y"]+j*self.step
            for i in range(max(0,floor((-43.2-self.origin["X"])/self.step)),
                           min(self.width,ceil((14.6-self.origin["X"])/self.step))):
                y=self.origin["X"]+i*self.step
                z=finish.height(x,y)
                if inside_wall_bedding(x,y):
                    continue
                tread=steps.height(x,y) if steps is not None else None
                if tread is not None:
                    # Fill only the first cell beside an approach and stop
                    # below the visible stone, even at the lower tread.
                    if z is None:
                        near=(finish.height(x+dx*self.step,y+dy*self.step)
                              for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)))
                        z=max((level for level in near if level is not None),default=None)
                    if z is not None:
                        z=min(z,tread-.034)
                if z is None:
                    continue
                old=self.height_at(i,j)
                if z-old > self.scale:
                    self.set_height(i,j,z)
                    count+=1
        return count


def main():
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("--apply",action="store_true")
    apply=args.parse_args().apply
    documents={n:read_json(PROJECT/f"Content/Scenes/Test_C_Campus_{n}.scene") for n in SCENES}
    survey={a["Name"]:a for a in documents["Survey"]["World"]["PersistentLevel"]["Actors"]}
    finish=Surface()
    steps=Surface()
    for a in survey.values():
        if a["Name"].startswith(("Public_Stone_Stair_","Courtyard_Paved_Landing_","Garden_steps_")):
            rows,vs=read_mesh(mesh_path(a))
            origin=native_origin(a)
            steps.add(triangles(rows,[plan(v,origin) for v in vs]))
    covers={}
    for name,bounds in COVERS.items():
        actor=survey[name]
        origin=native_origin(actor)
        path=mesh_path(actor)
        assert SUFFIX not in path.stem,"Crossing is already normalized"
        rows,vs=read_mesh(path)
        world=[plan(v,origin) for v in vs]
        full=list(triangles(rows,world))
        finish.add(full)
        strips=list(clipped_triangles(full))
        setup=read_json(sidecar(path)) if sidecar(path).is_file() else {}
        target=path.with_stem(path.stem+SUFFIX)
        covers[name]=(path,target,rows,origin,bounds,strips)
        print(name,f"{area(full):.1f} -> {area(strips):.1f} m²; {len(setup.get('BoxElems',[]))} obsolete support boxes")

    profiles={}
    for scene_name,doc in documents.items():
        actors=doc["World"]["PersistentLevel"]["Actors"]
        land=next(a for a in actors if a["Class"]=="ALandscape")
        path=PROJECT/land["Properties"]["HeightmapPath"]
        if path not in profiles:
            raster=Heightfield.read(land,path)
            n=raster.transfer(finish,steps)
            target=path.with_stem(path.stem+HEIGHT_SUFFIX)
            profiles[path]=(raster,target)
            print(path.name,n,"adjusted height samples")
        land["Properties"]["HeightmapPath"]=profiles[path][1].relative_to(PROJECT).as_posix()
        for actor in actors:
            if actor["Name"] not in covers:
                continue
            path,target,_,_,_,strip=covers[actor["Name"]]
            assert mesh_path(actor)==path and strip,(scene_name,actor["Name"])
            comp=mesh(actor)
            comp["Properties"].update(StaticMesh=target.relative_to(PROJECT).as_posix(),bBlockComponent=False)
            actor["Components"]=[c for c in actor["Components"] if c==comp or c["Class"]=="USceneComponent"]
            actor["Properties"]["bActorEnableCollision"]=False

    if apply:
        for raster,target in profiles.values():
            target.write_bytes(raster.raw)
        for _,target,rows,origin,bounds,strip in covers.values():
            write_cover(target,rows,origin,bounds,strip)
        for name,doc in documents.items():
            dump(PROJECT/f"Content/Scenes/Test_C_Campus_{name}.scene",doc)


if __name__=="__main__":
    main()
