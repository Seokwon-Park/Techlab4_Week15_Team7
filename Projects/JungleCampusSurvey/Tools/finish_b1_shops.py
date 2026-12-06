"""Build the B1 Jungle Step enclosure and shops from the saved Survey blockout."""

from collections import defaultdict
from copy import deepcopy
from pathlib import Path

from hitori_scene import BOX_FACES, actor, cross, rgba, scene_component, sub, unit, vec, write_png
from restore_nest_planting import PROJECT, SCENES, dump, read_json, sidecar, soil_setup


FOLDER = "Base Camp/00 B1/Retail and Jungle Step"
MODELS = Path("Content/Models/CampusSurvey/B1Retail")
FINISHES = Path("Content/Models/CampusSurvey/Finishes")
STAGE_MATS = Path("Content/Materials/CampusStage")
WOOD = FINISHES/"Wood_AE8864.mat"
PANEL = FINISHES/"Concrete_DBDAD0.mat"
METAL = FINISHES/"CoatedMetal_495351.mat"
PACKAGE = MODELS/"B1_Package_Pattern.mat"
BLOCKOUT_IDS = (4,5,6,7,8,9,11,12,13,14,15)
# Positions and full dimensions of the Survey blockout bounds
# recorded before the first fit-out replaced the user's editing actors.
REFERENCE_BLOCKOUT = {
    4: ((-46.406837, 12.771397, -1.166306), (.362823, 16.128773, 1.582404)),
    5: ((-46.406677, 12.737953, -3.383291), (.362822, 5.688306, 3.599972)),
    6: ((-46.406693, 5.561708, -3.383268), (.362822, 1.629218, 3.599968)),
    7: ((-46.406818, 20.018759, -3.383295), (.362823, 1.629220, 3.599978)),
    8: ((-50.737720, 20.731152, -2.732766), (8.835016, .267455, 4.788507)),
    9: ((-50.737720, 4.630322, -2.732766), (8.835016, .267455, 4.788507)),
    11: ((-47.737682, -2.972339, -2.732766), (1.917797, 4.426379, 4.788507)),
    12: ((-47.024971, -13.199346, -1.107698), (.362823, 16.128773, 1.695021)),
    13: ((-51.065189, -12.715463, -2.732766), (8.440147, 6.462586, 4.788507)),
    14: ((-47.028164, -19.753483, -3.383291), (.362822, 3.003259, 3.599972)),
    15: ((-51.065189, -21.333483, -2.732766), (8.440147, .244396, 4.788507)),
}
SUPERSEDED = {"00_B1_Interior_Detail_-1_-3", "00_B1_Interior_Detail__0_-3",
              "Interior_Door_trim_Detail_-1_-3", "Interior_Door_trim_Detail__0_-3"}
FLOOR, CEILING = -5.15, -.28
COLORS = ("#E16C5A","#D18F43","#E1CA65","#72AB72","#3D9D9E","#5D86BA","#9D73B0",
          "#D78E9F","#EDE2BD","#496C83","#C8D78A","#8C644F")


def shade(path, tint=None):
    return path, tint


def binding(path, tint):
    if tint is None:
        return {"Asset": path.as_posix()}
    return {"Base":path.as_posix(),"Overrides":{"VectorParameterValues":[{"Name":"BaseColor",
              "Value":vec(rgba(tint),"XYZW")}],"ScalarParameterValues":[],"TextureParameterValues":[]}}


class Model:
    def __init__(self, name, group):
        self.name, self.group = name, group
        self.parts=[]

    def block(self,x,y,z,dx,dy,dz,finish,*,solid=False):
        assert min(dx,dy,dz)>0
        self.parts.append(((x,y,z),(dx,dy,dz),finish,solid))

    def span(self,x0,x1,y0,y1,z0,z1,finish,*,solid=False):
        self.block((x0+x1)/2,(y0+y1)/2,(z0+z1)/2,x1-x0,y1-y0,z1-z0,finish,solid=solid)

    def export(self, suffix="_Fitted"):
        assert self.parts
        origin=self.parts[0][0]
        path=MODELS/(self.name+suffix+".obj")
        vs,uvs,normals,boxes=[],[],[],[]
        slots=defaultdict(list)
        for center,size,finish,solid in self.parts:
            x,y,z=(a-b for a,b in zip(center,origin))
            a,b,c=(v/2 for v in size)
            first=len(vs)+1
            corner=((-a,-b),(a,-b),(a,b),(-a,b))
            raw=[(y+dy,z+dz,-x-dx) for dz in (-c,c) for dx,dy in corner]
            vs.extend("v %.6f %.6f %.6f" % p for p in raw)
            for indices in BOX_FACES:
                face=tuple(reversed(indices))
                p,q,r=(raw[i] for i in face[:3]); n=unit(cross(sub(q,p),sub(r,p)))
                normals.append("vn %.6f %.6f %.6f" % n)
                normal=len(normals)
                axis=max(range(3),key=lambda i:abs(n[i]))
                u,v=((2,1),(0,2),(0,1))[axis]
                tokens=[]
                for i in face:
                    if finish[0]==PACKAGE:
                        tex=((raw[i][u]-min(raw[t][u] for t in face))/(max(raw[t][u] for t in face)-min(raw[t][u] for t in face)),
                             (raw[i][v]-min(raw[t][v] for t in face))/(max(raw[t][v] for t in face)-min(raw[t][v] for t in face)))
                    else:
                        tex=(raw[i][u]*.8,raw[i][v]*.8)
                    uvs.append("vt %.6f %.6f" % tex)
                    tokens.append(f"{first+i}/{len(uvs)}/{normal}")
                slots[finish].append("f "+" ".join(tokens))
            if solid:
                boxes.append({"Center":vec((x,y,z)),"Rotation":vec((0,0,0),("Pitch","Yaw","Roll")),**vec(size)})

        lines=["mtllib "+path.with_suffix(".mtl").name,"o "+self.name,*vs,*uvs,*normals]
        materials=[]
        for i,faces in enumerate(slots.values()):
            m=f"Finish_{i:02d}"
            lines.extend(("usemtl "+m,*faces))
            materials.extend(("newmtl "+m,"Kd 1 1 1","d 1",""))
        (PROJECT/path).write_text("\n".join(lines)+"\n",encoding="ascii",newline="\n")
        (PROJECT/path.with_suffix(".mtl")).write_text("\n".join(materials),encoding="ascii",newline="\n")
        if boxes:
            dump(sidecar(PROJECT/path),soil_setup(boxes))
        comp=scene_component("UStaticMeshComponent","UStaticMeshComponent",parent="DefaultSceneRoot",
                             StaticMesh=path.as_posix(),bBlockComponent=bool(boxes),
                             bCastShadow=True,bReceiveShadow=True,bGenerateOverlapEvents=False,bSimulatePhysics=False)
        a=actor("AStaticMeshActor",self.name,f"{FOLDER}/{self.group}",
                [scene_component("USceneComponent","DefaultSceneRoot",origin),comp],bool(boxes))
        return a, list(slots)


def enclosure(blockout):
    wood=shade(WOOD)
    wall=shade(PANEL)
    model=Model("B1_Jungle_Step_Wood_Enclosure","Jungle Step")
    bounds={n:tuple((a-b/2,a+b/2) for a,b in zip(c,size)) for n,(c,size) in blockout.items()}
    for n in range(4,10):
        x,y,z=bounds[n]
        # The three piers overlap the timber header as laid out. End their
        # upper faces at the header so the shared wall face cannot flicker.
        if n in (5,6,7):
            x,z=bounds[4][0],(min(FLOOR,z[0]),bounds[4][2][0])
        model.span(*x,*y,*z,wood,solid=True)

    retail=Model("B1_Coffee_and_Mart_Walls","Storefront")
    storefront_x=bounds[12][0][1]
    cafe=(bounds[13][1][1],bounds[11][1][0])
    mart=(bounds[14][1][1],bounds[13][1][0])
    door_z=bounds[12][2][0]
    for n in (11,12,13,14,15):
        x,y,z=bounds[n]
        if n in (11,13,14,15):
            z=(min(FLOOR,z[0]),z[1])
        if n==14:
            x,z=bounds[12][0],(z[0],door_z)
        retail.span(*x,*y,*z,wall,solid=True)
    back=bounds[13][0][0]
    separator=bounds[13][1][0]

    trim=Model("B1_Retail_Door_Frames","Storefront")
    for a,b,label in ((*cafe,"Cafe"),(*mart,"Mart")):
        metal=shade(METAL,"#24292A" if label=="Cafe" else "#545957")
        for y in (a+.022,b-.022):
            trim.block(storefront_x-.12,y,(FLOOR+door_z)/2,.30,.044,door_z-FLOOR,metal)
        trim.block(storefront_x-.12,(a+b)/2,door_z-.026,.30,b-a,.052,metal)
        trim.block(storefront_x+.024,(a+b)/2,door_z+.27,.05,min(1.55,b-a),.34,
                   shade(PANEL,"#41413C" if label=="Cafe" else "#715195"))
    return (model,retail,trim),storefront_x,back,separator,cafe,mart,door_z


def cafe_interior(front,back,cafe):
    furniture=Model("B1_Coffee_Counter_and_Display","Coffee shop")
    details=Model("B1_Coffee_Equipment_and_Menu","Coffee shop")
    wood=shade(WOOD)
    stone=shade(PANEL,"#E2CFAD")
    steel=shade(METAL,"#A9B3B4")
    dark=shade(METAL,"#2D3737")
    middle=sum(cafe)/2
    bread_y=cafe[1]-.56  # Left when entering and looking into the room along -X.
    fridge_y=cafe[0]+.43
    furniture.block(back+1.08,middle,FLOOR+.51,.99,2.79,1.02,wood,solid=True)
    furniture.block(back+1.08,middle,FLOOR+1.05,1.07,2.86,.12,stone)
    furniture.block(front-3.18,bread_y,FLOOR+.47,3.8,1.03,.94,wood,solid=True)
    furniture.block(front-3.18,bread_y,FLOOR+.97,3.92,1.09,.095,stone)
    for j in range(4):
        x=front-4.57+j*.83
        details.block(x,bread_y,FLOOR+1.035,.52,.55,.034,dark)
        for k in range(3):
            details.block(x-.15+.15*k,bread_y,FLOOR+1.092,.09,.13,.081,shade(WOOD,"#BD905D"))
    for y in (middle-.80,middle-.38):
        details.block(back+1.13,y,FLOOR+1.36,.47,.34,.49,steel)
        details.block(back+1.38,y,FLOOR+1.46,.032,.29,.13,dark)
    details.block(back+1.41,middle+.81,FLOOR+1.32,.40,.46,.34,dark)
    details.block(back+1.62,middle+.81,FLOOR+1.35,.026,.37,.23,shade(PANEL,"#598895"))
    for j in range(2):
        y=middle-.72+j*1.43
        details.block(back+.27,y,FLOOR+2.47,.09,1.25,.62,dark)
        details.block(back+.324,y,FLOOR+2.47,.022,1.14,.52,shade(PANEL,"#9CC6DA"))
        for k in range(4):
            details.block(back+.34,y-.25,FLOOR+2.58-.085*k,.012,.49,.018,shade(METAL,"#516E76"))
    furniture.block(front-2.75,fridge_y,FLOOR+1.03,2.32,.74,2.06,dark,solid=True)
    for j in range(3):
        x=front-3.53+j*.77
        details.block(x,fridge_y+.38,FLOOR+1.12,.72,.03,1.56,shade(PANEL,"#718D94"))
        for z in (.69,1.06,1.45):
            details.block(x,fridge_y+.40,FLOOR+z,.70,.023,.032,steel)
    return furniture,details


def mart_interior(front,back,separator,*,units=False):
    furniture=Model("B1_Mart_Shelves_and_Checkout","Convenience store")
    products=Model("B1_Mart_Packaged_Goods","Convenience store")
    fixtures=[]
    gray=shade(METAL,"#505353")
    white=shade(PANEL,"#F0E8D9")
    violet=shade(PANEL,"#76558D")
    shelves=(
        (front-3.45,-20.72,4.95,.55,1.95),
        (front-4.28,separator-.45,4.00,.55,1.95),
        (front-4.48,-18.25,2.54,.80,1.51),
    )
    for j,(x,y,long,depth,height) in enumerate(shelves):
        if units:
            furniture=products=Model(("B1_Mart_West_Rack","B1_Mart_East_Rack","B1_Mart_Center_Rack")[j],"Convenience store")
            fixtures.append(furniture)
        furniture.block(x,y,FLOOR+.08,long,depth,.16,gray,solid=True)
        island=j==2
        faces=(-1,1) if island else ((1,) if j==0 else (-1,))
        back_y=y if island else y-faces[0]*(depth/2-.046)
        furniture.block(x,back_y,FLOOR+height/2,long,.088,height,white,solid=True)
        for end in ((-1,) if island else (-1,1)):
            furniture.block(x+end*(long-.045)/2,y,FLOOR+height/2,.047,depth,height,gray,solid=True)
        for row in range(4):
            z=FLOOR+.27+row*.35
            furniture.block(x,y,z,long,depth,.049,white,solid=True)
            count=int(long/.25)
            for face in faces:
                furniture.block(x,y+face*(depth/2-.016),z+.029,long,.028,.028,violet)
                stock_y=y+face*.22 if island else y
                for k in range(count):
                    item_height=.15+.025*((k+3*row)%5)
                    width=.12+.026*((k+j)%4)
                    if (k+2*row+j)%9==0:
                        continue
                    px=x-long/2+.15+k*.245
                    color=COLORS[(3*k+row+2*j+face)%len(COLORS)]
                    products.block(px,stock_y,z+.027+item_height/2,width,.16,item_height,shade(PACKAGE,color))
            if island:
                # A shallow display faces the door. Keep the endcap within
                # the rack's width so it does not constrict either aisle.
                end_x=x+long/2+.09
                furniture.block(end_x,y,z,.18,depth-.04,.049,white,solid=True)
                furniture.block(end_x+.077,y,z+.027,.025,depth-.04,.031,violet)
                for k in range(4):
                    products.block(end_x,y-.27+.18*k,z+.13,.13,.14,.21,
                                   shade(PACKAGE,COLORS[(k+row*3)%len(COLORS)]))
    if units:
        furniture=Model("B1_Mart_Checkout","Convenience store")
        fixtures.append(furniture)
    furniture.block(front-1.45,-19.10,FLOOR+.51,1.47,1.20,1.02,white,solid=True)
    furniture.block(front-1.45,-19.10,FLOOR+1.05,1.55,1.23,.10,gray)
    furniture.block(front-1.47,-19.17,FLOOR+1.31,.18,.43,.38,gray)
    furniture.block(front-1.37,-19.17,FLOOR+1.33,.03,.34,.27,shade(PANEL,"#82999C"))
    for j in range(4):
        if units:
            furniture=products=Model(f"B1_Mart_Cooler_{j+1}","Convenience store")
            fixtures.append(furniture)
        y=-20.40+j*1.19
        furniture.block(back+.48,y,FLOOR+1.0,.80,1.13,2.0,gray,solid=True)
        furniture.block(back+.90,y,FLOOR+1.04,.028,1.03,1.52,shade(PANEL,"#778C93"))
        for row in range(4):
            z=FLOOR+.48+row*.33
            furniture.block(back+.923,y,z,.02,.98,.024,white)
            for k in range(5):
                h=.15+.02*((j+row+k)%3)
                products.block(back+.964,y-.39+.195*k,z+.014+h/2,.077,.115,h,shade(PACKAGE,COLORS[(k+row*2+j)%len(COLORS)]))
    return tuple(fixtures) if units else (furniture,products)


def package_material():
    # One low-contrast print atlas for every package. Per-slot material
    # instance colors distinguish the goods without extra color textures.
    pixels=bytes(v for y in range(64) for x in range(64) for v in (239+(3 if (x+y)%20<4 else 0)
                 +(7 if 14<x<50 and 18<y<45 else 0)-(8 if 20<x<44 and y in (23,24,32,33,36) else 0),)*3)
    texture=MODELS/"B1_Package_Pattern.png"
    write_png(PROJECT/texture,64,64,pixels)
    data=read_json(PROJECT/PANEL)
    data.update(BaseColor=vec((1,1,1,1),"XYZW"),Textures=[texture.as_posix(),""],Roughness=.79,
                SamplerState="LinearWrap")
    dump(PROJECT/PACKAGE,data)


def sign(label,loc):
    return actor("AActor",f"B1_{label}_Sign",f"{FOLDER}/Storefront",
                 [scene_component("USceneComponent","DefaultSceneRoot",loc),
                  scene_component("UTextRenderComponent","Text",parent="DefaultSceneRoot",Text=label,
                                  Font="Engine/Fonts/CookieRun.json",TextSize=.225,bBlockComponent=False)],False)


def main():
    docs={n:read_json(PROJECT/f"Content/Scenes/Test_C_Campus_{n}.scene") for n in SCENES}
    scenes={name:{a["Name"]:a for a in d["World"]["PersistentLevel"]["Actors"]} for name,d in docs.items()}
    survey=scenes["Survey"]
    names={f"AStaticMeshActor_{n}" for n in BLOCKOUT_IDS}
    use_saved_blockout=names<=survey.keys()
    assert use_saved_blockout or "B1_Coffee_and_Mart_Walls" in survey, "Expected the Survey retail layout"
    blockout=REFERENCE_BLOCKOUT.copy()
    if use_saved_blockout:
        for n in BLOCKOUT_IDS:
            source=survey[f"AStaticMeshActor_{n}"]
            assert any(c["Properties"].get("StaticMesh")=="Cube" for c in source["Components"])
            tr=source["Components"][0]["Properties"]["Transform"]
            assert not any(tr["Rotation"].values())
            blockout[n]=tuple(tr["Location"][k] for k in "XYZ"),tuple(tr["Scale"][k] for k in "XYZ")

    (PROJECT/MODELS).mkdir(parents=True,exist_ok=True)
    package_material()
    walls,front,back,separator,cafe,mart,door_z=enclosure(blockout)
    models=(*walls,*cafe_interior(front,back,cafe),*mart_interior(front,back,separator,units=True))
    exported=[model.export() for model in models]
    signs=[sign(label,(front+.053,(a+b)/2-.43,door_z+.26)) for (a,b),label in ((cafe,"COFFEE"),(mart,"MART"))]
    generated={model.name for model in models}|{a["Name"] for a in signs}|{"B1_Mart_Shelves_and_Checkout","B1_Mart_Packaged_Goods"}

    def unlit(path):
        out=STAGE_MATS/("Unlit_"+path.name)
        if not (PROJECT/out).exists():
            data=read_json(PROJECT/path)
            data["ShadingModel"]="Unlit"
            if len(data["Textures"])>1:
                data["Textures"][1]=""
            dump(PROJECT/out,data)
        return out

    for name,d in docs.items():
        level=d["World"]["PersistentLevel"]
        actors=[a for a in level["Actors"] if a["Name"] not in SUPERSEDED|generated
                and not (name=="Survey" and use_saved_blockout and a["Name"] in names)]
        for template,slots in exported:
            a=deepcopy(template)
            a["Components"][1]["OverrideMaterials"]=[{}]+[binding(unlit(path) if name in ("Stage05","Stage06") else path,tint)
                                                           for path,tint in slots]
            actors.append(a)
        actors.extend(deepcopy(signs))
        level["Actors"]=actors
        dump(PROJECT/f"Content/Scenes/Test_C_Campus_{name}.scene",d)
        print(name,len(exported),"retail meshes",len(signs),"signs")


if __name__=="__main__":
    main()
