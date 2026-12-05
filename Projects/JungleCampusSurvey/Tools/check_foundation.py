"""Regression checks for exterior backfill bleeding through the B1 floor."""

from collections import defaultdict
from math import floor


class Surface:
    def __init__(self):
        self.bins = defaultdict(list)

    def add(self, triangles):
        for a,b,c in triangles:
            det = (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
            if det < 1.e-9:
                continue
            for ix in range(floor(min(a[0],b[0],c[0])),floor(max(a[0],b[0],c[0]))+1):
                for iy in range(floor(min(a[1],b[1],c[1])),floor(max(a[1],b[1],c[1]))+1):
                    self.bins[ix,iy].append((a,b,c,det))

    def heights(self,x,y):
        for a,b,c,det in self.bins[floor(x),floor(y)]:
            u=((x-a[0])*(c[1]-a[1])-(y-a[1])*(c[0]-a[0]))/det
            v=((b[0]-a[0])*(y-a[1])-(b[1]-a[1])*(x-a[0]))/det
            if min(u,v,1-u-v)>=-1.e-6:
                yield a[2]+u*(b[2]-a[2])+v*(c[2]-a[2])

    def height(self,x,y):
        return max(self.heights(x,y),default=None)


def verify_crossing(geometry,elevation):
    from site_ground import COURT_FLIGHTS,COURT_LANDINGS,EAST_COURT_EDGE,interpolate
    finish = Surface()
    stairs = Surface()
    for name,(mesh,points) in geometry.items():
        if name=="Cross_Garden_Exterior_Grade":
            if mesh.uv_count!=len(points) or any(m.texture is None or m.texture.name!="Garden_Surface.png"
                                                   for m in mesh.materials.values()):
                raise ValueError("Crossing finish lost its registered landscape material")
            for x,y,_ in points:
                if y<-.0001 and not -17.0001<=x<=interpolate(y,EAST_COURT_EDGE)+.0001:
                    raise ValueError(f"Exterior finish intrudes into a basement wing at {(x,y)}")
            target=finish
        elif name.startswith(("Public_Stone_Stair_","Courtyard_Paved_Landing_")):
            if mesh.uv_count!=len(points) or any(m.texture is None or m.texture.name!="Garden_Entry_Granite.png" for m in mesh.materials.values()):
                raise ValueError(f"Survey crossing top lost its stone finish: {name}")
            target=stairs
        elif name in ("West_Gate_Paved_Approach","East_Gate_Paved_Approach"):
            if mesh.uv_count!=len(points) or any(m.texture is None or m.texture.name!="Garden_Entry_Brickwork.png" for m in mesh.materials.values()):
                raise ValueError(f"Missing gate promenade paving: {name}")
            target=finish
        else:
            continue
        for ids,key in mesh.faces:
            target.add((points[ids[0]],points[ids[i]],points[ids[i+1]]) for i in range(1,len(ids)-1))

    def check(x,y,expected,eps,layer=finish):
        z=layer.height(x,y)
        if z is None or abs(z-expected)>eps:
            raise ValueError(f"Crossing surface discontinuity at {(x,y)}: {z}, expected {expected} ±{eps}")
        if any(elevation(x,y,n)>z+.035 for n in (1,2)):
            raise ValueError(f"Terrain penetrates public crossing at {(x,y)}")
        return z

    for a,b,z0,z1,count,y0,y1 in COURT_FLIGHTS:
        for i in range(count):
            x=a+(i+.50)*(b-a)/count
            tread=z0+(z1-z0)*(i+int(z1>z0))/count
            for y in (y0+.04,(y0+y1)/2,y1-.04):
                check(x,y,tread,.008,stairs)
            for y in (y0-.035,y1+.035):
                check(x,y,tread,.12)
    for a,b,y0,y1,z in COURT_LANDINGS:
        x=(a+b)/2
        check(x,(y0+y1)/2,z,.008,stairs)
        check(x,y0-.035,z,.02)
        check(x,y1+.035,z,.02)
    for side in (-1,1):
        for delta in (-1.285,0,1.285):
            for y in (8.48,8.505):
                check(side*19.25+delta,y,-.48,.015)
    # Test the full B1 courtyard, including both exterior corners marked
    # in the site photo, and reject a longitudinal trench beside either wall.
    for y in (-42,-38,-34,-30,-26,-22,-18,-14,-10,-8,-5,-3,-1,-.04):
        for x,d in ((-16.94,1),(interpolate(y,EAST_COURT_EDGE)-.06,-1)):
            inner=finish.height(x+d*.36,y)
            if inner is None:
                raise ValueError(f"Missing courtyard margin at {(x,y)}")
            check(x,y,inner,.25)
    check(10.46,-.04,-1.15,.09)
    check(-16.94,-.04,-.78,.1)
    check(12.02,.12,-.36,.013)
    check(0,0,-3.28,.02)
    for x in (-32.9,-29,-24,-19,15,20,25,32.9):
        z=finish.height(x,.04)
        if z is None or z<-.55:
            raise ValueError(f"Missing rear foundation backfill at x={x}")
    for side in (-1,1):
        for i in range(46):
            x=side*(14.03+.09*i)
            for j in range(20):
                y=10.72+.19*j
                surface=finish.height(x,y)
                if surface is None or any(elevation(x,y,n)>surface+.035 for n in (1,2)):
                    raise ValueError(f"NEST bank intersects the crossing near {(x,y)}")
            join=finish.height(x,14.4999)
            if join is None or any(abs(join-elevation(x,14.50,n))>.005 for n in (1,2)):
                raise ValueError(f"NEST bank has an open terrain seam at {(x,14.50)}")
    print("Crossing: three west and two east flights, five landings, two paved gate approaches, both B1 flanks")


def verify_foundation(geometry, values, width, origin, spacing, height_step, static_vertices):
    ox, oy, oz = origin
    coarse = {(round((x - ox) / (2*spacing)), round((y - oy) / (2*spacing))): z
              for x, y, z in static_vertices}

    def elevation(x, y, stride):
        step = stride * spacing
        u, v = (x - ox) / step, (y - oy) / step
        i, j = floor(u), floor(v)
        u, v = u - i, v - j

        def at(a, b):
            if stride == 1:
                return oz + (values[(i+a)*width+j+b] - 32768)*height_step
            return coarse[i+a, j+b]

        low, high = at(0, 0), at(1, 1)
        # Match the lower-left/upper-right diagonal in both built meshes.
        if u >= v:
            return low*(1-u) + at(1, 0)*(u-v) + high*v
        return low*(1-v) + at(0, 1)*(v-u) + high*u

    _, slab = geometry["Structural_floor_B1"]
    underside = min(p[2] for p in slab)
    # Exterior grade meets the outside face of the wall. The concrete
    # floor now stops behind that face, inside the cladding thickness.
    from site_ground import BASE_FRONT_EDGE, BASE_SIDE_EDGE
    x0, x1 = -BASE_SIDE_EDGE, BASE_SIDE_EDGE
    street, rear = BASE_FRONT_EDGE, max(p[1] for p in slab)
    closure_mesh, closure = geometry["Foundation_Exterior_Grade_Closure"]
    if closure_mesh.uv_count != len(closure) or any(m.texture is None or m.texture.name != "Garden_Surface.png"
                                                   for m in closure_mesh.materials.values()):
        raise ValueError("Foundation closure must use the same baked terrain coordinates and material")
    covers = []
    for face, _ in closure_mesh.faces:
        xs, ys, zs = zip(*(closure[i] for i in face))
        u, v, a, b = min(xs), max(xs), min(ys), max(ys)
        if max(zs) - min(zs) > .001 or not (b <= street + .001 or v <= x0 + .001 or u >= x1 - .001):
            raise ValueError("Foundation closure crosses into enclosed space")
        covers.append((u, v, a, b, max(zs)))

    def visible_surface(x, y, stride):
        matching = [z for u, v, a, b, z in covers if u-.001 <= x <= v+.001 and a-.001 <= y <= b+.001]
        return max(elevation(x, y, stride), *matching) if matching else elevation(x, y, stride)

    # Sample immediately past the foundation and a few metres inside. The
    # public lower court has its own grade and is deliberately outside these zones.
    front = [(x, street + d) for x in range(-32, 33)
             for d in (.32, .75, 1.20, 1.90, 2.20, 3.0, 4.0)]
    sides = [(x, y) for x in (x0+.31, x0+.55, x1-.55, x1-.31)
             for y in range(-54, 0)]
    backs = [(x, rear-d) for x in (-32.69, -24, -18, 12, 21, 32.69) for d in (.31, .70, 1.0)]
    exposed = [(x, street-d) for x in range(-32, 33) for d in (0, .02, .60, 1.0, 1.5, 2.0)]
    exposed += [(x, y) for x in (x0-2.90, x0-.03, x1+.03, x1+2.90) for y in range(-54, 1)]
    for stride in (1, 2):
        peak = max(visible_surface(x, y, stride) for x, y in front + sides + backs)
        if peak > underside - .025:
            raise ValueError(f"{stride*spacing:.1f} m ground crosses the B1 foundation: {peak:.4f} m")
        outside = [visible_surface(x, y, stride) for x, y in exposed]
        if min(outside) < -.259 or max(outside) > -.241:
            raise ValueError(f"{stride*spacing:.1f} m street/apron seam is not flush: {min(outside):.4f} to {max(outside):.4f} m")
        print(f"B1 foundation {stride*spacing:.1f} m: interior max {peak:.4f} m, "
              f"apron {min(outside):.4f} to {max(outside):.4f} m")
    verify_crossing(geometry,elevation)
    from check_lower_garden import verify_lower_garden
    verify_lower_garden(geometry,elevation)
