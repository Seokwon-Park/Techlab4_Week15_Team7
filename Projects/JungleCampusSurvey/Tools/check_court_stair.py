"""Verify court stair support and headroom against the saved Hitori scene."""

from dataclasses import dataclass
from math import floor, hypot, isfinite
from pathlib import Path
import struct
import sys

from check_interiors import BlockingBox, CollisionIndex, FaceIndex
from verify_scene import SCENE_PATH, asset_path, component, raw_mesh_to_plan, read_json, read_obj


TOP_TOLERANCE = .022
HEADROOM = 2.03
LANDING_RUN = 2.0


@dataclass(frozen=True)
class StairFrame:
    origin: tuple
    along: tuple
    cross: tuple

    @classmethod
    def between(cls, head, foot):
        dx,dy=foot[0]-head[0],foot[1]-head[1]
        length=hypot(dx,dy)
        if length<=0:
            raise ValueError("Court stair HEAD and FOOT coincide")
        return cls(tuple(head),(dx/length,dy/length),(-dy/length,dx/length))

    def direction(self, vector):
        x,y,z=vector
        return (x*self.along[0]+y*self.along[1],x*self.cross[0]+y*self.cross[1],z)

    def local(self, point):
        return self.direction((point[0]-self.origin[0],point[1]-self.origin[1],point[2]))

    def plan(self, point):
        station,across,z=point
        return (self.origin[0]+station*self.along[0]+across*self.cross[0],
                self.origin[1]+station*self.along[1]+across*self.cross[1],z)


class StairColliderIndex(CollisionIndex):
    def __init__(self, actors, geometry, prefixes, frame):
        self.frame=frame
        super().__init__(actors,geometry,prefixes)

    def add(self, box):
        # Convert the existing world-space collision volume, not the rendered
        # shape, to the stair-aligned frame before indexing it.
        super().add(BlockingBox(self.frame.local(box.centre),
                                tuple(self.frame.direction(a) for a in box.directions),
                                box.extents,box.actor,box.folder))


class Heightfield:
    def __init__(self, actors):
        [actor]=[a for a in actors if a["Class"]=="ALandscape"]
        props=actor["Properties"]
        coords=props["Coordinates"]
        self.cols,self.rows=coords["SizeX"],coords["SizeY"]
        self.cell=coords["CellSize"]/100
        self.step=coords["ZScale"]/12800
        location=component(actor,"USceneComponent")["Transform"]["Location"]
        self.origin=(location["Y"],location["X"],location["Z"])
        raw=asset_path(props["HeightmapPath"]).read_bytes()
        self.values=struct.unpack(f"<{self.cols*self.rows}H",raw)

    def max_triangle_height(self, x, y, stride):
        # Use the higher of the two cell triangulations to account for both
        # the heightfield and the separately authored coarse terrain.
        ox,oy,oz=self.origin
        fx,fy=(y-oy)/(self.cell*stride),(x-ox)/(self.cell*stride)
        i,j=floor(fx),floor(fy)
        col,row=stride*i,stride*j
        if not (0<=col<self.cols-stride and 0<=row<self.rows-stride):
            raise ValueError(f"Stair sample outside terrain at {(x,y)}")
        u,v=fx-i,fy-j
        a,b,c,d=(self.values[r*self.cols+k] for k,r in
                 ((col,row),(col+stride,row),(col+stride,row+stride),(col,row+stride)))
        primary=a+(b-a)*u+(c-b)*v if u>=v else a+(d-a)*v+(c-d)*u
        secondary=a+(b-a)*u+(d-a)*v if u+v<=1 else c+(d-c)*(1-u)+(b-c)*(1-v)
        return oz+(max(primary,secondary)-32768)*self.step


def load_scene(scene_path):
    actors=read_json(scene_path)["World"]["PersistentLevel"]["Actors"]
    geometry,cache,refs={}, {}, set()
    for actor in actors:
        if actor["Class"]!="AStaticMeshActor":
            continue
        path=asset_path(component(actor,"UStaticMeshComponent")["StaticMesh"])
        mesh=read_obj(path,refs,cache)
        geometry[actor["Name"]]=(mesh,raw_mesh_to_plan(actor,mesh))
    return actors,geometry


def verify_glazed_bay(actors, geometry):
    folder = "Base Camp/00 B1/Stair-side glazed bay"
    glass = folder+"/Glass"
    for actor in actors:
        if actor["Properties"]["FolderPath"] == glass and actor["Name"] in geometry:
            mesh,_ = geometry[actor["Name"]]
            if not all(0 < m.alpha < 1 for m in mesh.materials.values()):
                raise ValueError("Opaque material in the B1 bay glazing")
    index = FaceIndex(actors,geometry,(folder,))
    # Independent probes near the stair, at midspan and at the far end of
    # the pale roof seen from both miniature viewpoints.
    for x,y in ((5.8,-37.5),(2.9,-39.0),(-.45,-40.82)):
        if not index.hits(2,(x,y,-1.5),-1.53,-1.47,folder):
            raise ValueError(f"Missing B1 bay roof over {x},{y}")
    front,west,back,east=(7.087,-35.598),(-.988,-40.122),(-1.310,-42.004),(6.592,-38.486)
    for (x,y),(u,v),fractions in (
        (front,west,(.08,.47,.92)),(east,back,(.08,.47,.92)),
        (west,back,(.22,.55)),(east,front,(.22,.55)),
    ):
        axis = 1 if abs(x-u)>abs(y-v) else 0
        for t in fractions:
            point = (x+(u-x)*t,y+(v-y)*t,-3.2)
            if not index.hits(axis,point,point[axis]-.28,point[axis]+.28,glass):
                raise ValueError(f"Missing B1 vestibule sidelight at {point}")
    print("PASS: low B1 roof at three positions and glazing flanking the lobby doors")


def verify_guide_edges(actors, geometry):
    # Probe both sides of the independently traced 1F guide edges. Headroom
    # alone could not detect the old balcony projecting into this corner.
    folder="Base Camp/01 1F/Court terrace"
    paving={n:g for n,g in geometry.items() if "Upper_court_paving_stone_surface" in n}
    if not paving:
        raise ValueError("Missing top surface of the outdoor terrace")
    index=FaceIndex(actors,paving,(folder,))
    for (x0,y0),(x1,y1) in (((-3.73,-42.87),(6.52,-39.06)),
                             ((8.91,-38.34),(13.26,-15.28))):
        dx,dy=x1-x0,y1-y0
        length=hypot(dx,dy)
        for t in (.15,.4,.65,.86):
            x,y=x0+t*dx,y0+t*dy
            for offset in (-.72,.72):
                p=x+offset*dy/length,y-offset*dx/length,-.15
                hits=index.hits(2,p,-.18,-.12,folder)
                if bool(hits)!=(offset>0):
                    raise ValueError(f"Upper terrace misses 1F guide at {p[:2]}")
    print("PASS: stored upper paving follows both 1F guide edges on 16 probes")


def verify_court_stair(actors, geometry):
    from court_stair import DECK_EDGE, FLIGHT_ROWS, FOOT, HEAD, LOW_Z, TOP_Z, WALK_WIDTH

    verify_glazed_bay(actors,geometry)
    verify_guide_edges(actors,geometry)
    frame=StairFrame.between(HEAD,FOOT)
    rows=tuple(FLIGHT_ROWS)
    if not rows or any(len(row)!=3 or not all(map(isfinite,row)) or row[1]<=row[0] for row in rows):
        raise ValueError("Court stair has no valid flight rows")
    if WALK_WIDTH<=0 or LOW_Z>=TOP_Z or len(DECK_EDGE)<2:
        raise ValueError("Court stair width, elevations, or deck boundary are invalid")
    if any(abs(a[1]-b[0])>TOP_TOLERANCE for a,b in zip(rows,rows[1:])):
        raise ValueError("Court stair flight rows leave a gap or overlap")

    prefixes={actor["Properties"]["FolderPath"].partition("/")[0] for actor in actors}
    rotated={name:(mesh,[frame.local(point) for point in points])
             for name,(mesh,points) in geometry.items()}
    visual=FaceIndex(actors,rotated,prefixes)
    collision=StairColliderIndex(actors,geometry,prefixes,frame)
    terrain=Heightfield(actors)
    offsets=(-.33*WALK_WIDTH,0,.33*WALK_WIDTH)
    problems=[]

    def rays(index, axis, point, near, far):
        return [hit for prefix in prefixes for hit in index.hits(axis,point,near,far,prefix)]

    def note(label, point, message, hit=None):
        xyz=frame.plan(point)
        cause=f" ({hit[-1]})" if hit else ""
        problems.append(f"{label} at plan {xyz[0]:.2f},{xyz[1]:.2f},{xyz[2]:.2f} m: "
                        f"{message}{cause}")

    def support_and_headroom(label, station, across, top):
        point=station,across,top
        rendered=rays(visual,2,point,top-TOP_TOLERANCE,top+TOP_TOLERANCE)
        colliders=rays(collision,2,point,top-.32,top+TOP_TOLERANCE)
        if not rendered:
            note(label,point,"visible tread or landing surface missing")
        if not any(abs(hit[1]-top)<=TOP_TOLERANCE for hit in colliders):
            note(label,point,"blocking tread or landing support missing")
        for index,kind in ((visual,"geometry"),(collision,"collision")):
            hits=rays(index,2,point,top+.045,top+HEADROOM)
            if hits:
                note(label,point,f"{kind} crosses the standing clearance",hits[0])
        x,y,_=frame.plan(point)
        for stride in (1,2):
            if terrain.max_triangle_height(x,y,stride)>top+TOP_TOLERANCE:
                note(label,point,f"the {terrain.cell*stride:.1f} m terrain covers the tread")

    def travel(label, start, end, across, top):
        for rise in (.33,1.10,1.72,HEADROOM):
            point=(start+end)/2,across,top+rise
            for index,kind in ((visual,"geometry"),(collision,"collision")):
                hits=rays(index,0,point,start,end)
                if hits:
                    note(label,point,f"{kind} blocks movement along the stair axis",hits[0])

    for j in range(7):
        along=-(j+.5)*LANDING_RUN/7
        for across in offsets:
            support_and_headroom("upper landing approach",along,across,TOP_Z)
    for across in offsets:
        travel("upper landing approach",-LANDING_RUN,-.035,across,TOP_Z)

    for index,(start,end,top) in enumerate(rows,1):
        label=f"flight row {index}"
        for across in offsets:
            for fraction in (.24,.50,.76):
                support_and_headroom(label,start+fraction*(end-start),across,top)
            lead=start+.20*(end-start)
            tail=end-.20*(end-start)
            travel(label,lead,tail,across,top)
            if index<len(rows):
                following,following_end,following_top=rows[index]
                travel(f"{label} to {index+1}",tail,following+.2*(following_end-following),
                       across,max(top,following_top))
            elif abs(top-LOW_Z)<=.32:
                support_and_headroom("lower connection",end+.11,across,LOW_Z)
    if problems:
        first=problems[:24]
        tail=f"\n  ... {len(problems)-len(first)} more failing samples" if len(problems)>len(first) else ""
        raise ValueError(f"Court stair: {len(problems)} failing samples\n  "+"\n  ".join(first)+tail)
    print(f"PASS: {len(rows)} court stair rows; support, clearance, movement and {LANDING_RUN:.1f} m upper approach")


if __name__=="__main__":
    try:
        path=Path(sys.argv[1]) if len(sys.argv)>1 else SCENE_PATH
        verify_court_stair(*load_scene(path))
    except (OSError,ValueError,KeyError,ImportError,TypeError) as error:
        print(f"FAIL: {error}",file=sys.stderr)
        sys.exit(1)
