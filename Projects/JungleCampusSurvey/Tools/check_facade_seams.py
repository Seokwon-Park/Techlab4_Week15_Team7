"""Check the emitted street elevation and both side-wall junctions in plan metres."""
from collections import defaultdict
from math import dist, hypot

from verify_scene import face_area_vector


def facade_rectangles(geometry, names, axis, baseline, sign):
    planes = defaultdict(list)
    for name in names:
        mesh, vertices = geometry[name]
        for indices, material in mesh.faces:
            points = [vertices[i] for i in indices]
            depth = [p[axis] for p in points]
            if (mesh.materials[material].alpha < .99 or max(depth)-min(depth) > .0001
                    or not -.001 <= sign*(depth[0]-baseline) <= .16):
                continue
            span = [p[1-axis] for p in points]
            z = [p[2] for p in points]
            left, right, bottom, top = min(span), max(span), min(z), max(z)
            if min(right-left, top-bottom) < .01 or top < -.27 or bottom > 14.20:
                continue
            # An inclined brace or a triangle is not its XZ bounding box.
            area = face_area_vector(points)[axis]*sign/2
            if abs(area - (right-left)*(top-bottom)) > .000005 or area<=0:
                continue
            planes[round(depth[0], 4)].append((left, right, bottom, top, name))
    return planes


def require_disjoint_panels(planes):
    if not planes:
        raise ValueError("No exterior panels to check")
    for plane, panels in planes.items():
        panels.sort()
        for i, (left,right,bottom,top,name) in enumerate(panels):
            for a,b,c,d,other in panels[i+1:]:
                if a >= right-.0002:
                    break
                if min(top,d)-max(bottom,c) > .0002:
                    raise ValueError(f'Duplicate facade faces {name}, {other} at {plane} m, '
                                     f'span {a:.3f}..{min(right,b):.3f}, z {max(bottom,c):.3f}..{min(top,d):.3f}')


def verify_facade_seams(actors, geometry):
    names = [a['Name'] for a in actors if a['Name'] in geometry
             and a['Properties']['FolderPath'].startswith('Base Camp/')]
    checks = 0
    for axis, baseline, sign in ((1,-56.,-1),(0,-33.,-1),(0,33.,1)):
        planes = facade_rectangles(geometry, names, axis, baseline, sign)
        require_disjoint_panels(planes)
        # Check there is still material on both sides of each floor joint.
        if axis == 1:
            for storey in range(1,5):
                for along in (-30.3,-24.7,-16.3,-3.15,.85,3.7,12.35,24.1,31.45):
                    if 4.80 < along < 20.08 and storey < 3:
                        continue
                    for offset in (-.065,.055):
                        height=(storey-1)*3.55+offset
                        if not any(l < along < r and b < height < t for panels in planes.values()
                                   for l,r,b,t,_ in panels):
                            raise ValueError(f'Open street spandrel x={along}, z={height:.3f}')
                        checks += 1
    # One front skin at the node of the diagonal brace. Two complete
    # crossing beams would count the diamond at their intersection twice.
    mesh, vertices = geometry['Street_glazed_wing_cross_brace']
    area = 0.
    for indices,_ in mesh.faces:
        points=[vertices[i] for i in indices]
        if all(abs(p[1]+55.91)<.0001 for p in points):
            area -= face_area_vector(points)[1]/2
    run,rise=32.61-20.38,6.73-.36
    length=hypot(run,rise)
    intersection=.20**2*length**2/(2*run*rise)
    if abs(area-(2*.20*length-intersection))>.001:
        raise ValueError(f'Diagonal brace skin area does not match its union: {area:.5f} m2')
    verify_entrance_stiles(actors,geometry)
    print(f'BASE facade: no overlapping exterior panel faces on three elevations; '
          f'{checks} street-edge coverage probes and welded brace section passed')
    nest_panels = []
    for actor in actors:
        path = actor['Properties']['FolderPath'].split('/')
        if (path[0] == 'Nest Camp' and actor['Name'] in geometry and
                {'Facade Panels','Floor Plates','End Elevations','Exterior Ribbons'}.intersection(path)):
            nest_panels.append(actor['Name'])
    for axis, baseline, sign in ((0,-17.8,1),(0,17.8,-1),(1,10.7,-1),(1,56.6,-1),
                                 (0,-33.,-1),(0,33.,1),(1,70.7,1)):
        require_disjoint_panels(facade_rectangles(geometry, nest_panels, axis, baseline, sign))
    print("NEST: disjoint exterior cladding and floor edges on all seven facade planes")


def verify_entrance_stiles(actors,geometry):
    leaves,stiles=[],[]
    sections={'Lower courtyard','Garden entrance','Terrace entrance','Stair-side glazed bay'}
    for actor in actors:
        parts=actor['Properties']['FolderPath'].split('/')
        if actor['Name'] not in geometry or len(parts)<3 or parts[2] not in sections:
            continue
        mesh,pts=geometry[actor['Name']]
        # These facade primitives are OBJ boxes with the bottom ring first.
        for ids,mat in mesh.faces:
            if len(ids)!=4 or max(pts[j][2] for j in ids)-min(pts[j][2] for j in ids)>.0001:
                continue
            a,b,c,d=(pts[i] for i in reversed(ids))
            if (b[0]-a[0])*(c[1]-b[1]) <= (b[1]-a[1])*(c[0]-b[0]):
                continue
            length,depth=dist(a,b),dist(b,c)
            leaf=abs(depth-.016)<.0002 and .35<length<.62 and mesh.materials[mat].alpha<.99
            stile=abs(depth-.042)<.0002 and abs(length-.033)<.0002
            if leaf or stile:
                ends=(tuple((v+w)/2 for v,w in zip(a,d)),tuple((v+w)/2 for v,w in zip(b,c)))
                (leaves if leaf else stiles).append(ends)
    # Two ground entrances, the dining door, and four sliders in the
    # paired inner/outer vestibule screens each have two parked leaves.
    if len(leaves)!=14:
        raise ValueError(f'Expected 14 parked entrance leaves, found {len(leaves)}')
    for start,end in leaves:
        for edge,side in ((start,1),(end,0)):
            # The glass foot is 1 cm above the foot of the frame.
            x,y,z=edge
            if not any(dist((x,y,z-.01),stile[side])<.0003 for stile in stiles):
                raise ValueError(f'The entrance glass and stile do not meet edge to edge at {edge}')
    print('BASE entrances: both edges of all 14 parked glass leaves butt against their aluminum stiles')
