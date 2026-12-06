"""Check sampled clearance and structural continuity in the exported Hitori interiors.

Run on the generated Survey project or pass its parsed scene and OBJ geometry.
Coordinates in the author's review fixtures describe the synthetic model only.
"""

from collections import defaultdict
from dataclasses import dataclass
from math import cos, floor, hypot, radians, sin
import sys


GEOMETRY_EPSILON = .00012
SLAB_TOP_TOLERANCE = .012
BUCKET_SIZE = 2.0
AXES = {"x": 0, "y": 1, "z": 2}
IDENTITY = ((1, 0, 0), (0, 1, 0), (0, 0, 1))


@dataclass(frozen=True)
class ProjectedFace:
    polygon: tuple
    bounds: tuple
    origin: tuple
    slope: tuple
    folder: str
    actor: str

    def intersect(self, u, v):
        u0, u1, v0, v1 = self.bounds
        if not (u0 - GEOMETRY_EPSILON <= u <= u1 + GEOMETRY_EPSILON
                and v0 - GEOMETRY_EPSILON <= v <= v1 + GEOMETRY_EPSILON):
            return None
        inside = False
        a, b = self.polygon[-1]
        for c, d in self.polygon:
            # Boundary contact is an intersection, including shared OBJ edges.
            du, dv = c - a, d - b
            if (min(a, c) - GEOMETRY_EPSILON <= u <= max(a, c) + GEOMETRY_EPSILON
                    and min(b, d) - GEOMETRY_EPSILON <= v <= max(b, d) + GEOMETRY_EPSILON
                    and abs(du * (v - b) - dv * (u - a)) <= GEOMETRY_EPSILON * hypot(du, dv)):
                inside = True
                break
            if (b > v) != (d > v) and u < a + du * (v - b) / dv:
                inside = not inside
            a, b = c, d
        if not inside:
            return None
        origin_u, origin_v, coordinate = self.origin
        slope_u, slope_v = self.slope
        return coordinate + slope_u * (u - origin_u) + slope_v * (v - origin_v)


def axis_projection(points, axis, folder, actor):
    # Represent ray intersections using the actual OBJ face and its plane.
    # This handles diagonal walls, nontriangular faces and missing face wedges.
    u, v = (index for index in range(3) if index != axis)
    start = points[0]
    for first, second in zip(points[1:], points[2:]):
        a, b = first[u] - start[u], first[v] - start[v]
        c, d = second[u] - start[u], second[v] - start[v]
        determinant = a * d - b * c
        if abs(determinant) <= 1e-9:
            continue
        rise, run = first[axis] - start[axis], second[axis] - start[axis]
        sl_u, sl_v = (rise*d - run*b) / determinant, (a*run - c*rise) / determinant
        u_values, v_values = zip(*((point[u], point[v]) for point in points))
        return ProjectedFace(tuple(zip(u_values, v_values)),
                             (min(u_values), max(u_values), min(v_values), max(v_values)),
                             (start[u], start[v], start[axis]), (sl_u, sl_v), folder, actor)
    return None


def in_folder(folder, prefix):
    return folder == prefix or folder.startswith(prefix + "/")


class FaceIndex:
    def __init__(self, actors, geometry, prefixes):
        self.buckets = defaultdict(list)
        for actor in actors:
            name = actor["Name"]
            folder = actor["Properties"]["FolderPath"]
            if name not in geometry or not any(in_folder(folder, prefix) for prefix in prefixes):
                continue
            visual = [entry["Properties"] for entry in actor["Components"]
                      if entry["Class"] in ("USceneComponent", "UStaticMeshComponent")]
            if not all(props.get("bVisible", True) for props in visual):
                continue
            mesh, vertices = geometry[name]
            for polygon, _ in mesh.faces:
                points = [vertices[index] for index in polygon]
                for axis in range(3):
                    face = axis_projection(points, axis, folder, name)
                    if face is None:
                        continue
                    u0, u1, v0, v1 = face.bounds
                    for u in range(floor((u0 - GEOMETRY_EPSILON) / BUCKET_SIZE),
                                   floor((u1 + GEOMETRY_EPSILON) / BUCKET_SIZE) + 1):
                        for v in range(floor((v0 - GEOMETRY_EPSILON) / BUCKET_SIZE),
                                       floor((v1 + GEOMETRY_EPSILON) / BUCKET_SIZE) + 1):
                            self.buckets[axis, u, v].append(face)

    def hits(self, axis, point, low, high, folder):
        u, v = (value for idx, value in enumerate(point) if idx != axis)
        key = (axis, floor(u / BUCKET_SIZE), floor(v / BUCKET_SIZE))
        out = []
        for face in self.buckets.get(key, ()):
            if in_folder(face.folder, folder):
                distance = face.intersect(u, v)
                if distance is not None and low <= distance <= high:
                    out.append((distance, face.actor))
        return sorted(set(out))


def dot(a, b):
    return sum(x*y for x, y in zip(a, b))


def plan_point(native):
    return native[1], native[0], native[2]


def local_rotation(pitch, yaw, roll):
    # FRotator passes Roll, Pitch, Yaw to MakeFromEuler. Use the equivalent
    # Rz(yaw) Ry(pitch) Rx(roll) in column-vector form.
    cp, sp = cos(pitch), sin(pitch)
    cy, sy = cos(yaw), sin(yaw)
    cr, sr = cos(roll), sin(roll)
    return ((cy*cp, cy*sp*sr-sy*cr, cy*sp*cr+sy*sr),
            (sy*cp, sy*sp*sr+cy*cr, sy*sp*cr-cy*sr),
            (-sp, cp*sr, cp*cr))


def world_transform(entry, entries, cache):
    name = entry["Name"]
    if name in cache:
        return cache[name]
    tr = entry["Properties"]["Transform"]
    local_origin = tuple(tr["Location"][axis] for axis in "XYZ")
    local_scale = tuple(tr["Scale"][axis] for axis in "XYZ")
    local_rot = local_rotation(*(radians(tr["Rotation"][axis]) for axis in ("Pitch", "Yaw", "Roll")))
    if entry.get("ParentActor"):
        raise ValueError(f"Unsupported external actor attachment for collider {name}")
    if entry.get("Parent"):
        parent_origin, parent_axes, parent_scale = world_transform(entries[entry["Parent"]], entries, cache)
    else:
        parent_origin, parent_axes, parent_scale = (0,0,0), IDENTITY, (1,1,1)
    scaled_origin = tuple(a*b for a, b in zip(local_origin, parent_scale))
    origin = tuple(a + dot(b, scaled_origin) for a, b in zip(parent_origin, parent_axes))
    orientation = tuple(tuple(dot(row, col) for col in zip(*local_rot)) for row in parent_axes)
    scale = tuple(a*b for a, b in zip(local_scale, parent_scale))
    cache[name] = (origin, orientation, scale)
    return cache[name]


@dataclass(frozen=True)
class BlockingBox:
    centre: tuple
    directions: tuple
    extents: tuple
    actor: str
    folder: str

    def along_ray(self, axis, point, near, far):
        # Intersect the full sample segment with the oriented volume. This
        # finds a box even when the entire segment starts and ends inside it.
        start = tuple((0.0 if i == axis else value) - self.centre[i] for i, value in enumerate(point))
        for direction, extent in zip(self.directions, self.extents):
            offset, speed = dot(direction, start), direction[axis]
            if abs(speed) <= 1e-9:
                if abs(offset) > extent + GEOMETRY_EPSILON:
                    return None
                continue
            limits = sorted(((-extent-offset)/speed, (extent-offset)/speed))
            near, far = max(near, limits[0]), min(far, limits[1])
            if near > far + GEOMETRY_EPSILON:
                return None
        return near, far


class CollisionIndex:
    def __init__(self, actors, geometry, prefixes):
        self.buckets = defaultdict(list)
        for actor in actors:
            properties = actor["Properties"]
            folder = properties["FolderPath"]
            name = actor["Name"]
            if not properties.get("bActorEnableCollision") or not any(in_folder(folder, p) for p in prefixes):
                continue
            entries = {entry["Name"]: entry for entry in actor["Components"]}
            cache = {}
            for entry in entries.values():
                props = entry["Properties"]
                if not props.get("bBlockComponent"):
                    continue
                kind = entry["Class"]
                if kind == "UBoxComponent":
                    origin, orientation, scale = world_transform(entry, entries, cache)
                    extents = tuple(props["BoxExtent"][axis] * abs(s) for axis,s in zip("XYZ",scale))
                    directions = tuple(plan_point(column) for column in zip(*orientation))
                    self.add(BlockingBox(plan_point(origin), directions, extents,
                                         f"{name}/{entry['Name']}", folder))
                elif kind == "UStaticMeshComponent" and name in geometry:
                    from pathlib import Path
                    from verify_scene import asset_path, read_json

                    sidecar = Path(str(asset_path(props["StaticMesh"])) + ".bodysetup")
                    if sidecar.is_file():
                        setup = read_json(sidecar)
                        origin, orientation, scale = world_transform(entry, entries, cache)
                        for i, shape in enumerate(setup["BoxElems"]):
                            position = tuple(shape["Center"][axis]*s for axis,s in zip("XYZ",scale))
                            centre = tuple(p+dot(row,position) for p,row in zip(origin,orientation))
                            rotation = local_rotation(*(radians(shape["Rotation"][axis]) for axis in ("Pitch","Yaw","Roll")))
                            directions = tuple(plan_point(tuple(dot(row, col) for row in orientation))
                                               for col in zip(*rotation))
                            extents = tuple(shape[axis]*abs(s)/2 for axis,s in zip("XYZ",scale))
                            self.add(BlockingBox(plan_point(centre), directions, extents,
                                                 f"{name}/BodySetup {i+1}", folder))
                        continue
                    # Mesh.cpp constructs a box from the whole AABB without a sidecar.
                    bounds = [(min(values), max(values)) for values in zip(*geometry[name][1])]
                    centre = tuple((lo+hi)*.5 for lo,hi in bounds)
                    extents = tuple(max(.005, (hi-lo)*.5) for lo,hi in bounds)
                    self.add(BlockingBox(centre, IDENTITY, extents, name + " (OBJ AABB)", folder))

    def add(self, box):
        if min(box.extents) <= 0:
            raise ValueError(f"Degenerate blocking box: {box.actor}")
        span = tuple(dot(tuple(abs(v) for v in col), box.extents) for col in zip(*box.directions))
        ranges = [range(floor((value-ext-GEOMETRY_EPSILON)/BUCKET_SIZE),
                        floor((value+ext+GEOMETRY_EPSILON)/BUCKET_SIZE)+1) for value, ext in zip(box.centre, span)]
        for axis in range(3):
            u, v = (r for idx, r in enumerate(ranges) if idx != axis)
            for i in u:
                for j in v:
                    self.buckets[axis, i, j].append(box)

    def hits(self, axis, point, low, high, folder):
        u, v = (floor(value / BUCKET_SIZE) for idx, value in enumerate(point) if idx != axis)
        out = []
        for box in self.buckets.get((axis,u,v), ()):
            if in_folder(box.folder, folder):
                interval = box.along_ray(axis, point, low, high)
                if interval is not None:
                    out.append((*interval, box.actor))
        return sorted(out)


def verify_door(index, collision, fixture):
    x, y, z = fixture["center"]
    width, height, thickness = (float(fixture[key]) for key in ("width", "height", "thickness"))
    folder = fixture["folder"].rstrip("/")
    label = fixture["label"]
    axis = AXES.get(fixture["normal"])
    if axis not in (0, 1) or min(width, height, thickness) <= .02:
        raise ValueError(f"Malformed door fixture: {label}")
    depth = (x, y)[axis]

    def scan(side, rise, prefix, source=index):
        position = (x + side*axis, y + side*(1-axis), z + rise)
        radius = .5*thickness + .13
        return source.hits(axis, position, depth - radius, depth + radius, prefix)

    # The 3x3 clear volume checks both jambs and floor/head proximity. A
    # narrow slit, open center only, or an overlapping prop cannot pass.
    building = folder.partition("/")[0]
    blockers = fixture.get("collision_folder", building)
    for offset in (-.43*width, 0.0, .43*width):
        for elevation in (.10, .52*height, height - .09):
            hits = scan(offset, elevation, building)
            if hits:
                raise ValueError(f"{label}: obstruction in doorway at side offset {offset:.2f} m, "
                                 f"height {elevation:.2f} m ({hits[0][1]})")
            hits = scan(offset, elevation, building, collision)
            if hits:
                raise ValueError(f"{label}: collision blocks doorway at side offset {offset:.2f} m, "
                                 f"height {elevation:.2f} m ({hits[0][2]})")
    for offset in (-.5*width-.075, .5*width+.075):
        for elevation in (.46*height, .82*height):
            if not scan(offset, elevation, folder):
                raise ValueError(f"{label}: wall face missing beside doorway at offset {offset:+.2f} m")
            if not scan(offset, elevation, blockers, collision):
                raise ValueError(f"{label}: wall collider missing beside doorway at offset {offset:+.2f} m")
    for offset in (-.29*width, .29*width):
        if not scan(offset, height + .055, folder):
            raise ValueError(f"{label}: lintel face missing over doorway")
        if not scan(offset, height + .055, blockers, collision):
            raise ValueError(f"{label}: lintel collider missing over doorway")


def verify_slab(index, collision, fixture):
    x, y, height = fixture["point"]
    label = fixture["label"]
    folder = fixture["folder"].rstrip("/")
    building = folder.partition("/")[0]
    blockers = fixture.get("collision_folder", building)
    radius = fixture.get("window", .24)
    if radius <= SLAB_TOP_TOLERANCE:
        raise ValueError(f"Malformed slab search window: {label}")
    for dx, dy in ((0, 0), (-.16, 0), (.16, 0), (0, -.16), (0, .16)):
        position = x + dx, y + dy, height
        hits = index.hits(2, position, height - radius, height + radius, building if fixture["open"] else folder)
        active = collision.hits(2, position, height - radius, height + radius, building if fixture["open"] else blockers)
        if fixture["open"]:
            if hits:
                raise ValueError(f"{label}: slab or ceiling crosses intended vertical opening ({hits[0][1]})")
            if active:
                raise ValueError(f"{label}: collider crosses intended vertical opening ({active[0][2]})")
        else:
            matches = [hit for hit in hits if abs(hit[0] - height) <= SLAB_TOP_TOLERANCE]
            if not matches:
                raise ValueError(f"{label}: floor surface missing at expected top {height:.3f} m")
            if any(hit[0] > height + SLAB_TOP_TOLERANCE for hit in hits):
                raise ValueError(f"{label}: another plate sits above expected top {height:.3f} m")
            if not any(abs(hit[1] - height) <= SLAB_TOP_TOLERANCE for hit in active):
                raise ValueError(f"{label}: floor collider missing at top {height:.3f} m")
            if any(hit[1] > height + SLAB_TOP_TOLERANCE for hit in active):
                raise ValueError(f"{label}: blocker protrudes above expected floor top {height:.3f} m")


def verify_nest_garden_finish(index):
    """Check actual exported faces, including coincident faces within a mesh batch."""
    import nest

    def single_face(point, plane):
        _, y, z = point
        candidates = index.buckets.get((0, floor(y / BUCKET_SIZE), floor(z / BUCKET_SIZE)), ())
        hits = []
        for face in candidates:
            if not in_folder(face.folder, "Nest Camp"):
                continue
            depth = face.intersect(y, z)
            if depth is not None and abs(depth-plane) < .00025:
                hits.append(face.actor)
        if len(hits) != 1:
            raise ValueError(f"NEST exterior finish at {point} has {len(hits)} faces at x={plane}: {hits[:4]}")

    pitch = (nest.COURT_REAR - nest.MOUTH) / 11
    checked = 0
    for wall, normal in ((nest.COURT_LEFT, 1), (nest.COURT_RIGHT, -1)):
        for level in nest.HEIGHTS:
            for bay in range(11):
                middle = nest.MOUTH + (bay + .5) * pitch
                # Do not sit on a shared triangle diagonal or a cut edge.
                single_face((wall, middle + .031, level + 3.211), wall)
                for offset in (-.285*pitch+.031, .011, .285*pitch-.031):
                    single_face((wall, middle + offset, level + 1.63), wall - normal*.223)
                checked += 4
    print(f"NEST: {checked} exported wall and window intersections have one finish face each")


def verify_interiors(actors, geometry):
    import base_interior
    import nest_interior

    specs = [(module.qa_doors(), module.qa_slabs()) for module in (base_interior, nest_interior)]
    prefixes = {entry["folder"].partition("/")[0]
                for doors, slabs in specs for entry in (*doors, *slabs)}
    index = FaceIndex(actors, geometry, prefixes)
    verify_nest_garden_finish(index)
    collision = CollisionIndex(actors, geometry, prefixes)
    base_interior.verify_public_paths(index,collision)
    nest_interior.verify_public_paths(index,collision)
    nest_interior.nest_fittings.verify_fitout(index,collision)
    errors = []
    # The photographed public floor guide lists B1 plus 1F–4F in BASE
    # and 1F–4F in NEST. Underground and common ground elevations come
    # from the registered exterior plans, not the meshes under review.
    standards = (("BASE", 5, (-5.15, 0.0)), ("NEST", 4, (0.0,)))
    for (building, storeys, main_datums), (doors, slabs) in zip(standards, specs):
        portal_levels = {door["level"] for door in doors}
        solid_slabs = [slab for slab in slabs if not slab["open"]]
        slab_levels = {slab["level"] for slab in solid_slabs}
        if len(portal_levels) != storeys or portal_levels != slab_levels:
            errors.append(f"{building}: door and floor checks must cover the {storeys} storeys in the public guide")
        if not any(slab["open"] for slab in slabs):
            errors.append(f"{building}: no fixture for the visible open vertical space")
        for datum in main_datums:
            if not any(abs(slab["point"][2] - datum) <= SLAB_TOP_TOLERANCE for slab in solid_slabs):
                errors.append(f"{building}: no solid plate fixture at the registered {datum:.2f} m datum")
        for check, fixtures in ((verify_door, doors), (verify_slab, slabs)):
            for fixture in fixtures:
                try:
                    check(index, collision, fixture)
                except ValueError as error:
                    errors.append(f"{building} level {fixture['level']}: {error}")
        print(f"{building} interior fixtures: {len(doors)} doorway assemblies and {len(slabs)} slab/void samples")
    if errors:
        raise ValueError("Interior geometry verification found " + str(len(errors)) + " issue(s):\n  "
                         + "\n  ".join(errors))


def main():
    from verify_scene import SCENE_PATH, asset_path, component, raw_mesh_to_plan, read_json, read_obj

    actors = read_json(SCENE_PATH)["World"]["PersistentLevel"]["Actors"]
    geometry, material_cache, references = {}, {}, set()
    for actor in actors:
        if actor["Class"] != "AStaticMeshActor":
            continue
        path = asset_path(component(actor, "UStaticMeshComponent")["StaticMesh"])
        mesh = read_obj(path, references, material_cache)
        geometry[actor["Name"]] = (mesh, raw_mesh_to_plan(actor, mesh))
    verify_interiors(actors, geometry)
    print("PASS: interior opening clearance, wall returns, lintels, slabs and floor voids")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, ImportError, TypeError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
