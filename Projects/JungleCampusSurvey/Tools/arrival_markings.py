"""Paint and street furniture registered to the daytime aerial of the front entrance."""
from math import ceil, cos, hypot, pi, sin
from random import Random

from PIL import Image, ImageDraw


# Ground-plane fit to the outer BASE corners and road-side column line.
# The blue spaces start beside the planted verge and stop at the apron nose.
BLUE_ROW = ((-19.85,-57.94),(-6.15,-58.21),(-6.15,-63.28),(-19.85,-63.01))
GREEN_ROW = ((44.10,-72.30),(56.70,-72.30),(56.70,-77.05),(44.10,-77.05))
BLUE = "#54A0C6"
GREEN = "#78A79D"
WHITE = "#F3F4EF"


WEST_WALK_WIDTH = 5.85
WEST_ROUTE = ((-37.8,60.2),(-38.25,43.),(-39.25,25.),(-39.8,10.),(-40.35,-8.),
              (-41.0,-28.),(-41.25,-45.),(-41.1,-50.),(-40.5,-53.3),
              (-39.1,-55.45),(-36.8,-57.65),(-33.6,-59.8),(-29.6,-61.75),
              (-25.8,-63.25),(-22.3,-64.75),(-19.2,-65.85),(-15.6,-66.1),
              (-11.45,-66.1),(-8.35,-66.0),(-5.9,-65.78))


def promenade_width(x):
    taper=min(1.,max(0.,(x+24.0)/5.))
    return WEST_WALK_WIDTH-1.50*taper


def write_textures(folder):
    # Each paint sheet represents one bay. Local v=0 is its building end.
    size=(480,704)
    def markings(background, access):
        im=Image.new("RGB",size,background)
        d=ImageDraw.Draw(im)
        d.rectangle((3,3,476,700),outline=WHITE,width=9)
        if access:
            d.line((115,3,115,700),fill=WHITE,width=9)
            for y in range(-100,710,109):
                d.line((5,y,111,y+92),fill=WHITE,width=9)
            d.arc((223,356,339,474),38,282,fill=WHITE,width=15)
            d.ellipse((257,303,281,327),fill=WHITE)
            d.line(((266,332),(271,383),(321,383),(347,426),(365,419)),fill=WHITE,width=16,joint="curve")
            d.line(((269,353),(310,353)),fill=WHITE,width=11)
        else:
            # White electric-car stencil visible at the aisle end of the green row.
            d.rounded_rectangle((181,486,305,550),12,outline=WHITE,width=9)
            d.line(((194,487),(207,465),(277,465),(291,487)),fill=WHITE,width=8)
            d.rectangle((190,545,205,559),fill=WHITE)
            d.rectangle((280,545,295,559),fill=WHITE)
            d.polygon(((250,493),(225,519),(245,517),(234,537),(265,508),(245,510)),fill=WHITE)
        return im
    markings(BLUE,True).save(folder/"Accessible_Bay.png")
    markings(GREEN,False).save(folder/"Green_Parking_Bay.png")
    icon=Image.new("RGB",(192,192),"#26669A")
    d=ImageDraw.Draw(icon)
    d.rectangle((4,4,187,187),outline=WHITE,width=6)
    d.arc((38,65,131,157),35,280,fill=WHITE,width=12)
    d.ellipse((73,26,94,47),fill=WHITE)
    d.line(((82,54),(86,101),(125,101),(146,142),(161,137)),fill=WHITE,width=12,joint="curve")
    d.line(((86,70),(120,70)),fill=WHITE,width=9)
    icon.save(folder/"Accessible_Sign.png")
    # One complete pavement width. The two distinct light bands turn with the
    # roadway and the granite blocks are staggered along the walking direction.
    rng=Random(365)
    tile=Image.new("RGB",(512,256),"#53565F")
    paint=ImageDraw.Draw(tile)
    for row in range(16):
        for col in range(-1,33):
            u=(col+.5*(row%2))*16
            across=(u+8)/512
            pale=across<.22 or .82<across<.97
            tone=rng.choice((161,171,181,186,195) if pale else (83,94,101,108,121,137,147))
            if .22<across<.29 and rng.random()<.56:
                tone+=41
            paint.rectangle((u,row*16,u+14,row*16+14),fill=(tone,tone+1,tone+5))
    tile.save(folder/"West_Granite_Promenade.png")


def west_promenade(scene,ground,group):
    # These are the centres of the patterned paving at the north wing,
    # sports court and front corner in the rectified full-campus photograph.
    route=WEST_ROUTE
    stations=[]
    for a,b in zip(route,route[1:]):
        dx,dy=b[0]-a[0],b[1]-a[1]
        n=ceil(hypot(dx,dy)/.64)
        stations.extend((a[0]+dx*j/n,a[1]+dy*j/n) for j in range(n))
    stations.append(route[-1])
    vertices,faces,uvs=[],[],[]
    sections=[]
    div=10
    for i,(x,y) in enumerate(stations):
        a,b=stations[max(0,i-1)],stations[min(i+1,len(stations)-1)]
        dx,dy=b[0]-a[0],b[1]-a[1]
        length=hypot(dx,dy)
        row=[]
        for j in range(div+1):
            offset=(j/div-.5)*promenade_width(x)
            u,v=x+dy/length*offset,y-dx/length*offset
            row.append((u,v,ground(u,v)+.025))
        sections.append(row)
    # Native OBJ materials clamp their sampler at UV borders. Give each
    # tile its own UV island, sharing positions at the repeated joint.
    for first in range(0,len(stations)-1,4):
        last=min(first+4,len(stations)-1)
        distance=[0.]
        for i in range(first,last):
            a,b=stations[i],stations[i+1]
            distance.append(distance[-1]+hypot(b[0]-a[0],b[1]-a[1]))
        for i in range(first,last+1):
            for j,p in enumerate(sections[i]):
                vertices.append(p)
                uvs.append((j/div,distance[i-first]/distance[-1]))
                if i>first and j:
                    k=len(vertices)-1
                    faces.append((k-div-2,k-div-1,k,k-1))
    scene.mesh("West granite walk around both buildings",vertices,faces,"#FFFFFF",group,collision=False,
               texture="West_Granite_Promenade.png",uvs=uvs)


def frontage_screen(scene,ground,group):
    x,y=-10.15,-72.18
    w,d=5.75,2.65
    for side,offset,span in (("street",-d/2,w),("court",d/2,w),("west",-w/2,d),("east",w/2,d)):
        along=side in ("street","court")
        for i in range(ceil(span/.16)+1):
            t=span*(i/ceil(span/.16)-.5)
            u,v=(x+t,y+offset) if along else (x+offset,y+t)
            z=ground(u,v)
            size=(.125,.052,1.83) if along else (.052,.125,1.83)
            scene.box("Front enclosure "+side+" fin",(u,v,z+.94),size,"#343A3D",group,collision=False)
        u,v=(x,y+offset) if along else (x+offset,y)
        size=(span,.085,.07) if along else (.085,span,.07)
        scene.box("Front enclosure cap",(u,v,ground(u,v)+1.89),size,"#41474A",group,collision=False)


def front_bank(scene,ground,group):
    # The ragged stone face and low dark fence follow the edge of the site
    # below the parking area. Keep the carriageway past the last post open.
    edge=((-30.6,-67.1),(-26.5,-70.6),(-23.2,-73.8),(-19.2,-76.6),
          (-14.8,-79.4),(-10.3,-81.4),(-7.,-83.5),(-2.8,-85.5))
    rng=Random(9231)
    colors=("#777970","#89877C","#9A958A","#74786E","#A59D91")
    stone={color:([],[]) for color in colors}
    for i,(a,b) in enumerate(zip(edge,edge[1:])):
        dx,dy=b[0]-a[0],b[1]-a[1]
        length=hypot(dx,dy)
        ux,uy=dx/length,dy/length
        count=ceil(length/.78)
        for row in range(3):
            for j in range(count):
                t=(j+.4*(row%2))/count
                x=a[0]+t*dx+uy*(.34+.62*row)
                y=a[1]+t*dy-ux*(.34+.62*row)
                z=ground(x,y)
                verts,faces=stone[rng.choice(colors)]
                start=len(verts)
                w,d,h=rng.uniform(.40,.60),rng.uniform(.36,.54),rng.uniform(.29,.56)
                for k in range(7):
                    angle=k*2*pi/7+rng.uniform(-.10,.10)
                    u,v=w*cos(angle),d*sin(angle)
                    verts.append((x+ux*u+uy*v,y+uy*u-ux*v,z-.13))
                for k in range(7):
                    bx,by,_=verts[start+k]
                    verts.append((x+(bx-x)*.67,y+(by-y)*.67,z+h*rng.uniform(.65,1.1)))
                    nxt=(k+1)%7
                    faces.append((start+k,start+7+k,start+7+nxt,start+nxt))
                faces.append(tuple(start+7+k for k in reversed(range(7))))
        posts=ceil(length/1.80)
        for j in range(posts+int(i==len(edge)-2)):
            u,v=a[0]+j*dx/posts,a[1]+j*dy/posts
            z=ground(u,v)
            scene.box("Forecourt bank fence post",(u,v,z+.57),(.055,.055,1.14),
                      "#434B47",group,collision=False)
        for level in (.39,1.08):
            scene.beam("Forecourt bank rail",(*a,ground(*a)+level),(*b,ground(*b)+level),
                       .043,"#4D554E",group,collision=False)
    for color,(verts,faces) in stone.items():
        scene.mesh("Forecourt stone bank "+color[1:],verts,faces,color,group,collision=False)


def row_point(row,u,v):
    a,b,c,d=row
    return tuple((1-v)*((1-u)*aa+u*bb)+v*((1-u)*dd+u*cc) for aa,bb,cc,dd in zip(a,b,c,d))


def parking_row(scene,row,count,access,ground,group):
    kind="Accessible" if access else "Green"
    for i in range(count):
        def xy(u,v):
            return row_point(row,(i+u)/count,v)
        corners=[xy(u,v) for u,v in ((0,0),(0,1),(1,1),(1,0))]
        vertices=[(x,y,ground(x,y)+.023) for x,y in corners]
        scene.mesh(f"{kind} painted bay {i+1}",vertices,[(0,1,2,3)],"#FFFFFF",group,collision=False,
                   texture="Accessible_Bay.png" if access else "Green_Parking_Bay.png",
                   uvs=[(0,0),(0,1),(1,1),(1,0)])
        for u in ((.48,.78) if access else (.32,.70)):
            x,y=xy(u,.13)
            scene.box(f"{kind} wheel stop {i+1}",(x,y,ground(x,y)+.085),(.63,.18,.13),
                      "#292D32",group,collision=False)
        if access:
            x,_=xy(.62,0)
            sign=[(x+dx,-56.042,z) for dx,z in ((-.23,1.49),(.23,1.49),(.23,1.95),(-.23,1.95))]
            scene.mesh(f"Accessible parking wall sign {i+1}",sign,[(0,1,2,3)],"#FFFFFF",group,collision=False,
                       texture="Accessible_Sign.png",uvs=[(0,1),(1,1),(1,0),(0,0)])


def crossing(scene,name,quad,count,amber,ground,group):
    # Cross the actual grade. A straight quad can cut into the sloping drive.
    columns,rows=count*2,8
    stripes={WHITE:([],[])}
    if amber:
        stripes["#D5AB5E"]=([],[])
    for i in range(columns):
        if i%2 and not amber:
            continue
        color="#D5AB5E" if amber and i%2 else WHITE
        verts,faces=stripes[color]
        start=len(verts)
        for j in range(rows+1):
            for edge in (i,i+1):
                x,y=row_point(quad,edge/columns,j/rows)
                verts.append((x,y,ground(x,y)+.026))
        for j in range(rows):
            k=start+2*j
            ids=(k,k+1,k+3,k+2)
            a,b,c=(verts[n] for n in ids[:3])
            if (b[0]-a[0])*(c[1]-a[1]) < (b[1]-a[1])*(c[0]-a[0]):
                ids=tuple(reversed(ids))
            faces.append(ids)
    for color,(v,f) in stripes.items():
        scene.mesh(name+(" amber" if color!=WHITE else " white"),v,f,color,group,collision=False)


def markings(scene,ground,stripe,crown,island_centre,island_radii,group):
    west_promenade(scene,ground,group)
    frontage_screen(scene,ground,group)
    front_bank(scene,ground,group)
    parking_row(scene,BLUE_ROW,4,True,ground,group)
    parking_row(scene,GREEN_ROW,4,False,ground,group)
    crossing(scene,"Lobby crossing",((4.10,-61.98),(7.05,-67.52),(3.42,-69.28),(.97,-64.41)),
             6,True,ground,group)
    crossing(scene,"Drop off exit crossing",((7.55,-87.64),(9.20,-93.16),(6.46,-94.64),(4.70,-89.10)),
             7,True,ground,group)
    crossing(scene,"Parking junction crossing",((23.05,-77.91),(27.54,-82.61),(29.27,-80.55),(24.77,-76.03)),
             6,False,ground,group)
    cx,cy=island_centre
    rx,ry=island_radii
    for name,dx,dy,width in (("Forecourt island edging",.26,.26,.14),("Forecourt outer lane edge",3.66,3.57,.11)):
        # The outside white line opens at the parking entrance and the marked crossings.
        angles=(tuple(j*2*pi/100 for j in range(101)),) if dx<1 else (
            tuple((43+j*1.5)*pi/180 for j in range(59)),tuple((192+j*1.5)*pi/180 for j in range(67)))
        for part,arc in enumerate(angles):
            points=[(cx+(rx+dx)*cos(a),cy+(ry+dy)*sin(a)) for a in arc]
            stripe(scene,f"{name} {part}",[(x,y,ground(x,y)+.025) for x,y in points],width,WHITE,group)
    for j in range(9):
        a=(212+j*5.95)*pi/180
        k=a-.053
        inner=(cx+(rx+3.71)*cos(a),cy+(ry+3.55)*sin(a))
        outer=(cx+(rx+4.65)*cos(k),cy+(ry+4.62)*sin(k))
        stripe(scene,f"Front kerb white hatch {j}",[(*p,ground(*p)+.028) for p in (inner,outer)],
                       .095,WHITE,group)
    for i,(x,y) in enumerate(((4.3,-61.8),(7.6,-60.4),(10.0,-59.7),(13.0,-58.9),(16.0,-58.6),(18.8,-59.2))):
        crown(scene,f"Apron clipped evergreen {i}",x,y,ground(x,y)+.46,.37,.93,i,group)
    for i,(x,y) in enumerate(((26.0,-68.6),(-13.0,-65.4),(9.9,-90.8))):
        z=ground(x,y)
        scene.cyl(f"Forecourt lamp pole {i}",(x,y,z+2.76),(.105,.105,5.52),"#34383C",group,collision=False)
        scene.cyl(f"Forecourt flat lamp head {i}",(x,y,z+5.53),(.64,.64,.095),"#4B4F55",group,collision=False)


def shelter(scene,x,y,ground,group):
    for number,dy in enumerate((-1.62,1.62)):
        name=f"Courtside shelter {number+1}"
        z=ground(x,y+dy)
        scene.box(name+" metal roof",(x,y+dy,z+2.48),(6.35,1.82,.13),"#878A8E",group,collision=False)
        for u in (-2.93,2.93):
            for v in (-.70,.70):
                scene.box(name+" dark post",(x+u,y+dy+v,z+1.22),(.095,.095,2.44),"#353A3A",group,collision=False)
        scene.box(name+" bench",(x,y+dy+.18,z+.47),(5.75,.46,.105),"#96795D",group,collision=False)
