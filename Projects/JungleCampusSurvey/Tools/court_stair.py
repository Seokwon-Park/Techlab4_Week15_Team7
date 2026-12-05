"""Education courtyard stair in survey plan metres, measured in two miniature views."""

from math import atan2, ceil, degrees, hypot, pi, sin, cos


# Registered 1F guide. The terrace long edge ends at crop pixel (835,473);
# the stair's outer side runs from (632,475) to the turn at (847,512).
# Project the two ends onto one threshold normal to that run. Its drawn
# width is 2.24 m. The guide is schematic; riser count remains estimated.
HEAD = (7.717, -38.699)
FOOT = (9.852, -26.242)
TOP_Z, LOW_Z = -.15, -4.76
WALK_WIDTH = 2.20
LENGTH = hypot(FOOT[0]-HEAD[0], FOOT[1]-HEAD[1])
DX, DY = ((FOOT[i]-HEAD[i])/LENGTH for i in range(2))
YAW = degrees(atan2(DY, DX))
# The level parts at the head and halfway down show up as changes of slope
# on both side plates at 71.80 and 75.93 s.
TOP_LANDING_RUN = 1.22
MID_START, MID_END = 6.14, 7.27
MID_Z = (TOP_Z + LOW_Z) / 2
LANDING_DEPTH = 1.18
HALF = WALK_WIDTH / 2


def at(station, across=0):
    return (HEAD[0]+station*DX-across*DY, HEAD[1]+station*DY+across*DX)


# From the street-facing wall to the stair, then from the other tip along
# the cafeteria fascia. These are the two long straight edges in the 1F
# plan and the 71.80 s miniature. The corner has no projecting balcony.
COURT_TIP = at(0, HALF+.045)
DECK_TIP = at(0, -HALF-.045)
DECK_EDGE = (
    (-3.73,-43.10), COURT_TIP, DECK_TIP,
    (13.26,-15.28), (7.10,-8.63), (10.94,0.),
)


def flight(start, end, high, low, risers):
    # The final riser ends on the next landing; no extra tread extends through it.
    run = (end-start)/(risers-1)
    rise = (high-low)/risers
    return [(start+i*run,start+(i+1)*run,high-(i+1)*rise) for i in range(risers-1)]


FLIGHT_ROWS = (
    (0,TOP_LANDING_RUN,TOP_Z),
    *flight(TOP_LANDING_RUN,MID_START,TOP_Z,MID_Z,14),
    (MID_START,MID_END,MID_Z),
    *flight(MID_END,LENGTH,MID_Z,LOW_Z,14),
)


def approach_grade(x, y, elevation):
    # Fit both terrain grids beneath the last treads and the stone apron.
    # Keep the continuation of the path at the apron elevation, then blend
    # it back to the existing court. Scope the cut to the lower approach.
    rx, ry = x-FOOT[0], y-FOOT[1]
    station, across = rx*DX+ry*DY, -rx*DY+ry*DX
    outside = max(-3.0-station, station-3.0, abs(across)-2.55, 0.)
    if outside >= 1.8:
        return elevation
    weight = min(1., outside/1.8)
    weight = weight*weight*(3-2*weight)
    walk = LOW_Z-.025
    return walk+(elevation-walk)*weight


def guard_mesh(scene, side, folder):
    name = "Deck side" if side < 0 else "Court side"
    orange, hem = "#B96A3D", "#C87B49"
    thickness = .042
    lateral = side*(HALF+thickness/2)
    # The top of each plate runs level over the narrow landing to its own
    # end face. The final tip has a small solid border around the perforations.
    profile = ((0.,TOP_Z),(TOP_LANDING_RUN,TOP_Z),(MID_START,MID_Z),
               (MID_END,MID_Z),(LENGTH,LOW_Z))
    verts, faces, ids = [], [], {}

    def vertex(s, t, z):
        key = tuple(round(a,6) for a in (*at(s,t),z))
        if key not in ids:
            ids[key] = len(verts)
            verts.append(key)
        return ids[key]

    t0, t1 = lateral-thickness/2, lateral+thickness/2
    for k, ((s0,z0),(s1,z1)) in enumerate(zip(profile,profile[1:])):
        def point(s,t,h):
            level = z0 + (z1-z0)*(s-s0)/(s1-s0)
            return vertex(s,t,level+h)

        def face(points):
            faces.append(tuple(point(*p) for p in points))

        def strip(lo,hi,h0,h1,t,reverse):
            corners = ((lo,t,h0),(hi,t,h0),(hi,t,h1),(lo,t,h1))
            face(tuple(reversed(corners)) if reverse else corners)

        cells = max(1, round((s1-s0)/.16))
        for j in range(cells):
            left = s0+(s1-s0)*j/cells
            right = s0+(s1-s0)*(j+1)/cells
            middle = (left+right)/2
            for t,reverse in ((t0,False),(t1,True)):
                strip(left,right,-.245,.19,t,reverse)
                strip(left,right,.79,.96,t,reverse)
            # Front and back of a folded sheet joined around each punched hole.
            # Solid borders at the plate ends frame the opening onto the deck.
            for row in range(4):
                bottom = .19+row*.15
                top = bottom+.15
                if (k==0 and j==0) or (k==len(profile)-2 and j==cells-1):
                    strip(left,right,bottom,top,t0,False)
                    strip(left,right,bottom,top,t1,True)
                    continue
                mid = (bottom+top)/2
                ring = ((right,mid),(right,top),(middle,top),(left,top),
                        (left,mid),(left,bottom),(middle,bottom),(right,bottom))
                hole = tuple((middle+.032*cos(i*pi/4),mid+.032*sin(i*pi/4)) for i in range(8))
                for i in range(8):
                    n = (i+1)%8
                    shell = (ring[i],ring[n],hole[n],hole[i])
                    face([(s,t0,h) for s,h in shell])
                    face([(s,t1,h) for s,h in reversed(shell)])
                    a,b = hole[i],hole[n]
                    face(((a[0],t0,a[1]),(b[0],t0,b[1]),(b[0],t1,b[1]),(a[0],t1,a[1])))
            for h in (-.245,.96):
                corners=((left,t0,h),(right,t0,h),(right,t1,h),(left,t1,h))
                face(tuple(reversed(corners)) if h<0 else corners)
        for s in (s0,s1):
            if s not in (profile[0][0],profile[-1][0]):
                continue
            corners=((s,t0,-.245),(s,t1,-.245),(s,t1,.96),(s,t0,.96))
            face(tuple(reversed(corners)) if s==profile[0][0] else corners)

        # The folded top and inside handgrip both run along the direction of travel.
        for label,offset,height,width,color in (
            ("folded edge",lateral,.968,.058,hem),
            ("handrail",lateral-side*.077,.755,.041,"#9F5935"),
        ):
            scene.beam(name+" "+label,(*at(s0,offset),z0+height),(*at(s1,offset),z1+height),
                       width,color,folder,collision=False)
        count = max(1,ceil((s1-s0)/.18))
        for i in range(count):
            f = (i+.5)/count
            s = s0+(s1-s0)*f
            z = z0+(z1-z0)*f
            scene.collider((*at(s,lateral),z+.3575),((s1-s0)/count,thickness,1.205),YAW,folder)
    scene.mesh(name+" perforated steel plate",verts,faces,orange,folder,collision=False)


def build(building):
    scene = building.scene
    folder = building.folder("Court terrace/Outdoor stair")
    rows = (*FLIGHT_ROWS,(LENGTH,LENGTH+LANDING_DEPTH,LOW_Z))
    # Flat tread caps and vertical risers share edges. The stepped ribbon has
    # a continuous sloping concrete underside so the lower court sees its soffit.
    verts,faces = [],[]

    def quad(a,b,c,d):
        index = len(verts)
        verts.extend((a,b,c,d))
        faces.append((index,index+1,index+2,index+3))

    previous = TOP_Z
    for start,end,z in rows:
        a,b = at(start,-HALF),at(start,HALF)
        c,d = at(end,-HALF),at(end,HALF)
        quad((*a,z),(*c,z),(*d,z),(*b,z))
        if previous>z:
            quad((*a,previous),(*a,z),(*b,z),(*b,previous))
        underside0,underside1 = previous-.36,z-.36
        quad((*b,underside0),(*d,underside1),(*c,underside1),(*a,underside0))
        quad((*a,underside0),(*c,underside1),(*c,z),(*a,z))
        quad((*b,z),(*d,z),(*d,underside1),(*b,underside0))
        scene.collider((*at((start+end)/2),z-.135),(end-start,WALK_WIDTH,.27),YAW,folder)
        previous=z
    c,d=at(rows[-1][1],-HALF),at(rows[-1][1],HALF)
    quad((*c,LOW_Z-.36),(*d,LOW_Z-.36),(*d,LOW_Z),(*c,LOW_Z))
    scene.mesh("Court stair folded concrete flight",verts,faces,"#A39E94",folder,collision=False)
    for side in (-1,1):
        guard_mesh(scene,side,folder)
