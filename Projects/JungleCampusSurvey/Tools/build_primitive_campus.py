"""Build the textured pre-StaticMesh campus with Hitori's built-in geometry."""

from collections import Counter
import json
from math import atan2, cos, degrees, hypot, pi, sin, sqrt
from pathlib import Path

from PIL import Image

from arrival_markings import BLUE_ROW
from build_stage_worlds import write, write_json
from hitori_scene import Campus, PROJECT, actor, engine_point, look_rotation, rgba, scene_component, vec
from site_ground import NEST_SIGN_BEDS, guide_point, nest_sign_point


SCENE = Path("Content/Scenes/Test_C_Campus_Primitive.scene")
ASSETS = Path("Content/Materials/PrimitiveCampus")
ROUND_COLLISION = Path("Content/Models/PrimitiveCampus/RoundCylinder.obj")
GROUND, COURT = -.25, -5.15
PALETTE = {
    "Facade": ("#E9EAEC", "Materials/light-grey-marble-1k.jpg", 4),
    "Paving": ("#D8DADE", "Terrain/grey-concrete-blocks_1k_color.jpg", 6),
    "Concrete": ("#E1E0DA", "Terrain/concrete-sidewalk_1k_color.jpg", 2),
    "Grass": ("#E6ECD6", "Terrain/wild-meadow-grass_1k_color.jpg", 12),
    "Planting": ("#DFE6CC", "Terrain/wild-meadow-grass_1k_color.jpg", 3),
    "Road": ("#A6ADB6", "Terrain/black-tarmac_1k_color.jpg", 8),
    "Bark": ("#C5AEA1", "Materials/oak-bark_1k_color.jpg", 2),
    "Leaves": ("#BED18B", "Materials/green-tree-leaves_1k_color.jpg", 2),
    "Shrub": ("#C6D2A2", "Materials/ivy-ground-cover_1k_color.jpg", 2),
    "Glass": ("#4A646E", "", 1), "Frame": ("#505B62", "", 1),
    "Orange": ("#D88742", "", 1), "Wood": ("#B08863", "", 1),
    "CourtBlue": ("#4F6789", "", 1),
    "AccessibleBay": ("#FFFFFF", "Models/CampusSurvey/Accessible_Bay.png", 1),
    "White": ("#F5F1E9", "", 1), "Rubber": ("#34373C", "", 1),
    "Silver": ("#BFC7CB", "", 1), "Red": ("#925D57", "", 1),
}


def materials():
    (PROJECT / ASSETS).mkdir(parents=True, exist_ok=True)
    for name, (color, texture, repeats) in PALETTE.items():
        if texture and repeats == 1:
            assert (PROJECT / "Content" / texture).is_file(), texture
            texture = f"Content/{texture}"
        elif texture:
            source = Image.open(PROJECT / "Content" / texture).convert("RGB")
            tile = source.resize((max(64, 1024 // repeats),) * 2, Image.Resampling.LANCZOS)
            atlas = Image.new("RGB", (tile.width * repeats, tile.height * repeats))
            for x in range(repeats):
                for y in range(repeats):
                    atlas.paste(tile, (x * tile.width, y * tile.height))
            texture = (ASSETS / f"{name}.jpg").as_posix()
            atlas.save(PROJECT / texture, quality=90)
        write_json(ASSETS / f"{name}.mat", {
            "Properties": {"bTwoSided": False, "bRenderBeforeDOF": False},
            "MaterialDomain": "Surface", "BlendMode": "Opaque", "ShadingModel": "Unlit",
            "BaseColor": vec(rgba(color), "XYZW"), "SpecularColor": vec((0, 0, 0)),
            "Shininess": 1, "Metallic": 0, "Roughness": 1, "EmissiveIntensity": 0,
            "SamplerState": "LinearWrap", "BlendState": "Opaque", "PSOType": 0,
            "Textures": [texture, ""],
        })


class Layout:
    def __init__(self):
        self.scene = Campus()
        self.solids = []

    def object(self, name, folder):
        root = scene_component("USceneComponent", "DefaultSceneRoot")
        entry = actor("AActor", self.scene._name(name), folder, [root])
        self.scene.actors.append(entry)
        return entry

    def part(self, obj, name, center, size, surface, *, mesh="Cube", block=False, rotation=(0, 0, 0)):
        # Built-in cube side is one metre, sphere/cylinder diameter is two.
        width, length, height = size
        if mesh != "Cube":
            width, length = width / 2, length / 2
        if mesh == "Sphere":
            height /= 2
        component = scene_component(
            "UStaticMeshComponent", name, engine_point(center), rotation, (length, width, height),
            parent="DefaultSceneRoot", StaticMesh=mesh, bBlockComponent=block,
            bGenerateOverlapEvents=False, bCastShadow=False, bReceiveShadow=False)
        component["OverrideMaterials"] = [{"Asset": (ASSETS / f"{surface}.mat").as_posix()}]
        obj["Components"].append(component)
        if block:
            obj["Properties"]["bActorEnableCollision"] = True
            self.solids.append((obj["Name"], center, size))

    def slab(self, obj, name, bounds, top, surface, *, thickness=.32, block=True):
        x0, x1, y0, y1 = bounds
        self.part(obj, name, ((x0+x1)/2, (y0+y1)/2, top-thickness/2),
                  (x1-x0, y1-y0, thickness), surface, block=block)

    def solid(self, obj, name, bounds, low, high, surface="Facade"):
        self.slab(obj, name, bounds, high, surface, thickness=high-low)

    def stripe(self, obj, name, start, end, z, width, surface="White"):
        x, y = start
        dx, dy = end[0]-x, end[1]-y
        self.part(obj, name, (x+dx/2, y+dy/2, z), (width, hypot(dx, dy), .012),
                  surface, rotation=(0, degrees(atan2(dx, dy)), 0))

    def stairs(self, name, x0, x1, y0, y1, bottom, top, count):
        obj = self.object(name, "03 Exterior routes")
        for i in range(count):
            a = y0 + (y1-y0)*i/count
            b = y0 + (y1-y0)*(i+1)/count
            z = bottom+(top-bottom)*(i+1)/count
            self.solid(obj, f"Tread_{i+1:02}", (x0,x1,min(a,b),max(a,b)), min(bottom,top)-.2, z, "Concrete")
        return obj


def terrain(layout):
    for label, bounds, top, surface in (
        ("West meadow", (-68,-33,-70,78), GROUND-.04, "Grass"),
        ("East meadow", (33,85,-70,78), GROUND-.04, "Grass"),
        ("North meadow", (-33,33,70.7,78), GROUND-.04, "Grass"),
        ("South grounds", (-68,85,-123,-70), GROUND-.04, "Grass"),
        ("Forecourt", (-33,33,-70,-56), GROUND, "Paving"),
        ("Front foundations", (-33,33,-56,-43.1), GROUND, "Concrete"),
        ("West connection", (-33,-17,-43.1,10.7), GROUND, "Paving"),
        ("East connection", (13,33,-43.1,10.7), GROUND, "Paving"),
        ("Dormitory grounds", (-33,33,10.7,70.7), GROUND, "Paving"),
    ):
        obj = layout.object(label, "01 Ground")
        layout.slab(obj, "Surface", bounds, top, surface, thickness=1.15)
    obj = layout.object("Education lower courtyard", "01 Ground")
    layout.slab(obj, "Paving", (-17,13,-43.1,10.7), COURT, "Paving", thickness=.8)
    for name, bounds in (("West wall",(-17.23,-17,-43.1,10.7)), ("East wall",(13,13.23,-43.1,10.7)),
                         ("Street wall",(-17,13,-43.33,-43.1)), ("Dorm wall",(-17,13,10.7,10.93))):
        layout.solid(obj, name, bounds, COURT, GROUND, "Concrete")


def buildings(layout):
    base = "02 Buildings/Education"
    for name, bounds in (
        ("West wing",(-33,-17,-56,0)), ("East wing",(20.08,33,-56,0)),
        ("Street west return",(-17,4.8,-56,-43.1)),
    ):
        obj = layout.object(name, base)
        layout.solid(obj, "Block", bounds, GROUND, 7.1)
    for name,bounds in (
        ("Street upper bridge",(-33,33,-56,-43.1)), ("Dorm-facing upper bridge",(-33,33,-12.9,0)),
        ("West upper wing",(-33,-20,-43.1,-12.9)), ("East upper wing",(20,33,-43.1,-12.9)),
    ):
        obj = layout.object(name, base)
        layout.solid(obj, "Block", bounds, 7.1, 14.2)
        layout.slab(obj, "Roof cap", bounds, 14.38, "Concrete", thickness=.17)

    obj = layout.object("Main entrance outdoor lobby", base)
    layout.slab(obj, "Stone floor", (4.8,20.08,-56,-43.1), -.15, "Paving")
    layout.part(obj, "Front round pier", (12.55,-55.57,3.45), (.72,.72,7.2), "Concrete", mesh="Cylinder", block=True)
    for i, x in enumerate((-13.9,-6.75,5.38)):
        for j, y in enumerate((-.68,-12.42)):
            pier = layout.object(f"Garden bridge pier {i+1}-{j+1}", base)
            layout.part(pier, "Round column", (x,y,(COURT+7.1)/2), (.84,.84,7.1-COURT), "Concrete", mesh="Cylinder", block=True)

    obj = layout.object("Open east terrace", base)
    layout.slab(obj, "Terrace floor", (9.5,20.08,-43.1,-10.5), -.15, "Paving")
    # Rails stay off the stair entrance and leave the lobby's east exit open.
    for i, (x,y,sx,sy) in enumerate(((-.95,-43.14,11.45,.10),(17.0,-43.14,6.05,.10),
                                     (9.55,-20.0,.10,18.95),(16.3,-10.53,7.45,.10))):
        layout.part(obj, f"Guard_{i}", (x,y,.42), (sx,sy,1.05), "Frame", block=True)
    for name,bounds in (("West residence wing",(-33,-17.8,10.7,70.7)),
                        ("East residence wing",(17.8,33,10.7,70.7)),
                        ("Rear residence wing",(-17.8,17.8,56.6,70.7))):
        obj = layout.object(name, "02 Buildings/Dormitory")
        layout.solid(obj, "Block", bounds, GROUND, 13.4)
        layout.slab(obj, "Roof edge", bounds, 13.58, "Concrete", thickness=.17)

    for name,fixed,start,end,axis,levels,step in (
        ("Education street glazing",-56,-31,31,"x",(1.65,5.12,8.83,12.39),3.1),
        ("Education garden glazing",.0,-31,31,"x",(8.83,12.39),3.1),
        ("Education west outer glazing",-33,-54,-2,"y",(1.65,5.12,8.83,12.39),3.4),
        ("Education east outer glazing",33,-54,-2,"y",(1.65,5.12,8.83,12.39),3.4),
        ("Education west court glazing",-20,-41,-15,"y",(8.83,12.39),2.6),
        ("Education east court glazing",20,-41,-15,"y",(8.83,12.39),2.6),
        ("Education court street glazing",-43.1,-18,18,"x",(8.83,12.39),2.6),
        ("Education court garden glazing",-12.9,-18,18,"x",(8.83,12.39),2.6),
        ("Dorm west court windows",-17.8,13,55,"y",(1.65,5.0,8.35,11.7),3.75),
        ("Dorm east court windows",17.8,13,55,"y",(1.65,5.0,8.35,11.7),3.75),
        ("Dorm west street windows",-33,13,68,"y",(1.65,5.0,8.35,11.7),3.75),
        ("Dorm east street windows",33,13,68,"y",(1.65,5.0,8.35,11.7),3.75),
        ("Dorm rear court windows",56.6,-16,16,"x",(1.65,5.0,8.35,11.7),3.75),
    ):
        for row,z in enumerate(levels):
            obj = layout.object(f"{name} {row+1}", "02 Buildings/Facade details")
            for i in range(int((end-start)/step)+1):
                u=start+i*step
                if name=="Education street glazing" and z<7.1 and 4.0<u<21.0:
                    continue
                pos=(u,fixed,z) if axis=="x" else (fixed,u,z)
                width=1.42 if name.startswith("Dorm") else 1.98
                size=(width,.11,1.25 if name.startswith("Dorm") else 2.19)
                if axis=="y":
                    size=(size[1],size[0],size[2])
                layout.part(obj, f"Pane_{i+1:02}", pos, size, "Glass")

    for i,(x,y,z,swap) in enumerate(((-19.55,-31,8.15,True), (2.8,-13.58,8.15,False),
                                     (12.0,-13.58,11.70,False))):
        obj = layout.object(f"Orange court balcony {i+1}", base)
        w, d = (1.6,8.4) if swap else (8.4,1.6)
        for name,dz,depth,mat in (("Floor",0,.26,"Concrete"),("Open canopy",2.3,.33,"Orange"),
                                  ("Front parapet",.55,.95,"Orange")):
            dx,dy,sx,sy=0,0,w,d
            if name=="Front parapet":
                dx,dy,sx,sy=(.7,0,.16,d) if swap else (0,-.7,w,.16)
            layout.part(obj,name,(x+dx,y+dy,z+dz),(sx,sy,depth),mat)


def routes(layout):
    stair = layout.stairs("Orange education court stair", 7.15, 9.5, -41.0, -26.0, -.15, COURT, 30)
    for i in range(3):
        y=-38.5+5*i
        for side,x in enumerate((7.08,9.57)):
            layout.part(stair, f"Orange_side_{side}_{i}", (x,y,.20-(i+.5)*5/3),
                        (.12,5.28,.64), "Orange", block=True, rotation=(18.435,0,0))
    landing = layout.object("Lobby stair landing", "03 Exterior routes")
    layout.slab(landing,"Top connector",(7.15,9.5,-43.1,-41.0),-.15,"Paving")
    layout.stairs("Dormitory garden approach", -2.8, 2.8, -2.5, 10.7, COURT, GROUND, 29)
    for side, x0, x1 in (("West",-37.35,-12.5),("East",13,37.35)):
        obj=layout.object(f"{side} dormitory garden path", "03 Exterior routes")
        layout.slab(obj,"Cross path",(x0,x1,6.8,10.7),GROUND+.012,"Paving")
        if side == "West":
            layout.solid(obj,"South guard",(-17.25,-12.5,6.79,6.89),GROUND+.012,.82,"Frame")
            layout.solid(obj,"East guard",(-12.55,-12.45,6.79,10.7),GROUND+.012,.82,"Frame")
    for x in (-35.5,35.5):
        obj=layout.object(f"Perimeter walk {x:+g}", "03 Exterior routes")
        layout.slab(obj,"Paving",(x-1.85,x+1.85,-65,70),GROUND,"Paving")


def tree(layout, name, x, y, z, height, folder):
    obj=layout.object(name,folder)
    dia=height*.10
    layout.part(obj,"Trunk",(x,y,z+height*.35),(dia,dia,height*.7),"Bark",mesh="Cylinder",block=True)
    for i,(dx,dy,dz,size) in enumerate(((-.20,.02,.69,.52),(.19,.05,.73,.49),
                                      (.02,-.18,.75,.44),(.02,.06,.89,.49))):
        layout.part(obj,f"Crown_{i+1}",(x+dx*height,y+dy*height,z+dz*height),
                    (size*height,size*height,size*height),"Leaves",mesh="Sphere")


def garden(layout):
    dorm_centres=[]
    for ring in NEST_SIGN_BEDS:
        pts=[nest_sign_point(*p) for p in ring]
        dorm_centres.append(tuple(sum(p[i] for p in pts)/len(pts) for i in (0,1)))
    for name, z, beds in (("Dorm garden",GROUND,dorm_centres),
                          ("Education garden",COURT,[(-10.4,-34),(-9.9,-14.7),(0.6,-22.7),(7.5,-10)])):
        folder=f"04 Gardens/{name}"
        for i,(x,y) in enumerate(beds):
            bed=layout.object(f"{name} planter {i+1}",folder)
            layout.part(bed,"Low concrete edge",(x,y,z+.19),(6.2,6.9,.38),"Concrete",mesh="Cylinder",block=True)
            layout.part(bed,"Planting surface",(x,y,z+.36),(5.87,6.58,.065),"Planting",mesh="Cylinder")
            for j,(dx,dy) in enumerate(((-2.0,.2),(-1.4,1.5),(1.7,-1.3),(.9,-2.1))):
                scrub=layout.object(f"{name} shrub {i+1}-{j+1}",folder)
                layout.part(scrub,"Foliage",(x+dx,y+dy,z+.59),(1.0,1.1,.55),"Shrub",mesh="Sphere")
            tree(layout,f"{name} tree {i+1}",x+.25,y+.55,z+.38,3.05+i*.24,folder)
    for i,(x,y) in enumerate(((-39,-48),(-39,-23),(-39,38),(40,-48),(41,-24),(41,27),
                               (-25,-68),(21,-69),(30,5.2),(-24,5.2))):
        tree(layout,f"Perimeter tree {i+1}",x,y,GROUND,3.1+i%3*.29,"04 Gardens/Perimeter")


def forecourt(layout):
    folder="05 Arrival and sports"
    obj=layout.object("Driveway and arrival loop",folder)
    layout.slab(obj,"Front carriageway",(-29,28,-87,-70),GROUND+.025,"Road")
    layout.slab(obj,"East carriageway",(28,72,-90,-79),GROUND+.025,"Road")
    layout.slab(obj,"Parking carriageway",(43.5,72,-79,-72),GROUND+.025,"Road")
    obj=layout.object("Central arrival island",folder)
    layout.part(obj,"Low ring",(11,-78,GROUND+.17),(15,9.5,.29),"Concrete",mesh="Cylinder",block=True)
    layout.part(obj,"Grassed center",(11,-78,GROUND+.32),(14.4,8.9,.10),"Planting",mesh="Cylinder")
    tree(layout,"Arrival island tree",11,-78,GROUND+.37,3.3,folder)
    left, right=BLUE_ROW[0][0], BLUE_ROW[1][0]
    for i in range(4):
        obj=layout.object(f"Accessible blue bay {i+1}",folder)
        x0,x1=left+(right-left)*i/4,left+(right-left)*(i+1)/4
        layout.slab(obj,"Blue paint and access marking",(x0,x1,-63.18,-58.07),GROUND+.008,
                    "AccessibleBay",thickness=.01,block=False)
    for i,(x,color) in enumerate(((58,"Silver"),(62,"Red"),(67,"White"))):
        obj=layout.object(f"Parked car {i+1}",folder)
        y=-75.3
        layout.part(obj,"Body",(x,y,.28),(1.85,4.12,.65),color,block=True)
        layout.part(obj,"Cabin",(x,y+.19,.81),(1.58,2.02,.52),"Glass")
        layout.part(obj,"Roof",(x,y+.19,1.08),(1.45,1.72,.13),color)
        for side,dx in enumerate((-.92,.92)):
            for j,dy in enumerate((-1.26,1.25)):
                layout.part(obj,f"Wheel_{side}_{j}",(x+dx,y+dy,.075),(.66,.66,.22),
                            "Rubber",mesh="Cylinder",rotation=(0,0,90))

    left,front=guide_point(131,594)
    right,back=guide_point(199,446)
    obj=layout.object("Blue basketball court",folder)
    layout.slab(obj,"Court slab",(left,right,front,back),GROUND+.045,"CourtBlue")
    a,b,c,d=left+.75,right-.75,front+.85,back-.85
    points=((a,c),(b,c),(b,d),(a,d),(a,c))
    for i,(p,q) in enumerate(zip(points,points[1:])):
        layout.stripe(obj,f"Court boundary {i}",p,q,GROUND+.058,.08)
    layout.stripe(obj,"Center line",(a,(c+d)/2),(b,(c+d)/2),GROUND+.058,.08)
    for i,y in enumerate((c+.38,d-.38)):
        post=layout.object(f"Basketball goal {i+1}",folder)
        x=(a+b)/2
        layout.part(post,"Post",(x,y,1.37),(.20,.20,3.15),"Frame",mesh="Cylinder",block=True)
        layout.part(post,"Backboard",(x,y+(.48 if i==0 else -.48),2.98),(1.62,.105,.88),"White")


def round_collision_asset(path=ROUND_COLLISION, aspect=1.0):
    segments=20
    ring=[(cos(2*pi*i/segments),sin(2*pi*i/segments)) for i in range(segments+1)]
    lines=["o RoundCylinder"]
    for z in (-.5,.5):
        lines.extend(f"v {y*aspect:.7f} {z:.7f} {-x:.7f}" for x,y in ring)
    for v in (0,1):
        lines.extend(f"vt {i/segments:.7f} {v}" for i in range(segments+1))
    lines.extend(f"vt {(.5+.5*x):.7f} {(.5-.5*y):.7f}" for x,y in ring)
    offset=segments+1
    for i in range(1,segments+1):
        face=(i,i+offset,i+1+offset,i+1)
        lines.append("f "+" ".join(f"{j}/{j}" for j in face))
    for indexes,base in ((range(1,segments+1),0),(range(segments,0,-1),offset)):
        lines.append("f "+" ".join(f"{base+i}/{2*offset+i}" for i in indexes))
    write(path,"\n".join(lines)+"\n")
    boxes=[]
    for i in range(17):
        a, b = ((-7.4+14.8*j/17)/7.5 for j in (i,i+1))
        boxes.append({"Center":vec((0,(a+b)*aspect/2,0)), "Rotation":vec((0,0,0),("Pitch","Yaw","Roll")),
                      "X":round(1.97*sqrt(1-max(abs(a),abs(b))**2),6), "Y":round((b-a)*aspect,6), "Z":1.0})
    # Match every edge of the rendered 20-sided cylinder. Keep the interior
    # fill and angle each perimeter box along its corresponding chord.
    rim=[(x,y*aspect) for x,y in ring]
    depth=min(1,aspect)*.27
    for (x0,y0),(x1,y1) in zip(rim,rim[1:]):
        dx,dy=x1-x0,y1-y0
        length=hypot(dx,dy)
        boxes.append({
            "Center":vec(((x0+x1)/2-dy*depth/(2*length),(y0+y1)/2+dx*depth/(2*length),0)),
            "Rotation":vec((0,degrees(atan2(dy,dx)),0),("Pitch","Yaw","Roll")),
            "X":round(length,6),"Y":round(depth,6),"Z":1.0,
        })
    write_json(Path(str(path)+".bodysetup"), {
        "Properties":{}, "BoneName":"", "PhysicsType":0, "bOverrideMass":False, "MassInKgOverride":0,
        "Friction":.5, "Restitution":.1, "SphereElems":[], "BoxElems":boxes, "SphylElems":[],
    })


def update_round_collisions(actors):
    count=0
    written=set()
    for obj in actors:
        components=obj["Components"]
        for comp in components:
            props=comp["Properties"]
            if props.get("StaticMesh") not in ("Cylinder", ROUND_COLLISION.as_posix()):
                continue
            scale=props["Transform"]["Scale"]
            aspect=round(scale["Y"]/scale["X"],6)
            path=ROUND_COLLISION if aspect==1 else ROUND_COLLISION.with_stem(f"RoundCylinder_{aspect:.6f}")
            if path not in written:
                round_collision_asset(path,aspect)
                written.add(path)
            scale["Y"]=scale["X"]
            props["StaticMesh"]=path.as_posix()
            count+=1
    return count


ROUTE_CHECKS = (
    ("Front entrance west opening", (8.5,-62), (8.5,-44), GROUND, -.15),
    ("Front entrance east opening", (16.0,-61), (16.0,-44), GROUND, -.15),
    ("Exterior west side", (-35.5,-56), (-35.5,16), GROUND, GROUND),
    ("Exterior east side", (35.5,-56), (35.5,18), GROUND, GROUND),
    ("West side to dorm garden", (-35.5,8.6), (-15.0,8.6), GROUND, GROUND+.012),
    ("West entrance into dorm garden", (-15.0,8.6), (-15.0,12.5), GROUND+.012, GROUND),
    ("East side to dorm garden", (35.5,8.6), (15.0,8.6), GROUND, GROUND+.012),
    ("East entrance into dorm garden", (15.0,8.6), (15.0,12.5), GROUND+.012, GROUND),
    ("Dorm garden from east", (15.0,11.6), (5.0,11.6), GROUND, GROUND),
    ("Education court stair", (8.3,-42.7), (8.3,-25.9), -.15, COURT),
    ("Dorm court stair", (0.0,-3.1), (0.0,11.7), COURT, GROUND),
)


def verify(layout):
    counts=Counter()
    materials_used=set()
    for entry in layout.scene.actors:
        for comp in entry["Components"]:
            if comp["Class"] != "UStaticMeshComponent":
                continue
            mesh=comp["Properties"]["StaticMesh"]
            assert mesh in ("Cube","Cylinder","Sphere"), mesh
            counts[mesh] += 1
            materials_used.add(comp["OverrideMaterials"][0]["Asset"])
    for ref in materials_used:
        mat=json.loads((PROJECT / ref).read_text(encoding="utf-8"))
        assert mat["ShadingModel"] == "Unlit", ref
        for texture in filter(None, mat["Textures"]):
            assert (PROJECT / texture).is_file(), texture

    # Check the authored collision boxes before running the engine. Cylinders
    # use conservative enclosing rectangles. Walk a 0.42 m radius at 2 m height.
    for label, a, b, start_z, end_z in ROUTE_CHECKS:
        delta=(b[0]-a[0],b[1]-a[1])
        steps=max(1,round(hypot(*delta)/.08))
        last=start_z
        for i in range(steps+1):
            x,y=(a[k]+delta[k]*i/steps for k in (0,1))
            spans=[(name,z-h/2,z+h/2,abs(x-u)<=w/2+1e-6 and abs(y-v)<=l/2+1e-6)
                   for name,(u,v,z),(w,l,h) in layout.solids
                   if abs(x-u)<w/2+.42 and abs(y-v)<l/2+.42]
            floor=max((top for _,_,top,center in spans if center and top<=last+.30),default=-1000)
            assert abs(floor-last)<.35, (label,"floor gap",x,y,last,floor)
            for name,low,top,_ in spans:
                assert low>=floor+2.0 or top<=floor+.30, (label,"blocked",name,x,y,floor)
            last=floor
        assert abs(last-end_z)<.12, (label,last,end_z)
    return counts


def build():
    materials()
    round_collision_asset()
    layout=Layout()
    for place in (terrain,buildings,routes,garden,forecourt):
        place(layout)
    counts=verify(layout)
    round_count=update_round_collisions(layout.scene.actors)
    for name,eye,aim in (("Primitive campus overview",(-83,-105,95),(0,-1,0)),
                         ("Outdoor lobby",(10,-67,2),(9,-46,1.8)),
                         ("Education courtyard",(14,-41,10),(-3,-16,-3)),
                         ("Dorm garden",(28,4,28),(0,32,0))):
        layout.scene.camera(name,eye,aim,62)
    pos=engine_point((8.5,-61,1.45))
    rotation=look_rotation(pos,engine_point((8.5,-45,1.45)))
    spawn=scene_component("UCapsuleComponent","CapsuleComponent",pos,rotation,
                          bBlockComponent=False,bGenerateOverlapEvents=False)
    layout.scene.actors.append(actor("APlayerStart","PrimitiveCampus_Start","00 Views",[spawn]))
    write_json(SCENE,{"Version":4,"World":{"Properties":{"GameModeOverride":"AGameModeBase"},
                                           "PersistentLevel":{"Actors":layout.scene.actors}}})
    print(f"{SCENE}: {len(layout.scene.actors)} actors, {dict(counts)}, {round_count} round colliders, "
          f"{len(ROUTE_CHECKS)} walk routes verified")


if __name__ == "__main__":
    build()
