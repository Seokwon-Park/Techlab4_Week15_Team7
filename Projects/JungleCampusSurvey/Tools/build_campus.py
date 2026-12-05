"""Generate the source-drawn campus as a new independent Hitori project."""
from math import atan, degrees
import base
import base_interior
from base_collision import BaseGeometry
import nest
import nest_interior
import site_ground
import ground_finish
from hitori_scene import Campus, actor, engine_point, look_rotation, scene_component
from review_camera import cameras


def lights(scene):
    for kind,comp,name,angle,intensity in (
        ("ADirectionalLightActor","UDirectionalLightComponent","Daylight",(52,-34,0),1.04),
        ("ASkyLightActor","USkyLightComponent","Sky",(0,0,0),.70),
    ):
        lamp = scene_component(comp,comp,rotation=angle,
                               Intensity=intensity,LightColor=0xffffffff,
                               bCastShadows=kind=="ADirectionalLightActor")
        scene.actors.append(actor(kind,name,"Lighting",[lamp]))
    for title,xyz in (("Dining",(16,-26,-.7)),("Lecture seats",(1,-51,1.8))):
        lamp = scene_component("UPointLightComponent","UPointLightComponent",engine_point(xyz),
                               Intensity=2.8,LightColor=0xffdceeff,AttenuationRadius=9.,
                               SourceRadius=.25,LightFalloffExponent=1.6,bCastShadows=True)
        scene.actors.append(actor("APointLightActor",title,"Lighting",[lamp]))

    def corridor_lamp(title, x, y, ceiling, along_x=False):
        # A flush luminaire and a local fill share a centre. Their placement
        # is for interior legibility, not a survey of the wiring.
        size=(.88,.16,.035) if along_x else (.16,.88,.035)
        scene.box(title+" diffuser",(x,y,ceiling-.024),size,"#F8F5E8",
                  "Lighting/Indoor fixtures",collision=False)
        lamp=scene_component("UPointLightComponent","UPointLightComponent",engine_point((x,y,ceiling-.19)),
                             Intensity=2.6,LightColor=0xfff2f5ff,AttenuationRadius=8.5,
                             SourceRadius=.24,LightFalloffExponent=1.65,bCastShadows=False)
        scene.actors.append(actor("APointLightActor",title,"Lighting/Indoor lights",[lamp]))

    for level in range(5):
        ceiling=base_interior.floor_z(level+1)-.27
        stations=[(21.5,-34),(21.5,-22),(21.5,-11),(-21,-35),(-21,-21),(-21,-8),
                  (27,-34),(27,-20),(-27.4,-31),(-27.4,-16)]
        if level==0:
            stations=[(16.5,-32),(16.5,-22),(25,-30),(-20.3,-33),(-20.3,-17)]
        for i,(x,y) in enumerate(stations):
            corridor_lamp(f"Base_{level}_light_{i:02d}",x,y,ceiling)
        if level>=3:
            for x in (-13,1,14):
                corridor_lamp(f"Base_{level}_bridge_light_{x+20}",x,-11.45,ceiling,True)
    for level,z in enumerate(nest.HEIGHTS,1):
        ceiling=z+nest_interior.WALL_HEIGHT
        for wing,x in (("A",nest_interior.A_HALL),("C",nest_interior.C_HALL)):
            for i,y in enumerate((15.6,25.8,36.0,46.2,56.4)):
                corridor_lamp(f"Nest_{level}_{wing}_light_{i}",x,y,ceiling)
        for i,x in enumerate((-25,-12,0,12,25)):
            corridor_lamp(f"Nest_{level}_B_light_{i}",x,nest_interior.B_HALL,ceiling,True)


def build():
    scene = Campus()
    site_ground.build(scene,ground_finish.build(site_ground))
    building = BaseGeometry(scene)
    base.build(building)
    base_interior.build(building)
    building.finish()
    nest_interior.build(scene)
    lights(scene)
    for name,pose in cameras.items():
        eye = pose["position"]
        target = tuple(a+b for a,b in zip(eye,pose["forward"]))
        vfov=degrees(2*atan(pose["resolution"][1]/(2*pose["focal"])))
        scene.camera("View_"+name,eye,target,vfov)
    portal=cameras["Portal"]
    start=engine_point(portal["position"])
    aim=engine_point(tuple(a+b for a,b in zip(portal["position"],portal["forward"])))
    # PIE spawns its freely movable pawn from APlayerStart's native capsule.
    spawn=scene_component("UCapsuleComponent","CapsuleComponent",start,look_rotation(start,aim),
                          bBlockComponent=False,bGenerateOverlapEvents=False)
    scene.actors.append(actor("APlayerStart","Study_Start","Views",[spawn]))
    scene.finish()


if __name__=="__main__":
    build()
