"""The three open, sheet-metal balconies visible in the BASE courtyard."""
from math import cos, hypot, pi, sin

from PIL import Image, ImageDraw, PngImagePlugin


# (storey, facade y, plan-centre x, width, outward projection). The drone
# photograph fixes the northern pair one floor apart; the miniature at 71.8
# seconds and walk at 93.5 seconds show the single opposing assembly.
BALCONIES = ((3,-12.9,-7.05,7.10,1.47),
             (4,-12.9, 7.95,10.90,1.47),
             (3,-43.1,-6.5,9.38,1.46))
BACK_GLASS = "#536772A3"
TEXTURE = "Base_Balcony_Folded_Metal.png"
PAINT_TEXTURE = "Base_Balcony_Orange_Paint.png"


def write_metal_texture(assets):
    paint_metadata=PngImagePlugin.PngInfo()
    paint_metadata.add(b"sRGB",b"\x00")
    Image.new("RGB",(8,8),"#CD7B3B").save(assets/PAINT_TEXTURE,pnginfo=paint_metadata)
    # A solid-backed perforated facing. The distant silhouette stays
    # continuous, while the dense punched pattern reads in the 113 s view.
    image = Image.new("RGB",(2048,256),(195,108,43))
    draw = ImageDraw.Draw(image)
    for row,y in enumerate(range(-5,262,7)):
        for x in range((row%2)*3-7,2054,7):
            draw.ellipse((x,y,x+2,y+3),fill=(121,68,36))
    for x in range(0,2048,171):
        draw.line((x,0,x,255),fill=(154,87,38))
    image.save(assets/TEXTURE)


def front_curve(edge, depth, radius):
    """Open U-shaped outer edge, left to right, with both tails on the wall."""
    points=[edge.at(0,0)]
    for centre,start in ((radius,pi),(edge.length-radius,pi/2)):
        for i in range(9):
            angle=start-i*pi/16
            points.append(edge.at(centre+radius*cos(angle),-(depth-radius+radius*sin(angle))))
    return [*points,edge.at(edge.length,0)]


def build(building, edge, depth, tag):
    from base import Line, terrace_face_cells

    scene,z = building.scene,building.z
    section = "Open courtyard balconies/"+tag
    folder = building.folder(section)
    radius=.70
    outer=front_curve(edge,depth,radius)
    inner=front_curve(edge.section(.095,edge.length-.095),depth-.095,radius-.095)
    canopy=front_curve(edge.section(-.045,edge.length+.045),depth+.045,radius+.045)

    def plate(name,ring,bottom,top,color,texture=None):
        n=len(ring)
        vertices=[(x,y,z+h) for h in (bottom,top) for x,y in ring]
        faces=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]
        faces.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
        uvs=[(.1*x+.02*h,.1*y+.03*h) for x,y,h in vertices] if texture else None
        scene.mesh(tag+" "+name,vertices,faces,color,folder,collision=False,texture=texture,uvs=uvs)

    plate("orange soffit",outer,-.53,-.035,"#FFFFFF",PAINT_TEXTURE)
    plate("recessed floor",inner,-.035,.014,"#81756A")
    _,strips=terrace_face_cells(outer)
    scene.floor_colliders(strips,z-.53,z+.014,folder)
    plate("orange canopy",canopy,2.53,3.09,"#FFFFFF",PAINT_TEXTURE)

    # A slim folded hollow perimeter leaves a usable floor from the window
    # to the parapet. There is no pane or high screen on the outside edge.
    n=len(outer)
    # The folded guard starts at the top of the painted soffit. Sharing
    # their vertical outer faces produced speckled triangles at its ends.
    vertices=[(x,y,z+h) for ring,h in ((outer,-.035),(outer,1.12),(inner,1.12),(inner,-.035))
              for x,y in ring]
    distances=[0.]
    for a,b in zip(outer,outer[1:]):
        distances.append(distances[-1]+hypot(b[0]-a[0],b[1]-a[1]))
    uvs=[(s/distances[-1],t) for t in (0.,1.,1.,0.) for s in distances]
    faces=[]
    for i,(a,b) in enumerate(zip(outer,outer[1:])):
        for layer in range(3):
            j,k=layer*n,((layer+1)%4)*n
            faces.append((j+i,j+i+1,k+i+1,k+i))
        wall=Line(a,b)
        mx,my=wall.at(wall.length/2,.0475)
        scene.collider((mx,my,z+.56),(wall.length,.095,1.12),wall.yaw,folder)
    faces.extend(((0,n,2*n,3*n),(n-1,4*n-1,3*n-1,2*n-1)))
    scene.mesh(tag+" folded parapet",vertices,faces,"#FFFFFF",folder,collision=False,
               texture=TEXTURE,uvs=uvs)
    for u in (.37,edge.length-.37):
        x,y=edge.at(u,-depth+.36)
        scene.cyl("Recessed canopy rod",(x,y,z+1.825),(.048,.048,1.41),
                  "#79746B",folder,collision=False)

    building.piece("Balcony lintel",edge,0,edge.length,2.70,3.55,.26,"#DADBD6",section)
    # The rear glass sits in the white elevation. The precise door width
    # and hinge location cannot be recovered in the oblique photograph.
    door=edge.length*.39
    left,right=door-.54,door+.54
    for first,last in ((0.,left),(right,edge.length)):
        building.clear_wall(edge.section(first,last),.025,2.70,section,glass=BACK_GLASS,spacing=1.27)
    opening=edge.section(left,right)
    for u in (0.,opening.length-.04):
        building.piece("Rear doorway jamb",opening,u,u+.04,0,2.27,.09,
                       "#444E50",section,inset=.11)
    building.piece("Rear doorway head",opening,0,opening.length,2.25,2.32,.09,
                   "#444E50",section,inset=.11)
    building.clear_wall(opening,2.32,2.70,section,glass=BACK_GLASS)
