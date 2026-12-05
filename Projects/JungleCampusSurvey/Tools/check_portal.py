"""Independent dimensional checks on the exported street elevation, in plan metres."""
from math import hypot, inf


def verify_balconies(actors,geometry):
    from check_interiors import FaceIndex, CollisionIndex
    from PIL import Image

    placements=(("North_3F",-7.05,-12.9,-1,7.10,7.10),("North_4F",7.95,-12.9,-1,10.65,10.90),
                ("South_3F",-6.5,-43.10,1,7.10,9.38))
    for tag,cx,wall,out,z,width in placements:
        floor=4 if tag.endswith("4F") else 3
        group=f"Base Camp/0{floor} {floor}F"
        lo,hi=sorted((wall-2,wall+2))
        vicinity=[]
        for a in actors:
            name=a["Name"]
            if a["Properties"]["FolderPath"].startswith(group) and name in geometry:
                pts=geometry[name][1]
                if (min(p[0] for p in pts)<cx+5.5 and max(p[0] for p in pts)>cx-5.5
                        and min(p[1] for p in pts)<hi and max(p[1] for p in pts)>lo):
                    vicinity.append(a)
        visuals=FaceIndex(vicinity,geometry,(group,))
        blockers=CollisionIndex([a for a in actors if a["Class"]=="AActor"],geometry,(group,))
        def traced(index,axis,point,a,b):
            return index.hits(axis,point,min(a,b),max(a,b),group)

        for plate_name in ("canopy","soffit"):
            plate=geometry[f"{tag}_balcony_orange_{plate_name}"][0]
            if not plate.uv_count:
                raise ValueError(f"{tag}: {plate_name} lacks paint UVs")
            for mat in plate.materials.values():
                if mat.alpha!=1 or mat.rgb!=(1.,1.,1.) or not mat.texture:
                    raise ValueError(f"{tag}: {plate_name} lacks an opaque, untinted paint texture")
                with Image.open(mat.texture) as swatch:
                    if (swatch.info.get("srgb")!=0 or swatch.mode!="RGB" or
                            swatch.getextrema()!=((205,205),(123,123),(59,59))):
                        raise ValueError(f"{tag}: {plate_name} paint differs from the orange sRGB swatch")
        panel=geometry[tag+"_balcony_folded_parapet"][0]
        if not all(mat.alpha==1 and mat.texture and mat.texture.name=="Base_Balcony_Folded_Metal.png"
                   for mat in panel.materials.values()):
            raise ValueError(f"{tag}: expected a continuous folded metal parapet")
        panel_points=geometry[tag+"_balcony_folded_parapet"][1]
        if abs(min(point[2] for point in panel_points)-(z-.035))>.001:
            raise ValueError(f"{tag}: guard and painted soffit must meet at a single seam")
        for offset_x in (-.37,-.24,0.,.24,.37):
            x=cx+offset_x*width
            for h in (1.35,1.82,2.35):
                for idx in (visuals,blockers):
                    if traced(idx,1,(x,wall,z+h),wall+.04*out,wall+1.70*out):
                        raise ValueError(f"{tag}: obstruction across the open balcony at {x}, z={z+h}")
            for offset in (.25,.8,1.12):
                p=(x,wall+offset*out,z)
                for idx in (visuals,blockers):
                    if not traced(idx,2,p,z-.025,z+.028):
                        raise ValueError(f"{tag}: absent walking floor at {p}")
                for h in (2.53,3.09):
                    if not traced(visuals,2,p,z+h-.008,z+h+.008):
                        raise ValueError(f"{tag}: unclosed canopy at {p}")
                if traced(visuals,2,p,z+.12,z+1.20):
                    raise ValueError(f"{tag}: lower housing fills the usable balcony")
            for idx in (visuals,blockers):
                if not traced(idx,1,(x,wall,z+.72),wall+1.31*out,wall+1.52*out):
                    raise ValueError(f"{tag}: missing metal guard at {x}")
        centre=cx+out*.11*width
        for idx in (visuals,blockers):
            for h in (.48,1.40,2.02):
                if traced(idx,1,(centre,wall,z+h),wall-.35,wall+.15):
                    raise ValueError(f"{tag}: closed rear doorway")
        for dx in (-3.12,2.74):
            if not traced(visuals,1,(cx+dx,wall,z+1.65),wall-.30,wall+.30):
                raise ValueError(f"{tag}: missing rear glazing")
    print("BASE balconies: three staggered open bays, orange canopy and soffit, "
          "metal parapets, walkable floors and rear doorways")


def verify_portal(actors, geometry):
    from check_facade_seams import verify_facade_seams
    verify_facade_seams(actors,geometry)
    verify_balconies(actors,geometry)
    names=[a["Name"] for a in actors if a["Properties"]["FolderPath"].startswith("Base Camp/") and a["Name"] in geometry]
    # Independently rectified EEP_1 / EEP_2 centre lines (66 m external width).
    # Use their mean where the two lines lie within one painted stroke.
    expected={"West":4.80,"East":20.08}
    for side,x in expected.items():
        top_seams = []
        for level in (1,2):
            name=f"Portal_{level}F_{side}"
            _,points=geometry[name]
            xx,yy,zz=zip(*points)
            outer=(max(xx) if side=="West" else min(xx),min(yy))
            if hypot(outer[0]-x,outer[1]+56)>.005:
                raise ValueError(f"Portal {name}: outer corner {outer}")
            z=3.55*(level-1)
            if abs(min(zz)-z)>.005 or abs(max(zz)-z-3.55)>.005:
                raise ValueError(f"Portal {name}: vertical discontinuity")
            top_seams.append(outer)
        error=hypot(top_seams[1][0]-top_seams[0][0],top_seams[1][1]-top_seams[0][1])
        print(f"{side} facade corner: 1F/2F gap {error*1000:.2f} mm, street Y={top_seams[0][1]:.2f}")

    # Check the two levels of the actual curtain wall along the return, even
    # where the interior has a stair opening. A corner post alone cannot pass.
    panes=[]
    solid_faces=[]
    for name in names:
        mesh,points=geometry[name]
        for face,mat in mesh.faces:
            xx,yy,zz=zip(*(points[i] for i in face))
            if max(yy)<-56.01 or min(yy)>-43:
                continue
            if mesh.materials[mat].alpha<.99 and max(xx)-min(xx)<.0001 and max(yy)-min(yy)>.18:
                panes.append((xx[0],min(yy),max(yy),min(zz),max(zz)))
            if max(zz)-min(zz)<.001 and min(yy)<=-50<=max(yy) and min(xx)<=12<=max(xx):
                solid_faces.append((zz[0],name))
    for side,x in expected.items():
        for level in (1,2):
            height=(level-1)*3.55+1.7
            # Mullions interrupt short horizontal intervals; probe windows
            # on six independent transects and allow one jamb at a sample.
            hits=0
            for y in (-54.6,-53.7,-52.6,-51.7,-50.8,-49.4):
                planar=[abs(a-x) for a,b,c,d,e in panes if b<=y<=c and d<height<e]
                hits+=min(planar,default=inf)<.26
            if hits<5:
                raise ValueError(f"Unenclosed {side} return on {level}F: {hits}/6 glass samples")
            print(f"{side} {level}F return glazing: {hits}/6 samples on common facade")
    if any(2.6<z<4.3 for z,_ in solid_faces) or not any(6.4<z<7.2 for z,_ in solid_faces):
        raise ValueError(f"Unexpected double-height portal section: {solid_faces}")
