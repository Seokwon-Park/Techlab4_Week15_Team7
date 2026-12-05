"""Public education building. Geometry uses the survey project's plan axes."""

from math import atan2, ceil, cos, degrees, hypot, pi, sin
from itertools import groupby

import deck_paving
import crossing_paving
import base_balcony


B1_Z = -5.15
FLOOR_HEIGHT = 3.55
ROAD_Y = -56.0
COURT_END_Y = -43.10
B1_WEST = -17.0
FIRST_COURT_WEST = -17.0
SECOND_COURT_WEST = -20.0
WEST_PORTAL = 4.80
EAST_PORTAL = 20.08
EAST_BASEMENT = ((COURT_END_Y,5.0),(-39.0,9.5),(-15.5,13.5),(-8.5,7.5),(0.0,10.5))
# The B1 guide places one garden door on the long dining frontage. Its
# two adjacent exit symbols at the other end are on the long sides of
# the low vestibule seen at 134–146 s; the plan symbols sit inside it.
DINING_DOOR_Y = -20.25
DINING_DOOR_WIDTH = 2.0
BAY_FOOTPRINT = ((6.592,-38.486),(7.087,-35.598),(-.988,-40.122),(-1.310,-42.004))
BAY_DOOR_FRACTIONS = (.28,.77)
BAY_DOOR_WIDTH = 1.62
GROUND_EAST_COURT_ENTRY_Y = -3.30
GROUND_WEST_GARDEN_ENTRY_X = -18.80
# Leave the perimeter floor beam continuous under the roadside glazing.
STEP_WELL = (-5.20,WEST_PORTAL-.34,-55.53,-48.86)
DECK_Z = -.15
PORTAL_GLAZING = "Public vestibule"
LABELS = ("00 B1","01 1F","02 2F","03 3F","04 4F","05 Roof")

SHELL = "#D8DCE0"
FASCIA = "#CCD1D4"
PLACED_CONCRETE = "#C2C2B9"
SOFFIT = "#DBDAD0"
STONE = "#B9B4A7"
FRAME = "#414B50"
EXTERIOR_GLASS = "#607982AA"
COURT_GLASS = "#859CA195"
CLEAR_GLASS = "#CFDFDE34"
CAFE_UPPER_GLASS = "#708681A5"
ROAD_GLASS = "#566B77AD"
TIMBER = "#AE8864"
TIMBER_TONE = "#B89873"
TIMBER_EDGE = "#D1B590"
ORANGE = "#B86D42"

# Aperture edges on the rectified daytime aerial. West runs north to south.
# Ground-floor openings behind the street tree use the miniature as a second view.
WEST_OPENINGS = (
    ((9,57),(106,131),(154,203),(250,276),(299,324),(348,371),(420,443),(491,538),
     (563,586),(610,634),(681,704),(727,751),(796,844),(866,890),(905,926),(960,982)),
    ((32,54),(81,103),(130,176),(226,250),(276,299),(347,394),(442,490),(538,585),
     (633,656),(680,703),(726,774),(820,866),(905,926),(959,982)),
    ((6,55),(104,127),(152,200),(249,273),(297,345),(369,392),(441,465),(490,536),
     (561,583),(608,653),(679,702),(749,772),(819,842),(866,888),(913,959)),
    ((5,30),(78,103),(150,201),(223,248),(272,296),(344,393),(439,488),(511,560),
     (606,631),(654,678),(701,748),(795,819),(842,888),(935,981)),
)
ROAD_OPENINGS = (
    ((-30.88,-28.19),(-26.81,-25.50),(-24.00,-21.31),(-18.69,-15.81),
     (-14.50,-13.12),(-10.38,-7.62)),
    ((-30.81,-29.50),(-28.12,-25.50),(-22.69,-21.25),(-20.00,-17.32),
     (-15.88,-14.50),(-13.06,-10.38),(-9.00,-6.31)),
    ((-29.56,-26.88),(-25.38,-24.06),(-22.69,-21.38),(-20.00,-18.62),
     (-17.25,-14.50),(-11.75,-9.00),(-7.62,-6.38)),
    ((-29.50,-28.12),(-26.81,-25.50),(-22.75,-21.31),(-18.62,-15.88),(-14.56,-13.12),
     (-11.75,-10.38),(-7.69,-4.94),(-2.19,.62),(2.,3.38),(6.12,8.88),(10.31,11.69),
     (13.06,15.75),(18.62,20.),(24.12,26.75),(28.31,29.56)),
)
ROAD_RIBBON_START = -4.75
FACADE_SEAT = .14  # Back of the street curtain-wall spandrel.


def structural_floor_cells(level):
    # The outer wall owns the edge of the floor. The concrete slab meets
    # the back of the spandrel instead of passing through its front face.
    def seated(x,y):
        return (max(-33+FACADE_SEAT,min(33-FACADE_SEAT,x)),max(ROAD_Y+FACADE_SEAT,y))
    return tuple(tuple(seated(x,y) for x,y in cell) for cell in storey_footprint(level))

def basement_court_right(y):
    if y <= COURT_END_Y:
        return EAST_BASEMENT[0][1]
    for (y0,x0),(y1,x1) in zip(EAST_BASEMENT,EAST_BASEMENT[1:]):
        if y <= y1:
            return x0+(x1-x0)*(y-y0)/(y1-y0)
    return EAST_BASEMENT[-1][1]


def quad(west,east,south,north):
    return ((west,south),(east,south),(east,north),(west,north))


def terrace_face_cells(ring):
    """Return a conforming surface and horizontal strips for its collision."""
    heights = sorted({y for _,y in ring})
    edges = tuple(zip(ring, (*ring[1:],ring[0])))
    strips = []
    corners = {y:set() for y in heights}
    for low,high in zip(heights,heights[1:]):
        mid = (low+high)/2
        crossings = []
        for (x0,y0),(x1,y1) in edges:
            if not min(y0,y1)<mid<max(y0,y1):
                continue
            def at(y):
                return round(x0+(x1-x0)*(y-y0)/(y1-y0),9)
            crossings.append((at(mid),at(low),at(high)))
        crossings.sort()
        if len(crossings)%2:
            raise ValueError("Open outdoor terrace boundary")
        for (_,west0,west1),(_,east0,east1) in zip(crossings[::2],crossings[1::2]):
            strips.append(((west0,low),(east0,low),(east1,high),(west1,high)))
            corners[low].update((west0,east0))
            corners[high].update((west1,east1))

    # Split horizontal edges at shared vertices where the stair recess
    # divides a single paved interval in two. Adjacent faces then share
    # edges exactly, including on the underside of the deck.
    triangles = []
    for lower_left,lower_right,upper_right,upper_left in strips:
        for a,b,opposite in ((lower_left,lower_right,upper_right),
                             (upper_right,upper_left,lower_left)):
            y = a[1]
            row = sorted((x for x in corners[y] if min(a[0],b[0])<=x<=max(a[0],b[0])),
                         reverse=a[0]>b[0])
            triangles.extend(((x,y),(other,y),opposite) for x,other in zip(row,row[1:]))
    return triangles,strips


def rectangular_union(regions, omissions=()):
    all_regions = (*regions,*omissions)
    xs = sorted({x for a,b,_,_ in all_regions for x in (a,b)})
    ys = sorted({y for _,_,a,b in all_regions for y in (a,b)})
    for x0,x1 in zip(xs,xs[1:]):
        for y0,y1 in zip(ys,ys[1:]):
            x,y = (x0+x1)/2,(y0+y1)/2
            if (any(a < x < b and c < y < d for a,b,c,d in regions)
                    and not any(a < x < b and c < y < d for a,b,c,d in omissions)):
                yield quad(x0,x1,y0,y1)


def storey_footprint(level):
    """Closed CCW source cells, before 3D extrusion. B1=0, 1F=1, roof=5."""
    if level == 0:
        cells = [quad(a,b,ROAD_Y,COURT_END_Y)
                 for a,b in ((-33.0,B1_WEST),(B1_WEST,5.0),(5.0,33.0))]
        for (y0,x0),(y1,x1) in zip(EAST_BASEMENT,EAST_BASEMENT[1:]):
            cells += [quad(-33.0,B1_WEST,y0,y1),((x0,y0),(33.0,y0),(33.0,y1),(x1,y1))]
        return tuple(cells)
    if level in (1,2):
        # Read the two street returns independently from EEP_1 and EEP_2.
        # The survey's independent corner fits agree at X=4.80 and X=20.08.
        # The 1F stair void leaves the exterior floor beam continuous.
        west = FIRST_COURT_WEST if level==1 else SECOND_COURT_WEST
        mass = ((-33.0,west,ROAD_Y,0),(west,WEST_PORTAL,ROAD_Y,COURT_END_Y),
                (EAST_PORTAL,33.0,ROAD_Y,0))
        return tuple(rectangular_union(mass,(STEP_WELL,) if level==1 else ()))
    return tuple(rectangular_union(((-33.0,33.0,ROAD_Y,0),),((-20.0,20.0,-43.1,-12.9),)))


def boundary_edges(cells):
    directed = {}
    for cell in cells:
        for edge in zip(cell,(*cell[1:],cell[0])):
            reverse = edge[::-1]
            if reverse in directed:
                del directed[reverse]
            else:
                directed[edge] = None
    return tuple(directed)


def wall_edges(level):
    """Merge collinear footprint edges, preserving the direction with interior on the left."""
    boundary = dict.fromkeys(boundary_edges(storey_footprint(level)))
    result = []
    while boundary:
        first = next(iter(boundary))
        a,b = first
        loop=[a]
        while (a,b) in boundary:
            del boundary[a,b]
            if b == loop[0]:
                break
            loop.append(b)
            following = next(w for v,w in boundary if v==b)
            a,b = b,following
        bends=[]
        for i,(x,y) in enumerate(loop):
            u,v=loop[i-1]
            s,t=loop[(i+1)%len(loop)]
            if abs((x-u)*(t-y)-(y-v)*(s-x)) > 1e-7:
                bends.append((x,y))
        result.extend(zip(bends,(*bends[1:],bends[0])))
    return tuple(result)


def portal_corners(level):
    if level not in (1,2):
        raise ValueError("the public two-storey portal is on 1F and 2F")
    z=(level-1)*FLOOR_HEIGHT
    return {"West":(WEST_PORTAL,ROAD_Y,z),"East":(EAST_PORTAL,ROAD_Y,z)}


class Line:
    def __init__(self, a, b):
        self.a,self.b=a,b
        dx,dy=b[0]-a[0],b[1]-a[1]
        self.length=hypot(dx,dy)
        self.u,self.v=dx/self.length,dy/self.length
        self.yaw=degrees(atan2(dy,dx))

    def at(self, along, inward=0):
        x,y=self.a
        return x+self.u*along-self.v*inward, y+self.v*along+self.u*inward

    def portion(self, lo, hi):
        return Line(self.at(self.length*lo),self.at(self.length*hi))

    def section(self, start, end):
        return Line(self.at(start),self.at(end))


def portal_spans(length,centres,width):
    cursor = 0.
    for centre in centres:
        start,end = centre-width/2,centre+width/2
        if not cursor<=start<end<=length:
            raise ValueError("Door crosses the end of its facade")
        if start>cursor:
            yield False,cursor,start
        yield True,start,end
        cursor=end
    if cursor<length:
        yield False,cursor,length


class Building:
    def __init__(self, scene):
        self.scene=scene
        self.level=0
        self.z=B1_Z

    def floor(self, level):
        self.level=level
        self.z=B1_Z if level==0 else (level-1)*FLOOR_HEIGHT

    def folder(self, section):
        return f"Base Camp/{LABELS[self.level]}/{section}"

    def piece(self, name, edge, start, end, bottom, top, depth, color, section,
              *, inset=None, collision=True):
        if end-start < .012:
            return
        # Slab ends, pilasters and wall finishes meet in the same section.
        # Project the finishes at their own depths to avoid coincident faces.
        if inset is None:
            projection = {
                "Reinforced floor edge":.035, "Facade sill recess":.035,
                "Solid return to next slab":.017, "Facade head strip":.017,
                "Bridge edge beam":.046, "Vestibule structural header":.017,
            }.get(name,0)
            inset = depth/2-projection
        x,y=edge.at((start+end)/2,inset)
        self.scene.box(name,(x,y,self.z+(bottom+top)/2),(end-start,depth,top-bottom),
                       color,self.folder(section),edge.yaw,collision=collision)

    def flat_box(self, name, footprint, top, thickness, color, section, *, collision=True):
        x0,x1,y0,y1=footprint
        self.scene.box(name,((x0+x1)/2,(y0+y1)/2,self.z+top-thickness/2),
                       (x1-x0,y1-y0,thickness),color,self.folder(section),collision=collision)

    def solid_floor(self, name, cells, top, thickness, color, section, *, paving=False, collision=True):
        p = dict.fromkeys(v for cell in cells for v in cell)
        p = {v:i for i,v in enumerate(p)}
        n=len(p)
        vertices=[(x,y,self.z+z) for z in (top-thickness,top) for x,y in p]
        faces=[]
        top_faces=[]
        for cell in cells:
            face=tuple(p[v] for v in cell)
            faces.append(tuple(reversed(face)))
            if paving:
                top_faces.append(face)
            else:
                faces.append(tuple(i+n for i in face))
        faces.extend((p[a],p[b],p[b]+n,p[a]+n) for a,b in boundary_edges(cells))
        folder = self.folder(section)
        self.scene.mesh(name,vertices,faces,color,folder,collision=collision and not paving)
        if paving:
            self.scene.mesh(name+" stone surface",vertices[n:],top_faces,"#FFFFFF",folder,
                            collision=False,texture=deck_paving.TEXTURE,
                            uvs=[deck_paving.uv(x,y) for x,y in p])

    def clear_wall(self, edge, low, high, section, *, glass=COURT_GLASS, spacing=1.46,
                   upper_band=None):
        # This segment is fully glazed. Entrances are separate wall segments.
        if hasattr(self.scene,"collider"):
            x,y=edge.at(edge.length/2,.12)
            self.scene.collider((x,y,self.z+(low+high)/2),(edge.length,.034,high-low),
                                edge.yaw,self.folder(section))
        count=max(1,ceil(edge.length/spacing))
        step=edge.length/count
        for z0,z1 in ((low,low+.055),(high-.055,high)):
            self.piece("Aluminum glazing track",edge,0,edge.length,z0,z1,.105,FRAME,section,
                       inset=.10,collision=False)
        for i in range(count+1):
            u=max(.027,min(edge.length-.027,i*step))
            self.piece("Glazing mullion",edge,u-.027,u+.027,low,high,.095,FRAME,section,
                       inset=.10,collision=False)
        if upper_band:
            line,upper_glass=upper_band
            self.piece("Lower facade transom",edge,0,edge.length,line-.031,line+.031,.100,
                       FRAME,section,inset=.10,collision=False)
            panes=((low+.053,line-.030,glass),(line+.030,high-.053,upper_glass))
        else:
            panes=((low+.053,high-.053,glass),)
        for i in range(count):
            for bottom,top,pane_color in panes:
                self.piece("Recessed glass",edge,i*step+.027,(i+1)*step-.027,bottom,top,
                           .034,pane_color,f"{section}/Glass",inset=.12,collision=False)

    def ribbon_window(self, edge, section, *, sill=.53, head=2.61, height=FLOOR_HEIGHT,
                      glass=COURT_GLASS):
        self.piece("Reinforced floor edge",edge,0,edge.length,-.24,sill,.27,FASCIA,section)
        self.piece("Solid return to next slab",edge,0,edge.length,head,height,.27,SHELL,section)
        self.clear_wall(edge,sill,head,section,glass=glass)

    def framed_entry(self, edge, head, section, *, transom=2.32):
        """Open sliding leaves park against the adjacent fixed glass."""
        for start,end in ((-.045,.018),(edge.length-.018,edge.length+.045)):
            self.piece("Door jamb",edge,start,end,0,transom,.12,FRAME,section,inset=.075)
        self.piece("Sliding door operator",edge,-.045,edge.length+.045,transom,transom+.135,
                   .17,FRAME,section,inset=.09)
        if head>transom+.19:
            self.clear_wall(edge,transom+.135,head,section,glass=CLEAR_GLASS,
                            spacing=max(2.2,edge.length))
        # The dark rails and parked safety-glass leaves can be seen at 140 s.
        parked=min(.62,edge.length*.34)
        for start,end in ((-parked,-.04),(edge.length+.04,edge.length+parked)):
            self.piece("Parked glass leaf",edge,start+.033,end-.033,.07,transom-.03,.016,
                       CLEAR_GLASS,section+"/Glass",inset=-.055,collision=False)
            for u in (start,end-.033):
                self.piece("Parked leaf stile",edge,u,u+.033,.06,transom-.03,.042,
                           FRAME,section,inset=-.055,collision=False)
        self.piece("Door threshold",edge,0,edge.length,-.013,.012,.265,"#A9AAA2",section,
                   inset=.015)

    def vestibule_sign(self, edge, text, height, bottom, centre, section):
        # Flat applied lettering stays legible from the garden without a
        # solid background across the transom or its translucent fixed lite.
        from PIL import Image, ImageDraw, ImageFont
        font=ImageFont.load_default(size=64)
        x0,y0,x1,y1=font.getbbox(text)
        mask=Image.new("1",(x1-x0,y1-y0))
        ImageDraw.Draw(mask).text((-x0,-y0),text,font=font,fill=1)
        width,rows=mask.size
        unit=height/rows
        vertices,faces=[],[]
        for row in range(rows):
            for bit,columns in groupby(range(width),lambda col:mask.getpixel((col,row))):
                if not bit:
                    continue
                cols=list(columns)
                a=centre+unit*(cols[0]-width/2)
                b=centre+unit*(cols[-1]+1-width/2)
                high=self.z+bottom+(rows-row)*unit
                low=high-unit
                first=len(vertices)
                vertices.extend((*edge.at(along,-.045),z) for along,z in ((a,high),(a,low),(b,low),(b,high)))
                faces.append((first,first+1,first+2,first+3))
        self.scene.mesh("Garden vestibule "+text,vertices,faces,"#525B59",self.folder(section),collision=False)

    def metal_flutes(self, edge, start, end, low, high, section):
        for i in range(4):
            z=low+(high-low)*(i+.5)/4
            self.piece("Horizontal exterior louver",edge,start,end,z-.035,z+.035,.09,
                       "#B6B9B0",section,inset=.022,collision=False)

    def ceramic_windows(self, edge, section, *, front=False):
        # Alternating double and single tall openings with uninterrupted piers.
        n=max(1,round(edge.length/3.0))
        module=edge.length/n
        sets=((.23,.63),(.33,.88),(.20,.92),(.38,.76),(.16,.75),(.23,.74))
        for i in range(n):
            a,b=sets[(i+((self.level-1)%2)*2)%len(sets)]
            start,left,right,end=i*module,(i+a)*module,(i+b)*module,(i+1)*module
            for lo,hi in ((start,left),(right,end)):
                self.piece("Vertical ceramic facing",edge,lo,hi,0,FLOOR_HEIGHT,.32,
                           SHELL if i%4 else "#E2E1DB",section,inset=.12)
            self.piece("Facade sill recess",edge,left,right,0,.22,.24,FASCIA,section)
            self.piece("Facade head strip",edge,left,right,3.22,FLOOR_HEIGHT,.25,SHELL,section)
            self.clear_wall(Line(edge.at(left),edge.at(right)),.318,3.22,section,
                            glass=EXTERIOR_GLASS,spacing=1.56)
            self.piece("Pale projecting window sill",edge,left,right,.22,.318,.32,
                       "#E4E2D9",section,inset=.025,collision=False)
            if front and (i%6==0):
                self.metal_flutes(edge,left,right,2.74,3.08,section)

    def west_ceramic_face(self, edge):
        section="Exterior/West"
        apertures=WEST_OPENINGS[self.level-1]
        factor=edge.length/1000
        sill=.09
        end=0
        for i,(a,b) in enumerate(apertures):
            start,right=a*factor,b*factor
            head=3.43
            self.piece("West continuous panel",edge,end,start,0,FLOOR_HEIGHT,.31,
                       "#DFE2E5" if i%4==0 else SHELL,section,inset=.105)
            self.piece("West window head",edge,start,right,head,FLOOR_HEIGHT,.27,SHELL,section)
            self.piece("West pale sill cap",edge,start,right,0,sill+.018,.31,
                       "#CACFD1",section,inset=.012)
            self.exterior_glazing(edge.section(start,right),sill+.018,head,section,EXTERIOR_GLASS)
            end=right
        self.piece("West continuous panel",edge,end,edge.length-.28,0,FLOOR_HEIGHT,.31,
                   SHELL,section,inset=.105)

    def cafeteria_curtain_wall(self, edge):
        section="Lower courtyard"
        sill,head=.22,3.15
        soffit=-B1_Z+DECK_Z-.22
        self.piece("Solid return to next slab",edge,0,edge.length,head,soffit,
                   .27,SHELL,section)
        centres=()
        if min(edge.a[1],edge.b[1]) < DINING_DOOR_Y < max(edge.a[1],edge.b[1]):
            centres=((DINING_DOOR_Y-edge.a[1])/edge.v,)
        for door,start,end in portal_spans(edge.length,centres,DINING_DOOR_WIDTH):
            if door:
                self.framed_entry(edge.section(start,end),head,section)
            else:
                self.piece("Reinforced floor edge",edge,start,end,-.24,sill,.27,FASCIA,section)
                self.clear_wall(edge.section(start,end),sill,head,section,glass=CLEAR_GLASS,
                                upper_band=(2.23,CAFE_UPPER_GLASS))
        # On the exposed fascia the joints are visible above the cafeteria
        # transoms. Leave a separate reveal in the front finish plane.
        count=max(1,ceil(edge.length/2.36))
        for i in range(1,count):
            split=edge.length*i/count
            self.piece("Recessed spandrel joint",edge,split-.008,split+.008,head+.024,
                       soffit-.04,.012,"#ABAEA6",section,inset=-.023,collision=False)

    def ground_portal(self, edge):
        # Both doors sit at the same longitudinal station. Keep their open
        # areas within the actual mass edges instead of in the public court.
        sections = []
        south,north=sorted((edge.a[1],edge.b[1]))
        for lo,hi in ((south,min(north,-48.1)),(max(south,-44.2),north)):
            if hi-lo < .095:
                continue
            a,b=((lo,hi) if edge.u==0 and edge.v>0 else (hi,lo))
            x=edge.a[0]
            sections.append(Line((x,a),(x,b)))
        for segment in sections:
            self.ribbon_window(segment,PORTAL_GLAZING,sill=.22,head=2.80,glass=CLEAR_GLASS)
        lo,hi=max(south,-48.1),min(north,-44.2)
        if hi-lo>.1:
            x=edge.a[0]
            door=Line((x,lo),(x,hi)) if edge.v>0 else Line((x,hi),(x,lo))
            self.piece("Vestibule structural header",door,0,door.length,2.62,FLOOR_HEIGHT,.32,
                       SHELL,PORTAL_GLAZING)
            for low,high in ((0,.075),(door.length-.075,door.length)):
                self.piece("Recessed portal jamb",door,low,high,0,2.62,.18,FRAME,
                           PORTAL_GLAZING)

    def garden_entry(self, edge, *, west):
        centre=((GROUND_WEST_GARDEN_ENTRY_X-edge.a[0])/edge.u if west
                else (GROUND_EAST_COURT_ENTRY_Y-edge.a[1])/edge.v)
        section="Garden entrance" if west else "Terrace entrance"
        for door,lo,hi in portal_spans(edge.length,(centre,),1.76):
            segment=edge.section(lo,hi)
            if door:
                self.framed_entry(segment,2.80,section)
                self.piece("Entrance wall head",segment,0,segment.length,2.80,FLOOR_HEIGHT,
                           .27,SHELL,section)
            elif west:
                self.ceramic_windows(segment,"Exterior")
            else:
                self.ribbon_window(segment,"Middle courtyard")
        if west:
            # The rear garden walk sits 0.48 m below the level 1 slab.
            x=GROUND_WEST_GARDEN_ENTRY_X
            for i,(start,end,top) in enumerate(((0.,.62,0.),(.62,.95,-.16),(.95,1.28,-.32)),1):
                crossing_paving.stone(self.scene,f"West garden threshold stone {i}",x-1.08,x+1.08,
                                      start,end,self.z+top,self.z-.53,self.folder(section))

    def portal_jambs(self):
        for side,(x,y,_) in portal_corners(self.level).items():
            west,east=(x-.26,x) if side=="West" else (x,x+.26)
            cell=quad(west,east,y,y+.285)
            self.solid_floor(f"Portal_{self.level}F_{side}",(cell,),FLOOR_HEIGHT,
                             FLOOR_HEIGHT,PLACED_CONCRETE,"Roadside/Portal corners")
            # A folded corner cover stands just proud of the spandrel band.
            # Two overlapping coplanar faces would flicker at the storey joint.
            sign=1 if side=="West" else -1
            outside=x+sign*.049
            self.flat_box("Corner cover front",(min(west,outside),max(east,outside),y-.050,y-.039),
                          FLOOR_HEIGHT,FLOOR_HEIGHT,PLACED_CONCRETE,
                          "Roadside/Corner finish",collision=False)
            edge_x=sorted((outside,outside-sign*.010))
            self.flat_box("Corner cover return",(*edge_x,y-.039,y+.285),
                          FLOOR_HEIGHT,FLOOR_HEIGHT,PLACED_CONCRETE,
                          "Roadside/Corner finish",collision=False)

    def exterior_glazing(self,edge,sill,head,section,glass):
        self.clear_wall(edge,sill,head,section,glass=glass,spacing=1.65,
                        upper_band=(.94,glass))
        self.piece("Upper sash transom",edge,0,edge.length,2.47,2.52,.11,
                   FRAME,section,inset=.09,collision=False)
        self.piece("Smoked sill backing",edge,0,edge.length,sill+.05,.42,.022,
                   "#454F5A",section,inset=.148,collision=False)

    def street_curtain(self,edge,section):
        self.piece("Spandrel at slab",edge,0,edge.length,0,.16,FACADE_SEAT,"#54616B",section)
        self.piece("Curtain wall head",edge,0,edge.length,3.41,FLOOR_HEIGHT,FACADE_SEAT,
                   "#56636D",section)
        self.exterior_glazing(edge,.16,3.41,section,"#688590A0")

    def road_elevation(self, edge):
        section = "Roadside"
        # The ends of the street wall and its side returns butt against
        # the same solid corner. Neither wraps across the other's face.
        left=edge.a[0]
        if left==-33:
            self.flat_box("West street corner",(-33,-32.72,ROAD_Y,ROAD_Y+.28),
                          FLOOR_HEIGHT,FLOOR_HEIGHT,SHELL,section)
            edge=edge.section(.28,edge.length)
        if edge.b[0]>32.99:
            self.flat_box("East street corner",(32.72,33,ROAD_Y,ROAD_Y+.28),
                          FLOOR_HEIGHT,FLOOR_HEIGHT,SHELL,section)
            edge=edge.section(0,edge.length-.28)
        if self.level <= 2 and edge.a[0]>=EAST_PORTAL:
            self.street_curtain(edge.section(.26,edge.length),"Roadside/Glazed wing")
            return
        if self.level<=2:
            edge=edge.section(0,edge.length-.26)
        left=edge.a[0]
        end=edge.b[0] if self.level==4 else ROAD_RIBBON_START
        sill,head=.08,3.43
        pos=left
        for a,b in ROAD_OPENINGS[self.level-1]:
            self.piece("Street ceramic pier",edge,pos-left,a-left,0,FLOOR_HEIGHT,.29,
                       SHELL,section,inset=.11)
            segment=edge.section(a-left,b-left)
            self.piece("Street panel sill",segment,0,segment.length,0,sill,.24,FASCIA,section)
            self.piece("Street panel head",segment,0,segment.length,head,FLOOR_HEIGHT,.27,
                       SHELL,section)
            self.exterior_glazing(segment,sill,head,section,ROAD_GLASS)
            self.piece("Street panel vertical return",edge,b-left,b-left+.045,0,FLOOR_HEIGHT,
                       .11,"#A6AAA1",section,inset=-.045,collision=False)
            pos=b
        self.piece("Street end pier",edge,pos-left,end-left,0,FLOOR_HEIGHT,.29,
                   SHELL,section,inset=.11)
        if self.level<4:
            self.street_curtain(edge.section(end-left,edge.length),section)

    def foundation(self):
        height=-B1_Z
        for a,b in wall_edges(0):
            edge=Line(a,b)
            street=a[1]==b[1]==ROAD_Y
            side=a[0]==b[0] and abs(a[0])==33
            rear=a[1]==b[1]==0
            if street:
                for x0,x1,top in ((-33.,WEST_PORTAL,height),(WEST_PORTAL,EAST_PORTAL,height+DECK_Z-.23),
                                  (EAST_PORTAL,33.,height)):
                    self.piece("Below-grade shell",edge,x0-a[0],x1-a[0],-.27,top,.30,
                               PLACED_CONCRETE,"Foundation")
            elif side or rear:
                if side:
                    edge=edge.section(.30,edge.length-.30)
                self.piece("Below-grade shell",edge,0,edge.length,-.27,height,.30,PLACED_CONCRETE,
                           "Foundation")
            elif a[1]==b[1]==COURT_END_Y:
                self.piece("Lower court bay head",edge,0,edge.length,3.23,height,.32,FASCIA,
                           "Lower courtyard")
                # The rear of the glazed vestibule opens into this lobby.
                end_of_lobby=(BAY_FOOTPRINT[-1][0]-a[0])/edge.u
                self.clear_wall(edge.section(end_of_lobby,edge.length),.16,3.23,
                                "Lower courtyard",glass=CLEAR_GLASS)
            else:
                east=min(a[0],b[0])>0
                if east:
                    if b==(EAST_BASEMENT[0][1],COURT_END_Y):
                        split=(BAY_FOOTPRINT[0][0]-a[0])/edge.u
                        self.cafeteria_curtain_wall(edge.section(0,split))
                    else:
                        self.cafeteria_curtain_wall(edge)
                else:
                    self.ribbon_window(edge,"Lower courtyard",sill=.22,head=3.15,height=height)
                    self.metal_flutes(edge,.08,edge.length-.08,2.69,3.03,"Lower courtyard")

    def envelope(self):
        for a,b in wall_edges(self.level):
            edge=Line(a,b)
            if a[1]==b[1]==ROAD_Y:
                self.road_elevation(edge)
                continue
            if a[0]==b[0]==-33:
                self.west_ceramic_face(edge)
                continue
            if self.level==1 and a[1]==b[1]==0 and min(a[0],b[0])<GROUND_WEST_GARDEN_ENTRY_X<max(a[0],b[0]):
                self.garden_entry(edge,west=True)
                continue
            if (a[0]==b[0] and abs(a[0])==33) or a[1]==b[1]==0:
                if a[0]==b[0]==33 and a[1]==ROAD_Y:
                    edge=edge.section(.28,edge.length)
                self.ceramic_windows(edge,"Exterior")
                continue
            if self.level==1 and (a[0]==b[0] and a[0] in STEP_WELL[:2]
                                  and min(a[1],b[1])==STEP_WELL[2]
                                  or a[1]==b[1] and a[1] in STEP_WELL[2:]
                                  and min(a[0],b[0])==STEP_WELL[0]):
                if a[1]==b[1]==STEP_WELL[2]:
                    self.piece("Step well solid enclosure",edge,0,edge.length,0,1.02,.18,
                               FASCIA,"Jungle Step/Returns")
                continue
            east_return=self.level<=2 and a[0]==b[0]==EAST_PORTAL and min(a[1],b[1])==ROAD_Y
            west_return=self.level<=2 and a[0]==b[0]==WEST_PORTAL
            if east_return:
                t=(COURT_END_Y-a[1])/(b[1]-a[1])
                first,second=edge.portion(0,t),edge.portion(t,1)
                portal,court=(first,second) if a[1]==ROAD_Y else (second,first)
                portal=(portal.section(.285,portal.length) if portal.a[1]==ROAD_Y else
                        portal.section(0,portal.length-.285))
                if self.level==1:
                    self.ground_portal(portal)
                else:
                    self.ribbon_window(portal,"Roadside/Portal return",sill=.32,head=2.68)
                if self.level==1:
                    self.garden_entry(court,west=False)
                else:
                    self.ribbon_window(court,"Middle courtyard")
            elif west_return:
                if min(a[1],b[1])==ROAD_Y:
                    edge=(edge.section(.285,edge.length) if a[1]==ROAD_Y else
                          edge.section(0,edge.length-.285))
                if edge.length < .90:
                    self.piece("Short solid end at stair well",edge,0,edge.length,0,FLOOR_HEIGHT,
                               .26,SHELL,"Roadside/Portal return")
                elif self.level==1:
                    self.ground_portal(edge)
                else:
                    self.ribbon_window(edge,"Roadside/Portal return",sill=.32,head=2.68)
            else:
                bays=[(cx,width,depth) for floor,wall,cx,width,depth in base_balcony.BALCONIES
                      if floor==self.level and a[1]==b[1]==wall]
                if bays:
                    cx,width,depth=bays[0]
                    midpoint=(cx-a[0])/edge.u
                    first,last=midpoint-width/2,midpoint+width/2
                    self.ribbon_window(edge.section(0,first),"Middle courtyard")
                    tag=("North" if a[1]>-20 else "South")+f" {self.level}F balcony"
                    base_balcony.build(self,edge.section(first,last),depth,tag)
                    self.ribbon_window(edge.section(last,edge.length),"Middle courtyard")
                else:
                    self.ribbon_window(edge,"Middle courtyard")

        if self.level <= 2:
            self.portal_jambs()
        if self.level==2:
            # The double plan line below the west 2F glazing is the narrow
            # exposed roof over the wider 1F wing, outside the enclosed floor.
            cap=(quad(SECOND_COURT_WEST,FIRST_COURT_WEST,COURT_END_Y,0),)
            self.solid_floor("West setback roof strip",cap,-.02,.25,
                             "#C6C7BB","West court setback")
            lip=Line((FIRST_COURT_WEST,COURT_END_Y),(FIRST_COURT_WEST,0))
            self.piece("Low setback roof rim",lip,0,lip.length,-.02,.12,.15,
                       FASCIA,"West court setback")
        if self.level==3:
            front=Line((WEST_PORTAL,ROAD_Y),(EAST_PORTAL,ROAD_Y))
            back=Line((EAST_PORTAL,COURT_END_Y),(WEST_PORTAL,COURT_END_Y))
            for edge in (front,back):
                self.piece("Bridge edge beam",edge,0,edge.length,-.54,0,.34,SOFFIT,
                           "Slabs/Portal soffit")

    def street_glazing_structure(self):
        # In the two-storey east bay, the rectangular steel diagonals
        # share one welded node. Tessellate the cross-section as a union.
        xa,xb,za,zb=20.38,32.61,.36,6.73
        cx,cz=(xa+xb)/2,(za+zb)/2
        slope=(zb-za)/(xb-xa)
        half=.1*hypot(1,slope)
        ring=((xa,za-half),(cx,cz-half),(xb,za-half),(xb,za+half),
              (cx+half/slope,cz),(xb,zb-half),(xb,zb+half),(cx,cz+half),
              (xa,zb+half),(xa,zb-half),(cx-half/slope,cz),(xa,za+half))
        front,_=terrace_face_cells(ring)
        points={point:i for i,point in enumerate(dict.fromkeys(p for tri in front for p in tri))}
        n=len(points)
        verts=[(x,y,z) for y in (ROAD_Y+.09,ROAD_Y+.29) for x,z in points]
        caps=[tuple(points[p] for p in tri) for tri in front]
        faces=[*caps,*(tuple(n+i for i in reversed(tri)) for tri in caps)]
        for a,b in boundary_edges(front):
            i,j=points[a],points[b]
            faces.append((j,i,n+i,n+j))
        self.scene.mesh("Street glazed wing cross brace",verts,faces,"#B9BEB4",
                        self.folder("Roadside/Glazed wing"),collision=False)
        self.scene.cyl("Street portal round support",(12.55,-55.57,3.27),
                       (.72,.72,6.84),PLACED_CONCRETE,"Base Camp/Structure/Street portal")

    def cafeteria(self):
        section="Public cafeteria"
        # Keep the strip between the garden doorway and the inner dining
        # corridor clear of chairs as well as the table tops.
        for y in (-29.5,-24.9,-17.6):
            edge=basement_court_right(y)
            for x in (edge+1.80,edge+4.63):
                self.flat_box("Pale cafeteria table",(x-.74,x+.74,y-.355,y+.355),
                              .75,.058,"#E0D6B9",section)
                for dx in (-.60,.60):
                    for dy in (-.24,.24):
                        self.flat_box("Cafeteria table foot",
                                      (x+dx-.025,x+dx+.025,y+dy-.025,y+dy+.025),
                                      .70,.70,"#969D93",section,collision=False)
                for dx in (-.41,.41):
                    for sign in (-1,1):
                        tx,ty=x+dx,y+sign*.64
                        self.flat_box("Muted green dining chair",(tx-.20,tx+.20,ty-.18,ty+.18),
                                      .43,.08,"#B2C6B5",section)
                        self.flat_box("Muted green chair back",
                                      (tx-.20,tx+.20,ty+sign*.17-.025,ty+sign*.17+.025),
                                      .79,.38,"#B2C6B5",section,collision=False)
                        for lx in (-.15,.15):
                            for ly in (-.12,.12):
                                self.flat_box("Dining chair foot",
                                              (tx+lx-.016,tx+lx+.016,ty+ly-.016,ty+ly+.016),
                                              .37,.37,"#9BA294",section,collision=False)
        for x0,x1,y0,y1 in ((11.94,12.65,-37.68,-34.32),(14.30,14.98,-37.68,-35.42)):
            self.flat_box("Pale birch serving counter",(x0,x1,y0,y1),.88,.81,
                          "#BEA480",section)
            self.flat_box("Light cafeteria counter top",(x0-.028,x1+.028,y0-.025,y1+.025),
                          .925,.045,"#EFE4C9",section)
            self.flat_box("Counter toe recess",(x0+.034,x1-.034,y0+.042,y1-.042),.084,.084,
                          "#7F6C56",section,collision=False)

    def stair_bay(self):
        # At 71.80 / 75.93 s a low pale roof with a dark glazed edge is
        # visible beside the upper end of the stair. The longer dimension
        # extends into the court. Absolute roof height is an estimate.
        # The roof's inner long edge sits just below the straight court-side
        # terrace rim. Its short end meets the outside of the stair plate.
        outline = BAY_FOOTPRINT
        cells,strips = terrace_face_cells(outline)
        floor_top, roof_top = B1_Z, -1.50
        section = "Stair-side glazed bay"
        for name,z,depth,color in (("Low bay paving",floor_top,.30,"#BCB8AE"),
                                   ("Low bay pale roof",roof_top,.145,"#D9D6C9")):
            self.solid_floor(name,cells,z-self.z,depth,color,section,collision=False)
            self.scene.floor_colliders(strips,z-depth,z,self.folder(section))

        high = roof_top-self.z-.145
        # The miniature locates the roof. The B1 drawing records two exit
        # bays along it; the walk at 134–146 s shows outer and inner sliders.
        # Keep their paired openings lined up through the vestibule.
        for a,b,has_doors in ((outline[1],outline[2],True),(outline[0],outline[3],True),
                              (outline[2],outline[3],False),(outline[0],outline[1],False)):
            edge=Line(a,b)
            self.piece("Bay recessed head",edge,0,edge.length,high-.13,high,.185,
                       "#575C58",section,inset=.07)
            centres=tuple(f*edge.length for f in BAY_DOOR_FRACTIONS) if has_doors else ()
            for door,start,end in portal_spans(edge.length,centres,BAY_DOOR_WIDTH):
                segment=edge.section(start,end)
                if door:
                    self.framed_entry(segment,high-.13,section)
                    if a==outline[1]:
                        self.piece("Inset entrance mat",segment,0,segment.length,.001,.008,1.08,
                                   "#393F3C",section,inset=.82,collision=False)
                else:
                    self.piece("Bay stone sill",segment,0,segment.length,-.04,.08,.18,
                               "#AAA79C",section,inset=.07)
                    self.clear_wall(segment,.08,high-.13,section,glass=CLEAR_GLASS,
                                    spacing=1.42,upper_band=(2.45,COURT_GLASS))
            if a==outline[1]:
                centre=edge.length*sum(BAY_DOOR_FRACTIONS)/2
                self.vestibule_sign(edge,"BASE CAMP",.19,2.72,centre,section)
                self.vestibule_sign(edge,"5",.56,1.46,centre,section)
        # The previous study stopped the glazing and floor short of the
        # building. Fill exactly to the two existing structural slab edges.
        inner_east,inner_west=outline[0],outline[3]
        (sy,sx),(ey,ex)=EAST_BASEMENT[:2]
        join_y=sy+(inner_east[0]-sx)*(ey-sy)/(ex-sx)
        east_corner=(inner_east[0],join_y)
        west_corner=(inner_west[0],COURT_END_Y)
        neck=(inner_west,west_corner,(sx,sy),east_corner,inner_east)
        cells,strips=terrace_face_cells(neck)
        self.solid_floor("Lobby connection floor",cells,0,.27,SOFFIT,section,collision=False)
        self.scene.floor_colliders(strips,floor_top-.27,floor_top,self.folder(section))
        self.solid_floor("Lobby connection roof",cells,roof_top-self.z,.145,SHELL,section,collision=False)
        self.scene.floor_colliders(strips,roof_top-.145,roof_top,self.folder(section))
        for a,b in ((west_corner,inner_west),(inner_east,east_corner)):
            end=Line(a,b)
            self.clear_wall(end,0,high,section,glass=CLEAR_GLASS)

    def jungle_step(self):
        section="Jungle Step"
        x0,wall,outer,inner=STEP_WELL
        bottom_landing=wall-2.08
        wide_split=inner-1.77
        for title,count,y0,y1 in (("Timber seating tier",13,outer,wide_split),
                                  ("Timber side stair",27,wide_split,inner)):
            run=(bottom_landing-x0)/count
            for i in range(count):
                a,b=x0+i*run,x0+(i+1)*run
                top=-B1_Z*(count-i)/count
                self.flat_box(title,(a,b,y0,y1),top,top,TIMBER,section)
                self.flat_box("Pale timber nosing",(b-.019,b+.009,y0,y1),top+.008,.034,
                              TIMBER_EDGE,section,collision=False)
        self.flat_box("Jungle Step lower paved landing",(bottom_landing,wall,outer,inner),.016,.17,
                      STONE,section)
        self.flat_box("Street-side plaster return",(x0,wall,outer-.18,outer),-B1_Z,-B1_Z,
                      "#DDD6C7",section)
        self.flat_box("Lower timber presentation backing",(wall-.14,wall+.075,outer,inner),
                      2.67,2.67,TIMBER_TONE,section)
        self.flat_box("Pale display surround under upper glass",(wall-.14,wall+.075,outer,inner),
                      4.12,1.45,"#D9D5CA",section)
        display=(outer+inner)/2
        self.flat_box("Public fixed presentation panel",
                      (wall-.193,wall-.135,display-1.25,display+1.25),3.57,1.37,
                      "#333C40",section,collision=False)
        self.clear_wall(Line((wall,outer),(wall,inner)),4.12,4.95,section,glass=CLEAR_GLASS)
        self.flat_box("Window head under entry deck",(wall-.13,wall+.17,outer,inner),
                      -B1_Z+DECK_Z,.12,FASCIA,section)
        shelf=(wall-x0)/8
        self.flat_box("Full-height shelf wall",(x0,wall,inner,inner+.19),5.94,5.94,
                      TIMBER_TONE,section)
        for i in range(8):
            a=x0+i*shelf
            self.flat_box("Timber niche upright",(a,a+.10,inner-.13,inner+.035),5.91,5.91,
                          TIMBER_EDGE,section)
            for z in (1.18,2.55,3.91,5.26):
                self.flat_box("Timber niche shelf",(a+.10,a+shelf,inner-.13,inner+.035),z,.064,
                              TIMBER,section,collision=False)
            for slot,(lo,hi) in enumerate(((.10,1.12),(1.23,2.49),(2.60,3.85),(3.96,5.20))):
                if (i,slot) not in ((1,2),(2,1),(3,3),(4,2),(5,1),(5,3),(6,2),(7,1)):
                    self.flat_box("Flush oak niche panel",(a+.112,a+shelf-.012,inner-.119,inner-.071),
                                  hi,hi-lo,TIMBER_TONE if i%3 else TIMBER_EDGE,
                                  section,collision=False)

    def light_guard(self, edge, bottom, top, section):
        self.piece("Pale guard upstand",edge,0,edge.length,bottom,bottom+.18,.14,FASCIA,section)
        self.piece("Dark top rail",edge,0,edge.length,top-.045,top,.071,FRAME,section,
                   collision=False)
        count=max(1,ceil(edge.length/.27))
        step=edge.length/count
        for i in range(count):
            x=(i+.5)*step
            self.piece("Dark guard picket",edge,x-.013,x+.013,bottom+.18,top-.045,.042,
                       FRAME,section,collision=False)

    def public_terrace(self):
        import court_stair

        entry = (quad(WEST_PORTAL,EAST_PORTAL,ROAD_Y,COURT_END_Y),)
        self.solid_floor("Road arrival stone deck",entry,DECK_Z,.23,STONE,"Portal deck",paving=True)
        self.scene.floor_colliders(entry,DECK_Z-.23,DECK_Z,self.folder("Portal deck"))
        border = court_stair.DECK_EDGE
        perimeter = (*border,(EAST_PORTAL,border[-1][1]),(EAST_PORTAL,border[0][1]))
        # Tile parallel to the last riser. An axis-aligned approximation to
        # this oblique threshold would leave a narrow unsupported strip.
        local = []
        for x,y in perimeter:
            rx,ry = x-court_stair.HEAD[0],y-court_stair.HEAD[1]
            local.append((round(rx*court_stair.DY-ry*court_stair.DX,9),
                          round(rx*court_stair.DX+ry*court_stair.DY,9)))
        def to_plan(x,y):
            return court_stair.at(y,-x)
        faces,strips = terrace_face_cells(local)
        faces = tuple(tuple(to_plan(x,y) for x,y in cell) for cell in faces)
        section = "Court terrace"
        self.solid_floor("Upper court paving",faces,DECK_Z,.22,"#CAC2B1",section,paving=True)
        self.scene.floor_colliders(strips,DECK_Z-.22,DECK_Z,self.folder(section),
                                  to_plan=to_plan,yaw=court_stair.YAW-90)
        for a,b in zip(border,border[1:]):
            if (a,b)==(court_stair.COURT_TIP,court_stair.DECK_TIP):
                continue
            edge = Line(b,a)
            # In the 71.80 s close-up the court-side guard meets the orange
            # tip; a short strip of paving shows before the long inner rail.
            guard=edge.portion(0,1-.28/edge.length) if a==court_stair.DECK_TIP else edge
            self.light_guard(guard,DECK_Z,.85,section)
            self.piece("Court terrace fascia",edge,0,edge.length,DECK_Z-.59,DECK_Z-.22,
                       .12,FASCIA,section)
        court_stair.build(self)

    def bridge_supports(self):
        top=2*FLOOR_HEIGHT-.27
        for y in (-.68,-12.42):
            for x in (-13.9,-6.75,5.38):
                self.scene.cyl("Circular exposed bridge pier",(x,y,(top+B1_Z)/2),
                               (.84,.84,top-B1_Z),"#E1DFD6",
                               "Base Camp/Structure/Nest-facing colonnade")

    def roof_edge(self):
        for a,b in wall_edges(5):
            edge=Line(a,b)
            end_trim=.15 if a[0]==b[0] and abs(a[0])==33 else 0.
            self.piece("Roof parapet curb",edge,end_trim,edge.length-end_trim,0,.15,.15,FASCIA,"Roof edge")
            self.piece("Roof guard rail",edge,0,edge.length,.97,1.00,.045,FRAME,
                       "Roof edge",collision=False)
            for i in range(ceil(edge.length/.18)):
                u=(i+.5)*edge.length/ceil(edge.length/.18)
                self.piece("Roof fence wire",edge,u-.009,u+.009,.15,.97,.021,
                           "#596161","Roof edge",collision=False)
            for i in range(ceil(edge.length/1.04)):
                u=i*edge.length/ceil(edge.length/1.04)
                self.scene.beam("Inclined roof guard upright",(*edge.at(u,.08),self.z+.13),
                                (*edge.at(u+.24,.08),self.z+.99),.035,FRAME,
                                self.folder("Roof edge"),collision=False)
        for a,b,c,d in ((24.4,30.7,-8.4,-2.4),(22.3,24.4,-4.7,-2.4),
                        (-30.6,-24.4,-53.6,-47.1),(-24.4,-22.2,-53.6,-49.6)):
            self.flat_box("Roof-level projection",(a,b,c,d),2.12,2.12,SHELL,"Roof profile")
            self.flat_box("Thin roof enclosure top",(a,b,c,d),2.23,.11,FASCIA,"Roof profile")
        # The oblique aerial shows a grouped bank of condenser cabinets at
        # the roadside corner, and a long row beside the far plant room.
        section="Roof plant"
        folder=self.folder(section)
        for y,centres in ((-54.90,(-30.3,-28.95,-27.60,-26.25,-24.90,-23.55,-22.20)),
                          (-53.53,(-21.8,-20.45)),(-52.12,(-21.8,-20.45)),
                          (-50.71,(-21.35,)),(-49.36,(-21.35,)),
                          (-1.36,(11.5,12.85,14.20,15.55,16.90,18.25,19.60,20.95,
                                  22.3,23.65,25.0,26.35,27.70))):
            for x in centres:
                self.flat_box("Condenser base",(x-.54,x+.54,y-.48,y+.48),.19,.12,
                              "#666F6D",section,collision=False)
                self.flat_box("Condenser cabinet",(x-.58,x+.58,y-.51,y+.51),1.46,1.27,
                              "#C1C5C3",section,collision=False)
                self.flat_box("Condenser coil face",(x-.48,x+.48,y-.52,y-.51),
                              1.24,.90,"#495351",section,collision=False)
                for grille in range(5):
                    self.flat_box("Coil grille slat",(x-.48,x+.48,y-.53,y-.52),
                                  .42+grille*.16,.025,"#727979",section,collision=False)
                self.scene.cyl("Fan rim",(x,y,self.z+1.475),(.86,.86,.030),
                               "#8B928F",folder,collision=False)
                self.scene.cyl("Fan outlet",(x,y,self.z+1.495),(.70,.70,.015),
                               "#555E5B",folder,collision=False)
        for a,b in (((-30.0,-51.8,2.66),(-24.8,-51.8,2.66)),
                    ((-24.8,-51.8,2.66),(-24.8,-50.4,2.66))):
            self.scene.beam("Galvanised extract duct",(*a[:2],self.z+a[2]),
                            (*b[:2],self.z+b[2]),.34,"#ABB1AF",folder,collision=False)
        self.scene.cyl("Plant exhaust stack",(-28.4,-48.75,self.z+2.61),(.48,.48,.76),
                       "#969D9A",folder,collision=False)
        self.scene.cyl("Exhaust cowl",(-28.4,-48.75,self.z+3.02),(.64,.64,.12),
                       "#B1B7B2",folder,collision=False)


def build(scene):
    base_balcony.write_metal_texture(scene.scene.asset_dir)
    base=Building(scene)
    for level in range(6):
        base.floor(level)
        name="Roof deck" if level==5 else f"Structural floor {LABELS[level][3:]}"
        base.solid_floor(name,structural_floor_cells(level),0,.27,SOFFIT,"Slabs")
        if level==0:
            base.foundation()
            base.cafeteria()
            base.stair_bay()
            base.jungle_step()
        elif level==5:
            base.roof_edge()
        else:
            base.envelope()
            if level==1:
                base.street_glazing_structure()
                base.public_terrace()
    base.bridge_supports()
