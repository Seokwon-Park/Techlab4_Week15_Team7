"""Fixed camera recovered from the photographed editor session and independent public views."""
from math import cos, radians, sin, tan
import numpy as np


# These saved editor values project the old two facade corners onto the user's
# screenshot. They are used for comparison, never for generating geometry.
NATIVE_POSITION = (-61.82, 9.96842, 5.51445)
NATIVE_QUATERNION = (.0188893,.0904185,-.20362,.974683)
VIEWPORT = (2168,1322)
ELEVATION_FOV = 62.0


def native_pose():
    q = np.array(NATIVE_QUATERNION[:3])
    w = NATIVE_QUATERNION[3]
    def rotate(v):
        return v+2*np.cross(q,w*v+np.cross(q,v))
    def plan(v):
        return np.array(v)[[1,0,2]]
    fwd,right,up = [plan(rotate(v)) for v in np.eye(3)]
    width,height = 1302,794
    return dict(position=plan(NATIVE_POSITION),forward=fwd,right=right,up=up,
                focal=height/(2*tan(radians(ELEVATION_FOV/2))),resolution=(width,height))


def aimed(eye, aim, vfov):
    fwd = np.array(aim)-np.array(eye)
    fwd = fwd/np.linalg.norm(fwd)
    right = np.cross(fwd,[0.,0.,1.])
    right /= np.linalg.norm(right)
    up = np.cross(right,fwd)
    return dict(position=eye,forward=fwd,right=right,up=up,
                focal=720/(2*tan(radians(vfov/2))),resolution=(1280,720))


def stair_study_pose():
    # Fit to eight outer and inner BASE roof corners in Miniature.mp4 at 22.13 s.
    # Stair vertices were held out, so the reference does not force a match.
    return dict(position=(-107.0639944,12.0902347,88.7472962),
                forward=(.738760625,-.127882695,-.661724078),
                right=(-.137453735,-.989785627,.037827015),
                up=(.659802402,-.063011337,.748792602),
                focal=1280.984844,resolution=(1280,720))


def stair_alternate_pose():
    # Partial roof corners and long parallel edges are visible at 75.93 s.
    # This fit is a second angle, with looser absolute position accuracy.
    fwd = np.array((.658,.138,-.740))
    fwd /= np.linalg.norm(fwd)
    right = np.array((.223,-.975,.017))
    right -= np.dot(right,fwd)*fwd
    right /= np.linalg.norm(right)
    up = np.cross(right,fwd)
    return dict(position=(-57.243,-46.573,80.584),forward=fwd,right=right,up=up,
                focal=1745.824196,resolution=(1280,720))


cameras = {
    "Portal":native_pose(),
    "Street":aimed((9.5,-78,5.6),(9.5,-46,4.2),53),
    "Campus":aimed((-120,-66,85),(0,1,1.7),50),
    "Court":aimed((-24,-57,33),(0,-23,-1.9),53),
    "LearningHall":aimed((20.70,-30.60,5.13),(23.2,-28.10,4.95),71),
    "ResidenceHall":aimed((24.20,14.65,1.61),(25.1,20.60,1.42),68),
    "LowerHall":aimed((14.0,-34.1,-3.53),(17.1,-24.5,-3.59),64),
    "StairOverview":stair_study_pose(),
    "StairAlternate":stair_alternate_pose(),
    # The first camera frames the last treads and upper deck at their joint.
    # The second looks at the lower landing without sitting inside the planter.
    "StairTop":aimed((1.07,-32.91,4.65),(7.62,-38.16,-.49),49),
    "StairFoot":aimed((3.78,-22.28,-2.55),(9.57,-27.05,-4.76),56),
    # Reframe the walkthrough against rail ends, not against the surrounding
    # glazing and planting. Those features remain independent comparisons.
    "StairField":dict(position=(5.97336,-7.41181,-.76197),
                      forward=(.364350,-.929105,-.063343),right=(-.931214,-.364177,-.014658),
                      up=(.009449,-.064326,.997884),focal=1350.997,resolution=(1280,720)),
    "Stair71":dict(position=(-43.87072113,14.7053235,87.0727186),
                   right=(-.75526236,-.65172083,-.06956092),up=(.43157256,-.57438049,.69558046),
                   forward=(.49327872,-.49532516,-.71507279),focal=1933.421247,resolution=(1280,720)),
    "GroundReported":dict(position=(-1.595433,.320544,-1.490590),
                          right=(-.294261,-.955725,-.000001),up=(-.093043,.028647,.995250),
                          forward=(.951185,-.292863,.097353),focal=.617147*2098/2,resolution=(2098,1314)),
    "GroundGateA":aimed((12.85,1.4,2.15),(17.6,9.9,-.01),59),
    "GroundGateC":aimed((-12.85,1.4,2.15),(-17.6,9.9,-.01),59),
}

# Registered on the visible roof corners and building feet in Miniature.mp4.
# The view reported in Hitori uses the saved editor transform in plan axes.
audit_cameras = {
    "GardenPlanting": aimed((.5,-8.,5.8),(-2.5,-26.,-3.6),57),
    "CrossingRepaint": dict(position=(.89434,18.9295,16.2655),
                            forward=(sin(-.022372)*cos(.941311),-cos(-.022372)*cos(.941311),-sin(.941311)),
                            right=(-cos(-.022372),-sin(-.022372),0.),
                            up=(sin(-.022372)*sin(.941311),-cos(-.022372)*sin(.941311),cos(.941311)),
                            focal=756.12,resolution=(1816,1303)),
    "CourtReported": dict(position=(-19.2143,-31.0106,12.1533),
                          forward=(.68524253,.15317240,-.71202659),
                          right=(.21814585,-.97591664,-.00000119),
                          # The editor toolbar covers the top 46 px of the viewport.
                          up=(.69487838,.15532515,.70215275),focal=944/(2*tan(radians(31))),
                          resolution=(1549,944)),
    "NestGarden": dict(position=(-19.8652423,-21.29192975,71.9763404),
                       forward=(.3270716,.58006599,-.74602119),right=(.9008924,-.42976144,.06081104),
                       up=(.28533673,.69197439,.6631398),focal=1217.50796,resolution=(1280,720)),
    "NestOuter": dict(position=(4.63914613,128.51515972,51.19645973),
                      forward=(-.00200038,-.82305767,-.56795429),right=(-.99238039,-.06833586,.10252497),
                      up=(.12319561,-.56383179,.81664959),focal=869.22977,resolution=(1280,720)),
    "Arrival": dict(position=(-43.76238028,-129.94457918,78.77071745),
                    forward=(.35845471,.66126871,-.65896428),right=(.93094488,-.30586764,.19946586),
                    up=(.06965532,.68495889,.72524441),focal=1501.45201,resolution=(1280,720)),
    "LowerEntrance": aimed((0,-33,-3.50),(3.1,-38.3,-3.60),63),
    # The walk passes the round near pier and looks toward the southern frontage.
    "LowerWalk": aimed((7.0,-5.5,-.67),(.57,-33,1.25),54),
    "CourtMini80": dict(position=(19.094066,-61.855698,101.358583),
                        forward=(-.13959786,.39449218,-.90823365),right=(.81769703,.56322405,.11895478),
                        up=(-.55846576,.72605412,.40119995),focal=1762.84747,resolution=(1280,720)),
    # One building corner and the traced island outline are visible at 42.83 s.
    # The obscured base of that corner gives this view looser registration.
    "Parking": dict(position=(100.13014512,-60.48933936,81.93435291),
                    forward=(-.62525838,-.20774598,-.75225898),right=(-.20138903,.97422216,-.10165456),
                    up=(-.75398569,-.08793633,.65097832),focal=1292.49670,resolution=(1280,720)),
}
