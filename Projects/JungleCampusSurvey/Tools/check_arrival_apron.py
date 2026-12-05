"""Check the cut stone faces, clamp UVs and grade under the entrance steps."""
from PIL import Image

from check_foundation import Surface
from site_ground import ARRIVAL_APRON, ARRIVAL_UPPER, CELL, rendered_elevation


def verify_arrival_apron(geometry,assets):
    slabs=Surface()
    if any(n.startswith('Drop_zone_nosing_') for n in geometry):
        raise ValueError('Coping must be flush with the paving instead of a second close front surface')
    expected_area=abs(sum(a[0]*b[1]-b[0]*a[1] for a,b in
                          zip(ARRIVAL_APRON.ring,(*ARRIVAL_APRON.ring[1:],ARRIVAL_APRON.ring[0]))))/2
    total=0.
    for tag,z in (('apron',-.146),('upper_return',-.049)):
        name=f'Drop_zone_{tag}_stone_pavers'
        mesh,points=geometry[name]
        uv=[tuple(map(float,s.split()[1:])) for s in (assets/(name+'.obj')).read_text('ascii').splitlines()
            if s.startswith('vt ')]
        for p,(u,v) in zip(points,uv,strict=True):
            if (abs(p[2]-z)>.0001 or not 0<u<1 or not 0<v<1 or
                    abs((p[0]+7.2)/40.8-u)>.0001 or abs((p[1]+79.2)/24.-(1-v))>.0001):
                raise ValueError(f'Incorrect granite mapping on {name} at {p}')
        if any(m.texture is None or m.texture.name!='Arrival_Apron_Granite.png' for m in mesh.materials.values()):
            raise ValueError(f'{name} lost its registered granite atlas')
        for ids,_ in mesh.faces:
            a,b,c=(points[i] for i in ids)
            area=((b[0]-a[0])*(c[1]-a[1])-(c[0]-a[0])*(b[1]-a[1]))/2
            if area<=0:
                raise ValueError(f'Reversed entrance paver in {name}')
            slabs.add(((a,b,c),))
            total+=area
    if abs(total-expected_area)>.012:
        raise ValueError('The two apron tops overlap or leave missing stone')
    with Image.open(assets/'Arrival_Apron_Granite.png') as atlas:
        if min(len(set(atlas.crop(bounds).convert('L').getdata())) for bounds in
               ((280,800,480,1040),(1470,330,1670,570)))<10:
            raise ValueError('The entrance paving lost its stone courses')
    samples=0
    clearance=100.
    for a in range(73):
        for b in range(49):
            x,y=-6.82+a*.56,-77.88+b*.47
            if not ARRIVAL_APRON.covers(x,y):
                continue
            zs=list(slabs.heights(x,y))
            top=-.049 if ARRIVAL_UPPER.covers(x,y) else -.146
            if len(zs)!=1 or abs(zs[0]-top)>.0001:
                raise ValueError(f'Missing or superimposed entrance step under {(x,y)}: {zs}')
            gap=top-max(rendered_elevation(x,y,cell) for cell in (CELL,2*CELL))
            if gap<.004:
                raise ValueError(f'Landscape intersects entrance pavers at {(x,y)}: {gap:.4f} m')
            clearance=min(clearance,gap)
            samples+=1
    print(f'Arrival apron: {samples} single top samples, {total:.2f} m2, '
          f'{clearance:.3f} m minimum sampled grade clearance, bounded UVs on both steps')
