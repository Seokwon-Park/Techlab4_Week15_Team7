"""Check B1 garden terraces, steps and doorway junctions in the saved scene."""
from math import ceil,hypot

from check_foundation import Surface


def verify_lower_garden(geometry,elevation):
    def surface(*names,texture=None):
        layer=Surface()
        for name in names:
            mesh,points=geometry[name]
            if texture and (mesh.uv_count!=len(points) or
                            any(s.texture is None or s.texture.name!=texture for s in mesh.materials.values())):
                raise ValueError(f"Missing registered UVs or texture on {name}")
            for face,_ in mesh.faces:
                layer.add((points[face[0]],points[face[i]],points[face[i+1]]) for i in range(1,len(face)-1))
        return layer

    base=surface("Cross_Garden_Exterior_Grade")
    paving=surface("B1_shared_table_court","B1_upper_garden_lane","B1_circular_seating_terrace",
                   "B1_lounge_recess","B1_south_dining_terrace",texture="B1_Square_Paving.png")
    apron=surface("B1_cafeteria_threshold","B1_glazed_foyer_threshold",texture="B1_Square_Paving.png")
    planting=surface(*(f"B1_garden_{i}_planted_soil" for i in range(5,9)))
    tree_well=surface("B1_stair-side_planting_opening")
    for i in range(5,9):
        surface(f"B1_garden_{i}_masonry",texture="B1_Coursed_Stone.png")
    for x,y in ((-14,-16),(7.0,-21.0),(-7.6,-26.0),(-13,-34.0)):
        if planting.height(x,y) is None:
            raise ValueError(f"Traced planting outline missing at {(x,y)}")
    for x,y in ((-8.45,-15.9),(3.5,-16.4),(-4.8,-27.1),(-6.4,-38.4)):
        if planting.height(x,y) is not None or paving.height(x,y) is None:
            raise ValueError(f"B1 seating pocket filled or missing its paving at {(x,y)}")

    steps=[]
    for i in range(1,6):
        _,points=geometry[f"B1_short_garden_stair_{i}"]
        levels=[q[2] for q in points]
        if max(levels)-min(levels)>.001:
            raise ValueError(f"Sloping tread at B1 short garden stair {i}")
        steps.append(max(levels))
    _,lower=geometry["B1_shared_table_court"]
    for high,low in zip(steps,(*steps[1:],lower[0][2])):
        if abs(high-low-.132)>.002:
            raise ValueError(f"B1 short garden stair has a broken level transition: {high} to {low}")
    a,b=geometry["B1_short_garden_stair_1"][1],geometry["B1_short_garden_stair_5"][1]
    for polygon,z in ((a,steps[0]),(b,lower[0][2])):
        if not any((v:=paving.height(x,y)) is not None and abs(v-z)<.002 for x,y,_ in polygon):
            raise ValueError("B1 short garden stair does not meet its landing")

    for x,y,nx,ny in ((12.69,-20.25,-.985,.171),(4.826,-36.865,-.489,.872),(.869,-39.081,-.489,.872)):
        for side in (-.65,0,.65):
            for t in (.025,.55,1.01):
                xx,yy=x+nx*t-ny*side,y+ny*t+nx*side
                z=apron.height(xx,yy)
                grounds=[q for q in (base.height(xx,yy),elevation(xx,yy,1),elevation(xx,yy,2)) if q is not None]
                if z is None or abs(z-(-5.15-.039*t/1.04))>.003 or max(grounds)>z+.01:
                    raise ValueError(f"Garden terrain or finish breaks the doorway approach at {(xx,yy)}")

    # A low garden-side route links the double glass foyer to the food-service
    # door, skirting the outside of the right planting bank and foot of the stair.
    route=((.38,-38.18),(3.10,-34.10),(5.10,-31.70),(5.90,-27.90),(8.15,-25.48),
           (10.35,-24.40),(11.25,-22.95),(11.71,-20.08))
    for a,b in zip(route,route[1:]):
        length=hypot(b[0]-a[0],b[1]-a[1])
        count=ceil(length/.14)
        nx,ny=(a[1]-b[1])/length,(b[0]-a[0])/length
        previous={}
        for i in range(count+1):
            cx,cy=(a[k]+(b[k]-a[k])*i/count for k in range(2))
            for side in (-.45,0,.45):
                x,y=cx+side*nx,cy+side*ny
                levels=[z for z in (base.height(x,y),apron.height(x,y)) if z is not None]
                if not levels or planting.height(x,y) is not None or tree_well.height(x,y) is not None:
                    raise ValueError(f"Missing open garden approach at {(x,y)}")
                current=max(levels)
                if side in previous and abs(current-previous[side])>.10:
                    raise ValueError(f"Unmarked step in B1 garden approach at {(x,y)}")
                previous[side]=current
    print("B1 garden: four planted areas, four seating courts, five 0.132 m rises and three connected threshold aprons")
