"""Serialize Base Camp physics independently of Hitori's single-box OBJ fallback."""
from collections import defaultdict
from math import ceil

from hitori_scene import actor, engine_point, scene_component, vec


class BaseGeometry:
    def __init__(self, scene):
        self.scene = scene
        self.colliders = defaultdict(list)

    def collider(self, center, size, yaw, folder):
        if min(size) <= 0:
            raise ValueError(f"Invalid wall or floor collider at {center}")
        bucket = self.colliders[folder]
        native_extent = vec(engine_point(tuple(value / 2 for value in size)))
        bucket.append(scene_component(
            "UBoxComponent", f"Box_{len(bucket)+1:04d}", engine_point(center),
            (0, -yaw, 0), parent="DefaultSceneRoot", visible=False,
            BoxExtent=native_extent, bHiddenInGame=True, bDrawOnlyIfSelected=True,
            bBlockComponent=True, bGenerateOverlapEvents=False, bSimulatePhysics=False,
        ))

    def box(self, name, center, size, color, folder, yaw=0, *, collision=True):
        self.scene.box(name, center, size, color, folder, yaw, collision=False)
        if collision:
            self.collider(center, size, yaw, folder)

    def cyl(self, name, center, size, color, folder, yaw=0, *, collision=True):
        self.scene.cyl(name, center, size, color, folder, yaw, collision=False)
        if collision:
            # Cruciform approximation stays inside the circular concrete column.
            for angle in (0, 45):
                self.collider(center, (size[0]*.91, size[1]*.40, size[2]), yaw+angle, folder)
                self.collider(center, (size[0]*.40, size[1]*.91, size[2]), yaw+angle, folder)

    def beam(self, *args, collision=False, **kwargs):
        if collision:
            raise ValueError("Supply a separate collision shape for a sloping beam")
        self.scene.beam(*args, collision=False, **kwargs)

    def mesh(self, name, vertices, faces, color, folder, *, collision=True, texture=None, uvs=None):
        self.scene.mesh(name, vertices, faces, color, folder, collision=False,texture=texture,uvs=uvs)
        if not collision:
            return
        # Horizontal structural plates are written as convex floor cells.
        # Tile each cell separately, preserving courtyard and stair openings.
        bottom = min(v[2] for v in vertices)
        top = max(v[2] for v in vertices)
        caps = [face for face in faces if len(face) >= 3 and all(abs(vertices[i][2]-top)<.0001 for i in face)]
        if not caps:
            raise ValueError(f"Missing collision profile for {name}")
        self.floor_colliders(([vertices[i][:2] for i in face] for face in caps),bottom,top,folder)

    def floor_colliders(self, outlines, bottom, top, folder, *, to_plan=None, yaw=0):
        for outline in outlines:
            ys = sorted(set(y for _,y in outline))
            if len(ys) != 2:
                raise ValueError(f"Expected a horizontal strip in {folder}")
            y0,y1 = ys
            low = [x for x,y in outline if y==y0]
            high = [x for x,y in outline if y==y1]
            x0,x1,x2,x3 = min(low),max(low),min(high),max(high)
            count = max(1,ceil(max(abs(x2-x0),abs(x3-x1))/.10))
            for i in range(count):
                t0,t1 = i/count,(i+1)/count
                # Choose the interior of each strip on angled courtyard edges.
                left = max(x0+(x2-x0)*t for t in (t0,t1))
                right = min(x1+(x3-x1)*t for t in (t0,t1))
                if right>left:
                    xy = ((left+right)/2,y0+(y1-y0)*(t0+t1)/2)
                    if to_plan is not None:
                        xy = to_plan(*xy)
                    self.collider((*xy,(bottom+top)/2),
                                  (right-left,(y1-y0)/count,top-bottom),yaw,folder)

    def finish(self):
        for index,(folder, boxes) in enumerate(self.colliders.items()):
            self.scene.actors.append(actor(
                "AActor", f"Base_collision_{index:03d}", folder+"/Collision",
                [scene_component("USceneComponent","DefaultSceneRoot"), *boxes], True,
            ))
