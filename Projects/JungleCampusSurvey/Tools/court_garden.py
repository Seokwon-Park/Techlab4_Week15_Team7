"""B1 Connect Garden. The four planting outlines are traced from the on-site map.

The map is visible at 130.00 s in the walkthrough. Positions are registered to
the B1 courtyard, with the long west wall and both ends of the court as datums.
Miniature 51.10, 75.93 and 80.07 s supply the separate seats, levels and stairs.
"""
from math import ceil,cos,degrees,hypot,pi,sin
from random import Random


def plan(u,v):
    # Projective rectification of the 950 px wide 130.00 s source image.
    w=1+.000068734555*u-.000201148122*v
    x=(.131478427*u+.010834563*v-51.3366014)/w
    y=(.013272574*u-.124762200*v+5.2240853)/w
    return max(-16.78,x), max(-42.90,min(-.15,y))


def outline(points):
    return tuple(plan(u,v) for u,v in points)


SIGN_BEDS=(
    ((246,264),(254,73),(258,69),(307,74),(303,140),(316,154),(307,158),(303,164),
     (308,177),(300,180),(293,187),(290,196),(291,206),(295,213),(303,219),(313,221),
     (323,218),(331,211),(334,201),(336,160),(313,137),(314,124),(357,164),(353,227),(283,244),(279,267)),
    ((370,240),(376,165),(387,163),(396,171),(390,184),(386,230),(410,232),(423,221),
     (407,199),(407,193),(414,183),(446,225),(438,265),(399,281)),
    ((298,267),(300,258),(350,248),(358,254),(370,273),(363,280),(348,262),
     (319,267),(316,276),(318,282),(350,325),(339,329),(300,281)),
    ((238,391),(244,281),(287,286),(326,342),(280,373),(278,396)),
)
BEDS=tuple(outline(points) for points in SIGN_BEDS)
PLAZA=outline(((239,390),(246,263),(254,72),(308,75),(338,84),(386,91),
               (434,96),(476,104),(466,199),(449,254),(445,299),(416,405),(306,403)))
STAIR=outline(((354,251),(369,243),(382,260),(367,268)))
UPPER=-3.82
LOWER=-4.48
UPPER_PATH=outline(((280,245),(353,226),(356,164),(370,163),(369,241),(369,243),
                    (354,251),(350,247),(300,257),(285,275),(276,273)))
U_PATIO=outline(((354,251),(367,268),(382,260),(389,271),(382,281),(361,296),
                 (351,321),(340,329),(300,281),(298,267),(301,257),(350,248)))
RING_PATIO=outline(((288,214),(283,197),(292,179),(303,174),(300,163),(313,146),
                    (336,160),(336,201),(329,216),(315,226),(296,222)))
EAST_PATIO=outline(((385,232),(389,182),(397,172),(410,183),(407,198),
                    (424,221),(416,232),(409,235)))
SOUTH_PATIO=tuple((min(-1.68,x),y) for x,y in outline(
    ((278,398),(280,373),(327,342),(351,346),(377,371),(378,397))))
SOUTH_LEVEL=-5.10
RING_CENTRE=plan(311,200)
LOUNGE_CENTRE=plan(399,215)
LONG_INSET=outline(((320,279),(330,271),(350,294),(355,305),(349,313),(343,313)))

# Long face of the low glass foyer; the building team registers both doors to it.
BAY_A,BAY_B=(7.087,-35.598),(-.988,-40.122)
CAFE_A,CAFE_B=(12.48,-21.46),(12.90,-19.04)
CAFE_OUT=(-.985,.171)
CAFE_APRON=(CAFE_A,CAFE_B,*(tuple(p[k]+CAFE_OUT[k]*1.04 for k in (0,1)) for p in (CAFE_B,CAFE_A)))
DOOR_YARD=((7.087,-35.598),(-.988,-40.122),(-1.310,-42.004),(-1.310,-43.10),
           (5.0,-43.10),(6.592,-41.65),(6.592,-38.486))


def distance_segment(x,y,a,b):
    dx,dy=b[0]-a[0],b[1]-a[1]
    t=max(0.,min(1.,((x-a[0])*dx+(y-a[1])*dy)/(dx*dx+dy*dy)))
    return hypot(x-a[0]-t*dx,y-a[1]-t*dy),t


def distance_outline(x,y,ring):
    edges=tuple(zip(ring,(*ring[1:],ring[0])))
    hits=sum((a[1]>y)!=(b[1]>y) and x<a[0]+(b[0]-a[0])*(y-a[1])/(b[1]-a[1]) for a,b in edges)
    return 0 if hits%2 else min(distance_segment(x,y,a,b)[0] for a,b in edges)


def grade(x,y,level):
    if y> -10.0 or y< -43.12:
        return level
    def trim(target,d,flat,falloff):
        nonlocal level
        t=max(0.,min(1.,(d-flat)/falloff))
        level=min(level,target+(level-target)*t*t*(3-2*t))
    if y< -32 and -4<x<12:
        # Ground beneath the foyer floor stays 4 cm low; a paved outer apron
        # reaches the door sill separately. The rest of the court stays open.
        trim(-5.21,distance_outline(x,y,DOOR_YARD),1.10,2.0)
    if -27.8<y< -16.8 and x>6.5:
        # The filmed dining-room path descends alongside the glazed wall
        # from the orange stair toward the sill; its crossfall returns to soil.
        a,b=(10.80,-26.20),(12.69,-20.25)
        d,t=distance_segment(x,y,a,b)
        trim(-4.81-.39*t,d,1.52,2.5)
        # On the door's south edge the longitudinal approach slopes upward.
        # Keep the complete rectangular sill, including the 1 m grid diagonal
        # beneath its two outside corners, clear of the approach surface.
        trim(-5.205,distance_outline(x,y,CAFE_APRON),.95,1.55)
    if -35<y< -18 and -10<x<4.5:
        # Retain the flat table terrace at the foot of the small garden stair.
        trim(LOWER-.055,distance_outline(x,y,U_PATIO),.42,1.35)
    if -43.12<y< -32 and -13<x<0:
        trim(SOUTH_LEVEL-.055,distance_outline(x,y,SOUTH_PATIO),.45,1.1)
    for (u,v),radius in ((RING_CENTRE,2.55),(LOUNGE_CENTRE,1.65)):
        trim(UPPER-.055,hypot(x-u,y-v),radius,1.0)
    return level


STONE="#B29C7D"
COPING="#C7B89E"
LOAM="#77634B"
PAVERS="#C2BBAA"
METAL="#58705A"


def write_textures(folder):
    import numpy as np
    from PIL import Image
    # One repeat is 2.40 m in plan, or 2.40 x 1.20 m on an upright face.
    yy,xx=np.indices((256,256))
    rng=np.random.default_rng(1437)
    grain=rng.normal(0,1.75,xx.shape)
    def save(name,base,value):
        pixels=np.clip(np.asarray(base)+value[:,:,None],0,255).round().astype("uint8")
        Image.fromarray(pixels).save(folder/name)
    square=rng.uniform(-3.5,3.5,(4,4))[yy//64,xx//64]
    seam=np.minimum(xx%64,yy%64)
    save("B1_Square_Paving.png",(197,191,176),square+grain-np.where(seam==0,26,np.where(seam==1,8,0)))
    course=yy//32
    shifted=(xx+(course%2)*32)%256
    stone=rng.uniform(-7,7,(8,4))[course,shifted//64]
    edge=np.minimum(yy%32,shifted%64)
    veil=2.*np.sin(2*pi*(xx+3*yy)/256)+1.8*np.cos(2*pi*(yy-2*xx)/256)
    save("B1_Coursed_Stone.png",(185,163,136),stone+veil+grain*1.4-np.where(edge<2,25,0))


def top_mesh(scene,g,label,ring,level,color,group,texture=None):
    # Subdivide the source polygon in plan before sampling its height. A
    # single triangle stretched down the long planting bank would float.
    points=[];faces=[];indices={}
    def vertex(x,y):
        xy=round(x,6),round(y,6)
        if xy not in indices:
            indices[xy]=len(points)
            points.append((x,y,level(x,y)))
        return indices[xy]
    pieces=8
    for ia,ib,ic in g.cap_faces(ring):
        a,b,c=ring[ia],ring[ib],ring[ic]
        lattice={}
        for u in range(pieces+1):
            for v in range(pieces-u+1):
                lattice[u,v]=vertex(*(a[k]+(u*(b[k]-a[k])+v*(c[k]-a[k]))/pieces for k in (0,1)))
        for u in range(pieces):
            for v in range(pieces-u):
                faces.append((lattice[u,v],lattice[u+1,v],lattice[u,v+1]))
                if u+v+1<pieces:
                    faces.append((lattice[u+1,v],lattice[u+1,v+1],lattice[u,v+1]))
    uv=[(x/2.4,y/2.4) for x,y,_ in points] if texture else None
    scene.mesh(label,points,faces,color,group,collision=False,texture=texture,uvs=uv)


def stone_face(scene,label,foot,top,group):
    points=[];faces=[];uv=[];distance=0.
    for i in range(len(top)):
        j=(i+1)%len(top);length=hypot(top[i][0]-top[j][0],top[i][1]-top[j][1])
        start=len(points)
        points.extend((foot[i],foot[j],top[j],top[i]))
        uv.extend(((distance/2.4,foot[i][2]/1.2),((distance+length)/2.4,foot[j][2]/1.2),
                   ((distance+length)/2.4,top[j][2]/1.2),(distance/2.4,top[i][2]/1.2)))
        faces.append((start,start+1,start+2,start+3));distance+=length
    scene.mesh(label,points,faces,"#FFFFFF",group,collision=False,texture="B1_Coursed_Stone.png",uvs=uv)


def platform(scene,g,label,ring,top,group,paint=PAVERS):
    ring=g.right_winding(tuple(ring))
    def value(x,y):
        return top(x,y) if callable(top) else top
    front=[(x,y,value(x,y)) for x,y in ring]
    foot=[(x,y,min(g.finished_elevation(x,y)-.15,z-.14)) for x,y,z in front]
    stone_face(scene,label+" stone face",foot,front,group)
    textured=paint==PAVERS
    if callable(top):
        top_mesh(scene,g,label,ring,top,"#FFFFFF" if textured else paint,group,"B1_Square_Paving.png" if textured else None)
    else:
        uv=[(x/2.4,y/2.4) for x,y,_ in front] if textured else None
        scene.mesh(label,front,g.cap_faces(ring),"#FFFFFF" if textured else paint,group,collision=False,
                   texture="B1_Square_Paving.png" if textured else None,uvs=uv)


def wall(scene,g,label,ring,ground,rise,group):
    ring=g.right_winding(ring)
    top_mesh(scene,g,label+" planted soil",ring,lambda x,y:ground(x,y)+rise-.058,LOAM,group)
    top=[]
    for a,b in zip(ring,(*ring[1:],ring[0])):
        n=max(1,ceil(hypot(b[0]-a[0],b[1]-a[1])/1.05))
        for k in range(n):
            x,y=(a[j]+(b[j]-a[j])*k/n for j in (0,1))
            top.append((x,y,ground(x,y)+rise))
    lower=[(x,y,min(z-.38,g.finished_elevation(x,y)-.12)) for x,y,z in top]
    stone_face(scene,label+" masonry",lower,top,group)
    for i,(a,b) in enumerate(zip(top,(*top[1:],top[0]))):
        length=hypot(b[0]-a[0],b[1]-a[1])
        count=max(1,ceil(length/1.07))
        for j in range(count):
            t0=(j+.008)/count;t1=(j+.992)/count
            ends=[tuple(a[k]+t*(b[k]-a[k]) for k in range(3)) for t in (t0,t1)]
            scene.beam(f"{label} cap {i} {j}",*ends,.15,COPING,group,collision=False)


def round_table(scene,name,x,y,z,group):
    scene.cyl(name+" foot",(x,y,z+.025),(.46,.46,.05),METAL,group,collision=False)
    scene.cyl(name+" stem",(x,y,z+.35),(.085,.085,.68),METAL,group,collision=False)
    scene.cyl(name+" round top",(x,y,z+.71),(.77,.77,.055),"#C7C8B9",group,collision=False)


def chair(scene,name,x,y,z,angle,group):
    u,v=cos(angle),sin(angle)
    def point(side,forward,h):
        return (x+forward*u-side*v,y+forward*v+side*u,z+h)
    scene.box(name+" seat",point(0,0,.411),(.49,.52,.055),METAL,group,degrees(angle),collision=False)
    vertices=[point(s,f,h) for f,h in ((-.22,.405),(-.36,.79)) for s in (-.26,.26)]
    scene.mesh(name+" inclined back",vertices,((0,1,3,2),(2,3,1,0)),METAL,group,collision=False)
    for i,side in enumerate((-.215,.215)):
        for j,fore in enumerate((-.17,.17)):
            scene.beam(f"{name} folded leg {i} {j}",point(side,fore*1.52,.005),
                       point(side,fore,.41),.031,METAL,group,collision=False)


def garden_lamp(scene,index,x,y,z,angle,group):
    from hitori_scene import actor,engine_point,scene_component
    # In the 93.5 s frame the post ends at one corner of an open fork.
    # Its opposite arm reaches up and over to the underside of the flat disc.
    name=f"B1 path light {index}"
    metal="#42483E"
    def p(along,height):
        return (x+along*cos(angle),y+along*sin(angle),z+height)
    scene.cyl(name+" mounting foot",p(0,.035),(.24,.24,.07),metal,group,collision=False)
    scene.beam(name+" mast",p(0,.065),p(0,2.83),.069,metal,group,collision=False)
    scene.beam(name+" upright",p(0,2.80),p(-.105,3.36),.045,metal,group,collision=False)
    scene.beam(name+" fork",p(0,2.80),p(.31,3.36),.043,metal,group,collision=False)
    scene.cyl(name+" diffuser",p(.095,3.361),(.56,.56,.046),"#FCF4DB",group,collision=False)
    scene.cyl(name+" flat shade",p(.095,3.396),(.62,.62,.043),metal,group,collision=False)
    light=scene_component("UPointLightComponent","UPointLightComponent",engine_point(p(.095,3.30)),
                          Intensity=2.2,LightColor=0xffdaf0ff,AttenuationRadius=6.2,
                          SourceRadius=.24,LightFalloffExponent=1.7,bCastShadows=False)
    scene.actors.append(actor("APointLightActor",f"B1_garden_path_light_{index}","Lighting/Garden",[light]))


def retained_crown(scene,name,x,y,z,height,seed,evergreen,group):
    # 93.5, 108 and 124.75 s: upright clipped conifers hold their foliage,
    # while a few deciduous trees retain sparse bronze leaves near branch tips.
    rng=Random(seed)
    patches=[([],[]) for _ in range(3)]
    def cluster(cx,cy,cz,radius,depth,lift,yaw):
        vertices,faces=rng.choice(patches)
        first=len(vertices)
        count=8
        edge=[rng.uniform(.74,1.12) for _ in range(count)]
        for row,(scale,vertical) in enumerate(((.52,-.56),(1.,-.16),(.69,.42))):
            for j in range(count):
                a=yaw+(j+.22*row)*2*pi/count;k=edge[j]*scale
                vertices.append((cx+k*radius*cos(a),cy+k*depth*sin(a),cz+lift*(vertical+rng.uniform(-.1,.1))))
        vertices.append((cx+.04*radius,cy-.10*depth,cz+lift*.74))
        faces.append(tuple(first+j for j in reversed(range(count))))
        for row in range(2):
            n=first+row*count
            faces.extend((n+j,n+(j+1)%count,n+count+(j+1)%count,n+count+j) for j in range(count))
        faces.extend((first+2*count+j,first+2*count+(j+1)%count,first+3*count) for j in range(count))
    if evergreen:
        # Offset the branches rather than wrapping one conical surface around
        # the trunk. The little dark gaps are visible against the lit windows.
        for tier in range(8):
            h=(.17+.103*tier)*height
            radius=height*(.038+.126*(1-tier/8))
            for j in range(6):
                a=(j+tier*.38)*pi/3+rng.uniform(-.12,.12)
                reach=radius*(.42+.18*rng.random())
                cluster(x+reach*cos(a),y+reach*sin(a),z+h,radius*.81,radius*.72,
                        height*(.16-.005*tier),a)
        colors=("#37523E","#465C40","#516747")
    else:
        for j in range(22):
            a=j*2.39+rng.uniform(-.26,.26)
            f=rng.uniform(.53,.95);r=height*(.15+.12*(1-f))*(.50+.55*rng.random())
            cluster(x+r*cos(a),y+r*sin(a),z+height*f,height*.066,height*.067,height*.068,a)
        colors=("#786A49","#887455","#697152")
    for i,((vertices,faces),color) in enumerate(zip(patches,colors)):
        if faces:scene.mesh(f"{name} retained foliage {i}",vertices,faces,color,group,collision=False)


TREE_STATIONS = ((264,110,4.2),(267,170,4.1),(270,211,3.05),(267,243,3.7),
                 (266,298,6.0),(272,318,3.55),(275,339,5.45),(257,357,3.0),
                 (254,376,3.15),(425,238,5.65),(417,252,2.65))
EVERGREEN_STATIONS = (1,3,8,10)


def tree_station(g,i):
    u,v,h=TREE_STATIONS[i]
    x,y=plan(u,v)
    surface=g.finished_elevation(x,y)
    base=max(UPPER,surface+.02)+(.44 if i>=9 else .36) if i<4 or i>=9 else surface+.46
    return x,y,base,h


def deciduous_tree(scene,g,i,group):
    x,y,base,h=tree_station(g,i)
    g.plant(scene,f"B1 garden tree {i+1}",x,y,h,i+21,group,base-.058-g.finished_elevation(x,y))


def low_shrubs(scene,g,group):
    rng=Random(892)
    for i,ring in enumerate(BEDS):
        area=g.Region.of(ring)
        x0,y0,x1,y1=area.bounds
        for j in range(round((x1-x0)*(y1-y0)*.65)):
            x,y=rng.uniform(x0,x1),rng.uniform(y0,y1)
            if not all(area.covers(x+dx,y+dy) for dx,dy in ((0,0),(.50,0),(-.50,0),(0,.50),(0,-.50))):
                continue
            if i<2:
                z=max(UPPER,g.finished_elevation(x,y)+.02)+(.36,.44)[i]-.085
            elif i==2:
                z=LOWER+.58-.085
            else:
                z=g.finished_elevation(x,y)+.46-.085
            verts,faces=[],[]
            g.low_plant_clump(verts,faces,x,y,z,rng)
            scene.mesh(f"B1 garden {i+5} low shrubs {j}",verts,faces,
                       ("#757B50","#80805A","#7E7853")[j%3],group,collision=False)


def build(scene,g):
    group="Site/Connect Garden/BASE"
    upper=lambda x,y:max(UPPER,g.finished_elevation(x,y)+.02)
    platforms=(("B1 shared table court",U_PATIO,LOWER),("B1 upper garden lane",UPPER_PATH,upper),
               ("B1 circular seating terrace",RING_PATIO,upper),("B1 lounge recess",EAST_PATIO,upper),
               ("B1 south dining terrace",SOUTH_PATIO,SOUTH_LEVEL))
    for label,ring,z in platforms:
        platform(scene,g,label,ring,z,group)
    for index,ring in enumerate(BEDS):
        if index in (0,1):
            ground=upper
        elif index==2:
            ground=lambda x,y:LOWER
        else:
            ground=g.finished_elevation
        wall(scene,g,f"B1 garden {index+5}",ring,ground,(.36,.44,.58,.46)[index],group)
    # The long clipped inset is visibly independent of the U in both model
    # views. Keep its rim low enough to read the uninterrupted paved terrace.
    platform(scene,g,"B1 long inset",LONG_INSET,LOWER+.085,group,"#ADA58F")
    a,b,c,d=STAIR
    for j in range(5):
        def point(k0,k1,t):return tuple(k0[i]+(k1[i]-k0[i])*t for i in (0,1))
        ring=tuple(point(p,q,t) for p,q,t in ((a,d,j/5),(b,c,j/5),(b,c,(j+1)/5),(a,d,(j+1)/5)))
        platform(scene,g,f"B1 short garden stair {j+1}",ring,UPPER+(LOWER-UPPER)*j/5,group,COPING)
    # Outer seating arcs, a central round plinth and the smaller offset crescent
    # are distinguishable at 51.10 and 75.93 seconds, on the same stone terrace.
    cx,cy=RING_CENTRE
    for j,(radius,start,end) in enumerate(((2.13,.26,1.70),(2.13,1.86,3.28),(2.13,3.52,4.75),(2.13,4.95,6.31),
                                          (1.24,-1.10,2.80),(.68,1.60,5.89))):
        x,y,z=cx,cy,UPPER
        if j==5:
            x,y=plan(311,166)
            z=upper(x,y)
        count=ceil((end-start)*radius/.25)
        angles=[start+(end-start)*i/count for i in range(count+1)]
        ring=[(x+(radius+.22)*cos(t),y+(radius+.22)*sin(t)) for t in angles]
        ring.extend((x+(radius-.22)*cos(t),y+(radius-.22)*sin(t)) for t in reversed(angles))
        platform(scene,g,f"B1 ring bench {j+1}",ring,z+.42,group,COPING)
    scene.cyl("B1 central circular seat",(cx,cy,UPPER+.195),(1.26,1.26,.39),"#B7AB94",group,collision=False)
    # Real surfaces in the 110–134 s walkthrough have furniture bearing on
    # the paving, separated from the retained planting and the food-service doors.
    for i,(u,v,z) in enumerate(((399,215,UPPER),(308,380,SOUTH_LEVEL),(334,378,SOUTH_LEVEL))):
        x,y=plan(u,v);round_table(scene,f"B1 outdoor table {i+1}",x,y,z,group)
        for k,ang in enumerate((.3,2.45,4.3)):
            chair(scene,f"B1 outdoor chair {i+1} {k+1}",x+.89*cos(ang),y+.89*sin(ang),z,ang+pi,group)
    x,y=plan(339,292)
    scene.box("B1 shared table top",(x,y,LOWER+.79),(2.10,.85,.055),"#B9B9AD",group,-44,collision=False)
    ang=-44*pi/180
    for i,f in enumerate((-.85,.85)):
        for j,s in enumerate((-.31,.31)):
            xx,yy=x+f*cos(ang)-s*sin(ang),y+f*sin(ang)+s*cos(ang)
            foot=LOWER+(.085 if g.Region.of(LONG_INSET).covers(xx,yy) else 0)
            underside=LOWER+.79-.0275
            scene.box(f"B1 shared table leg {i} {j}",(xx,yy,(foot+underside)*.5),
                      (.042,.042,underside-foot),"#888E82",group,-44,collision=False)
    # Two entrance aprons touch the surveyed B1 door sills. Ground under the
    # glass bay is held below the indoor floor and tapers back into the path.
    for label,a,b,outside in (("B1 glazed foyer threshold",BAY_A,BAY_B,(-.489,.872)),
                              ("B1 cafeteria threshold",CAFE_A,CAFE_B,CAFE_OUT)):
        ring=(a,b,(b[0]+outside[0]*1.04,b[1]+outside[1]*1.04),(a[0]+outside[0]*1.04,a[1]+outside[1]*1.04))
        def apron(x,y,start=a,normal=outside):
            dist=(x-start[0])*normal[0]+(y-start[1])*normal[1]
            return -5.15-.039*max(0,min(1,dist/1.04))
        platform(scene,g,label,ring,apron,group)
    for i in range(len(TREE_STATIONS)):
        xx,yy,base,h=tree_station(g,i)
        if i in EVERGREEN_STATIONS:
            g.court_tree(scene,f"B1 garden tree {i+1}",xx,yy,h,i+21,group,
                         base-.058-g.finished_elevation(xx,yy),True)
            retained_crown(scene,f"B1 garden tree {i+1}",xx,yy,base-.058,h,i+21,True,group)
        else:
            deciduous_tree(scene,g,i,group)
        if i in (4,6,9):
            for k in range(3):
                a=k*2*pi/3+.22
                scene.beam(f"B1 tree timber support {i} {k}",(xx+.77*cos(a),yy+.77*sin(a),base-.07),
                           (xx+.07*cos(a),yy+.07*sin(a),base+1.48),.058,"#84745E",group,collision=False)
    for i,(u,v,h) in enumerate(((250,301,2.95),(252,327,3.35),(252,352,2.95))):
        xx,yy=plan(u,v)
        base=g.finished_elevation(xx,yy)+.46-.058
        scene.cyl(f"B1 west evergreen {i} stem",(xx,yy,base+.30),(.09,.09,.63),"#675B45",group,collision=False)
        retained_crown(scene,f"B1 west evergreen {i}",xx,yy,base,h,52+i,True,group)
    # One visible evergreen grows in a flush square cut-out beside the orange
    # stair, just beyond the timber-braced tree in the 108.17 s frame.
    xx,yy=7.24,-28.34
    square=tuple((xx+dx,yy+dy) for dx,dy in ((-.62,-.62),(.62,-.62),(.62,.62),(-.62,.62)))
    top_mesh(scene,g,"B1 stair-side planting opening",square,lambda x,y:g.finished_elevation(x,y)+.018,LOAM,group)
    base=g.finished_elevation(xx,yy)+.018
    g.court_tree(scene,"B1 stair-side cypress",xx,yy,2.83,64,group,.018,True)
    retained_crown(scene,"B1 stair-side cypress",xx,yy,base,2.83,64,True,group)
    for i,(u,v,level,yaw) in enumerate(((414,276,None,.96),(345,232,UPPER,-.7),(326,348,SOUTH_LEVEL,2.1)),1):
        x,y=plan(u,v)
        garden_lamp(scene,i,x,y,g.finished_elevation(x,y) if level is None else level,yaw,group)
    low_shrubs(scene,g,group)
