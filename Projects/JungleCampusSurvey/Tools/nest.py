"""NEST Camp public exterior, reconstructed in campus plan coordinates.

The 1F and 4F diagrams provide the outer mass and courtyard proportions.
The miniature at 22.13 and 63.50 s shows the inner window repeats, glazing,
and wing-end slit. The 27, 32, and 97 s angles show the roof joints and outer
window rhythm. The night walkthrough informs the pale facade and dark glazing.
"""

from dataclasses import dataclass
from math import atan2, ceil, degrees, hypot
import crossing_paving


LEFT, RIGHT = -33.0, 33.0
MOUTH, REAR = 10.70, 70.70
COURT_LEFT, COURT_RIGHT, COURT_REAR = -17.8, 17.8, 56.6
HEIGHTS = (0.0, 3.35, 6.7, 10.05)
WALL_TOP, ROOF_LINE = 13.4, 13.58
ENTRY_WIDTH, ENTRY_HEIGHT = 1.70, 2.32

SHELL = "#CFD2D3"
PANEL = "#D3D6D6"
END = "#A9ADAE"
SILL = "#ADB3B3"
PANEL_JOINT = "#B7BDBC"
BASE = "#AEAEA4"
SLAB = "#BBBFB7"
GLASS = ("#41525C", "#4F6065", "#46565B")
FRAME = "#303B3F"
ROOF = "#D2D5D3"
POCKET = "#AFB3AD"
CAP = "#C3C5BD"

ROOF_POCKETS = ((-29.4, -20.2, 57.3, 63.1), (20.3, 29.2, 57.3, 63.5))
STAIR_CORES=tuple((x,y) for x in (-30.52,27.12) for y in (11.32,57.28))
STAIR_WIDTH,LANDING,FLIGHT=3.16,.94,2.68


def slab_cells(floor, inset=0.0):
    from base import rectangular_union
    rectangle=((LEFT+inset,RIGHT-inset,MOUTH+inset,REAR-inset),)
    holes=[(COURT_LEFT-inset,COURT_RIGHT+inset,MOUTH+inset,COURT_REAR+inset)]
    if floor>1:
        holes.extend((x,x+STAIR_WIDTH,y+LANDING,y+2*LANDING+FLIGHT) for x,y in STAIR_CORES)
    return tuple(rectangular_union(rectangle,holes))


def floor_plate(scene, level, z):
    from base import boundary_edges
    floor = HEIGHTS.index(z) + 1
    # At ground level the plinth itself carries the surface to the door.
    # Upstairs the slab edge is embedded inside the wall, behind its finish.
    cells = slab_cells(floor, inset=.38 if floor == 1 else .17)
    index={point:i for i,point in enumerate(dict.fromkeys(p for cell in cells for p in cell))}
    count=len(index)
    vertices=[(x,y,top) for top in (z-.24,z) for x,y in index]
    faces=[]
    for cell in cells:
        tile=tuple(index[p] for p in cell)
        faces.extend((tuple(reversed(tile)),tuple(i+count for i in tile)))
    faces.extend((index[a],index[b],index[b]+count,index[a]+count) for a,b in boundary_edges(cells))
    scene.mesh(f"Nest {level} floor plate", vertices, faces, SLAB, f"Nest Camp/{level}/Floor Plates")


@dataclass(frozen=True)
class Elevation:
    name: str
    start: tuple
    finish: tuple

    @property
    def length(self):
        return hypot(self.finish[0] - self.start[0], self.finish[1] - self.start[1])

    def panel(self, scene, name, u0, u1, z0, z1, inner, outer, color, folder, *, collision=True):
        x, y = self.start
        tx = (self.finish[0] - x) / self.length
        ty = (self.finish[1] - y) / self.length
        u, depth = (u0 + u1) / 2, (inner + outer) / 2
        center = (x + u * tx + depth * ty, y + u * ty - depth * tx, (z0 + z1) / 2)
        scene.box(f"{self.name} {name}", center, (u1 - u0, outer - inner, z1 - z0), color, folder,
                  yaw=degrees(atan2(ty, tx)), collision=collision)


WEST_STREET = Elevation("West street", (LEFT, REAR), (LEFT, MOUTH))
EAST_STREET = Elevation("East street", (RIGHT, MOUTH), (RIGHT, REAR))
REAR_STREET = Elevation("Back street", (RIGHT, REAR), (LEFT, REAR))
WEST_GARDEN = Elevation("West garden", (COURT_LEFT, MOUTH), (COURT_LEFT, COURT_REAR))
EAST_GARDEN = Elevation("East garden", (COURT_RIGHT, COURT_REAR), (COURT_RIGHT, MOUTH))
REAR_GARDEN = Elevation("Back garden", (COURT_LEFT, COURT_REAR), (COURT_RIGHT, COURT_REAR))
WEST_END = Elevation("West wing end", (LEFT, MOUTH), (COURT_LEFT, MOUTH))
EAST_END = Elevation("East wing end", (COURT_RIGHT, MOUTH), (RIGHT, MOUTH))
SIDES = (WEST_STREET, EAST_STREET, REAR_STREET, WEST_GARDEN, EAST_GARDEN, REAR_GARDEN, WEST_END, EAST_END)


@dataclass(frozen=True)
class GardenEntrance:
    name: str
    face: Elevation
    x: float
    approach_width: float
    # Distance outside the facade and top of each stone. Threshold and
    # interior have a common 0 m datum; approach heights follow site grade.
    steps: tuple

    @property
    def span(self):
        center=self.x-self.face.start[0]
        return center-ENTRY_WIDTH/2,center+ENTRY_WIDTH/2

    def stone_bounds(self):
        edge=self.face.start[1]
        for i,(distance,z) in enumerate(self.steps):
            next_distance=self.steps[i+1][0] if i+1<len(self.steps) else 0.
            yield (self.x-self.approach_width/2,self.x+self.approach_width/2,
                   edge-distance,edge-next_distance,z)


# Four exterior gaps and arrows are visible on the 1F EEP. The campus
# guide independently places the same four NEST Gate symbols at the
# court-side corners. The wing doors are offset from the bedroom corridors.
GARDEN_ENTRANCES=(
    GardenEntrance("A wing entrance",EAST_END,19.25,2.45,((1.72,-.33),(1.34,-.17),(.96,0.))),
    GardenEntrance("C wing entrance",WEST_END,-19.25,2.25,((1.42,-.33),(1.06,-.17),(.70,0.))),
    GardenEntrance("B east garden entrance",REAR_GARDEN,16.62,2.05,((1.92,-.30),(1.47,-.15),(1.02,0.))),
    GardenEntrance("B west garden entrance",REAR_GARDEN,-16.62,2.05,((1.60,-.15),(1.12,0.))),
)


def solid_spans(begin,end,gaps):
    for lo,hi in sorted(gaps):
        if lo>=end: break
        if hi<=begin: continue
        if lo>begin: yield begin,lo
        begin=max(begin,hi)
    if begin<end: yield begin,end


def entrance_frame(scene,gate,folder):
    lo,hi=gate.span
    for a,b in ((lo-.115,lo),(hi,hi+.115)):
        gate.face.panel(scene,"stone entrance jamb",a,b,0,ENTRY_HEIGHT+.12,-.34,.176,CAP,folder)
    gate.face.panel(scene,"stone entrance head",lo,hi,ENTRY_HEIGHT,ENTRY_HEIGHT+.12,-.34,.176,CAP,folder)


def window(scene, side, left, right, bottom, top, pane, folder):
    outer = 0.036
    middle = (left + right) / 2
    transom=bottom+(top-bottom)*.47
    for a, b in ((left, left + 0.09), (middle - 0.026, middle + 0.026), (right - 0.09, right)):
        for low, high in ((bottom + .09, transom - .030), (transom + .030, top - .09)):
            side.panel(scene, "recessed window frame", a, b, low, high, -0.30, -0.223, FRAME, folder)
    for lo, hi in ((bottom, bottom + 0.09),(transom-.030,transom+.030),(top - 0.09, top)):
        side.panel(scene, "recessed window rail", left, right, lo, hi, -0.30, -0.223, FRAME, folder)
    side.panel(scene, "projecting sill", left - 0.055, right + 0.055, bottom - 0.044, bottom + 0.057,
               -0.24, outer + 0.027, SILL, folder, collision=False)
    side.panel(scene, "window head", left - 0.055, right + 0.055, top - 0.065, top + 0.046,
               -0.235, outer, SILL, folder, collision=False)
    for u0, u1 in ((left - 0.055, left + 0.068), (right - 0.068, right + 0.055)):
        side.panel(scene, "window jamb", u0, u1, bottom + 0.057, top - 0.065,
                   -0.235, outer, SILL, folder, collision=False)
    for u0, u1 in ((left + 0.09, middle - 0.026), (middle + 0.026, right - 0.09)):
        for lo,hi in ((bottom+.09,transom-.030),(transom+.030,top-.09)):
            side.panel(scene, "blue gray glazing", u0, u1,lo,hi,
                       -0.269, -0.248, pane+"A6",folder,collision=False)


def window_bays(scene, side, begin, end, count, z, folder, corner_return=0.):
    sill, lintel = z + 0.81, z + 2.53
    start, finish = begin + corner_return, end - corner_return
    side.panel(scene, "continuous upper panels", start, finish, lintel, z + 3.35, -0.34, 0, PANEL, folder)
    side.panel(scene, "continuous sill panels", start, finish, z, sill, -0.34, 0, SHELL, folder)
    pitch = (end - begin) / count
    pier = 0.215 * pitch
    for i in range(count):
        u0, u1 = begin + pitch * i, begin + pitch * (i + 1)
        left, right = u0 + pier, u1 - pier
        side.panel(scene, "solid window pier", max(u0,start), left, sill, lintel, -0.34, 0, PANEL, folder)
        side.panel(scene, "solid window pier", right, min(u1,finish), sill, lintel, -0.34, 0, PANEL, folder)
        window(scene, side, left, right, sill, lintel, GLASS[i % len(GLASS)], folder)
        if i > 0:
            side.panel(scene, "panel joint", u0 - 0.012, u0 + 0.012, z + 0.08, z + 3.27,
                       0.001, 0.009, PANEL_JOINT, folder, collision=False)


def vertical_strip(scene, side, center, width, bottom, top, front, folder):
    u0, u1 = center - width / 2, center + width / 2
    jamb = 0.078
    for a, b in ((u0, u0 + jamb), (u1 - jamb, u1)):
        side.panel(scene, "ribbon window jamb", a, b, bottom, top, front - 0.36, front, FRAME, folder)
    floors = (bottom, *(z for z in HEIGHTS if bottom < z < top), top)
    for level, ceiling in zip(floors, floors[1:]):
        lo, hi = level + 0.115, ceiling - 0.09
        for a, b in ((level, lo), (hi, ceiling)):
            side.panel(scene, "ribbon window transom", u0 + jamb, u1 - jamb, a, b,
                       front - 0.36, front, FRAME, folder)
        side.panel(scene, "dark vertical glazing", u0 + jamb, u1 - jamb, lo, hi,
                   front - 0.021, front, GLASS[0] + "BA", folder, collision=False)

SLATE_TEXTURE = "Residence_End_Cladding.png"
CLADDING_BASE, CLADDING_SPAN = -.40, 14.0


def write_cladding_texture(assets):
    from PIL import Image

    # The fine horizontal joints belong to the wall finish. Averaging
    # their coverage in the texels keeps the pale joint legible obliquely.
    rows = 1024
    image = Image.new("RGB", (8, rows))
    pixels = []
    for row in range(rows):
        z = CLADDING_BASE + (row+.5)*CLADDING_SPAN/rows
        distance = abs((z+.28) % .56 - .28)
        shade = max(0., min(1., (.008 + CLADDING_SPAN/(2*rows) - distance)*rows/CLADDING_SPAN))
        pixels.extend([tuple(round(v-14*shade) for v in (169,173,174))]*8)
    image.putdata(pixels)
    image.save(assets/SLATE_TEXTURE)


def wing_end(scene, side, slit_center, slit_width):
    from hitori_scene import BOX_FACES

    folder = f"Nest Camp/End Elevations/{side.name}"
    bottom, top = 0.19, 12.56
    left, right = slit_center - slit_width / 2, slit_center + slit_width / 2
    gate=next(e for e in GARDEN_ENTRANCES if e.face==side)
    shell_areas=[]
    for lo,hi in ((-.35,bottom),(bottom,ENTRY_HEIGHT),(ENTRY_HEIGHT,top),(top,WALL_TOP)):
        holes=[gate.span] if lo<ENTRY_HEIGHT else []
        if bottom<=lo<top: holes.append((left,right))
        shell_areas.extend((a,b,lo,hi) for a,b in solid_spans(0,side.length,holes))
    entrance_frame(scene,gate,folder)
    vertices, faces, uvs = [], [], []
    for u0, u1, z0, z1 in shell_areas:
        # Beyond the corner only the projecting skin returns. The side
        # walls already own the first 34 cm of the inward part of the cap.
        divisions = sorted({u0, u1, *(u for u in (.34, side.length-.34) if u0 < u < u1)})
        for a, b in zip(divisions, divisions[1:]):
            inner = -.28 if .34 <= (a+b)/2 <= side.length-.34 else 0.0
            offset = len(vertices)
            for z in (z0, z1):
                for u, depth in ((a, .155), (b, .155), (b, inner), (a, inner)):
                    vertices.append((side.start[0]+u, side.start[1]-depth, z))
                    uvs.append((u/side.length, (z-CLADDING_BASE)/CLADDING_SPAN))
            faces.extend(tuple(offset+i for i in face) for face in BOX_FACES)
    scene.mesh(side.name+" slate cladding", vertices, faces, "#FFFFFF", folder,
               texture=SLATE_TEXTURE, uvs=uvs)
    vertical_strip(scene, side, slit_center, slit_width, bottom, top, 0.004, folder)


def rear_glazing(scene, side, folder):
    bottom, top = 0.31, 2.72
    gates=[e for e in GARDEN_ENTRANCES if e.face==side]
    gaps=[e.span for e in gates]
    for lo,hi in solid_spans(0,side.length,gaps):
        side.panel(scene,"base of common glazing",lo,hi,0,bottom,-.35,.06,SHELL,folder)
    side.panel(scene, "common glazing soffit", 0, side.length, top, 3.35, -0.35, 0.06, PANEL, folder)
    pitch = side.length / 19
    for index in range(19):
        left = 0.0 if index == 0 else pitch * index + 0.037
        right = side.length if index == 18 else pitch * (index + 1) - 0.037
        for a,b in solid_spans(left,right,gaps):
            side.panel(scene,"common garden glazing",a,b,bottom,top,-.19,-.16,GLASS[1]+"85",folder,collision=False)
    for index in range(1, 19):
        u = pitch * index
        for a,b in solid_spans(u-.037,u+.037,gaps):
            side.panel(scene,"garden glazing mullion",a,b,bottom,top,-.164,-.103,FRAME,folder,collision=False)
    for gate in gates:
        entrance_frame(scene,gate,folder)
        a,b=gate.span
        side.panel(scene,"glazed entrance transom",a,b,ENTRY_HEIGHT+.12,top,-.19,-.16,
                   GLASS[1]+"85",folder,collision=False)


def elevations(scene):
    for index, z in enumerate(HEIGHTS, 1):
        level = f"0{index} {index}F"
        floor_plate(scene, level, z)
        folder = f"Nest Camp/{level}/Facade Panels"
        window_bays(scene, WEST_GARDEN, 0.0, WEST_GARDEN.length, 11, z, folder)
        window_bays(scene, EAST_GARDEN, 0.0, EAST_GARDEN.length, 11, z, folder)
        window_bays(scene, REAR_STREET, 0.0, REAR_STREET.length, 15, z, folder, corner_return=.34)
        window_bays(scene, WEST_STREET, 0.0, 8.2, 2, z, folder)
        window_bays(scene, WEST_STREET, 13.8, 58.15, 10, z, folder)
        window_bays(scene, EAST_STREET, 2.0, 48.4, 10, z, folder)
        window_bays(scene, EAST_STREET, 53.3, 60.0, 2, z, folder)
        if index == 1:
            rear_glazing(scene, REAR_GARDEN, folder)
        else:
            window_bays(scene, REAR_GARDEN, 1.76, REAR_GARDEN.length - 1.65, 7, z, folder)

    folder = "Nest Camp/Exterior Ribbons"
    for side, u0, u1, inset_center, color, front in (
        (WEST_STREET, 8.2, 13.8, 10.5, END, 0.42), (WEST_STREET, 58.15, 60, 58.86, PANEL, 0.035),
        (EAST_STREET, 0, 2, 1.23, PANEL, 0.035), (EAST_STREET, 48.4, 53.3, 51.3, END, 0.32),
        (REAR_GARDEN, 0, 1.76, 0.87, END, 0.06),
        (REAR_GARDEN, REAR_GARDEN.length - 1.65, REAR_GARDEN.length, REAR_GARDEN.length - 0.82, END, 0.06),
    ):
        bottom = 3.35 if side == REAR_GARDEN else 0.0
        side.panel(scene, "continuous ribbon panels", u0, inset_center - 0.35, bottom, WALL_TOP,
                   -0.28, front, color, folder)
        side.panel(scene, "continuous ribbon panels", inset_center + 0.35, u1, bottom, WALL_TOP,
                   -0.28, front, color, folder)
        vertical_strip(scene, side, inset_center, 0.70, bottom, WALL_TOP, max(0.004, front - 0.13), folder)
    wing_end(scene, EAST_END, 6.8, 0.78)
    wing_end(scene, WEST_END, 7.9, 0.63)


def subtract_patch(bounds, cut):
    x0, x1, y0, y1 = bounds
    ax, bx = max(x0, cut[0]), min(x1, cut[1])
    ay, by = max(y0, cut[2]), min(y1, cut[3])
    if ax >= bx or ay >= by:
        return (bounds,)
    pieces = ((x0, ax, y0, y1), (bx, x1, y0, y1), (ax, bx, y0, ay), (ax, bx, by, y1))
    return tuple(bounds for bounds in pieces if bounds[1] > bounds[0] and bounds[3] > bounds[2])


def standing_seam(scene, bounds, pitch_axis, folder):
    x0, x1, y0, y1 = bounds
    if pitch_axis == "x":
        start, end, edge_a, edge_b = x0, x1, y0, y1
    else:
        start, end, edge_a, edge_b = y0, y1, x0, x1
    pitch = 0.365
    profile = [(start, ROOF_LINE)]
    for i in range(ceil((start + 0.03) / pitch), ceil((end - 0.03) / pitch)):
        center = pitch * i
        profile.extend((center + offset, ROOF_LINE + raise_by) for offset, raise_by in (
            (-0.025, 0.0), (-0.010, 0.031), (0.013, 0.031), (0.025, 0.0)))
    profile.append((end, ROOF_LINE))
    if pitch_axis == "x":
        vertices = [(t, edge, z) for t, z in profile for edge in (edge_a, edge_b)]
        faces = [(i, i + 2, i + 3, i + 1) for i in range(0, len(vertices) - 2, 2)]
    else:
        vertices = [(edge, t, z) for t, z in profile for edge in (edge_a, edge_b)]
        faces = [(i, i + 1, i + 3, i + 2) for i in range(0, len(vertices) - 2, 2)]
    scene.mesh("Standing seam metal roof", vertices, faces, ROOF, folder, collision=False)


def roof(scene):
    folder = "Nest Camp/05 Roof"
    regions = ((LEFT, COURT_LEFT, MOUTH, COURT_REAR), (COURT_RIGHT, RIGHT, MOUTH, COURT_REAR),
               (LEFT, RIGHT, COURT_REAR, REAR))
    for i, region in enumerate(regions):
        patches = (region,)
        for pocket in ROOF_POCKETS:
            patches = tuple(part for patch in patches for part in subtract_patch(patch, pocket))
        for x0, x1, y0, y1 in patches:
            scene.box("Roof support and fascia", ((x0 + x1) / 2, (y0 + y1) / 2, 13.473),
                      (x1 - x0, y1 - y0, 0.209), CAP, folder)
            standing_seam(scene, (x0, x1, y0, y1), "y" if i < 2 else "x", folder)

    for x0, x1, y0, y1 in ROOF_POCKETS:
        scene.box("Lower roof pocket slab", ((x0 + x1) / 2, (y0 + y1) / 2, 12.84),
                  (x1 - x0, y1 - y0, 0.24), POCKET, folder)
        rim = ((x0, y0), (x1, y0), (x1, y1), (x0, y1))
        for start, end in zip(rim, rim[1:] + rim[:1], strict=True):
            edge = Elevation("Roof pocket", start, end)
            edge.panel(scene, "low pocket upstand", 0, edge.length, 12.96, 13.60,
                       0.0, 0.13, CAP, folder)
    for x, y, width, depth, top in ((-30.85, 59.6, 4.1, 5.8, 15.16), (30.6, 60.3, 4.35, 5.2, 15.06)):
        scene.box("Raised gray roof volume", (x, y, (12.96 + top) / 2), (width, depth, top - 12.96),
                  "#92989B",folder)
        scene.box("Sheet metal roof volume coping", (x, y, top + 0.033),
                  (width + 0.12, depth + 0.12, 0.066), ROOF, folder)
    for side in SIDES:
        side.panel(scene, "narrow drip trim", 0, side.length, 13.40, 13.64, -0.13, 0.17, CAP, folder,
                   collision=False)


def garden_steps(scene):
    for gate in GARDEN_ENTRANCES:
        for i,(x0,x1,y0,y1,z) in enumerate(gate.stone_bounds(),1):
            foundation=gate.steps[0][1]-.65
            if gate.face in (WEST_END,EAST_END):
                crossing_paving.stone(scene,f"{gate.name} entry stone {i}",x0,x1,y0,y1,z,
                                      foundation,"Nest Camp/01 1F/Garden threshold")
                continue
            scene.box(gate.name+" approach stone",((x0+x1)/2,(y0+y1)/2,(z+foundation)/2),
                      (x1-x0,y1-y0,z-foundation),"#A7A8A0","Nest Camp/01 1F/Garden threshold")


def build(scene):
    for side in SIDES:
        side.panel(scene, "concrete plinth", 0, side.length, -3.2, 0.0, -0.38, 0.005, BASE,
                   "Nest Camp/00 Foundation")
    elevations(scene)
    garden_steps(scene)
    roof(scene)
