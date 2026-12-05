"""Public room and corridor partitions from the education-building drawings."""

from dataclasses import dataclass
from math import ceil, hypot

import base


WALL_DEPTH = .17
DOOR_HEIGHT = 2.30
CASING_WIDTH = .045
CASING_DEPTH = .018
CASING_REBATE = .004
CASING_COLOR = "#989898"
WALLS = ("#CEBBA4","#D5D0C2","#DFDED6","#DBDDD6","#DBDDD6")


@dataclass(frozen=True)
class Partition:
    label: str
    normal: str
    line: float
    start: float
    end: float
    openings: tuple = ()
    ceiling: float | None = None

    def xy(self, along):
        return (self.line,along) if self.normal=="x" else (along,self.line)


# The plan data is the heavy white building geometry in EEP_B1 to EEP_4.
# The diagrams put Base Camp on the right; their image axes map to -Y and -X.
# Dimensions are rounded to the survey assembly and omit minor service cells.
LOWER_FLOOR = (
    Partition("Cafeteria inner wall","x",20.8,-39.45,-11.90,((-30.3,1.45),(-20.55,1.42))),
    Partition("Cafeteria back return","y",-28.50,20.885,32.65),
    Partition("Lower west gallery wall","x",-22.1,-35.74,-3.80,((-27.2,1.38),(-14.35,1.28),(-6.2,1.15))),
    Partition("Gallery room divider","y",-13.15,-32.65,-22.185),
    # The 141–153 s walkthrough faces a light timber wall. A second
    # opening carries the vestibule route into the Jungle Step passage.
    Partition("Lower lobby western wall","y",-46.35,-16.80,base.WEST_PORTAL,
              ((-11.1,1.36),(-5.7,1.56),(.96,1.50))),
    Partition("Lower lobby eastern wall","y",-46.35,base.WEST_PORTAL,19.8,((6.6,1.45),(14.1,1.24)),
              ceiling=base.DECK_Z-.23),
    Partition("Lower lobby side return","x",-16.80,-55.65,-46.435),
)

GROUND_FLOOR = (
    Partition("East arrival and gallery wall","x",23.4,-42.36,-12.60,((-38.0,1.24),(-33.5,1.46),(-18.2,1.30))),
    Partition("East gallery room divider","y",-28.4,23.485,32.65),
    Partition("East arrival room rear wall","y",-44.14,23.4,32.65,((26.15,1.40),)),
    Partition("West meeting passage wall","x",-23.25,-40.90,-4.68,
              ((-37.72,1.30),(-31.0,1.55),(-21.80,1.26),(-10.35,1.16))),
    Partition("West public room division","y",-23.25,-32.65,-23.335),
    Partition("Timber hall approach wall","y",-47.36,-16.65,-5.54,((-10.37,1.60),)),
    Partition("Timber hall approach return","x",-16.65,-55.66,-47.445),
)

SECOND_FLOOR = (
    Partition("East learning passage wall","x",23.0,-44.15,-12.55,
              ((-39.55,1.44),(-28.2,1.45),(-18.1,1.36))),
    Partition("East broad teaching room divider","y",-24.5,23.085,32.65),
    Partition("West learning passage wall","x",-23.07,-43.55,-4.35,
              ((-40.12,1.20),(-28.45,1.62),(-19.70,1.26),(-8.95,1.25))),
    Partition("West broad teaching room divider","y",-24.16,-32.65,-23.155),
    Partition("South learning passage wall","y",-46.25,-22.985,base.WEST_PORTAL-.315,
              ((-17.18,1.19),(-9.15,1.40),(-1.54,1.35))),
    Partition("South broad teaching room divider","x",-10.20,-55.65,-46.335),
)

UPPER_FLOORS = (
    Partition("East court gallery wall","x",23.0,-43.95,-19.17,((-39.81,1.49),(-28.76,1.47))),
    Partition("East teaching room division","y",-24.50,23.085,32.65),
    Partition("West court gallery wall","x",-22.85,-43.95,-4.57,
              ((-39.55,1.27),(-28.0,1.36),(-19.72,1.36),(-8.79,1.28))),
    Partition("West teaching room division","y",-24.0,-32.65,-22.935),
    Partition("Road wing gallery wall","y",-46.30,-22.765,22.915,
              ((-15.54,1.35),(-5.06,1.34),(3.25,1.30),(13.8,1.30))),
    Partition("Road wing study room division","x",-1.04,-55.65,-46.385),
    Partition("Garden bridge gallery wall","y",-10.08,-22.765,22.915,
              ((-14.05,1.35),(-3.35,1.30),(5.10,1.39),(15.63,1.33))),
    Partition("Garden bridge study room division","x",.64,-9.995,-.30),
)
# EEP_3 and EEP_4 repeat the principal public gallery and classroom divisions.
PARTITIONS = (LOWER_FLOOR,GROUND_FLOOR,SECOND_FLOOR,UPPER_FLOORS,UPPER_FLOORS)


def floor_z(level):
    return base.B1_Z if level==0 else (level-1)*base.FLOOR_HEIGHT


def ceiling_z(level, partition):
    return floor_z(level+1)-.27 if partition.ceiling is None else partition.ceiling


def wall_folder(level):
    return f"Base Camp/{base.LABELS[level]}/Interior"


def opening_limits(partition):
    return tuple((c-w/2,c+w/2) for c,w in sorted(partition.openings))


def wall_solids(partition, bottom, top):
    start=partition.start
    for lo,hi in opening_limits(partition):
        yield start,lo,bottom,top,"Wall"
        yield lo,hi,bottom+DOOR_HEIGHT,top,"Lintel"
        start=hi
    yield start,partition.end,bottom,top,"Wall"


def add_door_casing(scene, wall, floor, folder):
    face_distance = WALL_DEPTH/2 + CASING_DEPTH/2 - CASING_REBATE
    head = floor + DOOR_HEIGHT
    for lo,hi in opening_limits(wall):
        casing = (("Jamb",lo-CASING_WIDTH,lo,floor,head),
                  ("Jamb",hi,hi+CASING_WIDTH,floor,head),
                  ("Head",lo-CASING_WIDTH,hi+CASING_WIDTH,head,head+CASING_WIDTH))
        for part,a,b,z0,z1 in casing:
            x,y = wall.xy((a+b)/2)
            for side in (-face_distance,face_distance):
                if wall.normal == "x":
                    center,size = (x+side,y,(z0+z1)/2),(CASING_DEPTH,b-a,z1-z0)
                else:
                    center,size = (x,y+side,(z0+z1)/2),(b-a,CASING_DEPTH,z1-z0)
                scene.box(f"{wall.label} Casing {part}",center,size,CASING_COLOR,
                          f"{folder}/Door trim",collision=False)


def build(scene):
    for level,walls in enumerate(PARTITIONS):
        bottom=floor_z(level)
        folder=wall_folder(level)
        for wall in walls:
            z_top=ceiling_z(level,wall)
            for lo,hi,z0,z1,part in wall_solids(wall,bottom,z_top):
                x,y=wall.xy((lo+hi)/2)
                longitudinal=hi-lo
                sxy=(WALL_DEPTH,longitudinal) if wall.normal=="x" else (longitudinal,WALL_DEPTH)
                scene.box(f"{wall.label} {part}",(x,y,(z0+z1)/2),(*sxy,z1-z0),
                          WALLS[level],folder)
            add_door_casing(scene,wall,bottom,folder)


def qa_doors():
    return tuple(
        {"level":level,"label":f"{wall.label} opening {i}","center":(*wall.xy(c),floor_z(level)),
         "normal":wall.normal,"width":width,"height":DOOR_HEIGHT,
         "thickness":WALL_DEPTH,"folder":wall_folder(level)}
        for level,walls in enumerate(PARTITIONS) for wall in walls
        for i,(c,width) in enumerate(sorted(wall.openings),1)
    )


def verify_public_paths(visual,physical):
    # Independent image-registered routes use the actual stored actor mesh
    # faces and engine collision boxes. Traverse both layers of the lobby.
    front=base.Line((7.087,-35.598),(-.988,-40.122))
    back=base.Line((6.592,-38.486),(-1.310,-42.004))
    routes=[]
    for name,frac in (("left",.28),("right",.77)):
        u,v=front.at(frac*front.length)
        a,b=back.at(frac*back.length)
        routes.append(("B1 glazed lobby "+name,base.B1_Z,
                       ((u-.49,v+.87),(u,v),(a,b),(a,-43.7),(.96,-44.65),(.96,-47.55))))
    routes.extend((("B1 dining",base.B1_Z,((11.3,-20.25),(14.4,-20.25),(19.5,-20.55),(22.7,-20.55))),
                   ("1F east terrace",0.,((18.80,-3.30),(20.25,-3.30),(23.70,-3.30))),
                   ("1F west garden",0.,((-18.80,1.6),(-18.80,-.3),(-18.80,-3.75)))))
    for name,datum,path in routes:
        for (x,y),(u,v) in zip(path,path[1:]):
            dx,dy=u-x,v-y
            distance=hypot(dx,dy)
            count=max(1,ceil(distance/.20))
            for lateral in (-.34,0,.34):
                ax,ay=x-lateral*dy/distance,y+lateral*dx/distance
                for i in range(count):
                    x0,y0=ax+dx*i/count,ay+dy*i/count
                    x1,y1=ax+dx*(i+1)/count,ay+dy*(i+1)/count
                    for z in (datum+.12,datum+1.00,datum+1.86):
                        # Horizontal and vertical legs of a short local
                        # grid path meet at a common point without gaps.
                        for axis,lo,hi in ((0,x0,x1),(1,y0,y1)):
                            if abs(hi-lo)<1.e-7: continue
                            for index in (visual,physical):
                                hits=index.hits(axis,(x1,y0,z),min(lo,hi),max(lo,hi),"Base Camp")
                                if hits:
                                    raise ValueError(f"{name} blocked at {(x1,y0,z)} by {hits[0]}")
    for frac in (.28,.77):
        u,v=front.at(frac*front.length,.37)
        w,k=back.at(frac*back.length)
        for x,y in ((u,v),(w,k-.30),(w,-42.75),(.96,-45.5)):
            for index in (visual,physical):
                if not index.hits(2,(x,y,base.B1_Z),base.B1_Z-.025,base.B1_Z+.025,"Base Camp"):
                    raise ValueError(f"B1 lobby floor gap at {(x,y)}")
    print("BASE public entries: five exterior routes, twin lobby screens and support through to the interior")


def qa_slabs():
    return (
        *({"label":f"{base.LABELS[i]} west public gallery","level":i,
           "point":(-20.2,-29.2,floor_z(i)),"folder":f"Base Camp/{base.LABELS[i]}/Slabs",
           "open":False} for i in (0,1)),
        {"label":"2F recessed west public gallery","level":2,
         "point":(-21.4,-29.2,floor_z(2)),"folder":"Base Camp/02 2F/Slabs","open":False},
        {"label":"2F exposed roof outside recessed west facade","level":2,
         "point":(-18.35,-29.2,floor_z(2)-.02),"folder":"Base Camp/02 2F/West court setback","open":False},
        {"label":"2F courtyard beyond the west roof edge","level":2,
         "point":(-16.35,-29.2,floor_z(2)),"folder":"Base Camp/02 2F/Slabs","open":True},
        *({"label":f"{base.LABELS[i]} near the west classroom wall","level":i,
           "point":(-21.05,-29.2,floor_z(i)),"folder":f"Base Camp/{base.LABELS[i]}/Slabs",
           "open":False} for i in (3,4)),
        {"label":"1F Jungle Step well","level":1,"point":(-1.6,-52.0,0.0),
         "folder":"Base Camp/01 1F/Slabs","open":True},
        {"label":"3F courtyard void","level":3,"point":(0,-27.50,floor_z(3)),
         "folder":"Base Camp/03 3F/Slabs","open":True},
    )


# Eye and look-at locations in plan-space meters for inside the public areas.
INTERIOR_VIEWS = (
    ("BASE B1 café",(14.0,-34.1,-3.53),(17.1,-24.5,-3.53)),
    ("BASE 1F passage",(-20.05,-34.75,1.61),(-20.62,-20.0,1.60)),
    ("BASE 2F learning passage",(21.22,-37.4,5.16),(22.10,-25.2,5.10)),
    ("BASE 3F study passage",(-21.43,-37.35,8.71),(-22.12,-22.3,8.67)),
    ("BASE 4F garden bridge",(13.2,-11.54,12.26),(1.67,-11.37,12.20)),
)
