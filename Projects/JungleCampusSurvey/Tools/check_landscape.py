"""Check the seating recesses and arrival route in the exported meshes and splat map."""
from math import ceil, hypot
from PIL import Image

from check_foundation import Surface
from check_interiors import CollisionIndex
from site_ground import CELL, COLUMNS, CROSS_PATHS, NEST_STEPS, ORIGIN, ROWS, nest_sign_point


def verify_court_ways(geometry,weights):
    pavement,obstacles=Surface(),Surface()
    for name,(mesh,points) in geometry.items():
        if name in ("Cross_Garden_Exterior_Grade","West_Gate_Paved_Approach","East_Gate_Paved_Approach",
                    f"Garden_steps_{len(NEST_STEPS)}_lower_approach"):
            target=pavement
        elif name.startswith(("Crossing_Planter_","Connect_Garden_Transverse_Public_Court_Detail_",
                              "Public_Stone_Stair_","Courtyard_Paved_Landing_")):
            target=obstacles
        else:
            continue
        for ids,_ in mesh.faces:
            for i in range(1,len(ids)-1):
                a,b,c=(points[k] for k in (ids[0],ids[i],ids[i+1]))
                target.add(((a,b,c),))
                if target is obstacles:
                    target.add(((a,c,b),))

    # The two outer paving strips cross the whole 10.7 m gap. The central
    # branch joins the transverse walk at its oblique end around y=2.7.
    for title,path,y0,width in zip(("east","west","centre"),CROSS_PATHS,(0.,0.,2.8),(1.85,2.10,1.55)):
        smallest=float("inf")
        for j in range(ceil((10.7-y0)/.14)+1):
            y=min(10.7,y0+j*.14)
            cuts=sorted(x+(u-x)*(y-v)/(b-v) for (x,v),(u,b) in zip(path.ring,(*path.ring[1:],path.ring[0]))
                        if min(v,b)<=y<max(v,b))
            if len(cuts)!=2 or cuts[1]-cuts[0]<width:
                raise ValueError(f"Missing {title} through-way at y={y}")
            # Leave one half texel at each mapped edge, where the raster can
            # sample the adjacent planting surface. Include every tread and
            # planter in the actual saved meshes as a possible obstruction.
            inset=.12
            clear=cuts[1]-cuts[0]-2*inset
            smallest=min(smallest,clear)
            steps=ceil(clear/.10)
            for k in range(steps+1):
                x=cuts[0]+inset+clear*k/steps
                z=pavement.height(x,y)
                if z is None or weights(x,y)[0]>32 or any(z+.06<h<z+1.85 for h in obstacles.heights(x,y)):
                    raise ValueError(f"Blocked or unpaved {title} garden through-way at {(round(x,2),round(y,2))}")
        print(f"Crossing {title} through-way: {smallest:.2f} m minimum verified within the paved contour")
    # At the eastern NEST gate the lower apron of the six small steps
    # continues the cross-court paving. A sunken support surface here
    # previously left a 16 cm hollow before the first riser.
    gate=NEST_STEPS[-1]
    foot=gate.high-gate.count*gate.rise
    for side in (-.90,0.,.90):
        for j in range(35):
            x,y=gate.point(gate.length+.05*j,side)
            z=pavement.height(x,y)
            if z is None or abs(z-foot)>.035:
                raise ValueError(f"NEST lower gate apron does not meet the crossing at {(x,y)}: {z}")


def verify_arrival(geometry):
    from check_arrival_apron import verify_arrival_apron
    from hitori_scene import MODELS, PROJECT
    from site_ground import rendered_elevation

    verify_arrival_apron(geometry,PROJECT/MODELS)

    for row,texture,count,tint in (("Accessible","Accessible_Bay.png",4,(84,160,198)),
                                   ("Green","Green_Parking_Bay.png",4,(120,167,157))):
        boxes=[]
        for i in range(1,count+1):
            mesh,pts=geometry[f"{row}_painted_bay_{i}"]
            material=next(iter(mesh.materials.values()))
            if material.texture is None or material.texture.name!=texture or mesh.uv_count!=4:
                raise ValueError(f"{row} bay {i}: missing paint or four UV corners")
            with Image.open(material.texture) as img:
                pixels=img.convert("RGB")
                histogram={color:n for n,color in pixels.getcolors(64)}
                if histogram.get(tint,0)<pixels.width*pixels.height*.60:
                    raise ValueError(f"{row} bay {i}: incorrect painted surface")
            for x,y,z in pts:
                if abs(z-rendered_elevation(x,y,CELL)-.023)>.002:
                    raise ValueError(f"{row} bay {i}: lifted or buried at {(x,y)}")
            boxes.append((min(x for x,_,_ in pts),max(x for x,_,_ in pts)))
        if any(abs(a[1]-b[0])>.006 for a,b in zip(boxes,boxes[1:])):
            raise ValueError(f"{row} bay markings are discontinuous")

    main,points=geometry["West_granite_walk_around_both_buildings"]
    if main.uv_count!=len(points) or any(
            m.texture is None or m.texture.name!="West_Granite_Promenade.png" for m in main.materials.values()):
        raise ValueError("Missing curved mosaic pavement or UVs")
    obj=PROJECT/MODELS/"West_granite_walk_around_both_buildings.obj"
    uv=[tuple(map(float,s.split()[1:])) for s in obj.read_text("ascii").splitlines() if s.startswith("vt ")]
    if any(min(p)<0 or max(p)>1 for p in uv) or sum(abs(v-1)<1e-7 for _,v in uv)<100:
        raise ValueError("West pavement would stretch the terminal texel with Hitori's clamp sampler")
    for idx,mat in main.faces:
        a,b,c=(points[k] for k in idx[:3])
        if (b[0]-a[0])*(c[1]-a[1]) <= (b[1]-a[1])*(c[0]-a[0]):
            raise ValueError("Reversed pavement face around the corner")
    for expected in ("Lobby_crossing_amber","Drop_off_exit_crossing_amber",
                     "Parking_junction_crossing_white"):
        if expected not in geometry:
            raise ValueError(f"Missing road markings {expected}")
    print("Arrival: four blue accessible and four green bays, finished grades, three crossings and curved textured west promenade")


def verify_garden_supports(actors, geometry):
    court_group="Site/Connect Garden/Transverse Public Court"
    stone=[a for a in actors if a["Name"].startswith(("Public_Stone_Stair_","Courtyard_Paved_Landing_"))]
    public=CollisionIndex(stone,geometry,(court_group,))
    from site_ground import COURT_FLIGHTS,COURT_LANDINGS
    expected=sum(flight[4] for flight in COURT_FLIGHTS)+len(COURT_LANDINGS)
    if len(stone)!=expected or len([flight for flight in COURT_FLIGHTS if flight[0]<0])!=3:
        raise ValueError(f"Expected {expected} stored treads/landings including three staggered west runs, found {len(stone)}")
    for actor in stone:
        name=actor["Name"]
        mesh,points=geometry[name]
        xs,ys,zs=zip(*(points[k] for k in mesh.faces[0][0]))
        top=max(zs)
        for u in (.01,.5,.99):
            for v in (.01,.5,.99):
                x=min(xs)+u*(max(xs)-min(xs))
                y=min(ys)+v*(max(ys)-min(ys))
                contacts=public.hits(2,(x,y,0.),top-.01,top+.02,court_group)
                if not any(hit.startswith(name+"/") and abs(hi-top)<.001 for _,hi,hit in contacts):
                    raise ValueError(f"No level collision below transverse stone {name} at {(x,y)}")
    group = "Site/Connect Garden/NEST"
    stairs = {a["Name"]:a for a in actors if a["Name"].startswith("Garden_steps_")}
    measurements, largest_error = 0, 0.
    for j, flight in enumerate(NEST_STEPS,1):
        length = flight.length / flight.count
        runs = [("upper_approach",-1.55,0.)]
        runs.extend((f"tread_{i+1}",i*length,(i+1)*length) for i in range(flight.count))
        runs.append(("lower_approach",flight.length,flight.length+1.55))
        for suffix,s0,s1 in runs:
            name = f"Garden_steps_{j}_{suffix}"
            actor = stairs.pop(name)
            components = actor["Components"]
            blocking = [c for c in components if c["Properties"].get("bBlockComponent")]
            if not actor["Properties"]["bActorEnableCollision"] or not blocking or any(
                c["Class"] != "UBoxComponent" or c["Properties"].get("bVisible") for c in blocking
            ):
                raise ValueError(f"{name} requires hidden oriented supports and a nonblocking OBJ")
            index = CollisionIndex([actor],geometry,(group,))
            mesh, points = geometry[name]
            surface = Surface()
            for ids,_ in mesh.faces:
                surface.add((points[ids[0]],points[ids[k]],points[ids[k+1]]) for k in range(1,len(ids)-1))
            for i in range(17):
                s = s0+.002+(s1-s0-.004)*i/16
                for k in range(25):
                    side = flight.sides[0]+.002+(flight.sides[1]-flight.sides[0]-.004)*k/24
                    x,y = flight.point(s,side)
                    visual = surface.height(x,y)
                    hits = index.hits(2,(x,y,0),-10,5,group)
                    support = max((hi for _,hi,_ in hits),default=None)
                    if support is None or visual is None or abs(support-visual)>.0052:
                        raise ValueError(f"{name} at {(x,y)}: OBJ {visual}, support {support}")
                    largest_error = max(largest_error,abs(support-visual))
                    measurements += 1
    if stairs:
        raise ValueError(f"Unexpected garden stair surfaces: {list(stairs)}")
    print(f"NEST stair collision: {measurements:,} stored OBJ/OBB samples, "
          f"maximum error {largest_error*1000:.2f} mm")


def verify_gate_approaches(actors, geometry):
    """Follow the actual stone and collision from the two flights to the three doors."""
    prefixes=("West_Gate_Paved_Approach","East_Gate_Paved_Approach","Public_Stone_Stair_",
              "Courtyard_Paved_Landing_","C_wing_entrance_entry_stone_","A_wing_entrance_entry_stone_",
              "West_garden_threshold_stone_")
    subset=[a for a in actors if a["Name"].startswith(prefixes)]
    envelope=[a for a in actors if a["Name"]=="Nest_Collision_Envelope"
              or a["Properties"]["FolderPath"].endswith("/Garden entrance/Collision")]
    groups=sorted({a["Properties"]["FolderPath"] for a in subset+envelope})
    support=CollisionIndex(subset+envelope,geometry,groups)
    finish=Surface()
    for a in subset:
        mesh,points=geometry[a["Name"]]
        for face,_ in mesh.faces:
            finish.add((points[face[0]],points[face[i]],points[face[i+1]]) for i in range(1,len(face)-1))
    details=Surface()
    for name,(mesh,points) in geometry.items():
        if name.startswith("Connect_Garden_Transverse_Public_Court_Detail_"):
            for face,_ in mesh.faces:
                details.add((points[face[0]],points[face[i]],points[face[i+1]]) for i in range(1,len(face)-1))
    # At the two staggered west boxes the case sits on its own stone
    # landing. The columns of foliage begin inside the planter rim.
    for i,(x,y,level) in enumerate(((-15.52,2.48,-1.04),(-12.95,4.84,-1.88)),3):
        for dx,dy in ((-.27,-.51),(.27,-.51),(-.27,.51),(.27,.51)):
            floor=finish.height(x+dx,y+dy)
            rim=details.height(x+dx,y+dy)
            if floor is None or abs(floor-level)>.002 or rim is None or abs(rim-floor-.45)>.002:
                raise ValueError(f"Unsupported west landing planter {i} at {(x+dx,y+dy)}")
        for j in range(3):
            points=geometry[f"West_step_shrub_{i}_{j}"][1]
            zs=[p[2] for p in points]
            if abs(min(zs)-level-.425)>.002 or max(zs)-min(zs)>1.:
                raise ValueError(f"Incorrect height of the west landing shrub {i}/{j}")
    checks=0
    biggest=0.
    for name,(xa,ya),(xb,yb) in (
            ("sports walk and west flight",(-36.1,3.66),(-9.60,3.66)),
            ("east flight and gate forecourt",(9.70,4.03),(32.92,4.03)),
            ("NEST C",(-19.25,3.66),(-19.25,10.68)),
            ("NEST A",(19.25,4.03),(19.25,10.68)),
            ("Base west",(-18.8,3.66),(-18.8,.02))):
        dx,dy=xb-xa,yb-ya
        length=hypot(dx,dy)
        steps=ceil(length/.093)
        for offset in (-.32,0.,.32):
            last=None
            for j in range(steps+1):
                x,y=xa+dx*j/steps+dy/length*offset,ya+dy*j/steps-dx/length*offset
                z=finish.height(x,y)
                if z is None:
                    raise ValueError(f"Gap in {name} surface at {(x,y)}")
                if last is not None and abs(last-z)>.181:
                    raise ValueError(f"Unexpected {name} riser at {(x,y)}: {last} to {z}")
                last=z
                hits=[hi for folder in groups for _,hi,_ in support.hits(2,(x,y,0.),z-.032,z+.032,folder)]
                # The fitted metal sill at the Base doorway is 12 mm proud
                # of the flush stone. The stone itself must still have its
                # own correctly positioned support under the sill.
                lip=.013 if name=="Base west" and y<.16 else .006
                if not hits or min(abs(contact-z) for contact in hits)>.006 or abs(max(hits)-z)>lip:
                    raise ValueError(f"Missing {name} foot support at {(x,y)}: finish {z:.4f}, contacts {hits}")
                biggest=max(biggest,abs(max(hits)-z))
                checks+=1
    print(f"Gate approaches: {checks:,} continuous paving/threshold collision samples, max difference {1000*biggest:.2f} mm")


def verify_landscape(actors, geometry, mask):
    verify_arrival(geometry)
    verify_garden_supports(actors,geometry)
    verify_gate_approaches(actors,geometry)
    soil = Surface()
    for name,(mesh,points) in geometry.items():
        if name.startswith("Garden_Bed_") and name.endswith("_soil"):
            for ids,_ in mesh.faces:
                soil.add([(points[ids[0]],points[ids[1]],points[ids[2]])])
    if not soil.bins:
        raise ValueError("The registered NEST planting contours are missing")
    for j,flight in enumerate(NEST_STEPS,1):
        for i in range(flight.count):
            mesh,points=geometry[f"Garden_steps_{j}_tread_{i+1}"]
            tread=Surface()
            for ids,_ in mesh.faces:
                tread.add((points[ids[0]],points[ids[k]],points[ids[k+1]]) for k in range(1,len(ids)-1))
            x,y=flight.point((i+.5)*flight.length/flight.count,sum(flight.sides)/2)
            z=tread.height(x,y)
            if z is None or abs(z-flight.high+(i+1)*flight.rise)>.002 or soil.height(x,y) is not None:
                raise ValueError(f"Missing stone tread in the path between beds: {j}/{i+1}")
    with Image.open(mask) as bitmap:
        def weights(x,y):
            row=int((x-ORIGIN[0])*bitmap.height/((COLUMNS-1)*CELL))
            col=int((y-ORIGIN[1])*bitmap.width/((ROWS-1)*CELL))
            return bitmap.getpixel((col,row))

        def samples(points):
            for a,b in zip(points,points[1:]):
                steps=max(1,ceil(hypot(a[0]-b[0],a[1]-b[1])/.32))
                for i in range(steps+1):
                    yield tuple(p+(q-p)*i/steps for p,q in zip(a,b))

        verify_court_ways(geometry,weights)
        paths=(((268,345),(272,355),(270,367),(272,389)),
               ((276,235),(281,252),(279,265),(273,279),(272,291)),
               ((352,304),(360,296),(372,286),(382,282)),
               ((354,204),(358,218),(355,235),(355,256)))
        for i,route in enumerate(paths,1):
            for x,y in samples([nest_sign_point(*point) for point in route]):
                if soil.height(x,y) is not None or weights(x,y)[0]>32:
                    raise ValueError(f"Seating pocket {i} has a blocked or unpaved approach at {(x,y)}")
        for p in ((252,312),(252,196),(330,278),(336,181)):
            if soil.height(*nest_sign_point(*p)) is None:
                raise ValueError(f"Missing raised planting bed around {p}")
        route=((2,-102),(8,-98),(16,-89),(25,-82),(31,-80),(34,-79),(40,-79),(47,-79))
        for x,y in samples(route):
            if weights(x,y)[2]<225:
                raise ValueError(f"Break between the street, entry crossing and parking aisle at {(x,y)}")
    print(f"Landscape: four accessible seating pockets, {len(NEST_STEPS)} short garden stair runs and a continuous gate-to-parking surface")
