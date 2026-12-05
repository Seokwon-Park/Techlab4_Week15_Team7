"""Pale stone paving between the NEST wing doors and Base Camp."""
import numpy as np
from PIL import Image


TEXTURE="Garden_Entry_Granite.png"
PROMENADE="Garden_Entry_Brickwork.png"
X0,X1=-44.,35.
Y0,Y1=-4.,14.


def uv(x,y):
    return (x-X0)/(X1-X0),(y-Y0)/(Y1-Y0)


def write_texture(assets):
    # Native static-mesh materials clamp the atlas. Give each stone a
    # world position so a doorstep, a stair riser and the adjoining path
    # have the same scale and can share their finishing material.
    w,h=3072,704
    x=X0+(np.arange(w)+.5)*(X1-X0)/w
    y=Y0+(np.arange(h)[:,None]+.5)*(Y1-Y0)/h
    course=.26
    length=.64
    rows=np.floor((y-Y0)/course).astype(int)
    xp=x-X0+(rows%2)*length*.5
    cols=np.floor(xp/length).astype(int)
    rng=np.random.default_rng(835)
    shade=rng.normal(0,3.0,(int(rows.max())+1,int(cols.max())+1))[rows,cols]
    def seam(d,p,scale):
        return np.clip((.006+.5*scale-abs((d+p*.5)%p-p*.5))/scale,0.,1.)
    seam_mask=np.maximum(seam(y-Y0,course,(Y1-Y0)/h),seam(xp,length,(X1-X0)/w))
    tone=shade+rng.normal(0,2.3,(h,w))-29.*seam_mask
    rgb=np.clip(np.array((192,190,183))+tone[:,:,None],0,255).round().astype('uint8')
    Image.fromarray(rgb).save(assets/TEXTURE,compress_level=4)
    # The 1F landing stones are light granite. Beyond them, the occupied
    # aerial shows a reddish, mottled unit paving with narrow stone bands.
    band=np.minimum.reduce([np.broadcast_to(abs(x-k),tone.shape) for k in (-31.45,-17.45,-10.82,9.63,17.65)])
    dx=(X1-X0)/w
    pale=np.clip((.09-band)/dx,0.,1.)
    rows=np.floor((y-Y0)/.115).astype(int)
    offset=x-X0+.1275*(rows%2)
    ix=np.floor(offset/.255).astype(int)
    tile=rng.uniform(0,1,(rows.max()+1,ix.max()+1))[rows,ix]
    palette=np.array(((142,122,111),(152,132,121),(167,149,138),(140,131,123),(160,142,128)))
    colour=palette[np.minimum((tile*5).astype(int),4)]
    grooves=np.maximum(seam(y-Y0,.115,(Y1-Y0)/h),seam(offset,.255,dx))
    brick=colour+rng.normal(0.,3.,tone.shape)[:,:,None]-grooves[:,:,None]*16
    brick=brick*(1.-pale[:,:,None])+np.array((197,192,181))*pale[:,:,None]
    # A pale apron continues beyond the bottom west nosing in the aerial.
    # Its far edge is partly hidden by vegetation and the camera angle.
    apron=(x>=-11.01)&(x<=-9.58)&(y>=1.14)&(y<=6.50)
    rgb=np.where(apron[:,:,None],rgb,brick)
    Image.fromarray(np.clip(rgb,0,255).round().astype('uint8')).save(assets/PROMENADE,compress_level=4)


def stone(scene,name,x0,x1,y0,y1,top,base,group,*,collision=True):
    ring=((x0,y0),(x1,y0),(x1,y1),(x0,y1))
    vertices=[(x,y,top) for x,y in ring]
    faces=[(0,1,2,3)]
    uvs=[uv(x,y) for x,y in ring]
    for (x,y),(a,b) in zip(ring,(*ring[1:],ring[0])):
        idx=len(vertices)
        vertices.extend(((x,y,base),(a,b,base),(a,b,top),(x,y,top)))
        depth=top-base
        uvs.extend((uv(x-depth,y) if x==a else uv(x,y-depth),
                    uv(a-depth,b) if x==a else uv(a,b-depth),uv(a,b),uv(x,y)))
        faces.append((idx,idx+1,idx+2,idx+3))
    scene.mesh(name,vertices,faces,"#FFFFFF",group,collision=collision,texture=TEXTURE,uvs=uvs)
    return vertices[:4]
