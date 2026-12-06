"""Public campus landscape reconstructed from the floor guide and model footage."""

from bisect import bisect_right
from dataclasses import dataclass
from math import atan2, ceil, cos, degrees, floor, hypot, pi, sin
from random import Random
from base import basement_court_right
from court_stair import approach_grade
import court_garden
import arrival_markings
import arrival_apron
import crossing_paving
from hitori_scene import engine_point, scene_component, vec


ORIGIN = (-68.4, -133.1, 0.0)
COLUMNS, ROWS, CELL = 193, 257, .9
NATIVE_COLUMNS, NATIVE_ROWS, NATIVE_CELL = 769, 1025, .225
NATIVE_TERRAIN_NAME = "Terrain_Heightfield_225mm"
# Align the grade transitions to the 30 cm side walls on both sides.
NATIVE_ORIGIN = (ORIGIN[0]+.075, ORIGIN[1], ORIGIN[2])
GROUND = "#7b8663"
GARDEN_PAVING = "#A3A5AE"
ROAD_PAVING = "#696C79"
GARDEN_TERRACE_PAVING = "#a79c89"
FRONT_LEVEL, B1_LEVEL, B1_Y = -.25, -5.15, -43.10
NEST_OPEN, NEST_BACK = 10.7, 70.7
GARDEN_LEFT, GARDEN_RIGHT, GARDEN_BACK = -17.7, 18.1, 56.9
# Expanded to common grid rows so the coarser cell cannot cross the interior
# face of the foundation. Public backfill hides the exterior half of that cut.
BASE_SIDE_EDGE = 33.0
BASE_SIDE_GRID_EDGE, BASE_SIDE_GRADE_EDGE = 34.2, 36.0
BASE_FRONT_EDGE, BASE_FRONT_GRADE_EDGE = -56.0, -57.5


def guide_point(px, py):
    """Projected public guide crop registered to the BASE street frontage."""
    return ((px - 388.0) * 66.0 / 288.0, (637.0 - py) * 56.0 / 245.5)


def guide_perimeter_point(px, py):
    x, y = guide_point(px, py)
    if py <= 565.0:
        return x, NEST_OPEN + (565.0 - py) * 60.0 / 260.0
    if py < 637.0:
        return x, (637.0 - py) * NEST_OPEN / 72.0
    return x, y


def courtyard_point(px, py):
    # The NEST plan has its long side horizontal and rotates to the guide.
    return (33 - 66 * (py - 48) / 960, NEST_BACK - 60 * (px - 66) / 979)


def smooth(value):
    t = max(0.0, min(1.0, value))
    return t * t * (3 - 2 * t)


@dataclass(frozen=True)
class Region:
    ring: tuple
    bounds: tuple

    @classmethod
    def of(cls, outline, project=lambda x, y: (x, y)):
        ring = tuple(project(x, y) for x, y in outline)
        x, y = zip(*ring)
        return cls(ring, (min(x), min(y), max(x), max(y)))

    def covers(self, x, y):
        left, back, right, front = self.bounds
        if x < left or x > right or y < back or y > front:
            return False
        hits = 0
        for (u, v), (a, b) in zip(self.ring, (self.ring[-1], *self.ring[:-1])):
            if (v > y) != (b > y) and x < u + (a - u) * (y - v) / (b - v):
                hits += 1
        return hits % 2 == 1


def nest_sign_point(u, v):
    # Fit 15 independent NEST planting corners on the dimensioned garden
    # drawing to the sign at 8.12 s. Mean plan error is 0.49 m; the sign
    # supplies the open seating pockets obscured by trees in the drawing.
    return (46.080996-.142678086*u-.000897*v, -5.494525-.001743023*u+.144213131*v)


def nest_detail(u,v):
    # Drawing coordinates relative to the (286,261) courtyard crop.
    return courtyard_point(u+286,v+261)


def eased_corners(ring, radius):
    rounded = []
    for i, vertex in enumerate(ring):
        sides = []
        for other in (ring[i-1], ring[(i+1) % len(ring)]):
            dx,dy = other[0]-vertex[0],other[1]-vertex[1]
            length = hypot(dx,dy)
            f = min(radius/length,.27)
            sides.append((vertex[0]+f*dx,vertex[1]+f*dy))
        a,b = sides
        for t in (0,.5,1):
            rounded.append(tuple((1-t)**2*k+2*t*(1-t)*v+t*t*m for k,v,m in zip(a,vertex,b)))
    return tuple(rounded)


# In this order the sign labels the pockets 1, 4, 2, 3. The paths continue
# directly between the two returns of each planter into its seating area.
NEST_SIGN_BEDS = (
    ((252,291),(293,310),(307,344),(288,390),(279,386),(283,363),(276,356),
     (281,352),(274,327),(250,336),(265,377),(258,381),(247,377),(232,337)),
    ((257,172),(294,186),(320,244),(295,291),(282,285),(300,246),(282,208),
     (253,222),(271,260),(262,277),(252,272),(231,226)),
    ((329,264),(370,269),(374,277),(336,289),(346,322),(374,313),(369,297),
     (381,291),(393,325),(347,345),(323,337),(309,302)),
    ((338,168),(377,169),(394,208),(379,252),(364,250),(369,223),(380,213),
     (370,195),(347,187),(334,194),(348,231),(345,248),(339,246),(315,185)),
)
NEST_ISLANDS = tuple(Region.of(eased_corners(tuple(nest_sign_point(*p) for p in ring),.38))
                     for ring in NEST_SIGN_BEDS)
NEST_POCKETS = tuple(Region.of(points,nest_sign_point) for points in (
    ((274,327),(281,352),(276,356),(283,363),(279,386),(265,377),(250,336)),
    ((282,285),(300,246),(282,208),(253,222),(271,260),(262,277)),
    ((374,277),(336,289),(346,322),(374,313),(369,297),(381,291)),
    ((364,250),(369,223),(380,213),(370,195),(347,187),(334,194),(348,231),(345,248)),
))
NEST_MARGIN_BEDS = tuple(Region.of(ring,nest_detail) for ring in (
    ((70,200),(90,200),(189,241),(178,308),(144,324),(83,344),(72,310),(52,293)),
    ((94,381),(180,353),(208,404),(214,424),(211,446),(140,444),(104,424)),
    ((130,58),(233,13),(471,13),(374,80),(241,35),(142,71)),
    ((260,503),(396,443),(534,476),(552,482),(550,502)),
))
NEST_STONE = Region.of(((19,10),(65,10),(123,84),(238,34),(373,91),(500,39),
                        (638,97),(675,115),(780,115),(780,157),(656,157),(637,213),
                        (664,264),(780,251),(780,296),(679,309),(677,374),
                        (780,374),(780,411),(628,411),(598,438),(565,471),(535,456),
                        (399,419),(222,477),(139,466),(95,505),(32,505),(27,481),
                        (27,384),(24,356),(37,324),(26,289),(16,269),(26,241),
                        (27,193),(13,193)),nest_detail)
# Three distinct paths leave the NEST drawing at the open end. The two
# outside paths continue across the hall gap into the Base courtyard.
THROUGH_EAST=Region.of(((7.35,16.8),(10.02,16.8),(9.90,10.7),(9.48,7.1),
                        (8.66,3.3),(7.82,-1.3),(6.98,-5.6),(5.08,-5.4),
                        (5.79,-.55),(6.60,4.25),(7.31,8.25)))
THROUGH_WEST=Region.of(((-11.26,16.6),(-8.49,16.6),(-8.55,10.7),(-8.23,6.2),
                        (-8.30,1.8),(-9.10,-4.6),(-11.46,-4.9),(-10.79,1.55),
                        (-10.73,6.0),(-11.18,10.7)))
THROUGH_CENTRE=Region.of(((-3.60,16.4),(-1.56,16.5),(-1.60,10.7),(-1.53,4.75),
                          (-2.30,2.20),(-4.10,2.67),(-3.45,5.30),(-3.61,10.7)))
CROSS_PATHS=(THROUGH_EAST,THROUGH_WEST,THROUGH_CENTRE)

BASE_ISLANDS=tuple(Region.of(ring) for ring in court_garden.BEDS)
BASE_STONE=Region.of(court_garden.PLAZA)
CONNECT_STONE = tuple(Region.of(ring) for ring in (
    ((-13.5, -12.8), (-9.4, -11.6), (-7.9, -4.2), (-7.8, 3.7), (-9.1, 10.8),
     (-9.4, 14.4), (-13.3, 15.0), (-12.8, 9.9), (-11.8, 3.3), (-12.1, -5.3)),
    ((3.9, -11.1), (6.9, -11.1), (7.9, -3.9), (8.3, 2.2), (9.7, 9.1),
     (10.8, 14.9), (7.1, 14.5), (6.2, 8.9), (5.1, 2.9), (4.1, -4.0)),
))
TRANSVERSE_WALK = Region.of(((-37.4,2.55),(-30.5,2.50),(-21.8,1.45),(-16.0,1.45),
                             (-10.1,2.05),(-4.2,2.00),(0.7,1.45),(5.5,1.10),(13.5,1.10),
                             (20.7,1.65),(27.3,2.62),(33.5,3.12),(33.5,6.75),(26.7,6.02),
                             (19.7,6.50),(13.8,7.52),(5.30,7.52),(-0.8,7.65),(-6.4,6.48),
                             (-13.1,6.70),(-19.5,7.25),(-27.0,6.40),(-37.4,6.65)))

# The C-wing doorstep and stepped stone band open onto the same brick
# forecourt. The occupied aerial tracks this finish out to the sports walk.
WEST_GATE_X=-9.55
WEST_GATE_LINK=Region.of(((-40.4,1.44),(-35.1,.0),(-33.,.0),(WEST_GATE_X,.0),
                          (WEST_GATE_X,10.70),(-33.,10.70),(-35.1,10.70),(-40.0,8.83)))
EAST_GATE_X=9.68

# Extent of the photographed, occupied lawn, recovered on the plaza ground plane.
ISLAND_CENTRE = (9.36,-75.75)
ISLAND_RADII = (8.89,8.98)
# Registered near and far edges of the low stone apron at the front doors,
# with its two rounded noses. Miniature 13.87 s, checked at 9.73 s.
ARRIVAL_CURB = ((-5.01,-57.84),(-5.84,-61.46),(-6.35,-64.76),(-5.86,-65.89),(-5.2,-66.46),
                (-4.12,-66.71),(-2.89,-66.30),(-1.63,-65.21),(-.51,-63.87),(.50,-62.90),
                (2.46,-61.39),(5.25,-60.05),(8.34,-59.23),(11.03,-59.11),(13.83,-59.44),
                (16.66,-60.78),(18.94,-62.50),(20.76,-64.37),(22.29,-66.71),(23.25,-69.67),
                (23.49,-72.34),(23.69,-74.83),(23.92,-76.12),(24.96,-76.95),(26.12,-77.42),
                (27.38,-77.43),(28.94,-76.99),(30.17,-76.21),(31.27,-74.48),(31.64,-72.40))
ARRIVAL_INNER = ((19.71,-57.50),(21.70,-59.58),(23.26,-61.70),(24.26,-63.72),(24.96,-66.75),
                 (25.29,-69.64),(25.92,-70.97),(26.94,-71.93),(28.91,-72.52),ARRIVAL_CURB[-1])
ARRIVAL_APRON = Region.of(((-5.01,-56.04),*ARRIVAL_CURB,(32.07,-64.0),(32.45,-56.04)))
ARRIVAL_UPPER = Region.of(((19.71,-56.04),*ARRIVAL_INNER,(32.07,-64.0),(32.45,-56.04)))
# The gate lane from the street forks past the planted traffic island and
# meets the first parking aisle. In the 42.83 s view the crossing spans it.
ARRIVAL_LANE = Region.of(((1.9,-92.6),(2.6,-91.5),(4.2,-90.94),(4.5,-88.45),(7.85,-85.92),
                          (11.85,-83.21),(16.21,-80.78),(20,-78.3),(22.3,-77.3),(26.6,-76.7),(31.5,-75.7),(34.2,-75.7),
                          (36.1,-73.8),(36.8,-71.3),(36.4,-59.6),(36.4,-56.1),(42.9,-56.1),
                          (48.7,-77.7),(49.0,-84.1),(46.3,-81.9),(43.8,-81.4),(33,-82.2),
                          (30.4,-83.4),(27.1,-86.1),(18.1,-94.3),(8.8,-106),(4.4,-108.5),(-1.6,-101.8)))
# Looking back from the other direction (46.97 and 2.10 s) resolves the
# curve lost at the upper border of the 42.83 s parking view. The street
# follows the foot of the planted embankment outside the pedestrian plaza.
STREET_NEAR=((-69,-65.2),(-57.25,-68.78),(-43.37,-73.37),(-29,-78.89),(-20.34,-78.52),
             (-12.75,-81.04),(-6.20,-84.99),(.30,-90.13),(2.53,-91.51),(9.8,-101),
             (17.4,-111.5),(35,-126.5),(44,-135.1))
STREET_FAR=((-69,-73.6),(-46.31,-79.42),(-33.39,-82.59),(-22.11,-86.86),(-13.23,-92.23),
            (-6.75,-97.28),(-1.74,-101.95),(2.51,-106.69),(10.5,-117.5),(26,-131.7),(30,-135.1))
PUBLIC_STREET=Region.of((*STREET_NEAR,*reversed(STREET_FAR)))
PLAZA_BANK_EDGE=((-46,-54),(-42,-60),(-39,-65),(-29.94,-69.50),(-23,-69.2),(-15.55,-69.2),
                 (-10.94,-72.46),(-3.92,-81.66),(.65,-87.52),(3.42,-90.11))
ENTRY_SETTS=Region.of((*PLAZA_BANK_EDGE,(4.5,-88.45),(7.85,-85.92),(11.85,-83.21),(16.21,-80.78),
                       (20,-78.3),(26.6,-76.7),(32,-74),(36,-71),(36.12,-57.70),(33,-56.02),
                       (-33,-56.02),(-34,-55),(-41,-50)))
FORECOURT = Region.of(((251, 882), (544, 882), (548, 934), (549, 968), (572, 979),
                       (573, 1007), (519, 1007), (491, 1020), (448, 1056), (438, 1068),
                       (421, 1053), (416, 1034), (393, 1014), (380, 986), (373, 957),
                       (354, 946), (287, 945), (251, 930)), guide_point)
PARKING_AREA = Region.of(((578, 979), (760, 979), (760, 1005), (785, 1005), (785, 1182),
                          (761, 1182), (760, 1205), (595, 1205), (595, 1180), (570, 1180),
                          (570, 1023), (594, 1023), (594, 1006), (578, 1006)), guide_point)
# The rear apron is visible edge-on behind the nine trees at 30.40 s.
REAR_EDGE = ((42.6,70.7),(38.5,76.9),(35.9,80.1),(32.3,82.0),(21.6,83.6),
             (7.5,83.1),(-4.1,81.9),(-14.0,82.9),(-23.0,85.4),(-25.5,84.9),
             (-35.1,79.2),(-43.3,74.0),(-46.5,69.0))
REAR_WALK = Region.of(((-44,65),(-32.99,65),(-32.99,70.7),(33,70.7),(33,65),(40.3,64),*REAR_EDGE))
REAR_CURB = ((36.3,65.3),(35.18,69.98),(32.57,72.54),(30.49,73.21),(22.8,74.37),
             (-19.11,74.88),(-26.07,75.32),(-28.59,74.79),(-31.51,73.38),(-34.53,70.82),(-36.3,66))
REAR_PLANTING = Region.of(((-33,66),(-33,70.7),(33,70.7),(33,66),*REAR_CURB))
APPROACH_ISLAND_BORDER = Region.of(eased_corners(((34.5,-123.6),(11.7,-105.7),(11.3,-102.85),
                                    (19.6,-93.84),(28.06,-86.55),(32.55,-82.78),(42.97,-81.12),
                                    (45.77,-81.26),(46.61,-82.59),(46.48,-85.1),(41.64,-118.8)),.57))
APPROACH_ISLAND_LOAM = Region.of(eased_corners(((30.66,-113.14),(23.37,-107.54),(22.42,-105.88),
                                  (23.01,-104.02),(30.26,-97.72),(31.69,-96.84),(32.63,-97.02),
                                  (33.41,-97.79),(33.36,-111.43),(32.66,-112.65)),.48))
PARKING_APRON = Region.of(((39.1,-120.8),(41.2,-121),(43.3,-119.4),(48.25,-119.4),
                          (48.25,-81.1),(43.2,-81.1),(37.7,-83.3)))
PERIMETER_WALKS = tuple(Region.of(ring, guide_perimeter_point) for ring in (
    ((195, 321), (212, 291), (244, 275), (499, 273), (536, 280), (573, 313),
     (578, 343), (535, 343), (530, 306), (245, 306), (245, 344), (197, 346)),
    ((202, 329), (233, 331), (233, 836), (249, 877), (281, 882), (270, 944),
     (223, 930), (195, 908), (183, 868), (182, 635), (200, 586)),
    ((538, 341), (575, 342), (575, 388), (592, 429), (578, 455), (576, 856),
     (569, 976), (548, 976), (546, 876), (538, 864)),
))

# The continuous darker paver band is visible in the aerial photo. Its
# alignment is inside the pale outer apron shown separately on the guide.
ROAD_ZONES = tuple(Region.of(ring, guide_perimeter_point) for ring in (
    ((208,334),(224,333),(224,828),(230,851),(242,880),(269,898),(307,912),(357,916),
     (386,917),(388,927),(346,936),(296,933),(262,927),(227,911),(206,892),(196,864),
     (195,631),(206,580)),
    ((423,1039),(450,1047),(520,1007),(553,1007),(529,1021),(485,1059),(457,1082),
     (405,1129),(387,1109),(422,1065)),
))


def path_band(outline, width):
    centre = tuple(guide_perimeter_point(x,y) for x,y in outline)
    margins = [[], []]
    for index, (x,y) in enumerate(centre):
        start = centre[max(0,index-1)]
        end = centre[min(len(centre)-1,index+1)]
        dx,dy = end[0]-start[0],end[1]-start[1]
        dist = hypot(dx,dy)*2/width
        margins[0].append((x-dy/dist,y+dx/dist))
        margins[1].append((x+dy/dist,y-dx/dist))
    return Region.of((*margins[0],*reversed(margins[1])))


# Exclusive paver footprint along the facade; the painted surface follows its bend.
def west_granite_footprint():
    sides=[[],[]]
    route=arrival_markings.WEST_ROUTE
    for i,(x,y) in enumerate(route):
        ahead=route[min(i+1,len(route)-1)]
        behind=route[max(0,i-1)]
        dx,dy=ahead[0]-behind[0],ahead[1]-behind[1]
        length=hypot(dx,dy)
        half=arrival_markings.promenade_width(x)*.49
        for side,margin in zip(sides,(-half,half)):
            side.append((x+dy*margin/length,y-dx*margin/length))
    return Region.of((*sides[0],*reversed(sides[1])))

WEST_GRANITE=west_granite_footprint()

# Ground traced on the full-resolution aerial. The shallow planted triangle
# by the first accessible bay continues the strip along the ceramic facade.
FRONT_PLANTING=Region.of(((-37.05,-54.6),(-32.96,-54.95),(-32.96,-56.0),
                          (-20.15,-56.),(-20.15,-62.45),(-23.7,-61.30),
                          (-27.5,-59.89),(-31.6,-58.17),(-34.7,-56.8)))
WEST_MARGIN=Region.of(((-45.9,60.),(-32.95,60.),(-32.95,-56.),(-18.9,-56.),
                       (-18.9,-67.95),(-25.8,-69.3),(-45.9,-62.5)))

GARDEN_WALKS = tuple(path_band(outline, 1.42) for outline in (
    ((321,243),(318,230),(302,214),(281,209),(265,218),(250,238),(234,246),(205,254),
     (183,264),(174,279),(174,299),(180,317),(170,339),(156,361),(159,382),(167,402),(166,433)),
    ((165,628),(153,650),(154,668),(166,684),(179,695)),
    ((183,786),(174,801),(153,810),(141,823),(141,845),(147,856),(166,864),
     (174,875),(177,889),(188,895),(199,894)),
    ((584,455),(590,482),(601,508),(609,534),(600,560),(591,584),(590,606),
     (598,631),(607,648),(608,675),(598,697),(589,719),(591,749),(594,768),
     (605,797),(607,822),(600,846),(589,871),(585,895),(585,924),(585,964)),
))


def garden_paving(x, y):
    if WEST_GATE_LINK.covers(x,y) or (EAST_GATE_X<=x<=33.05 and 0.<=y<=NEST_OPEN):
        return 1.
    if FRONT_PLANTING.covers(x,y):
        return 0.
    if WEST_MARGIN.covers(x,y):
        return float(WEST_GRANITE.covers(x,y) or any(path.covers(x,y) for path in GARDEN_WALKS))
    if -5.7<=y<=16.85 and any(path.covers(x,y) for path in CROSS_PATHS):
        return 1.
    if REAR_WALK.covers(x,y):
        return float(not REAR_PLANTING.covers(x,y))
    if ARRIVAL_APRON.covers(x,y):
        return 1.
    if (6.1<=y<=NEST_OPEN and 17.80<=abs(x)<=20.70
        or (0<=y<=1.35 and (-33.0<=x<=-14.0 or 9.0<=x<=33.0))
        or (B1_Y<=y<=0 and (-17.0<=x<=-15.45 or 0<=interpolate(y,EAST_COURT_EDGE)-x<=1.55))):
        return 1.0
    if y >= NEST_OPEN and any(area.covers(x,y) for area in NEST_POCKETS):
        return 1.0
    if y >= NEST_OPEN and NEST_STONE.covers(x, y):
        return float(not any(area.covers(x, y) for area in NEST_ISLANDS + NEST_MARGIN_BEDS))
    if BASE_STONE.covers(x, y):
        return float(not any(area.covers(x, y) for area in BASE_ISLANDS))
    if FORECOURT.covers(x, y) or ENTRY_SETTS.covers(x,y):
        u, v = (x - ISLAND_CENTRE[0]) / ISLAND_RADII[0], (y - ISLAND_CENTRE[1]) / ISLAND_RADII[1]
        return float(u * u + v * v > .983)
    if APPROACH_ISLAND_BORDER.covers(x, y):
        return float(not APPROACH_ISLAND_LOAM.covers(x, y))
    return float(TRANSVERSE_WALK.covers(x,y)
                 or any(area.covers(x,y) for area in CONNECT_STONE + PERIMETER_WALKS + GARDEN_WALKS))


def road_paving(x, y):
    if ARRIVAL_LANE.covers(x,y) or PUBLIC_STREET.covers(x,y) or PARKING_APRON.covers(x,y):
        if APPROACH_ISLAND_BORDER.covers(x,y) or ARRIVAL_APRON.covers(x,y):
            return 0.
        return 1.
    # The west walk enters the same pale brick field as the parking bays.
    return float(WEST_GRANITE.covers(x,y) or (y>60. and ROAD_ZONES[0].covers(x,y)))


def garden_terrace_paving(x, y):
    if WEST_GATE_LINK.covers(x,y) or (EAST_GATE_X<=x<=33.05 and 0.<=y<=NEST_OPEN):
        return 0.
    return float(TRANSVERSE_WALK.covers(x,y) or
                 any(path.covers(x,y) for path in GARDEN_WALKS + NEST_POCKETS + CROSS_PATHS))


SURVEY_POINTS = tuple((*courtyard_point(x, y), el - 95.65) for x, y, el in (
    (402, 365, 95.50), (531, 325, 95.00), (786, 327, 94.00), (662, 387, 94.50),
    (780, 448, 94.50), (930, 402, 93.40), (890, 484, 93.40), (626, 475, 94.50),
    (501, 530, 95.10), (343, 533, 95.50), (721, 541, 93.90), (937, 565, 93.10),
    (485, 595, 95.10), (424, 653, 95.50), (685, 663, 94.00), (911, 669, 92.80),
    (969, 709, 93.50), (745, 738, 94.50), (529, 704, 94.90), (386, 724, 95.50),
))
EAST_COURT_EDGE = ((B1_Y, 5.0), (-39, 9.5), (-15.5, 13.5), (-8.5, 7.5), (0, 10.5))
B1_COURT_RISE = ((B1_Y, B1_LEVEL), (-40.6, B1_LEVEL), (-29, -4.72), (-14, -3.87),
                 (0, -3.28), (5.8, -3.065), (NEST_OPEN, -2.85))
NEST_COURT_RISE = ((NEST_OPEN, -2.85),
                   *sorted((y, z) for x, y, z in SURVEY_POINTS if abs(x) <= 3.5),
                   (GARDEN_BACK, -.15))
# Width of the inter-building strip is 10.7 m. Miniature 22.13 and
# 67.63 place the stone flights outside the two through paths. The longer
# pair, with its offset rail and planted landing, is visible at 44–56 s.
# The occupied aerial puts the west white stair band and the two staggered
# dark tree boxes below the door aprons. The camera sees the backs of
# the western nosings. Their counts use the measured grade difference.
COURT_FLIGHTS = ((-17.18,-16.02,-.48,-1.04,4,1.14,6.58),
                 (-15.02,-13.40,-1.04,-1.88,6,1.14,6.58),
                 (-12.50,-11.00,-1.88,-2.72,6,1.14,6.50),
                 (9.95,12.42,-2.92,-1.64,8,1.02,6.68),
                 (14.36,17.36,-1.64,-.48,8,1.02,7.00))
COURT_LANDINGS = ((-16.02,-15.02,1.14,6.58,-1.04),(-13.40,-12.50,1.14,6.58,-1.88),
                  (9.68,9.95,1.02,6.68,-2.92),(12.42,14.36,1.02,7.00,-1.64),
                  (17.36,18.35,1.02,7.00,-.48))
CROSS_SECTION = ((-34.2,-.25),(-26.50,-.32),(-21.50,-.48),(-17.18,-.48),(-16.02,-1.04),
                 (-15.02,-1.04),(-13.40,-1.88),(-12.50,-1.88),(-11.,-2.72),(-9.70,-2.92),(-8.2,-2.95),
                 (-3.0,-3.05),(2.75,-3.04),(6.40,-2.94),(9.68,-2.92),(9.95,-2.92),
                 (12.42,-1.64),(14.36,-1.64),(17.36,-.48),(18.35,-.48),(19.10,-.48),
                 (21.50,-.48),(26.0,-.32),(34.2,-.25))


@dataclass(frozen=True)
class GardenFlight:
    head: tuple
    axis: tuple
    length: float
    sides: tuple
    high: float
    count: int
    rise: float=.11

    @classmethod
    def between(cls,head,foot,sides,high,count):
        dx,dy=foot[0]-head[0],foot[1]-head[1]
        length=hypot(dx,dy)
        return cls(head,(dx/length,dy/length),length,sides,high,count)

    def point(self,s,t):
        dx,dy=self.axis
        return self.head[0]+dx*s+dy*t,self.head[1]+dy*s-dx*t

    def lower_bedding(self,x,y,existing):
        dx,dy=x-self.head[0],y-self.head[1]
        if abs(dx)>5.6 or abs(dy)>5.6:
            return existing
        ax,ay=self.axis
        s,t=dx*ax+dy*ay,dx*ay-dy*ax
        taper=max(-.7-s,s-self.length-.7,self.sides[0]-t-.63,t-self.sides[1]-.63,0.)
        target=self.high-self.count*self.rise*max(0.,min(1.,s/self.length))-.23
        return existing+(min(existing,target)-existing)*(1.-smooth(taper/1.05))


def drawing_flight(head,foot,width,top_el,low_el,count):
    a,b=nest_detail(*head),nest_detail(*foot)
    dx,dy=b[0]-a[0],b[1]-a[1]
    length=hypot(dx,dy)
    return GardenFlight(a,(dx/length,dy/length),length,(-width*.5,width*.5),
                        top_el-95.65,count,(top_el-low_el)/count)


# Riser marks between the blocks of small paving, aligned to the actual
# marked spot heights. The 1.6 m crossing and the eastern gate have their
# own treads, separate from the large stone flights between the buildings.
NEST_STEPS=(
    drawing_flight((260,243),(277,237),1.60,95.10,94.50,4),
    drawing_flight((371,247),(390,255),1.60,94.50,93.90,4),
    drawing_flight((170,455),(204,461),2.12,95.50,94.90,5),
    drawing_flight((297,425),(332,412),2.02,94.90,94.00,6),
    drawing_flight((488,421),(521,432),2.02,94.00,93.40,4),
    drawing_flight((567,430),(590,420),2.00,93.40,92.80,4),
    drawing_flight((708,139),(745,139),2.04,93.40,92.74,6),
)


def interpolate(value, anchors):
    coordinates = [coordinate for coordinate, _ in anchors]
    index = bisect_right(coordinates, value)
    if index == 0:
        return anchors[0][1]
    if index == len(anchors):
        return anchors[-1][1]
    a, low = anchors[index - 1]
    b, high = anchors[index]
    return low + (high - low) * (value - a) / (b - a)


def nest_grade(x, y):
    mid = interpolate(y, NEST_COURT_RISE)
    tendency = smooth((abs(x) - 3.4) / .4) * smooth((y - NEST_OPEN) / 4.4)
    level = mid
    if tendency:
        average, weights = 0.0, 0.0
        for sx, sy, height in SURVEY_POINTS:
            d2 = (x - sx) ** 2 + (y - sy) ** 2
            if d2 < 1e-10:
                return height
            strength = d2 ** -1.36
            average += height * strength
            weights += strength
        level += tendency*(average/weights-mid)
    # Outside the outermost spot levels, continue the bank to the actual
    # plinth. The old crop boundary formed a vertical trench at both wings.
    # Taper away on the shallower rear court before its two door approaches.
    bank = smooth((abs(x)-14.45)/3.25)*(1-smooth((y-40.0)/13.0))
    level+=(-.38-level)*bank
    for flight in NEST_STEPS:
        level=flight.lower_bedding(x,y,level)
    return level


def nest_east_landing(x, y, level):
    width = smooth((x - 20.5) / .9) * smooth((30.05 - x) / 1.0)
    depth = smooth((y - 6.2) / 1.05) * smooth((12.3 - y) / 1.5)
    return level + min(0.0, -.48 - level) * width * depth


def surrounding_grade(x, y, *, fine_foundation=False):
    if NEST_OPEN <= y <= NEST_BACK and abs(x) <= 33:
        if GARDEN_LEFT <= x <= GARDEN_RIGHT and y <= GARDEN_BACK:
            return nest_grade(x, y)
        return nest_east_landing(x, y, -.38)
    if -56.62 < y < NEST_OPEN and abs(x) < BASE_SIDE_GRADE_EDGE:
        if fine_foundation:
            # Put the transition in the foundation wall instead of the
            # public paving. The buried-to-exterior columns are
            # [-32.775, -33.0] on the west and [32.7, 32.925] on the east.
            frontage = smooth((y + 55.925) / NATIVE_CELL)
            inside = 32.775 if x < 0 else 32.7
            sides = 1 - smooth((abs(x) - inside) / NATIVE_CELL)
        else:
            frontage = smooth((y + 56.62) / .90)
            sides = 1 - smooth((abs(x) - BASE_SIDE_GRID_EDGE) / (BASE_SIDE_GRADE_EDGE - BASE_SIDE_GRID_EDGE))
        rear = 1 - smooth((y - .10) / 1.80)
        footprint = frontage * sides * rear
        subgrade = FRONT_LEVEL + (-5.48 - FRONT_LEVEL) * footprint
        if y <= B1_Y - 2.4:
            return subgrade
        opened = smooth(y / NEST_OPEN)
        east_end = interpolate(y, EAST_COURT_EDGE)
        end_blend = smooth((y - B1_Y) / 3.3)
        east_end -= 2.3 + end_blend * 2.6
        right = east_end + (GARDEN_RIGHT - east_end) * opened
        left = -13.15 + (GARDEN_LEFT + 13.15) * opened
        shoulder = 1.6 + end_blend * .6 + .8 * opened
        blend = (1 - smooth(max(left - x, x - right, 0.0) / shoulder))
        blend *= smooth((y - B1_Y + 2.4) / 2.4)
        garden = subgrade + (interpolate(y, B1_COURT_RISE) - subgrade) * blend
        return approach_grade(x,y,nest_east_landing(x,y,garden))

    # On the rear elevation the planted bank falls away past the edge of
    # the walk. Keep the registered public paving level up to its outer curb.
    west = smooth((-58.3 - x) / 7.0) * smooth((y + 11) / 11) * smooth((69 - y) / 13)
    rear = 0.
    if y>66 and -50<x<47:
        lip = interpolate(x,REAR_EDGE[::-1])
        rear = smooth((y-lip)/6.1)*smooth((x+50)/6.0)*smooth((47-x)/5.0)
    if y< -57 and x<45:
        near=interpolate(x,STREET_NEAR)
        far=interpolate(x,STREET_FAR)
        bank=6.1-3.1*smooth((x+18)/18)
        depth=(1.25+.65*smooth((12-x)/34))*smooth((near+bank-y)/bank)
        depth*=1-smooth((far-y-1.4)/8.5)
        dx,dy=x-4.,y+99.
        run=.774*dx+.633*dy
        across=abs(.633*dx-.774*dy)
        if 0<run<29 and across<6.4:
            ramp=1.42*(1.-smooth(run/29))
            weight=(1.-smooth((across-3.0)/3.4))*smooth(run/3.0)
            depth+=(ramp-depth)*weight
        return FRONT_LEVEL-depth
    return FRONT_LEVEL - 1.8 * (west + rear - west * rear)


CROSS_GRADE_SOUTH, CROSS_GRADE_NORTH = B1_Y, 14.50
CROSS_SEAM = CROSS_GRADE_NORTH - 2*CELL
CROSS_GRADE_WIDTH = 34.2


def section_weight(x,y):
    return (smooth((y+16.0)/13.0)
            * (1-smooth((y-NEST_OPEN)/(CROSS_GRADE_NORTH-NEST_OPEN)))
            * (1-smooth((abs(x)-32.0)/(CROSS_GRADE_WIDTH-32.0))))


def surveyed_cross_surface(x,y):
    weight = section_weight(x,y)
    if y<=0:
        level=court_garden.grade(x,y,interpolate(y,B1_COURT_RISE))
        level=approach_grade(x,y,level)
    else:
        level=surrounding_grade(x,y)
    section = interpolate(x,CROSS_SECTION)
    # The Base rear wall retains the high street-side soil while the
    # transverse flights move back to the sides of the three garden ways.
    # Preserve the bank at the wall and meet the actual tread along its side.
    if y<2.26 and (x>7.15 or x< -8.40):
        if x>0:
            rear=interpolate(x,((7.15,-2.94),(10.46,-1.15),(12.02,-.36),(18.24,-.36),(19.10,-.48),(21.5,-.48),(26.,-.32),(34.2,-.25)))
        else:
            rear=interpolate(x,((-34.2,-.25),(-23.,-.34),(-20.70,-.48),(-17.70,-.48),(-16.94,-.78),
                                (-15.85,-1.21),(-14.10,-1.21),(-11.5,-2.86),(-8.4,-2.95)))
        width=.64 if x>0 else .82
        section+=(rear-section)*(1-smooth((y-.18)/width))
    # Both 1F vestibules have a broad level doorstep north of the flights.
    if y>7.52 and 16.4<abs(x)<23.0:
        doorstep=smooth((abs(x)-16.4)/1.37)*(1-smooth((abs(x)-21.0)/2.0))
        section+=(-.48-section)*doorstep*smooth((y-7.52)/.90)
    # The central path follows the valley floor all the way to the B1 court;
    # the two flanks climb to the 1F entrance aprons.
    centre = interpolate(y,B1_COURT_RISE if y<=NEST_OPEN else NEST_COURT_RISE)
    section = centre+(section-centre)*smooth((abs(x)-2.6)/.9)
    finished = level+(section-level)*weight
    if NEST_OPEN-.2<y<CROSS_GRADE_NORTH+1.6:
        east_gate=NEST_STEPS[-1]
        foot_y=east_gate.point(east_gate.length,0.)[1]
        under_steps=east_gate.lower_bedding(x,y,finished)
        finished+=(under_steps-finished)*smooth((y-foot_y+.30)/.75)
    if y>=0 and abs(x)>30.0:
        finished += (FRONT_LEVEL-finished)*smooth((abs(x)-30.0)/3.0)
    return finished


def cross_surface(x,y):
    if y <= CROSS_SEAM-2*CELL:
        return surveyed_cross_surface(x,y)
    # The north edge falls on a row shared by both terrain grids. Its last
    # two triangles per 1.8 m cell meet either native surface exactly.
    pitch = 2*CELL
    u = (x-ORIGIN[0])/pitch
    i = floor(u)
    right = u-i
    low_x = ORIGIN[0]+i*pitch
    low_y = CROSS_SEAM if y>=CROSS_SEAM else CROSS_SEAM-pitch
    top = (y-low_y)/pitch
    a = surveyed_cross_surface(low_x,low_y)
    c = surveyed_cross_surface(low_x+pitch,low_y+pitch)
    if right>=top:
        b = surveyed_cross_surface(low_x+pitch,low_y)
        coarse = (1-right)*a + (right-top)*b + top*c
    else:
        d = surveyed_cross_surface(low_x,low_y+pitch)
        coarse = (1-top)*a + (top-right)*d + right*c
    if y>=CROSS_SEAM:
        return coarse
    design=surveyed_cross_surface(x,y)
    return design+(coarse-design)*smooth(top)


def grade(x,y, *, fine_foundation=False):
    level = surrounding_grade(x,y,fine_foundation=fine_foundation)
    if fine_foundation and 32.7-.00001 <= abs(x) < BASE_SIDE_GRADE_EDGE:
        # The crossing subbase used to keep the entire exterior strip low
        # even after the foundation cut had moved into the wall.
        if BASE_FRONT_EDGE <= y <= 1.90:
            return level
        if 1.90 < y <= CROSS_GRADE_NORTH:
            return cross_surface(x,y)
    if abs(y-CROSS_GRADE_NORTH)<1.e-7 and abs(x)<=CROSS_GRADE_WIDTH+.001:
        return cross_surface(x,CROSS_GRADE_NORTH)
    if not (CROSS_GRADE_SOUTH<y<CROSS_GRADE_NORTH and abs(x)<CROSS_GRADE_WIDTH):
        return level
    bedding = smooth((y-CROSS_GRADE_SOUTH)/1.0)*(1-smooth((y-NEST_OPEN)/(CROSS_GRADE_NORTH-NEST_OPEN)))
    subbase = cross_surface(x,y)-.29*bedding
    # Only the footprint contains an excavated basement. Keep the coarse
    # triangles clear of its rooms; the clipped finish meets the outer wall.
    edge = interpolate(min(y,0),EAST_COURT_EDGE)
    if y<1.95 and (x < -17.0+2.25 or x > edge-2.50):
        limit = level if y < -.01 else -5.48+(level+5.48)*smooth(y/1.95)
        result = min(subbase,limit)
        if fine_foundation and B1_Y < y < -.225 and 0 < x < 32.7:
            # Do not carry the courtyard's raised stair bedding into the
            # cafeteria. Start the cut at the fixed glazing and use the
            # below-floor value throughout the occupied side of the shell.
            distance = x-basement_court_right(y)
            depth = smooth((distance+.225)/.225)*smooth((y-B1_Y)/.45)*smooth((-.225-y)/.45)
            result -= max(0.,result-(-5.48))*depth
        return result
    # The exact finish spans the native 0.9 m and alternative 1.8 m grids.
    # Leave just enough bedding for a coarse diagonal at a landing break.
    return subbase


def finished_elevation(x,y):
    # Roots and street furniture sit on the finished backfill. At these edges
    # the sampled terrain also has a buried cut for the basement shell.
    if (BASE_SIDE_EDGE<=abs(x)<=BASE_SIDE_GRADE_EDGE and BASE_FRONT_EDGE<=y<=1.90
        or abs(x)<=BASE_SIDE_GRADE_EDGE and BASE_FRONT_GRADE_EDGE<=y<=BASE_FRONT_EDGE):
        return FRONT_LEVEL+.002
    if (CROSS_GRADE_SOUTH<=y<=CROSS_GRADE_NORTH and abs(x)<=CROSS_GRADE_WIDTH
        and (y>=0 or -17.0<=x<=interpolate(y,EAST_COURT_EDGE))):
        return cross_surface(x,y)
    return min(rendered_elevation(x,y,d) for d in (.9,1.8))


def rendered_elevation(x, y, interval):
    u, v = (x - ORIGIN[0]) / interval, (y - ORIGIN[1]) / interval
    i, j = floor(u), floor(v)
    lx, ly = ORIGIN[0] + i * interval, ORIGIN[1] + j * interval
    tx, ty = u - i, v - j
    a = grade(lx, ly)
    d = grade(lx + interval, ly + interval)
    if tx > ty:
        b = grade(lx + interval, ly)
        return a * (1-tx) + b * (tx-ty) + d * ty
    c = grade(lx, ly + interval)
    return a * (1-ty) + c * (ty-tx) + d * tx


def terrain(scene, material):
    points = [(ORIGIN[0] + i * CELL, ORIGIN[1] + j * CELL)
              for j in range(ROWS) for i in range(COLUMNS)]
    elevations = tuple(grade(x, y) for x, y in points)
    folder = "Site/Terrain Versions"
    scene.terrain(NATIVE_TERRAIN_NAME, NATIVE_COLUMNS, NATIVE_ROWS, native_elevations(), NATIVE_ORIGIN, NATIVE_CELL,
                  folder, material=material, visible=True, collision=True)
    indices = tuple(j*COLUMNS+i for j in range(0, ROWS, 2) for i in range(0, COLUMNS, 2))
    vertices = [(*points[k], elevations[k]) for k in indices]
    uvs = [((k // COLUMNS) / (ROWS - 1), (k % COLUMNS) / (COLUMNS - 1)) for k in indices]
    width = (COLUMNS + 1) // 2
    triangles = []
    for k in range(len(vertices) - width):
        if k % width != width - 1:
            triangles.extend(((k, k+1, k+1+width), (k, k+1+width, k+width)))
    scene.mesh("Terrain_StaticMesh_180cm", vertices, triangles, "#FFFFFF", folder, visible=False,
               collision=False, texture="Garden_Surface.png", uvs=uvs)


def native_elevations():
    return tuple(grade(NATIVE_ORIGIN[0]+i*NATIVE_CELL, NATIVE_ORIGIN[1]+j*NATIVE_CELL, fine_foundation=True)
                 for j in range(NATIVE_ROWS) for i in range(NATIVE_COLUMNS))


def crossing_finish(scene, group):
    # A heightfield cell cannot share a vertical edge with a basement wall
    # or put a sharp riser between two grid vertices. Fit the public surface
    # to the actual wall/slab outline, leaving holes for the stone flights.
    runs = [(a,b,c,d) for a,b,c,d,_ in COURT_LANDINGS]
    runs += [(a,b,c,d) for a,b,_,_,_,c,d in COURT_FLIGHTS]
    xs = sorted({-CROSS_GRADE_WIDTH,CROSS_GRADE_WIDTH,WEST_GATE_X,EAST_GATE_X,-17.0,-17.915,17.915,7.15,10.46,12.02, *range(-34,35),
                 *(x for x,_ in CROSS_SECTION), *(x for a,b,_,_ in runs for x in (a,b))})
    ys = sorted({CROSS_GRADE_SOUTH,CROSS_SEAM,CROSS_GRADE_NORTH,*[y for y,_ in EAST_COURT_EDGE],NEST_OPEN,.18,.82,8.42,8.5,
                 *(float(y) for y in range(-43,13)), *(y for _,_,a,b in runs for y in (a,b))})
    vertices,faces = [],[]
    west, east = ([],[],[]),([],[],[])

    def paving(tile,corners,bearing):
        verts,polys,supports=tile
        start=len(verts)
        verts.extend(corners)
        polys.extend(((start,start+1,start+2),(start,start+2,start+3)))
        if bearing:
            supports.append(corners)
    for south,north in zip(ys,ys[1:]):
        row_xs = [round(-CROSS_GRADE_WIDTH+i*2*CELL,6) for i in range(39)] if south==CROSS_SEAM else xs
        for left,right in zip(row_xs,row_xs[1:]):
            if any(a <= (left+right)/2 <= b and c <= (south+north)/2 <= d for a,b,c,d in runs):
                continue
            corners = [(left,south),(right,south),(right,north),(left,north)]
            if north<=0:
                # The east wall changes angle at -15.5 and -8.5. Adjacent
                # clipped cells use the same boundary point on each row.
                corners = [(max(-17.0,min(x,interpolate(y,EAST_COURT_EDGE))),y) for x,y in corners]
            face=[]
            for xy in corners:
                if xy not in face:
                    face.append(xy)
            if len(face)<3:
                continue
            if south>=0. and north<=NEST_OPEN and (right<=WEST_GATE_X or EAST_GATE_X<=left and right<=33.):
                is_west=right<=WEST_GATE_X
                bearing=(right<=COURT_FLIGHTS[0][0] or left>=COURT_FLIGHTS[-1][1]
                         or (left>=COURT_FLIGHTS[2][1] and is_west and south>=1.14 and north<=6.50))
                paving(west if is_west else east,[(x,y,cross_surface(x,y)) for x,y in face],bearing)
                continue
            start=len(vertices)
            vertices.extend((x,y,cross_surface(x,y)) for x,y in face)
            faces.extend((start,start+k,start+k+1) for k in range(1,len(face)-1))
    span_x,span_y=(COLUMNS-1)*CELL,(ROWS-1)*CELL
    uvs=[((y-ORIGIN[1])/span_y,(x-ORIGIN[0])/span_x) for x,y,_ in vertices]
    scene.mesh("Cross_Garden_Exterior_Grade",vertices,faces,"#FFFFFF",group,
               collision=False,texture="Garden_Surface.png",uvs=uvs)
    # Join the actual inside edge of the west sports-side promenade. Its
    # visible mesh is 25 mm above grade. The apron picks up that same edge.
    def boundary(y):
        z=WEST_GRANITE.ring
        return max(x+(a-x)*(y-b)/(d-b) for (x,b),(a,d) in zip(z,(*z[1:],z[0]))
                   if min(b,d)<=y<max(b,d))
    for i in range(22):
        y0,y1=i*NEST_OPEN/22,(i+1)*NEST_OPEN/22
        left0,left1=boundary(y0),boundary(y1)
        east_x=-CROSS_GRADE_WIDTH
        corners=[(left0,y0,FRONT_LEVEL+.025),(east_x,y0,cross_surface(east_x,y0)),
                 (east_x,y1,cross_surface(east_x,y1)),(left1,y1,FRONT_LEVEL+.025)]
        paving(west,corners,True)
    for name,(verts,polys,supports) in (("West_Gate_Paved_Approach",west),("East_Gate_Paved_Approach",east)):
        scene.mesh(name,verts,polys,"#FFFFFF",group,collision=False,texture=crossing_paving.PROMENADE,
                   uvs=[crossing_paving.uv(x,y) for x,y,_ in verts])
        actor=scene.actors[-1]
        for section,corners in enumerate(supports):
            a,b,c,d=corners
            start=(a[0]+d[0])*.5
            width=c[1]-b[1]
            flight=GardenFlight((start,(b[1]+c[1])*.5),(1.,0.),b[0]-start,(-width*.5,width*.5),a[2],1)
            support_garden_surface(actor,flight,0.,flight.length,(d,a,c,b),f"Paving {section}")


WALL, CAP, LOAM = "#9d947e", "#c0b6a1", "#82765d"
LEAF = ("#667D47", "#819254", "#5B7444", "#486840", "#76824B", "#668054")


def right_winding(points):
    area = sum(ax*by - ay*bx for (ax, ay), (bx, by) in zip(points[-1:] + points[:-1], points))
    return points if area > 0 else points[::-1]


def face_normal_z(a, b, c):
    return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])


def cap_faces(points):
    order = list(range(len(points)))
    result = []
    while len(order) > 3:
        for index, b in enumerate(order):
            a, c = order[index - 1], order[(index + 1) % len(order)]
            pa, pb, pc = points[a], points[b], points[c]
            if face_normal_z(pa, pb, pc) <= 1e-9:
                continue
            if any(all(u >= 0 for u in (face_normal_z(pa, pb, points[n]), face_normal_z(pb, pc, points[n]),
                                        face_normal_z(pc, pa, points[n]))) for n in order if n not in (a, b, c)):
                continue
            result.append((a, b, c))
            order.pop(index)
            break
        else:
            raise ValueError("A public landscape outline cannot be triangulated")
    result.append(tuple(order))
    return result


def ribbon(scene, label, lower, upper, color, group, close=False):
    count = len(lower)
    edges = range(count if close else count - 1)
    quads = [(i, (i+1) % count, count+(i+1) % count, count+i) for i in edges]
    scene.mesh(label, lower + upper, quads, color, group, collision=False)


def pad(scene, label, ring, get_z, color, group):
    points = right_winding(tuple(ring))
    scene.mesh(label, [(x,y,get_z(x,y)) for x,y in points], cap_faces(points), color, group, collision=False)


def planted_terrace(scene, label, area, height, group):
    ring = right_winding(area.ring)
    soil = [(x, y, finished_elevation(x,y) + height) for x, y in ring]
    footer = [(x, y, z - height - .32) for x, y, z in soil]
    ribbon(scene, label + "_Wall", footer, soil, WALL, group, True)
    pad(scene, label + "_Soil", ring, lambda x, y: finished_elevation(x,y) + height, LOAM, group)
    for i, (a, b) in enumerate(zip(soil, soil[1:] + soil[:1])):
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = hypot(dx, dy)
        pieces = ceil(length / .96)
        for j in range(pieces):
            tau = (j+.5) / pieces
            point = (a[0]+dx*tau, a[1]+dy*tau, a[2]+(b[2]-a[2])*tau+.03)
            scene.box(f"{label}_Coping_{i}_{j}", point, (length/pieces+.012, .23, .10), CAP,
                      group, atan2(dy, dx)*180/pi, collision=False)


def crown(scene, label, x, y, z, radius, rise, phase, group):
    rings = ((-.43,.39), (-.26,.82), (.04,.95), (.35,.69), (.48,.26))
    n = 8
    verts = []
    for j, (dz, ratio) in enumerate(rings):
        for i in range(n):
            a = 2*pi*(i+.23*j)/n
            r = radius*ratio*(1+.14*cos(3*a+j+phase))
            verts.append((x+r*cos(a), y+.88*r*sin(a), z+rise*dz))
    faces = [tuple(range(n-1, -1, -1))]
    for j in range(len(rings)-1):
        lower, upper = j*n, (j+1)*n
        faces.extend((lower+i, lower+(i+1)%n, upper+(i+1)%n, upper+i) for i in range(n))
    faces.append(tuple(range((len(rings)-1)*n, len(rings)*n)))
    scene.mesh(label, verts, faces, LEAF[phase % len(LEAF)], group, collision=False)


def plant(scene, label, x, y, rise, variant, group, mound=0.0):
    ground = finished_elevation(x,y) + mound
    if rise >= 2.1:
        stem = .7*rise
        diameter = .065 + .024*rise
        scene.cyl(label + "_Stem", (x, y, ground + stem*.5 - .14),
                  (diameter, diameter, stem + .47), "#625647", group, collision=False)
        crown(scene,label+"_Leader",x,y,ground+.83*rise,rise*.165,rise*.39,variant,group)
        for i in range(5):
            yaw=variant*.87+2.40*i
            spread=rise*(.16+.04*sin(variant+i))
            tip=(x+spread*cos(yaw),y+spread*sin(yaw),ground+rise*(.58+.045*i))
            crotch=(x+.03*rise*cos(yaw),y+.03*rise*sin(yaw),ground+rise*(.32+.029*i))
            scene.beam(f"{label}_Branch_{i}",crotch,tip,.035+.011*rise,"#695D4E",group,collision=False)
            crown(scene,f"{label}_Lateral_{i}",*tip,rise*(.135+.027*cos(i)),
                  rise*(.30+.03*cos(variant+i)),variant+i+2,group)
    else:
        crown(scene, label, x, y, ground+.29*rise, .69*rise, rise, variant, group)


def court_tree(scene, name, x, y, height, index, group, mound, evergreen):
    """Open deciduous branches and two slender evergreens in the stair foreground."""
    ground = finished_elevation(x,y)+mound
    rng = Random(130+index)
    bark, wood_faces, leaves, leaf_faces = [], [], [], []

    def limb(base, tip, r0, r1):
        dx,dy,dz = (b-a for a,b in zip(base,tip))
        length = hypot(dx,dy,dz)
        xy = hypot(dx,dy)
        tangent = (-dy/xy,dx/xy,0.) if xy else (1.,0.,0.)
        second = (-dz*tangent[1]/length, dz*tangent[0]/length,
                  (dx*tangent[1]-dy*tangent[0])/length)
        first = len(bark)
        for centre,radius in ((base,r0),(tip,r1)):
            for k in range(6):
                a = k*pi/3
                bark.append(tuple(v+radius*(cos(a)*u+sin(a)*w)
                                  for v,u,w in zip(centre,tangent,second)))
        for k in range(6):
            nxt = (k+1)%6
            wood_faces.append((first+k,first+nxt,first+nxt+6,first+k+6))
        wood_faces.append(tuple(first+6+k for k in range(6)))

    def spray(base, direction, length, width):
        # Short pointed sprays, clustered along drooping branches. The gaps
        # between layers preserve the narrower silhouette seen in the video.
        bx,by,bz = base
        u,v = cos(direction),sin(direction)
        first = len(leaves)
        leaves.extend(((bx,by,bz),(bx+length*.45*u-width*v,by+length*.45*v+width*u,bz-.05),
                       (bx+length*.55*u,by+length*.55*v,bz+.13),
                       (bx+length*.45*u+width*v,by+length*.45*v-width*u,bz-.05),
                       (bx+length*u,by+length*v,bz-.12)))
        leaf_faces.extend(tuple(first+p for p in triangle) for triangle in
                          ((0,2,1),(0,3,2),(1,2,4),(2,3,4),(0,1,4),(0,4,3)))

    if evergreen:
        limb((x,y,ground-.06),(x+.024,y,ground+height),.05,.008)
        for level in range(12):
            f = .13+.82*level/11
            radius = height*(.031+.19*(1-f))*(.88+.13*sin(level))
            for j in range(9):
                a = 2*pi*j/9+1.73*level+rng.uniform(-.09,.09)
                length = radius*rng.uniform(.84,1.06)
                start = (x,y,ground+height*f)
                for k in (-1,0,1):
                    spray(start,a+k*.19,length*rng.uniform(.80,1.04),
                          max(.021,length*.25))
    else:
        # The two leafless deciduous crowns in the footage have branching
        # silhouettes. Keeping the limbs connected also reads correctly at roof scale.
        lean = rng.uniform(0,2*pi)
        def trunk(f):
            sway = .065*height*f*f
            return (x+sway*cos(lean),y+sway*sin(lean),ground+height*f)
        knots = (-.035,.26,.48,.68,.84,1.)
        for a,b in zip(knots,knots[1:]):
            limb(trunk(a),trunk(b),height*(.020*(1-a)+.0015),height*(.020*(1-b)+.0015))
        for j in range(10):
            f = .35+.051*j
            a = lean+j*2.40
            reach = height*(.21-.085*f)*rng.uniform(.83,1.12)
            start = trunk(f)
            elbow = (start[0]+reach*.50*cos(a),start[1]+reach*.50*sin(a),start[2]+height*.10)
            limb(start,elbow,height*.010,height*.005)
            for fork in (-1,1):
                angle = a+fork*rng.uniform(.27,.71)
                tip = (elbow[0]+reach*.68*cos(angle),elbow[1]+reach*.68*sin(angle),
                       elbow[2]+height*rng.uniform(.085,.15))
                limb(elbow,tip,height*.005,height*.0024)
                for twig in (-.5,.35):
                    limb(tip,(tip[0]+reach*.33*cos(angle+twig),tip[1]+reach*.33*sin(angle+twig),
                              tip[2]+height*rng.uniform(.042,.08)),height*.0024,.003)
    scene.mesh(name+" branches",bark,wood_faces,"#584D3E",group,collision=False)
    if leaves:
        scene.mesh(name+" evergreen sprays",leaves,leaf_faces,"#4E6046",group,collision=False)


def seat(scene, label, x, y, z, yaw, group):
    angle = yaw * pi / 180
    for q in (-1, 1):
        scene.box(f"{label}_Stand_{q}", (x+.67*q*cos(angle), y+.67*q*sin(angle), z+.18),
                  (.15, .43, .44), "#848587", group, yaw, collision=False)
    scene.box(label + "_Seat", (x,y,z+.44), (1.85,.49,.115), "#c7c6b8", group, yaw, collision=False)


def edging(scene, label, centre, cross_section, colors, group):
    """Sweep stepped stone profile around the surveyed plan turns."""
    directions = []
    for a, b in zip(centre, centre[1:]):
        dx, dy = b[0]-a[0], b[1]-a[1]
        distance = hypot(dx, dy)
        directions.append((dy/distance, -dx/distance))
    angles = []
    for a, b in zip([directions[0], *directions], [*directions, directions[-1]]):
        divisor = 1 + a[0]*b[0] + a[1]*b[1]
        angles.append(((a[0]+b[0])/divisor, (a[1]+b[1])/divisor))
    sections = []
    for offset, height in cross_section:
        row = []
        for (cx, cy), (a, b) in zip(centre, angles):
            x, y = cx+offset*a, cy+offset*b
            z = finished_elevation(x,y)
            row.append((x, y, z+height))
        sections.append(row)
    for i, (a, b) in enumerate(zip(sections, sections[1:] + sections[:1])):
        ribbon(scene, f"{label}_Course_{i}", b, a, colors[i], group)
    for index in (0, len(centre)-1):
        profile = right_winding(tuple(cross_section))
        order = [cross_section.index(point) for point in profile]
        faces = cap_faces(profile)
        if index == len(centre)-1:
            faces = [face[::-1] for face in faces]
        scene.mesh(f"{label}_Return_{index}", [sections[i][index] for i in order], faces,
                   WALL, group, collision=False)


def nest_planter(scene, name, bed, rise, group):
    ring = right_winding(bed.ring)
    heights = [finished_elevation(x,y)+rise for x,y in ring]
    outer,inner = [],[]
    for i,(x,y) in enumerate(ring):
        edges = []
        for a,b in ((ring[i-1],ring[i]), (ring[i],ring[(i+1)%len(ring)])):
            dx,dy = b[0]-a[0],b[1]-a[1]
            length = hypot(dx,dy)
            edges.append((dy/length,-dx/length))
        a,b = edges
        width = .13/(1+a[0]*b[0]+a[1]*b[1])
        ox,oy = width*(a[0]+b[0]),width*(a[1]+b[1])
        outer.append((x+ox,y+oy,heights[i]))
        inner.append((x-ox,y-oy,heights[i]))
    def lower(points, by):
        return [(x,y,z-by) for x,y,z in points]
    ribbon(scene,name+" masonry",lower(outer,rise+.29),lower(outer,.085),"#A0917C",group,True)
    ribbon(scene,name+" cap edge",lower(outer,.085),outer,"#B4A894",group,True)
    ribbon(scene,name+" coping",outer,inner,"#C4BBA8",group,True)
    ribbon(scene,name+" inner lip",inner,lower(inner,.10),"#AD9C87",group,True)
    vertices,faces = [],[]
    def soil(a,b,c):
        edges = [(hypot(u[0]-v[0],u[1]-v[1]),u,v,w) for u,v,w in ((a,b,c),(b,c,a),(c,a,b))]
        length,p,q,r = max(edges,key=lambda edge:edge[0])
        if length>1.4:
            m = ((p[0]+q[0])/2,(p[1]+q[1])/2)
            soil(p,m,r)
            soil(m,q,r)
        else:
            i=len(vertices)
            vertices.extend((x,y,finished_elevation(x,y)+rise-.071) for x,y in (a,b,c))
            faces.append((i,i+1,i+2))
    for a,b,c in cap_faces(ring):
        soil(ring[a],ring[b],ring[c])
    scene.mesh(name+" soil",vertices,faces,"#88785D",group,collision=False)


def garden_table(scene,name,x,y,yaw,group):
    angle=yaw*pi/180
    def point(u,v):
        return x+u*cos(angle)-v*sin(angle), y+u*sin(angle)+v*cos(angle)
    z=finished_elevation(x,y)
    color="#DFE0D8"
    scene.box(name+" top",(x,y,z+.72),(.81,.83,.045),color,group,yaw,collision=False)
    for u in (-.34,.34):
        for v in (-.34,.34):
            a,b=point(u,v)
            floor_z=finished_elevation(a,b)-.035
            scene.beam(name+" table leg",(a,b,floor_z),(a,b,z+.70),.034,color,group,collision=False)
    for side in (-1,1):
        a,b=point(0,side*.73)
        h=finished_elevation(a,b)
        scene.box(name+" chair seat",(a,b,h+.43),(.43,.42,.047),color,group,yaw,collision=False)
        for u in (-.18,.18):
            for v in (-.16,.16):
                tx,ty=point(u,side*(.73+v))
                top=h+(.79 if v>0 else .42)
                scene.beam(name+" chair leg",(tx,ty,finished_elevation(tx,ty)-.028),(tx,ty,top),
                           .026,color,group,collision=False)
        for j in range(6):
            ax,ay=point(-.18+j*.072,side*.89)
            bx,by=point(-.18+j*.072,side*.94)
            scene.beam(name+" chair back",(ax,ay,h+.54),(bx,by,h+.79),.030,color,group,collision=False)
        ax,ay=point(-.20,side*.94)
        bx,by=point(.20,side*.94)
        scene.beam(name+" chair rim",(ax,ay,h+.79),(bx,by,h+.79),.034,color,group,collision=False)


def support_garden_surface(actor, flight, s0, s1, corners, label="Stone support"):
    # The OBJ importer fans each quad from corner 00 to corner 11. Along
    # a narrow strip, both parts are straight, with a change of slope at
    # that diagonal. Bound the height error across a strip to 5 mm.
    z00,z01,z10,z11 = (vertex[2] for vertex in corners)
    strips = max(1, ceil(max(abs(z01-z00), abs(z11-z10)) / .010))
    side0,side1 = flight.sides
    width = (side1-side0) / strips
    native_x,native_y = flight.axis[1],flight.axis[0]
    yaw = degrees(atan2(native_y,native_x))
    root = actor["Components"][0]
    origin = root["Properties"]["Transform"]["Location"]
    actor["Properties"]["bActorEnableCollision"] = True
    for strip in range(strips):
        t = (strip+.5)/strips
        side = side0+(strip+.5)*width
        start = (s0,z00+t*(z01-z00))
        end = (s1,z10+t*(z11-z10))
        diagonal = (s0+t*(s1-s0),z00+t*(z11-z00))
        nodes = (start,end) if abs((z11-z10)-(z01-z00))<1e-8 else (start,diagonal,end)
        for part,((sa,za),(sb,zb)) in enumerate(zip(nodes,nodes[1:])):
            angle = atan2(zb-za,sb-sa)
            half_depth = .05
            # Place the surface, then go down its normal to the box centre.
            x,y = flight.point((sa+sb)*.5+sin(angle)*half_depth,side)
            centre = engine_point((x,y,(za+zb)*.5-cos(angle)*half_depth))
            relative = tuple(value-origin[k] for k,value in zip("XYZ",centre))
            actor["Components"].append(scene_component(
                "UBoxComponent", f"{label} {strip+1}-{part+1}", relative,
                (-degrees(angle),yaw,0), parent=root["Name"], visible=False,
                BoxExtent=vec((hypot(sb-sa,zb-za)*.5,width*.5,half_depth)),
                bBlockComponent=True, bGenerateOverlapEvents=False, bSimulatePhysics=False,
                bDrawOnlyIfSelected=True))


def garden_stairs(scene,group):
    def run_surface(name,flight,stations):
        verts,faces=[],[]
        for s,height in stations:
            for t in flight.sides:
                x,y=flight.point(s,t)
                if height is not None:
                    z=height
                elif flight is NEST_STEPS[-1] and y<CROSS_GRADE_NORTH:
                    z=finished_elevation(x,y)+.004
                else:
                    z=rendered_elevation(x,y,CELL)+.022
                verts.extend(((x,y,z),(x,y,min(z-.14,finished_elevation(x,y)-.12))))
        for i in range(0,len(verts)-4,4):
            faces.extend(((i,i+2,i+6,i+4),(i+1,i,i+4,i+5),(i+2,i+3,i+7,i+6)))
        tail=len(verts)-4
        faces.extend(((0,1,3,2),(tail+2,tail+3,tail+1,tail)))
        scene.mesh(name,verts,faces,"#AFA89A",group,collision=False)
        support_garden_surface(scene.actors[-1],flight,stations[0][0],stations[-1][0],verts[::2])
    for j,flight in enumerate(NEST_STEPS,1):
        run_surface(f"Garden steps {j} upper approach",flight,((-1.55,None),(0.,flight.high)))
        for i in range(flight.count):
            z=flight.high-flight.rise*(i+1)
            run_surface(f"Garden steps {j} tread {i+1}",flight,
                        ((i*flight.length/flight.count,z),((i+1)*flight.length/flight.count,z)))
        run_surface(f"Garden steps {j} lower approach",flight,
                    ((flight.length,flight.high-flight.rise*flight.count),(flight.length+1.55,None)))


def low_plant_clump(outlines, faces, x, y, z, rng):
    """Three overlapping volumes used in the campus planting beds."""
    for k in range(3):
        a=k*2*pi/3+rng.random()*.55
        sx,sy=x+.17*cos(a),y+.17*sin(a)
        h=rng.uniform(.18,.46)
        radius=rng.uniform(.18,.37)
        first=len(outlines)
        for dz,spread in ((.025,.8),(h*.61,1.),(h,.28)):
            for j in range(6):
                t=j*pi/3+a
                outlines.append((sx+radius*spread*cos(t),sy+radius*spread*sin(t),z+dz))
        for lower in (first,first+6):
            faces.extend((lower+j,lower+(j+1)%6,lower+(j+1)%6+6,lower+j+6) for j in range(6))
        faces.append(tuple(first+12+j for j in range(6)))


def residence_garden(scene):
    group = "Site/Connect Garden/NEST"
    garden_stairs(scene,group)
    # Trunks are within the planted arms (walking film 15.5 and 31.5 s).
    # The pale objects inside the openings are tables and seats on paving.
    plants = (
        ((252,312,4.45),(278,312,3.2),(295,346,4.0),(288,372,1.4),(246,350,2.8)),
        ((252,196,3.6),(280,193,4.0),(306,242,3.4),(293,268,4.15),(249,245,2.6)),
        ((330,278,3.8),(353,276,2.0),(321,304,4.4),(340,334,2.85),(382,321,3.15)),
        ((336,181,3.15),(359,178,4.05),(384,201,3.55),(377,230,2.65),(333,216,3.25)),
    )
    for i,(bed,rise,specimens) in enumerate(zip(NEST_ISLANDS,(.49,.57,.52,.46),plants),1):
        name=f"Garden_Bed_{i}"
        nest_planter(scene,name,bed,rise,group)
        for j,(u,v,height) in enumerate(specimens):
            x,y=nest_sign_point(u,v)
            if not bed.covers(x,y):
                raise ValueError(f"Plant outside the registered bed: {name} {u,v}")
            if height>2.9:
                height*=1.23
            if j in (1,4) and height>2.1:
                court_tree(scene,f"{name}_Tree_{j}",x,y,height,i+j,group,rise-.07,i%2==0)
            else:
                plant(scene,f"{name}_Plant_{j}",x,y,height,i+j,group,rise-.07)
            if height>3.0:
                for k in range(3):
                    angle=(i+j)*.93+2*pi*k/3
                    ax,ay=x+.67*cos(angle),y+.67*sin(angle)
                    start=(ax,ay,finished_elevation(ax,ay)+rise-.13)
                    end=(x+.07*cos(angle),y+.07*sin(angle),finished_elevation(x,y)+rise+1.31)
                    scene.beam(f"{name}_Stake_{j}_{k}",start,end,.046,"#948570",group,collision=False)
    for i,(u,v,yaw) in enumerate(((263,344,26),(269,362,26),(275,234,27),(287,249,27),
                                   (351,304,-23),(354,204,19))):
        x,y=nest_sign_point(u,v)
        garden_table(scene,f"Garden_Table_{i}",x,y,yaw,group)
    for i,margin in enumerate(NEST_MARGIN_BEDS,1):
        nest_planter(scene,f"Residence border {i}",margin,.24,group)
    # Low clumps sit inside the planting arms around the seating, leaving
    # the paved clearings intact (walk 15-32 s, miniature 62-64 s).
    rng=Random(842)
    for i,(region,rise) in enumerate(zip(NEST_ISLANDS+NEST_MARGIN_BEDS,(.49,.57,.52,.46,.24,.24,.24,.24))):
        outlines,faces=[],[]
        left,bottom,right,top=region.bounds
        for _ in range(round((right-left)*(top-bottom)*.65)):
            x,y=rng.uniform(left,right),rng.uniform(bottom,top)
            if not all(region.covers(x+u,y+v) for u,v in ((.34,0),(-.34,0),(0,.34),(0,-.34))):
                continue
            z=finished_elevation(x,y)+rise-.09
            low_plant_clump(outlines,faces,x,y,z,rng)
        if faces:
            scene.mesh(f"Residence border planting {i+1}",outlines,faces,
                       ("#757B50","#80805A","#7E7853")[i%3],group,collision=False)
    for index, (u,v,height) in enumerate(((365,546,4.3),(417,659,3.4),(636,307,4.3),(720,723,3.6),
                                         (340,329,3.2),(487,316,3.5),(745,322,2.5),(935,306,2.1),
                                         (1010,431,4.6),(1020,645,3.4),(971,718,2.65),(578,738,1.1),
                                         (420,730,2.55),(323,440,2.5),(354,685,1.4)),1):
        x,y = courtyard_point(u,v)
        plant(scene,f"Garden_Margin_Plant_{index}",x,y,height,index,group)


def education_garden(scene):
    import site_ground
    court_garden.build(scene,site_ground)


def cross_garden(scene):
    group = "Site/Connect Garden/Transverse Public Court"
    crossing_finish(scene,group)

    def stone_run(name, x0, x1, y0, y1, top):
        base = min(rendered_elevation(x,y,step) for x in (x0,x1) for y in (y0,y1) for step in (.9,1.8))-.12
        corners=crossing_paving.stone(scene,name,x0,x1,y0,y1,top,base,group,collision=False)
        # Flat stone, including the short landings, bears directly on an
        # oriented box; the full OBJ remains a visual finish.
        flight=GardenFlight((x0,(y0+y1)*.5),(1,0),x1-x0,((y0-y1)*.5,(y1-y0)*.5),top,1)
        support_garden_surface(scene.actors[-1],flight,0,x1-x0,corners)

    def clipped_shrub(name,x,y,z,height,radius,phase):
        # The pale path silhouettes narrow dark shrubs from the soil up.
        verts,faces=[],[]
        for k,(level,spread) in enumerate(((0.,.74),(.17,.97),(.50,1.),(.85,.90),(1.,.63))):
            for j in range(9):
                a=2*pi*j/9+phase+.05*(k%2)
                r=radius*spread*(1.+.12*sin(j*2.6+k+phase))
                verts.append((x+r*cos(a),y+r*sin(a),z+level*height))
            if k:
                faces.extend(((k-1)*9+j,(k-1)*9+(j+1)%9,k*9+(j+1)%9,k*9+j) for j in range(9))
        faces.append(tuple(range(36,45)))
        scene.mesh(name,verts,faces,("#364337","#404C3A","#394734")[int(phase)%3],group,collision=False)

    for index, (xmin,xmax,ymin,ymax,elevation) in enumerate(COURT_LANDINGS,1):
        stone_run(f"Courtyard_Paved_Landing_{index}",xmin,xmax,ymin,ymax,elevation)
    for index, (a,b,z0,z1,steps,y0,y1) in enumerate(COURT_FLIGHTS,1):
        depth = (b-a)/steps
        for step in range(steps):
            lower,upper = a+step*depth,a+(step+1)*depth
            fraction = (step+1)/steps if z1>z0 else step/steps
            top = z0+(z1-z0)*fraction
            stone_run(f"Public_Stone_Stair_{index}_{step}",lower,upper,y0,y1,top)
        # The narrow stone cheeks follow each flight against the soil. The
        # inner face is continuous under the handrail, as at 46 and 49 s.
        for outer,inner in ((y0-.18,y0),(y1+.18,y1)):
            ring=[(a,outer,z0+.09),(b,outer,z1+.09),(b,inner,z1+.09),(a,inner,z0+.09)]
            bottom=[(x,y,min(z-.26,finished_elevation(x,y)-.09)) for x,y,z in ring]
            corners=ring+bottom
            faces=[(0,1,2,3),(4,5,1,0),(5,6,2,1),(6,7,3,2),(7,4,0,3)]
            if inner<outer:
                faces=[tuple(reversed(f)) for f in faces]
            scene.mesh(f"Public stair stone cheek {index} {inner:.2f}",corners,faces,"#FFFFFF",group,
                       collision=False,texture=crossing_paving.TEXTURE,uvs=[crossing_paving.uv(x,y) for x,y,z in corners])
        for rail, y in enumerate((y0+.12,y1-.12)):
            high0,high1 = z0+.88,z1+.88
            scene.beam(f"Public_Stair_Rail_{index}_{rail}",(a-.10,y,high0),(b+.10,y,high1),.047,
                       "#555b55",group,collision=False)
            scene.beam(f"Public_Stair_Lower_Rail_{index}_{rail}",(a,y,z0+.16),(b,y,z1+.16),.028,
                       "#555b55",group,collision=False)
            for post in range(1,ceil((b-a)/.26)):
                p = post/ceil((b-a)/.26)
                xx, zz = a+(b-a)*p, z0+(z1-z0)*p
                scene.box(f"Public_Stair_Spindle_{index}_{rail}_{post}",(xx,y,zz+.48),
                          (.024,.024,.80),"#555b55",group,collision=False)

    # The aerial and the site video show small box plants on the stair
    # landing and curved low planting beds to the NEST side of the crossing.
    for i,(x,y,z) in enumerate(((13.45,5.97,-1.64),(13.51,2.10,-1.64),(-15.52,2.48,-1.04),(-12.95,4.84,-1.88)),1):
        scene.box(f"Stone_Landing_Planter_{i}",(x,y,z+.225),(.63,1.14,.45),"#393D3B",group,collision=False)
        if i<=2:
            clipped_shrub(f"Stone Landing Shrub {i}",x,y,z+.425,1.16 if i==1 else .10,
                          .32 if i==1 else .20,i)
        else:
            for j,dy in enumerate((-.32,0.,.32)):
                clipped_shrub(f"West step shrub {i} {j}",x+.06*sin(i+j),y+dy,z+.425,
                              .63+.09*((i+j)%3),.24+.035*(j%2),i+j)
    # Walk 46–51 s: the right-hand rail follows the Base retaining edge
    # continuously over the intermediate landing.
    for height,gauge in ((.88,.047),(.16,.028)):
        scene.beam("East stair landing handrail",(12.42,1.14,-1.64+height),(14.36,1.14,-1.64+height),
                   gauge,"#555b55",group,collision=False)
    for i in range(1,7):
        scene.box("East landing baluster",(12.42+i*1.94/7,1.14,-1.64+.48),(.025,.025,.80),
                  "#555b55",group,collision=False)
    # At 46–51 s material joints remain level behind both flights while
    # the stair handrail descends in front. This is the Base plinth face.
    wall_start,wall_end=9.84,17.52
    cap=.02
    ys=(.82,.945)
    for i in range(8):
        xa=wall_start+i*(wall_end-wall_start)/8
        xb=wall_start+(i+1)*(wall_end-wall_start)/8
        low=min(interpolate(xa,CROSS_SECTION),interpolate(xb,CROSS_SECTION))-.10
        scene.box("East Base stair retaining panel",((xa+xb)/2,sum(ys)/2,(cap+low)/2),
                  (xb-xa-.014,ys[1]-ys[0],cap-low),"#C4C2BA",group,collision=False)
    scene.box("East Base stair upper curb",((wall_start+wall_end)/2,.55,cap+.017),
              (wall_end-wall_start,.80,.036),"#B6B5AD",group,collision=False)
    beds = (
        (((-34.5,10.4),(-34.5,7.10),(-32.45,7.88),(-30.20,8.05),(-26.50,6.15),
          (-23.9,5.85),(-21.50,6.54),(-20.65,8.35),(-20.65,10.42)),
         ((-30.90,8.62,4.05),(-23.86,7.70,1.5)),.12),
        (((-7.62,7.31),(-6.58,6.97),(-4.82,7.46),(-4.16,8.18),(-4.44,9.80),(-7.15,9.96)),
         ((-6.28,8.63,3.50),),.37),
        (((12.55,7.20),(16.68,7.20),(17.28,8.80),(17.35,10.38),(14.08,10.38)),
         ((15.10,8.86,2.85),(16.55,9.36,3.30)),.18),
    )
    for i,(ring,trees,level) in enumerate(beds,1):
        planted_terrace(scene,f"Crossing_Planter_{i}",Region.of(ring),level,group)
        for j,(x,y,ht) in enumerate(trees,1):
            plant(scene,f"Crossing_Planter_{i}_Tree_{j}",x,y,ht,i+j,group,level)
    # At 56–57 s the A-wing gate is reached from the shared upper
    # promenade via its own short handrail. Keep the centre of the door open.
    for x in (18.10,20.40):
        for ya,yb,za,zb in ((8.98,9.82,.54,.91),(9.82,10.45,.91,.91)):
            scene.beam("A gate approach handrail",(x,ya,za),(x,yb,zb),.041,"#484C49",group,collision=False)
        for y,z in ((9.01,-.33),(9.43,-.17),(9.84,0.),(10.41,0.)):
            scene.box("A gate approach upright",(x,y,z+.45),(.028,.028,.90),"#484C49",group,collision=False)
    # Narrow planted margins on the side opposite the landings are visible
    # along the cross walk in the aerial. Stop short of both building entries.
    shoulders=(
        ((-15.45,.12),(-11.38,.15),(-11.40,.81),(-14.4,.90),(-15.65,.78)),
        ((-34.3,.13),(-20.65,.13),(-20.68,1.25),(-22.80,2.40),(-25.80,2.72),
         (-28.90,2.40),(-34.3,1.15)),
        ((23.0,.17),(33.1,.18),(33.4,2.88),(30.2,2.48),(26.25,2.02),(23.15,1.30)),
        ((21.17,10.36),(21.19,8.27),(23.70,6.88),(27.25,6.62),
         (30.30,7.47),(33.25,7.32),(33.25,10.36)),
    )
    for i,ring in enumerate(shoulders):
        border=Region.of(eased_corners(ring,.23))
        nest_planter(scene,f"Cross walk planted border {i}",border,.16,group)
    # Low growth occupies the two tapered verges on the sports approach.
    # It also continues along the darker planting edges on the east side.
    for i,ring in enumerate((beds[0][0],*shoulders)):
        border=Region.of(ring)
        left,bottom,right,top=border.bounds
        rng=Random(323+i)
        for j in range(round((right-left)*(top-bottom)*1.3)):
            x,y=rng.uniform(left,right),rng.uniform(bottom,top)
            if all(border.covers(x+dx,y+dy) for dx,dy in ((.28,0),(-.28,0),(0,.28),(0,-.28))):
                clipped_shrub(f"Gate border foliage {i} {j}",x,y,finished_elevation(x,y)+.09,
                              rng.uniform(.22,.48),rng.uniform(.27,.47),rng.uniform(1,8))


def stripe(scene, label, centre, width, color, group):
    verts = []
    faces = []
    for (x,y,z),(u,v,w) in zip(centre,centre[1:]):
        dx,dy = u-x,v-y
        divisor = 2*hypot(dx,dy)/width
        nx,ny = -dy/divisor,dx/divisor
        start = len(verts)
        verts.extend(((x+nx,y+ny,z),(x-nx,y-ny,z),(u-nx,v-ny,w),(u+nx,v+ny,w)))
        faces.append((start,start+1,start+2,start+3))
    scene.mesh(label,verts,faces,color,group,collision=False)


def oval(x,y,rx,ry,n=48):
    return tuple((x+rx*cos(2*pi*i/n),y+ry*sin(2*pi*i/n)) for i in range(n))


def front_plaza(scene):
    group = "Site/Arrival Plaza"
    x,y = ISLAND_CENTRE
    rx,ry = ISLAND_RADII
    ring = oval(x,y,rx,ry)
    inside = oval(x,y,rx-.23,ry-.23)
    foot = [(u,v,-.33) for u,v in ring]
    edge = [(u,v,-.058) for u,v in ring]
    cap = [(u,v,-.058) for u,v in inside]
    rim = [(u,v,-.175) for u,v in inside]
    ribbon(scene,"Forecourt_Round_Island_Base",foot,edge,WALL,group,True)
    ribbon(scene,"Forecourt_Round_Island_Coping",edge,cap,CAP,group,True)
    ribbon(scene,"Forecourt_Round_Island_Inner_Fascia",cap,rim,WALL,group,True)
    pad(scene,"Forecourt_Round_Island_Grass",inside,lambda _x,_y:-.151,"#81794E",group)
    # In the full-size photo the single shrub is shorter than the parked cars are long.
    crown(scene,"Forecourt lawn centre shrub",x+.12,y+.15,.82,1.52,1.86,3,group)
    for j in range(7):
        a=j*2*pi/7
        crown(scene,f"Forecourt shrub branches {j}",x+.81*cos(a),y+.69*sin(a),.58+.12*sin(2*a),
              .76,1.22,3+j,group)

    # The lower top ends at the upper riser, which meets the outer step
    # at their shared tip. No tiled surface is buried inside the upper pad.
    lower_top=((-5.01,-56.04),*ARRIVAL_CURB,*reversed(ARRIVAL_INNER[:-1]),(19.71,-56.04))
    arrival_apron.write_texture(scene.asset_dir,ARRIVAL_CURB,ARRIVAL_INNER,ARRIVAL_UPPER.ring)
    for name,area,surface,base_z,top_z in (
            ("Drop zone apron",ARRIVAL_APRON,lower_top,FRONT_LEVEL-.02,-.146),
            ("Drop zone upper return",ARRIVAL_UPPER,ARRIVAL_UPPER.ring,-.146,-.049)):
        ring=right_winding(area.ring)
        bottom=[(*p,base_z) for p in ring]
        top=[(*p,top_z) for p in ring]
        ribbon(scene,name+" stone riser",bottom,top,"#A39787",group,True)
        surface=right_winding(surface)
        scene.mesh(name+" stone pavers",[(*p,top_z) for p in surface],cap_faces(surface),
                   "#FFFFFF",group,collision=False,texture=arrival_apron.TEXTURE,
                   uvs=[arrival_apron.uv(x,y) for x,y in surface])
    arrival_markings.markings(scene,lambda x,y:rendered_elevation(x,y,CELL),stripe,crown,
                             ISLAND_CENTRE,ISLAND_RADII,group)

    # Model 42.83 s and the aerial both show this distinct traffic island
    # between the roundabout and the parking banks.
    island = right_winding(APPROACH_ISLAND_LOAM.ring)
    foot = [(x,y,FRONT_LEVEL-.10) for x,y in island]
    curb = [(x,y,FRONT_LEVEL+.15) for x,y in island]
    ribbon(scene,"Parking_Approach_Island_Low_Fascia",foot,curb,WALL,group,True)
    pad(scene,"Parking_Approach_Island_Grass",island,lambda _x,_y:FRONT_LEVEL+.15,"#76805c",group)
    for i,(x,y) in enumerate(((38.7,-116.5),(39.2,-110.5),(39.7,-105.0),(40.3,-99.4),
                              (41.0,-93.6),(41.4,-88.1),(30.0,-86.7),(25.7,-90.4),
                              (21.2,-94.5),(17.1,-98.6),(13.1,-102.9))):
        a=oval(x,y,.77,.77,16)
        pad(scene,f"Traffic island tree pit {i}",a,lambda x,y:FRONT_LEVEL+.012,LOAM,group)
        plant(scene,f"Parking approach tree {i}",x,y,2.77+.46*(i%3),i,group)
    for tag,span,along in (("Street",((.7,-104.1),(7,-100.55)),(1.25,-1.35)),):
        (ax,ay),(bx,by)=span
        count=round(hypot(bx-ax,by-ay)/.88)
        for i in range(count):
            t=(i+.5)/count
            cx,cy=ax+(bx-ax)*t,ay+(by-ay)*t
            edge=[]
            for q in (-.5,.5):
                a,b=cx+along[0]*q,cy+along[1]*q
                edge.append((a,b,rendered_elevation(a,b,.9)+.025))
            stripe(scene,f"{tag} crossing {i}",edge,.42,"#DDDCD1",group)
    verge="Site/Planting/Arrival bank"
    for j,line in enumerate((STREET_NEAR[:9],STREET_FAR[:-2])):
        for k,(a,b) in enumerate(zip(line,line[1:])):
            n=max(1,round(hypot(b[0]-a[0],b[1]-a[1])/4.6))
            for i in range(n):
                t=(i+.4)/n
                x=a[0]+(b[0]-a[0])*t
                y=a[1]+(b[1]-a[1])*t+(1.9 if not j else -2.1)
                if x>=ORIGIN[0]+1.5 and y>ORIGIN[1]+1.5 and not ARRIVAL_LANE.covers(x,y):
                    plant(scene,f"Vergeline {j} {k} {i}",x,y,3.45+.39*((i+k)%4),k+i,verge)
    bank=eased_corners(PLAZA_BANK_EDGE,1.4)
    top=[(x,y,finished_elevation(x,y)+.11) for x,y in bank]
    ribbon(scene,"Arrival planted bank kerb",[(x,y,z-.27) for x,y,z in top],top,WALL,group)
    stripe(scene,"Arrival planted bank coping",top,.22,CAP,group)


def parked_car(scene,name,x,y,yaw,body,group):
    # The miniature places a few cars in the central banks; keep the aisles
    # and the adjacent marked crossing unoccupied.
    angle=yaw*pi/180
    def at(u,v,z):
        return x+u*cos(angle)-v*sin(angle),y+u*sin(angle)+v*cos(angle),FRONT_LEVEL+z
    sections=((-2.10,.71,.38,.69),(-1.82,.86,.28,.87),(-1.06,.90,.24,.94),
              (-.54,.75,.26,1.41),(.54,.74,.26,1.43),(1.22,.86,.27,.90),
              (1.92,.81,.31,.83),(2.13,.72,.42,.68))
    rows=[]
    for u,w,b,h in sections:
        rows.append([at(u,-w,b),at(u,w,b),at(u,w,.64),at(u,w*(.91 if h<1 else .82),h),
                     at(u,-w*(.91 if h<1 else .82),h),at(u,-w,.64)])
    vertices=[p for row in rows for p in row]
    shell=[tuple(range(5,-1,-1)),tuple(range(42,48))]
    glazing=[]
    for i in range(len(rows)-1):
        for j in range(6):
            a,b=i*6+j,i*6+(j+1)%6
            face=(a,b,b+6,a+6)
            glass=(j==3 and i in (2,4)) or (j in (2,4) and i in (2,3,4))
            (glazing if glass else shell).append(face)
    scene.mesh(name+" body",vertices,shell,body,group,collision=False)
    scene.mesh(name+" glazing",vertices,glazing,"#465657",group,collision=False)
    for u in (-1.29,1.32):
        for v in (-.79,.79):
            start=at(u,v-.108,.33)
            end=at(u,v+.108,.33)
            # True wheel discs, with the axle across the bay.
            wheel=[]
            for side in (start,end):
                for j in range(12):
                    f=2*pi*j/12
                    wheel.append((side[0]+.304*cos(f)*cos(angle),side[1]+.304*cos(f)*sin(angle),side[2]+.304*sin(f)))
            faces=[tuple(range(12)),tuple(range(23,11,-1))]
            faces.extend((k,k+12,(k+1)%12+12,(k+1)%12) for k in range(12))
            scene.mesh(name+" wheel",wheel,faces,"#343634",group,collision=False)


def car_park(scene):
    group = "Site/Arrival Plaza/Parking"
    pad(scene,"Parking_Asphalt",PARKING_AREA.ring,lambda x,y: max(rendered_elevation(x,y,d) for d in (.9,1.8))+.014,
        "#797B83",group)
    # North curb of the parking row also carries the four green painted spaces.
    pad(scene,"Parking north approach asphalt",((43.85,-77.90),(72.56,-77.90),(72.56,-71.81),(43.85,-71.81)),
        lambda x,y:rendered_elevation(x,y,CELL)+.014,"#797B83",group)
    for i,color in enumerate(("#283E58","#B3B7C0","#E2E3E5")):
        parked_car(scene,f"North parking vehicle {i}",58.28+i*3.10,-74.72,90,color,group)
    for bank, y in enumerate((1044,1125),1):
        for column in range(12):
            x=614+column*9.55
            ends=[(*guide_point(x,py),-.225) for py in (y,y+41)]
            stripe(scene,f"Parking_Bay_Divider_{bank}_{column}",ends,.078,"#c6c5ba",group)
        ends=[(*guide_point(px,y+20.5),-.224) for px in (614,614+11*9.55)]
        stripe(scene,f"Parking_Bank_Midline_{bank}",ends,.077,"#bdbdb5",group)
    for bank, (a,b,y0) in enumerate(((604,753,1179),(584,752,981)),1):
        inner = y0+2 if bank==1 else y0+21
        outer = y0+21 if bank==1 else y0+1
        for i in range(15):
            x = a+(b-a)*i/14
            ends=[(*guide_point(x,y),-.224) for y in (inner,outer)]
            stripe(scene,f"Parking_Perimeter_Bay_{bank}_{i}",ends,.073,"#c6c5ba",group)
    for side,(left,right,front,back) in enumerate(((571.2,591.5,1031.0,1173.0),(763,782.5,1014.5,1173.0))):
        for i in range(16):
            y = front+(back-front)*i/15
            ends=[(*guide_point(x,y),-.224) for x in (left,right)]
            stripe(scene,f"Parking_Edge_Bay_{side}_{i}",ends,.075,"#c6c5ba",group)
    # Smaller landscaped strip between the visible central and outer banks.
    x,y=guide_point(746,1102)
    scene.box("Parking_Island_Low_Curb",(x,y,-.191),(.95,11.7,.144),WALL,group,collision=False)
    scene.box("Parking_Island_Low_Green",(x,y,-.109),(.75,11.45,.058),"#7a825d",group,collision=False)
    for i in range(5):
        plant(scene,f"Parking_Island_Plant_{i}",x,y+(i-2)*2.24,.71+.12*(i%2),i,group,.165)
    for i,(px,py,yaw,col) in enumerate(((628.3,1054,90,"#BCC1BE"),(657,1075,-90,"#747F87"),
                                        (695.2,1054,90,"#A1A9A8"),(666.5,1135,90,"#BFC1B9"),
                                        (714.3,1156,-90,"#788285"),(633,990,90,"#ADB2AD"),
                                        (691,990,90,"#888D90"),(581,1104,0,"#A8ADAD"))):
        px,py=guide_point(px,py)
        parked_car(scene,f"Parked vehicle {i}",px,py,yaw,col,group)
    for i,(px,py,yaw) in enumerate(((641,1024,0),(670,1018,180),(691,1102,0),(671,1108,180))):
        cx,cy=guide_point(px,py)
        a=yaw*pi/180
        arrow=tuple((cx+u*cos(a)-v*sin(a),cy+u*sin(a)+v*cos(a))
                    for u,v in ((-1.35,-.08),(.52,-.08),(.47,-.32),(1.45,0),
                                (.47,.32),(.52,.08),(-1.35,.08)))
        pad(scene,f"Aisle arrow {i}",arrow,lambda x,y:FRONT_LEVEL+.033,"#CDCFC6",group)


def athletic_court(scene):
    group="Site/Sports Court"
    left,front=guide_point(131,594)
    right,back=guide_point(199,446)
    x,y=(left+right)/2,(front+back)/2
    hx,hy=(right-left)/2,(back-front)/2
    z=-.186
    pale="#eeeae4"
    scene.box("Multiuse_Blue_Court",(x,y,-.319),(2*hx,2*hy,.246),"#48546F",group,collision=False)
    ink_x,ink_y=hx-1.16,hy-1.32
    for i,(a,b) in enumerate(((-ink_y,-ink_y+5.95),(-hy*.27,hy*.27),(ink_y-5.95,ink_y))):
        scene.box(f"Multiuse blue playing band {i}",(x,y+(a+b)*.5,-.195),(2*ink_x,b-a,.010),
                  "#8B9FBA",group,collision=False)

    def line(label,points,width=.08):
        stripe(scene,label,[(*p,z) for p in points],width,pale,group)

    line("Playing_Paint_Outer_Lines",((x-ink_x,y-ink_y),(x+ink_x,y-ink_y),
                                      (x+ink_x,y+ink_y),(x-ink_x,y+ink_y),(x-ink_x,y-ink_y)))
    line("Centre_Paint_Line",((x-ink_x,y),(x+ink_x,y)))
    ring=oval(x,y,1.64,1.64,32)
    line("Centre_Circle",ring+ring[:1])
    for side,name in ((-1,"South"),(1,"North")):
        anchor=y+ink_y*side
        lane=((x-2.00,anchor),(x-2.00,anchor-side*5.95),
              (x+2.00,anchor-side*5.95),(x+2.00,anchor))
        line(f"{name}_Free_Throw_Lane",lane)
        arc=tuple((x+4.77*cos(k*pi/28),anchor-side*(1.34+4.77*sin(k*pi/28))) for k in range(29))
        line(f"{name}_Basketball_Paint_Arc",arc)
        outside=tuple((x+3.85*cos(k*pi/16),anchor-side*(.13+2.62*sin(k*pi/16))) for k in range(17))
        line(f"{name}_Multiuse_Dash",outside,.056)
        for i,offset in enumerate((-2.07,2.07)):
            scene.box(f"{name}_Orange_Sideline_{i}",(x+offset,anchor-side*.98,-.184),
                      (.61,1.86,.012),"#C59974",group,collision=False)
        post,board=anchor+side*.74,anchor-side*.67
        scene.cyl(f"{name}_Basket_Post",(x,post,1.52),(.19,.19,3.50),pale,group,collision=False)
        scene.beam(f"{name}_Basket_Horizontal_Support",(x,post,3.10),(x,board,3.10),.103,pale,group,collision=False)
        scene.box(f"{name}_Backboard",(x,board,3.16),(1.76,.085,1.02),pale,group,collision=False)
        ring=oval(x,board-side*.273,.228,.228,20)
        stripe(scene,f"{name}_Basket_Hoop",[(*p,2.92) for p in ring+ring[:1]],.030,"#af5e41",group)
        for j,(u,v) in enumerate(ring[::4]):
            scene.beam(f"{name}_Basket_Net_{j}",(u,v,2.922),(x+.65*(u-x),board-side*.273+.65*(v-(board-side*.273)),2.53),
                       .014,"#d5d5cb",group,collision=False)
    for side in (-1,1):
        edge=x+side*(hx+.41)
        for j in range(9):
            along=front-.31+(back-front+.62)*j/8
            scene.cyl(f"Court_Edge_Post_{side}_{j}",(edge,along,.99),(.083,.083,2.57),"#505751",group,collision=False)
        for j,level in enumerate((.26,2.19)):
            scene.beam(f"Court_Edge_Rail_{side}_{j}",(edge,front-.3,level),(edge,back+.3,level),
                       .058,"#545c56",group,collision=False)
        # The dark mesh visible in the aerial sits between the light poles.
        # Model its strands so the sports surface stays visible through it.
        verts,faces = [],[]
        for i in range(1,111):
            yy = front+(back-front)*i/111
            v = len(verts)
            verts.extend(((edge,yy-.009,-.09),(edge,yy+.009,-.09),
                          (edge,yy+.009,2.17),(edge,yy-.009,2.17)))
            face = (v,v+1,v+2,v+3)
            faces.extend((face,face[::-1]))
        for i in range(1,11):
            zz = -.07+i*.204
            v = len(verts)
            verts.extend(((edge,front,zz-.009),(edge,back,zz-.009),
                          (edge,back,zz+.009),(edge,front,zz+.009)))
            face = (v,v+1,v+2,v+3)
            faces.extend((face,face[::-1]))
        scene.mesh(f"Court_Wire_Mesh_{side}",verts,faces,"#59605a",group,collision=False)
    arrival_markings.shelter(scene,x,front-2.93,finished_elevation,group)


def public_landscape(scene):
    rows = (
        ("NEST_Promenade", guide_perimeter_point, ((231,354),(230,388),(230,424),(230,457),(229,493),
                                                   (229,529),(223,555))),
        ("BASE_Promenade", guide_point, ((230,652),(230,677),(230,709),(231,739),(230,774),(231,803),
                                         (232,830),(237,855),(246,879))),
        ("Court_Bank", guide_point, ((126,469),(124,491),(124,523),(124,554),(125,582),
                                    (143,606),(168,614),(195,611),(166,425),(188,424))),
        ("Arrival_Planting",guide_point,((276,955),(306,962),(336,963),(357,966),(377,1015),(402,1043),
                                         (596,964),(635,968),(681,963),(726,967))),
    )
    for title,project,intervals in rows:
        group=f"Site/Planting/{title}"
        for i, design_point in enumerate(intervals):
            x,y=project(*design_point)
            if title in ("BASE_Promenade","NEST_Promenade"):
                x=-34.85-.30*sin(.9*i)
            plant(scene,f"{title}_Tree_{i}",x,y,2.7+.33*(i%5),i,group)
            if i%2==0:
                plant(scene,f"{title}_Shrub_{i}",x-.87,y+.74,.69+.09*(i%3),i+3,group)
    group="Site/Planting/West ceramic facade"
    for i in range(56):
        y=-.62-.99*i
        x=-34.72-.64*sin(i*.43)
        plant(scene,f"Facade mixed border {i}",x,y,.93+.36*sin(1.7*i),i,group)
    for i in range(30):
        y=-1.1-1.81*i
        x=-35.53-.42*sin(i*.71)
        plant(scene,f"Outer border shrubs {i}",x,y,.73+.24*cos(i),i+2,group)
    for i,(x,y) in enumerate(((-30.6,-57.2),(-29.3,-57.6),(-27.8,-58.0),(-26.2,-58.5),
                              (-24.9,-59.6),(-23.4,-60.0),(-22.2,-59.1),(-21.0,-61.1))):
        plant(scene,f"South corner hedge {i}",x,y,.73+.14*cos(i),i+4,group)
    for i,(x,y,h) in enumerate(((-30.1,-57.78,2.82),(-23.85,-57.40,4.15),
                                 (-14.30,-73.9,3.3),(-6.53,-73.0,3.1),(-9.2,-68.8,3.65))):
        plant(scene,f"Front planted corner {i}",x,y,h,6+i,group)
    group="Site/Planting/Residence rear walk"
    for i,x in enumerate((25.18,18.82,13.59,7.41,1.17,-5.47,-11.24,-17.88,-23.69)):
        y=72.35+.16*sin(i)
        plant(scene,f"Rear avenue tree {i}",x,y,4.65+.38*sin(i*1.8),i,group)
    for title,curve,rise in (("Rear tree strip",REAR_CURB,.13),("Rear planted bank edge",REAR_EDGE,.14)):
        bottom=[(x,y,FRONT_LEVEL-.19) for x,y in curve]
        top=[(x,y,FRONT_LEVEL+rise) for x,y in curve]
        ribbon(scene,title+" face",bottom,top,WALL,group)
        ribbon(scene,title+" reverse",top,bottom,WALL,group)
        stripe(scene,title+" coping",top,.21,CAP,group)
    # The 30.40 s shot shows clumps beyond the paving at the two returns
    # and the descending rear edge, with clear space on the walk itself.
    for i,(x,y,height) in enumerate(((38,78.8,4.4),(36,81.3,3.5),(33.7,82.6,2.9),(30.5,83.9,3.9),
                                     (24.9,84.7,2.4),(18.4,85.0,4.0),(13.9,85.5,2.9),
                                     (8.1,85.0,2.5),(-17.9,85.2,2.6),(-22.5,87.1,3.7),
                                     (-27.2,85.7,3.5),(-35.6,80.7,3.9),(-40.6,77.6,4.3))):
        plant(scene,f"Rear bank planting {i}",x,y,height,2*i,group)


def build(scene, material):
    terrain(scene, material)
    residence_garden(scene)
    education_garden(scene)
    cross_garden(scene)
    front_plaza(scene)
    car_park(scene)
    athletic_court(scene)
    public_landscape(scene)
