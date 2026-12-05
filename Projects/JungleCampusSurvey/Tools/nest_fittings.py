"""NEST interior fit-out registered to the supplied furnished first-floor plan."""
from math import cos, pi, sin

WASH_CIRCLE=tuple((cos(i*2*pi/24),sin(i*2*pi/24)) for i in range(24))


class Room:
    def __init__(self,scene,folder,xy,z,collider):
        self.scene,self.folder,self.xy,self.z,self.collider=scene,folder,xy,z,collider

    def box(self,name,u,v,w,l,bottom,height,paint,*,block=False):
        a,b=self.xy(u-w/2,v-l/2),self.xy(u+w/2,v+l/2)
        x,y=(a[0]+b[0])/2,(a[1]+b[1])/2
        w,l=abs(a[0]-b[0]),abs(a[1]-b[1])
        z=self.z+bottom
        self.scene.box(name,(x,y,z+height/2),(w,l,height),paint,self.folder,collision=False)
        if block:
            self.collider(name,(x-w/2,x+w/2,y-l/2,y+l/2,z,z+height))

    def round(self,name,u,v,d1,d2,bottom,height,color):
        x,y=self.xy(u,v)
        a,b=self.xy(u-d1/2,v-d2/2),self.xy(u+d1/2,v+d2/2)
        self.scene.cyl(name,(x,y,self.z+bottom+height/2),(abs(a[0]-b[0]),abs(a[1]-b[1]),height),
                       color,self.folder,collision=False)


def twin_rooms(scene,row,z,folder,collider):
    inward=1 if row.rear>row.line else -1
    depth=abs(row.rear-row.line)
    for i,(a,b) in enumerate(zip(row.edges,row.edges[1:])):
        width=b-a
        def xy(u,v):
            along=b-u if i%2 else a+u
            across=row.line+inward*v
            return (across,along) if row.axis=="y" else (along,across)
        room=Room(scene,folder,xy,z,collider)
        # Wet rooms alternate against the shared plumbing wall. Keep both
        # the room's main entrance and the little bathroom doorway open.
        side,wash_depth=1.52,min(1.76,depth*.32)
        room.box("Bathroom divider", (side+width-.08)/2,wash_depth,width-.08-side,.11,
                 0,3.11,"#D8DAD3",block=True)
        for v0,v1 in ((.08,.36),(1.20,wash_depth-.05)):
            room.box("Bathroom return",side,(v0+v1)/2,.11,v1-v0,0,3.11,"#D8DAD3",block=True)
        room.box("Bathroom door head",side,.78,.11,.84,2.13,.98,"#D8DAD3",block=True)
        room.box("Bathroom tile floor",(width-.08+side+.055)/2,(wash_depth+.08)/2,
                 width-.135-side,wash_depth-.08,0,.009,"#A7B7B9")
        room.box("Basin cabinet",side+.40,.40,.52,.45,.12,.62,"#B3ADA0")
        room.round("Porcelain basin",side+.40,.40,.48,.35,.74,.065,"#F0F1EB")
        room.round("Toilet",width-.54,1.02,.41,.58,.10,.32,"#EBEDE7")
        room.box("Cistern",width-.54,1.38,.42,.16,.28,.40,"#E4E8E2")
        # The drawing shows two parallel beds with a pair of study places
        # at the foot. Finishes and furniture heights are estimates.
        far=depth-.13
        for u in (width*.5-.57,width*.5+.57):
            v=far-1.04
            room.box("Twin bed plinth",u,v,.94,2.03,.06,.255,"#B8A58B",block=True)
            room.box("Twin mattress",u,v,.96,2.02,.315,.175,"#EAE7DD")
            room.box("Folded duvet",u,v-.26,.94,1.38,.49,.05,"#C2CDCA")
            room.box("Pillow",u,far-.30,.69,.38,.49,.10,"#F0ECE1")
            desk=far-2.43
            room.box("Study desktop",u,desk,1.06,.56,.73,.05,"#C5B499",block=True)
            for leg in (-.43,.43):
                room.box("Desk cheek",u+leg,desk,.052,.43,.03,.70,"#A8A496")
            room.box("Study chair seat",u,desk-.46,.41,.40,.42,.07,"#778581")
            room.box("Study chair back",u,desk-.64,.41,.055,.47,.35,"#778581")
            room.round("Chair column",u,desk-.46,.09,.09,.08,.34,"#7E827A")


def plan_xy(px,py):
    # Fit the outside wall and both garden faces independently to the image.
    import nest
    def at(value,anchors):
        for (a,u),(b,v) in zip(anchors,anchors[1:]):
            if value<=b:
                return u+(v-u)*(value-a)/(b-a)
        return anchors[-1][1]
    return (at(py,((48,nest.RIGHT),(263,nest.COURT_RIGHT),(789,nest.COURT_LEFT),(1006,nest.LEFT))),
            at(px,((70,nest.REAR),(285,nest.COURT_REAR),(1041,nest.MOUTH))))


def common_rooms(scene,interior,collider):
    import nest
    def identity(x,y): return x,y
    def add_wall(room,a,b,*,depth=.14,base=0.,height=3.11,paint="#D9DACF"):
        room.box("Public room partition",(a[0]+b[0])/2,(a[1]+b[1])/2,
                 max(abs(a[0]-b[0]),depth),max(abs(a[1]-b[1]),depth),
                 base,height,paint,block=True)

    for room_id,ylo,yhi,west,stations,side_stations in (
        ("D107",300,433,204,[323,340,357,374,391,408,425],()),
        ("D108",640,755,195,[665,682,699,716],((218,651),(235,651),(218,732),(235,732)))):
        room=Room(scene,interior+"/Laundry "+room_id,identity,0,collider)
        # Blocks at the hall side leave a doorway between the public room and corridor.
        door=ylo+20
        for a,b in ((ylo,door-10),(door+10,yhi)):
            add_wall(room,plan_xy(west,a),plan_xy(west,b))
        add_wall(room,plan_xy(west,door-10),plan_xy(west,door+10),base=2.18,height=.93)
        outer=ylo if room_id=="D107" else yhi
        add_wall(room,plan_xy(west,outer),plan_xy(283,outer))
        for px,py in [*((west+11,y) for y in stations),*side_stations]:
            x,y=plan_xy(px,py)
            room.box("Laundry appliance",x,y,.83,.76,.045,1.05,"#CDCFCA",block=True)
            room.box("Laundry controls",x,y-.39,.65,.028,.89,.105,"#878E89")
            # Face the glass door toward the folding aisle.
            for radius,face,color in ((.271,.402,"#85918F"),(.216,.405,"#4E6063")):
                ring=[(x+radius*c,y-face,.54+radius*s) for c,s in WASH_CIRCLE]
                scene.mesh("Washer loading door",ring,[tuple(range(len(ring)))],color,room.folder,collision=False)
        for py in ((347,397) if room_id=="D107" else (693,)):
            x,y=plan_xy(241 if room_id=="D107" else 225,py)
            room.box("Folding worktop",x,y,1.22,.67,.84,.065,"#C0B39B",block=True)
            for dx in (-.46,.46):
                room.box("Folding table support",x+dx,y,.075,.53,.05,.79,"#969F97")

    gym=Room(scene,interior+"/Fitness D109",identity,0,collider)
    for py in (454,477,501,556,580,604):
        x,y=plan_xy(104,py)
        gym.box("Exercise mat",x,y,.88,1.90,.008,.028,"#899D9B")
    for py in (487,551):
        x,y=plan_xy(235,py)
        gym.box("Training bench frame",x,y,1.42,.49,.18,.14,"#646D6C",block=True)
        gym.box("Training bench pad",x,y,1.30,.39,.36,.11,"#495A59")
        for side in (-.68,.68):
            gym.box("Weight bench stand",x+side,y+.26,.065,.09,.09,1.08,"#858E88")
        scene.beam("Exercise bar",(x-.89,y+.26,1.11),(x+.89,y+.26,1.11),.045,"#9DA4A1",
                   gym.folder,collision=False)
        x,y=plan_xy(269,py)
        gym.box("Weight rack",x,y,1.55,.45,.04,.61,"#6B7472",block=True)
        for i in range(6):
            gym.box("Rack weight",x-.57+i*.225,y,.13,.34,.65,.16,"#394743")
    x,y=plan_xy(231,614)
    gym.box("Fitness stretching bench",x,y,.80,1.65,.30,.15,"#697B78",block=True)

    for gate in nest.GARDEN_ENTRANCES:
        room=Room(scene,interior+"/Vestibules/"+gate.name,identity,0,collider)
        y=gate.face.start[1]
        back=y+(2.08 if gate.face==nest.REAR_GARDEN else 3.55)
        left,right=gate.x-1.33,gate.x+1.33
        # Two jambs, glazing beside the clear path, and parked leaves near
        # the exterior reveal. Door mechanisms are not visible on the plan.
        for sign in (-1,1):
            x=gate.x+sign*.88
            room.box("Folded entry leaf",x,y+.37,.035,.71,.075,2.08,"#80969558")
            for v in (.055,.695):
                room.box("Entry leaf stile",x,y+v,.055,.035,.042,2.16,"#454E50")
            u0,u1=sorted((gate.x+sign*.82,gate.x+sign*1.33))
            room.box("Inner vestibule sidelight",(u0+u1)/2,back,u1-u0,.027,.075,2.16,"#819B9A68",block=True)
            add_wall(room,(gate.x+sign*.83,back),(gate.x+sign*.83,back),depth=.084,
                     height=2.26,paint="#45504E")
        add_wall(room,(left,back),(right,back),base=2.25,height=.11,paint="#45504E")
        flank=right if gate.x>0 else left
        add_wall(room,(flank,y+.22),(flank,back),depth=.12)
        room.box("Rubber vestibule mat",gate.x,(y+back)/2,1.53,back-y-.26,.002,.008,"#646963")


def stair_cores(scene,floor,z,interior,collider):
    import nest
    for x0,y0 in nest.STAIR_CORES:
        room=Room(scene,interior+"/Stairs",lambda x,y:(x,y),z,collider)
        w,land,run=nest.STAIR_WIDTH,nest.LANDING,nest.FLIGHT
        y1=y0+land
        if floor<4:
            rise=(nest.HEIGHTS[floor]-z)/2
            room.box("Stair half landing",x0+w/2,y1+run+land/2,w,land,
                     rise-.16,.16,"#B3B5B0",block=True)
            for flight,sign in enumerate((1,-1)):
                xc=x0+w*(.25+.5*flight)
                first=y1 if sign>0 else y1+run
                for i in range(10):
                    y=first+sign*run*(i+.5)/10
                    h=(flight+(i+1)/10)*rise
                    room.box("Stair tread",xc,y,w/2-.045,run/10,h-.19,.19,"#BFC0B9",block=True)
                    room.box("Tread nosing",xc,y-sign*(run/20-.020),w/2-.07,.037,
                             h,.009,"#949A91")
                railx=x0+w/2+(.04 if flight else -.04)
                start,end=(railx,first,z+rise*flight+1.0),(railx,first+sign*run,z+rise*(flight+1)+1.0)
                scene.beam("Interior stair handrail",start,end,.05,"#747E7E",room.folder,collision=False)
                for t in (0.14,.47,.80):
                    h=rise*(flight+t)
                    room.box("Stair baluster",railx,first+t*sign*run,.041,.041,h,.97,"#7A8280")
        else:
            room.box("Top stair guard",x0+w/4,y1,w/2+.03,.085,0,1.0,"#B8BDB8",block=True)
        if floor==1 and y0<20:
            # Both ends of the user-supplied sheet mark recycling under
            # the stairs. Locate the bins under the high half of the return.
            for i,colour in enumerate(("#798D83","#8799A4","#B7A677")):
                x=x0+w*.75-.48+i*.48
                room.box("Recycling cabinet",x,y1+.40,.43,.44,.04,.74,"#A7AEAA",block=True)
                room.box("Sorting bin rim",x,y1+.40,.445,.45,.78,.07,colour)
                room.box("Sorting bin slot",x,y1+.40,.29,.16,.85,.012,"#434D4C")
        if y0>50:
            # Lift symbols sit alongside the two back stair groups on all
            # four posted floor diagrams. The paired metal leaves are closed.
            xf=31.42 if x0>0 else -31.57
            yf=y0+2.64
            room.box("Lift enclosure",xf,yf,1.82,2.0,0,3.11,"#D4D5CC",block=True)
            for d in (-.33,.33):
                room.box("Lift door",xf+d,yf-1.025,.645,.044,.025,2.14,"#8C9592")
            room.box("Lift header",xf,yf-1.032,1.45,.062,2.165,.10,"#687371")


def verify_fitout(index,collision):
    import nest
    import nest_interior as ni
    count,stair_samples=0,0
    def top(source,x,y,z,folder):
        if not source.hits(2,(x,y,z),z-.007,z+.007,folder):
            raise ValueError(f"Missing {folder} surface at {(x,y,z)}")
    for floor,z in enumerate(nest.HEIGHTS,1):
        interior=ni.interior_folder(floor)
        for row in ni.rows(floor):
            if "rooms" not in row.name:
                continue
            direction=1 if row.rear>row.line else -1
            for i,(a,b) in enumerate(zip(row.edges,row.edges[1:])):
                name=interior+"/"+row.name+"/Fittings"
                for u in ((a+b)/2-.57,(a+b)/2+.57):
                    for d,h in ((1.33,.54),(2.56,.78)):
                        p=(u,row.rear-direction*d)
                        if row.axis=="y": p=p[::-1]
                        top(index,*p,z+h,name)
                # At head height the room entry must open past the wet room.
                u=b-.88 if i%2 else a+.88
                p=(u,row.line) if row.axis=="x" else (row.line,u)
                axis=1 if row.axis=="x" else 0
                lo,hi=sorted((row.line+.12*direction,row.line+1.92*direction))
                for source,folder in ((index,name),(collision,ni.collision_folder(floor))):
                    if source.hits(axis,(*p,z+1.58),lo,hi,folder):
                        raise ValueError(f"Blocked twin-room entry in {name} room {i+1}")
                count+=1
        if floor==4:
            continue
        for x0,y0 in nest.STAIR_CORES:
            for part in range(2):
                x=x0+nest.STAIR_WIDTH*(.25+.5*part)
                for i in range(10):
                    t=(i+.5)/10 if not part else 1-(i+.5)/10
                    y=y0+nest.LANDING+nest.FLIGHT*t
                    h=z+3.35/2*(part+(i+1)/10)
                    for source in (index,collision):
                        top(source,x,y,h,"Nest Camp")
                        if source.hits(2,(x,y,h),h+.06,h+1.87,"Nest Camp"):
                            raise ValueError(f"Headroom lost in NEST {floor}F stair at {(x,y,h)}")
                    stair_samples+=1
    if count!=244:
        raise ValueError(f"Expected 52 furnished ground-floor and 192 upper rooms, got {count}")
    for code,p,expected in (("Laundry D107",(215,374),1.095),("Laundry D108",(206,682),1.095),
                            ("Fitness D109",(104,477),.036),("Fitness D109",(235,551),.47)):
        top(index,*plan_xy(*p),expected,ni.interior_folder(1)+"/"+code)
    print(f"NEST: {count} twin-room pairs of beds and desks, 2 laundry rooms, 1 gym, "
          f"{stair_samples} tread-height and headroom checks, four garden vestibules")
