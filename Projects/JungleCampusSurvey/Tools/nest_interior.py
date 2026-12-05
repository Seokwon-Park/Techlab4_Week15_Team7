"""Room and circulation geometry for the three modeled NEST wings.

The exterior, floor levels and repetitive bays follow the reference model.
The supplied first-floor furniture plan fixes the twin-room arrangement,
the two laundries, gym and four garden vestibules. Upper-floor repeated
room uses are inferred from the numbered EEP rooms.
"""

from dataclasses import dataclass

import nest
import nest_fittings
from hitori_scene import actor, engine_point, scene_component, vec


CORRIDOR_WIDTH = 2.24
THICKNESS = 0.15
SLAB_THICKNESS = 0.24
WALL_HEIGHT = 3.35 - SLAB_THICKNESS
DOOR_WIDTH, DOOR_HEIGHT = 1.15, 2.18
COMMON_WIDTH = 1.44
WALL_COLOR = "#D9D5C9"
PARTITION_COLOR = "#DED8CB"
TRIM_COLOR = "#AAA394"
COLLISION_ROOT = "Nest Camp/Collision"
ROOM_START = nest.MOUTH + 0.27
A_HALL, C_HALL, B_HALL = 24.60, -25.40, 63.55
WALL_OFFSET = (CORRIDOR_WIDTH + THICKNESS) / 2
B_SOUTH, B_NORTH = B_HALL - WALL_OFFSET, B_HALL + WALL_OFFSET
A_IN, A_OUT = A_HALL - WALL_OFFSET, A_HALL + WALL_OFFSET
C_IN, C_OUT = C_HALL + WALL_OFFSET, C_HALL - WALL_OFFSET
FACADE_MARGIN = 0.27
B_COMMON_REAR_HALF = 6.4
B_COMMON_GARDEN_HALF = 14.5


@dataclass(frozen=True)
class RoomRow:
    name: str
    axis: str
    line: float
    rear: float
    edges: tuple
    door_width: float = DOOR_WIDTH
    first_partition: bool = True
    last_partition: bool = True

    @property
    def openings(self):
        if "rooms" not in self.name:
            return ((a+b)/2 for a,b in zip(self.edges,self.edges[1:]))
        # Consecutive keys have mirrored wet rooms. Their entrance sits at
        # the other end of the small entry passage beside the bathroom.
        return (a+.88 if i%2==0 else b-.88
                for i,(a,b) in enumerate(zip(self.edges,self.edges[1:])))


def evenly_spaced(start, finish, count):
    return tuple(start + (finish - start) * i / count for i in range(count + 1))


def rows(floor):
    garden_bays = evenly_spaced(nest.MOUTH, nest.COURT_REAR, 11)
    garden_edges = (ROOM_START, *garden_bays[1:-1], nest.COURT_REAR - 0.12)
    a_edges=c_edges=evenly_spaced(18.05,nest.COURT_REAR-.12,10)
    b_street_bays = evenly_spaced(nest.LEFT, nest.RIGHT, 15)
    b_street_edges = (nest.LEFT + FACADE_MARGIN, *b_street_bays[1:-1], nest.RIGHT - FACADE_MARGIN)
    b_garden_bays = evenly_spaced(nest.COURT_LEFT + 1.76, nest.COURT_RIGHT - 1.65, 7)
    b_garden_edges = (nest.COURT_LEFT + FACADE_MARGIN, *b_garden_bays[1:-1],
                      nest.COURT_RIGHT - FACADE_MARGIN)
    if floor == 1:
        # Pixels 286..919 on the furnished 1F sheet cover ten room modules.
        # The remaining space at each end belongs to the entrance/stair hall.
        garden_edges=evenly_spaced(18.05,nest.COURT_REAR-.12,10)
        a_edges=c_edges=garden_edges
    wings = (
        RoomRow("A Garden rooms", "y", A_IN, nest.COURT_RIGHT + FACADE_MARGIN, garden_edges),
        RoomRow("A Street rooms", "y", A_OUT, nest.RIGHT - FACADE_MARGIN, a_edges),
        RoomRow("C Garden rooms", "y", C_IN, nest.COURT_LEFT - FACADE_MARGIN, garden_edges),
        RoomRow("C Street rooms", "y", C_OUT, nest.LEFT + FACADE_MARGIN, c_edges),
    )
    if floor == 1:
        return wings + (
            RoomRow("B Back rooms West", "x", B_NORTH, nest.REAR - FACADE_MARGIN,
                    evenly_spaced(b_street_edges[0], -B_COMMON_REAR_HALF, 6)),
            RoomRow("B Back rooms East", "x", B_NORTH, nest.REAR - FACADE_MARGIN,
                    evenly_spaced(B_COMMON_REAR_HALF, b_street_edges[-1], 6)),
            RoomRow("B Garden corner core West", "x", B_SOUTH, nest.COURT_REAR + FACADE_MARGIN,
                    (C_IN, -B_COMMON_GARDEN_HALF), COMMON_WIDTH),
            RoomRow("B Garden corner core East", "x", B_SOUTH, nest.COURT_REAR + FACADE_MARGIN,
                    (B_COMMON_GARDEN_HALF, A_IN), COMMON_WIDTH),
        )
    return wings + (
        RoomRow("B Back rooms", "x", B_NORTH, nest.REAR - FACADE_MARGIN, b_street_edges),
        RoomRow("B Garden rooms", "x", B_SOUTH, nest.COURT_REAR + FACADE_MARGIN, b_garden_edges),
        RoomRow("B Garden corner core West", "x", B_SOUTH, nest.COURT_REAR + FACADE_MARGIN,
                (C_IN, b_garden_edges[0]), COMMON_WIDTH, last_partition=False),
        RoomRow("B Garden corner core East", "x", B_SOUTH, nest.COURT_REAR + FACADE_MARGIN,
                (b_garden_edges[-1], A_IN), COMMON_WIDTH, first_partition=False),
    )


def level_name(floor):
    return f"0{floor} {floor}F"


def interior_folder(floor):
    return f"Nest Camp/{level_name(floor)}/Interior"


def collision_folder(floor):
    return f"{COLLISION_ROOT}/{level_name(floor)}"


def qa_doors():
    result = []
    for floor, z in enumerate(nest.HEIGHTS, 1):
        for row in rows(floor):
            for i, u in enumerate(row.openings, 1):
                center = (row.line, u, z) if row.axis == "y" else (u, row.line, z)
                result.append({"level": level_name(floor), "center": center,
                               "normal": "x" if row.axis == "y" else "y", "width": row.door_width,
                               "height": DOOR_HEIGHT, "thickness": THICKNESS,
                               "folder": f"{interior_folder(floor)}/{row.name}",
                               "collision_folder": collision_folder(floor), "label": f"{row.name} opening {i}"})
    for gate in nest.GARDEN_ENTRANCES:
        folder=("Nest Camp/01 1F/Facade Panels" if gate.face==nest.REAR_GARDEN
                else "Nest Camp/End Elevations/"+gate.face.name)
        result.append({"level":"01 1F","center":(gate.x,gate.face.start[1],0.),"normal":"y",
                       "width":nest.ENTRY_WIDTH,"height":nest.ENTRY_HEIGHT,"thickness":.46,
                       "folder":folder,"collision_folder":COLLISION_ROOT+"/Envelope","label":gate.name})
    return tuple(result)


def qa_slabs():
    result = []
    for floor, z in enumerate(nest.HEIGHTS, 1):
        folder = f"Nest Camp/{level_name(floor)}/Floor Plates"
        for label, x, y, opened in (("A hall floor", A_HALL, 25.0, False),
                                     ("B cross hall floor", 0.0, B_HALL, False),
                                     ("C hall floor", C_HALL, 25.0, False),
                                     ("Open garden void", 0.0, 38.0, True)):
            result.append({"label": label, "level": level_name(floor), "point": (x, y, z),
                           "folder": folder, "collision_folder": collision_folder(floor), "open": opened})
    return tuple(result)


def verify_public_paths(index,collision):
    """From the first exterior tread through each lobby into the connecting hall."""
    for gate in nest.GARDEN_ENTRANCES:
        y=gate.face.start[1]
        if gate.face==nest.REAR_GARDEN:
            # A separate opening in the internal cross-hall wall links this public bay.
            hall=(B_COMMON_GARDEN_HALF+A_IN)/2 if gate.x>0 else (C_IN-B_COMMON_GARDEN_HALF)/2
            turn=y+3.0
        else:
            hall=A_HALL if gate.x>0 else C_HALL
            turn=y+4.8
        points=((gate.x,y-gate.steps[0][0]),(gate.x,turn),(hall,turn),(hall,B_HALL),(0.,B_HALL))
        for (ax,ay),(bx,by) in zip(points,points[1:]):
            axis=int(ay!=by)
            start,finish=sorted(((ax,ay)[axis],(bx,by)[axis]))
            for side in (-.40,0.,.40):
                for z in (.12,.90,1.82):
                    ray=(ax+axis*side,ay+(1-axis)*side,z)
                    for source in (index,collision):
                        hits=source.hits(axis,ray,start,finish,"Nest Camp")
                        if hits:
                            raise ValueError(f"{gate.name}: path from {(ax,ay)} to {(bx,by)} blocked at {hits[0]}")
        for x0,x1,y0,y1,z in gate.stone_bounds():
            for x in (gate.x-.4,gate.x+.4):
                point=(x,(y0+y1)/2,z)
                for source in (index,collision):
                    hits=source.hits(2,point,z-.012,z+.012,"Nest Camp")
                    if not hits:
                        raise ValueError(f"{gate.name}: missing visible or collision tread at {point}")


def box_parameters(bounds):
    x0, x1, y0, y1, z0, z1 = bounds
    return ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0)


def add_collider(components, name, bounds):
    center, dimensions = box_parameters(bounds)
    components.append(scene_component("UBoxComponent", f"{name} {len(components)}",
                                       engine_point(center), parent="DefaultSceneRoot", visible=False,
                                       BoxExtent=vec(engine_point(tuple(size / 2 for size in dimensions))),
                                       bBlockComponent=True, bGenerateOverlapEvents=False, bSimulatePhysics=False,
                                       bDrawOnlyIfSelected=True))


def start_colliders():
    return [scene_component("USceneComponent", "DefaultSceneRoot")]


def save_colliders(scene, name, folder, components):
    scene.actors.append(actor("AActor", name, folder, components, collision=True))


class ExteriorVisuals:
    """Keep the original render geometry while substituting precise collision."""

    def __init__(self, scene):
        self.scene = scene

    def box(self, name, center, dimensions, color, folder, yaw=0, *, collision=True):
        self.scene.box(name, center, dimensions, color, folder, yaw=yaw, collision=False)

    def mesh(self, name, vertices, faces, color, folder, *, collision=True, texture=None, uvs=None):
        self.scene.mesh(name, vertices, faces, color, folder, collision=False, texture=texture, uvs=uvs)


def along_wall(axis, line, a, b, lo, hi, width=THICKNESS):
    half = width / 2
    if axis == "y":
        return line - half, line + half, a, b, lo, hi
    return a, b, line - half, line + half, lo, hi


def wall_piece(scene, collision, name, bounds, color, folder):
    center, dimensions = box_parameters(bounds)
    scene.box(name, center, dimensions, color, folder, collision=False)
    if collision is not None:
        add_collider(collision, name, bounds)


def build_row(scene, row, floor, z, collision):
    folder = f"{interior_folder(floor)}/{row.name}"
    start, end = row.edges[0], row.edges[-1]
    header = z + DOOR_HEIGHT
    roof = z + WALL_HEIGHT
    low = start
    for u in row.openings:
        left, right = u - row.door_width / 2, u + row.door_width / 2
        wall_piece(scene, collision, "Corridor wall pier", along_wall(row.axis, row.line, low, left, z, header),
                   WALL_COLOR, folder)
        # Surface-mounted casings on each wall face. A single deep box
        # would duplicate the reveal and underside of the structural lintel.
        for face in (row.line - THICKNESS/2 - .008,row.line + THICKNESS/2 + .008):
            for a,b in ((left - .045,left),(right,right + .045)):
                wall_piece(scene,None,"Door jamb casing",along_wall(row.axis,face,a,b,z,header,.016),
                           TRIM_COLOR,folder)
            wall_piece(scene,None,"Door head casing",
                       along_wall(row.axis,face,left - .045,right + .045,header,header + .052,.016),
                       TRIM_COLOR,folder)
        low = right
    wall_piece(scene, collision, "Corridor wall pier", along_wall(row.axis, row.line, low, end, z, header),
               WALL_COLOR, folder)
    wall_piece(scene, collision, "Continuous wall and door lintels",
               along_wall(row.axis, row.line, start, end, header, roof), WALL_COLOR, folder)

    has_vestibule=(row.axis=="y" and floor==1 and row.edges[0]>ROOM_START+.1)
    first_index = 0 if row.first_partition and (row.axis == "x" or has_vestibule) else 1
    end_index = len(row.edges) if row.last_partition else -1
    partitions = row.edges[first_index:end_index]
    side = 1 if row.rear > row.line else -1
    near = row.line + side * THICKNESS / 2
    for u in partitions:
        if row.line == B_SOUTH and u in (C_IN, A_IN):
            continue  # The connected corridor return already closes this edge.
        a, b = sorted((near, row.rear))
        bounds = along_wall("x" if row.axis == "y" else "y", u, a, b, z, roof, 0.135)
        wall_piece(scene, collision, "Room partition", bounds, PARTITION_COLOR, folder)
    if "rooms" in row.name:
        nest_fittings.twin_rooms(scene,row,z,folder+"/Fittings",
                                 lambda name,bounds:add_collider(collision,name,bounds))


def floor_interior(scene, floor, z):
    collision = start_colliders()
    for cell in nest.slab_cells(floor):
        xx,yy=zip(*cell)
        add_collider(collision,"Floor slab",(min(xx),max(xx),min(yy),max(yy),z-SLAB_THICKNESS,z))
    grouped = rows(floor)
    for row in grouped:
        build_row(scene, row, floor, z, collision)
    for row in grouped[:4]:
        intervals=((row.edges[-1],B_SOUTH),)
        if "Street" in row.name:
            intervals=((row.edges[-1],57.16),(58.66,B_SOUTH))
        for lo,hi in intervals:
            bounds=along_wall("y",row.line,lo,hi,z,z+WALL_HEIGHT)
            wall_piece(scene,collision,"Corridor return",bounds,WALL_COLOR,f"{interior_folder(floor)}/Hall junctions")
    # Close the ends of the back garden's two outer bays against the connecting wing.
    for a, b in ((C_IN, nest.COURT_LEFT - 0.07), (nest.COURT_RIGHT + 0.07, A_IN)):
        bounds = along_wall("x", nest.COURT_REAR + FACADE_MARGIN, a, b, z, z + WALL_HEIGHT, 0.135)
        wall_piece(scene, collision, "Corner bay return", bounds, PARTITION_COLOR,
                   f"{interior_folder(floor)}/Hall junctions")
    if floor==1:
        nest_fittings.common_rooms(scene,interior_folder(floor),
                                   lambda name,bounds:add_collider(collision,name,bounds))
    nest_fittings.stair_cores(scene,floor,z,interior_folder(floor),
                              lambda name,bounds:add_collider(collision,name,bounds))
    save_colliders(scene, f"Nest_Collision_Floor_{floor}", collision_folder(floor), collision)


def side_bounds(side, a, b, lo, hi, outer):
    x, y = side.start
    tx, ty = (side.finish[0] - x) / side.length, (side.finish[1] - y) / side.length
    xs, ys = zip(*((x + u * tx + offset * ty, y + u * ty - offset * tx)
                  for u in (a, b) for offset in (-0.34, outer)), strict=True)
    return min(xs), max(xs), min(ys), max(ys), lo, hi


def exterior_collision(scene):
    collision = start_colliders()
    for side in nest.SIDES:
        gaps=[gate.span for gate in nest.GARDEN_ENTRANCES if gate.face==side]
        outer=.155 if side in (nest.EAST_END,nest.WEST_END) else .0
        for a,b in nest.solid_spans(0,side.length,gaps):
            add_collider(collision,"Exterior wall",side_bounds(side,a,b,-3.2,nest.WALL_TOP,outer))
        for a,b in gaps:
            add_collider(collision,"Entrance head",side_bounds(side,a,b,nest.ENTRY_HEIGHT,nest.WALL_TOP,outer))
    for gate in nest.GARDEN_ENTRANCES:
        for x0,x1,y0,y1,z in gate.stone_bounds():
            add_collider(collision,gate.name+" paving",(x0,x1,y0,y1,gate.steps[0][1]-.65,z))
    save_colliders(scene, "Nest_Collision_Envelope", f"{COLLISION_ROOT}/Envelope", collision)


def build(scene):
    nest.build(ExteriorVisuals(scene))
    exterior_collision(scene)
    for floor, z in enumerate(nest.HEIGHTS, 1):
        floor_interior(scene, floor, z)
