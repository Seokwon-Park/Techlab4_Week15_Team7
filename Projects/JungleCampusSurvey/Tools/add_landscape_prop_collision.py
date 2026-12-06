"""Fit survey props and walkable landscape details to static-mesh BodySetups."""

from collections import Counter, defaultdict
from math import atan2, ceil, cos, degrees, floor, hypot, radians, sin
from pathlib import Path
import re
from shutil import copyfile
from unittest.mock import patch

from bind_mesh_collision import candidates
from build_stage_worlds import PROFILES, STAGES, write_json
from hitori_scene import Campus, engine_point, vec
import site_ground as site
from verify_scene import PROJECT, SCENE_PATH, asset_path, read_json
PROP = re.compile(
    r"^(?:B1 (?:outdoor table|outdoor chair|shared table|tree timber support|path light)"
    r"|Garden_Table_|Garden_Bed_\d+_Stake|Stone_Landing_Planter|Parking_Island_Low_"
    r"|Front enclosure|Forecourt (?:lamp pole|bank fence post|bank rail)"
    r"|.*(?:wheel stop|_Seat|_Stand_|_Basket_Post|_Backboard|Court_Edge_Post| dark post| metal roof| bench))",
    re.I,
)
PROP_COLLISION_SUFFIX = "_LandscapeCollisionV2"
PLATFORM = re.compile(
    r"^(?:Drop zone .* stone pavers|Forecourt_Round_Island_Grass|Parking_Approach_Island_Grass"
    r"|B1 (?:shared table court|upper garden lane|circular seating terrace|lounge recess|south dining terrace"
    r"|long inset|ring bench \d+|short garden stair \d+|garden \d+ planted soil)"
    r"|(?:Garden_Bed_\d+|Residence border \d+|Cross walk planted border \d+)[_ ]soil"
    r"|Crossing_Planter_\d+_Soil|B1 .*apron)$", re.I,
)
EDGE = re.compile(r"coping$|^Forecourt_island_edging$", re.I)


def midpoint(low, high):
    return (low + high) / 2


def aabb(points):
    return tuple((min(axis), max(axis)) for axis in zip(*points))


def box(center, size, yaw=0, pitch=0):
    if any(value <= .000001 for value in size):
        raise ValueError(f"Degenerate collision box at {center}: {size}")
    return {"Center": vec(center), "Rotation": vec((pitch, yaw, 0), ("Pitch", "Yaw", "Roll")),
            **vec(size)}


def capsule(center, radius, height):
    return {"Center": vec(center), "Rotation": vec((0, 0, 0), ("Pitch", "Yaw", "Roll")),
            "Radius": radius, "Length": max(0, height - 2 * radius)}


def horizontal_box(points, depth=None, bottom=None):
    limits = aabb(points)
    dz = limits[2][1] - limits[2][0]
    z = limits[2][1] - (min(dz / 2, .035) if depth else 0)
    low = z - depth if depth else limits[2][0]
    if bottom is not None:
        low = bottom
    return box((midpoint(*limits[0]), midpoint(*limits[1]), midpoint(low, z)),
               (max(.015, limits[0][1] - limits[0][0]),
                max(.015, limits[1][1] - limits[1][0]), max(.015, z - low)))


def surface_boxes(points, faces, depth):
    # Intersect the surface triangles with regularly spaced strips and merge
    # adjoining intervals. Separate intervals preserve courtyards and cutouts.
    bounds = aabb(points)
    scan = int(bounds[1][1] - bounds[1][0] < bounds[0][1] - bounds[0][0])
    cross = 1 - scan
    low, high = bounds[scan]
    slope = bounds[2][1] - bounds[2][0] > .045
    count = max(1, ceil((high - low) / (.23 if slope else .16)))
    stride = (high - low) / count
    samples = (.006, .5, .994)
    bins = defaultdict(list)
    for face in faces:
        poly = [points[i] for i in face]
        for vertices in ([poly[0], poly[i], poly[i + 1]] for i in range(1, len(poly) - 1)):
            lo, hi = min(p[scan] for p in vertices), max(p[scan] for p in vertices)
            first = max(0, floor((lo - low) / stride))
            last = min(count - 1, floor((hi - low) / stride))
            for i in range(first, last + 1):
                for sample in samples:
                    center = low + (i + sample) * stride
                    hits = []
                    for a, b in zip(vertices, vertices[1:] + vertices[:1]):
                        if min(a[scan], b[scan]) <= center < max(a[scan], b[scan]):
                            t = (center - a[scan]) / (b[scan] - a[scan])
                            hits.append(tuple(a[k] + t * (b[k] - a[k]) for k in (cross, 2)))
                    if len(hits) == 2:
                        start, end = sorted(hits)
                        if end[0] - start[0] > .0001:
                            bins[i, sample].append((start, end))

    def runs(slices):
        groups = []
        for start, end in sorted(slices):
            if groups and start[0] <= groups[-1][-1][0] + .001:
                if end[0] > groups[-1][-1][0]:
                    groups[-1].extend((start, end))
            else:
                groups.append([start, end])
        return groups

    for i in range(count):
        outer_samples = [runs(bins[i, sample]) for sample in (samples[0], samples[-1])]
        for group in runs(bins[i, .5]):
            fits = [(group[0][0], group[-1][0])]
            for outer in outer_samples:
                fits = [(max(a, span[0][0]), min(b, span[-1][0])) for a, b in fits for span in outer
                        if min(b, span[-1][0]) - max(a, span[0][0]) > .01]
            for start, end in fits:
                yield from strip_boxes(start, end, group, low + (i + .5) * stride, stride,
                                       scan, cross, depth, slope, bounds[2][1])


def strip_boxes(start, end, group, position, stride, scan, cross, depth, slope, flat_z):
    divisions = max(1, ceil((end - start) / 1.45)) if slope else 1
    width = (end - start) / divisions
    for j in range(divisions):
        x = start + (j + .5) * width
        if slope:
            a, b = next((pair for pair in zip(group[::2], group[1::2])
                         if pair[0][0] - .001 <= x <= pair[1][0] + .001),
                        (group[0], group[-1]))
            top = a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0])
        else:
            top = flat_z
        center, size = [0, 0, top - depth / 2], [0, 0, depth]
        center[scan], center[cross] = position, x
        size[scan], size[cross] = stride, width
        yield box(center, size)


class SurveyShapes(Campus):
    def __init__(self):
        self.actors = [None]
        self.asset_dir = None
        self.details = []
        self.beam_axis = None

    def beam(self, name, start_xyz, end_xyz, width, color, folder, *, collision=True):
        self.beam_axis = (engine_point(start_xyz), engine_point(end_xyz), width)
        try:
            super().beam(name, start_xyz, end_xyz, width, color, folder, collision=collision)
        finally:
            self.beam_axis = None

    def _shape(self, name, center, vertices, faces, color, folder, collision):
        points = list(map(engine_point, vertices))
        if name.lower().endswith(("_stem", " stem")):
            bounds = aabb(points)
            radius = max(bounds[0][1] - bounds[0][0], bounds[1][1] - bounds[1][0]) * .62
            shape = capsule(tuple(midpoint(*span) for span in bounds), radius,
                            bounds[2][1] - bounds[2][0])
            self.details.append((name, folder, center, "SphylElems", [shape], False))
        elif not collision and (PROP.search(name) or re.search(r"garden \d+ cap \d+ \d+|_Coping_\d+_\d+", name, re.I)):
            bottom = None
            if re.search(r"(?:table .*top|table top|round top| chair seat|\bseat$|\bbench$)", name, re.I):
                bottom = min(p[2] for p in points) - (.65 if "table" in name.lower() else .34)
            if self.beam_axis:
                start, end, width = self.beam_axis
                dx, dy, dz = (b - a for a, b in zip(start, end))
                yaw = degrees(atan2(dy, dx))
                pitch = degrees(atan2(-dz, hypot(dx, dy)))
                shapes = [box(engine_point(center), (hypot(dx, dy, dz), width, width), yaw, pitch)]
            elif len(points) == 8:
                dx, dy = (points[1][i] - points[0][i] for i in range(2))
                length = hypot(*(points[2][i] - points[1][i] for i in range(2)))
                top = max(p[2] for p in points)
                low = min(p[2] for p in points) if bottom is None else bottom
                shapes = [box((*engine_point(center)[:2], midpoint(low, top)),
                              (hypot(dx, dy), length, top - low), degrees(atan2(dy, dx)))]
            else:
                shapes = [horizontal_box(points, bottom=bottom)]
            self.details.append((name, folder, center, "BoxElems", shapes, False))

    def mesh(self, name, vertices, faces, color, folder, **kwargs):
        points = list(map(engine_point, vertices))
        center = tuple(midpoint(*span) for span in aabb(vertices))
        if name.endswith(" branches") and color == "#584D3E":
            # court_tree emits the basal limb first. The first two rings
            # supply the trunk diameter and center without including branches.
            bounds = aabb(points[:6])
            x, y = (midpoint(*span) for span in bounds[:2])
            low = bounds[2][0]
            top = min(max(p[2] for p in points), low + 2.45)
            radius = max(bounds[0][1] - bounds[0][0], bounds[1][1] - bounds[1][0]) * .65
            self.details.append((name, folder, center, "SphylElems",
                                 [capsule((x, y, midpoint(low, top)), radius, top - low)], True))
        elif PLATFORM.fullmatch(name):
            depth = .18 if any(word in name.lower() for word in ("apron", "return")) else .30
            if re.search(r"soil|island|bench", name, re.I):
                depth = .62
            self.details.append((name, folder, center, "BoxElems",
                                 list(surface_boxes(points, faces, depth)), True))
        elif re.fullmatch(r"B1 outdoor chair \d+ \d+ inclined back", name):
            a, b, c, d = points
            dx, dy = b[0] - a[0], b[1] - a[1]
            z = aabb(points)[2]
            x, y = (sum(p[i] for p in points) / 4 for i in range(2))
            back = box((x, y, midpoint(*z)), (hypot(dx, dy), hypot(c[0] - a[0], c[1] - a[1]) + .035,
                       z[1] - z[0]), degrees(atan2(dy, dx)))
            self.details.append((name, folder, center, "BoxElems", [back], True))
        elif EDGE.search(name) and not kwargs.get("collision"):
            shape_list = []
            for face in faces:
                if len(face) != 4:
                    continue
                a,b,c,d = [points[i] for i in face]
                dx, dy = b[0] - a[0], b[1] - a[1]
                length = hypot(dx, dy)
                if not length:
                    continue
                width = abs(dx * (d[1] - a[1]) - dy * (d[0] - a[0])) / length
                if width < .035:
                    continue
                top = sum(v[2] for v in (a,b,c,d)) / 4
                x,y = (sum(v[i] for v in (a,b,c,d)) / 4 for i in range(2))
                shape_list.append(box((x,y,top-.12),(length+.015,width,.24),degrees(atan2(dy,dx))))
            if shape_list:
                self.details.append((name, folder, center, "BoxElems", shape_list, True))
        elif re.search(r"(?:North parking vehicle|Parked vehicle) \d+ body$", name, re.I):
            a, b = (tuple(sum(p[i] for p in row) / len(row) for i in range(3))
                    for row in (points[:6], points[-6:]))
            length = hypot(b[0] - a[0], b[1] - a[1])
            angle = degrees(atan2(b[1] - a[1], b[0] - a[0]))
            low, top = aabb(points)[2]
            center_xy = (midpoint(a[0], b[0]), midpoint(a[1], b[1]))
            shapes = [box((*center_xy, low + .17), (length, 1.65, .68), angle),
                      box((*center_xy, top - .27), (1.72, 1.37, .54), angle)]
            self.details.append((name, folder, center, "BoxElems", shapes, True))


def localize(shape, origin):
    center = shape["Center"]
    return dict(shape, Center=vec(tuple(center[axis] - offset for axis, offset in zip("XYZ", origin))))


def clean(name):
    return re.sub(r"[^a-zA-Z0-9_-]+", "_", name).strip("_")


def mesh_surface(path):
    points, faces = [], []
    with path.open(encoding="ascii") as stream:
        for line in stream:
            if line.startswith("v "):
                y, z, reverse_x = map(float, line.split()[1:4])
                points.append((-reverse_x, y, z))
            elif line.startswith("f "):
                faces.append([int(corner.split("/")[0]) - 1 for corner in line.split()[1:]])
    return points, faces


def fit_saved_seat(shape, points):
    center = shape["Center"]
    angle = radians(shape["Rotation"]["Yaw"])
    c, s = cos(angle), sin(angle)
    top = center["Z"] + shape["Z"] / 2
    corners = [set() for _ in range(4)]
    for x, y, z in points:
        if abs(z - top) > .20:
            continue
        dx, dy = x - center["X"], y - center["Y"]
        u, v = c * dx + s * dy, -s * dx + c * dy
        if abs(abs(u) - shape["X"] / 2) < .024 and abs(abs(v) - shape["Y"] / 2) < .024:
            corners[2 * (u > 0) + (v > 0)].add(round(z, 4))
    levels = Counter(level for values in corners for level in values)
    paired = [z for z, count in levels.items() if count >= 3
              and any(.035 < z - lower < .075 and n >= 3 for lower, n in levels.items())]
    if not paired:
        return shape
    upper = min(paired, key=lambda z: abs(z - top))
    bottom = min(center["Z"] - shape["Z"] / 2, upper - .35)
    return dict(shape, Center=dict(center, Z=midpoint(bottom, upper)), Z=upper - bottom)


def saved_stem(path, displaced_center):
    points, _ = mesh_surface(path)
    matches = []
    for i in range(len(points) - 23):
        bottom, top = points[i:i + 12], points[i + 12:i + 24]
        low, high = bottom[0][2], top[0][2]
        if not 1.3 <= high - low <= 5.5:
            continue
        if any(p[:2] != q[:2] or p[2] != low or q[2] != high for p, q in zip(bottom, top)):
            continue
        bounds = aabb(bottom)
        width, length = (high - low for low, high in bounds[:2])
        if not (.09 <= width <= .30 and abs(width - length) < .002):
            continue
        x, y = (midpoint(*span) for span in bounds[:2])
        error = hypot(x - displaced_center["X"], y - displaced_center["Y"])
        if error <= 6:
            matches.append((error, capsule((x, y, midpoint(low, high)), width * .62, high - low)))
    return min(matches, key=lambda item: item[0])[1] if matches else None


def authored_collision(scene):
    anchors = candidates(scene)
    static_meshes = {actor["Name"]: component["Properties"]["StaticMesh"] for actor in scene
                     for component in actor["Components"] if component["Class"] == "UStaticMeshComponent"}
    source = SurveyShapes()
    with patch.object(site, "support_garden_surface"), patch.object(site.arrival_apron, "write_texture"):
        for build in (site.residence_garden, site.education_garden, site.cross_garden, site.front_plaza,
                      site.car_park, site.athletic_court, site.public_landscape):
            build(source)

    assignments = defaultdict(lambda: defaultdict(list))
    skipped = Counter()
    saved_vertices = {}
    for name, folder, center, kind, shapes, direct in source.details:
        ix, iy = (floor(value / 18) for value in center[:2])
        cell = clean(f"{'_'.join(folder.split('/')[-2:])}_Detail_{ix:+d}_{iy:+d}")
        exact = clean(name)
        target = exact if direct or (kind == "SphylElems" and exact in anchors) else cell
        if target not in anchors:
            alternate = cell if direct else clean(name)
            if alternate not in anchors:
                skipped[name] += 1
                continue
            target = alternate
        actual_folder, origin, path, limits = anchors[target]
        if actual_folder != folder:
            skipped[name] += 1
            continue
        local = [localize(shape, origin) for shape in shapes]
        # The semantic generator and current saved OBJ must agree spatially.
        if not any(all(lo - .6 <= shape["Center"][axis] <= hi + .6
                       for axis, (lo, hi) in zip("XYZ", limits)) for shape in shapes):
            stem = (saved_stem(path, local[0]["Center"])
                    if kind == "SphylElems" and name.lower().endswith(("_stem", " stem")) else None)
            if stem is None:
                skipped[name] += 1
                continue
            local = [stem]
        if re.fullmatch(r"(?:B1 outdoor chair \d+ \d+|Garden_Table_\d+ chair) seat", name):
            if path not in saved_vertices:
                saved_vertices[path], _ = mesh_surface(path)
            local = [fit_saved_seat(shape, saved_vertices[path]) for shape in local]
        assignments[target][kind].extend(local)

    # This island was resized in the editor. Fit its saved local geometry
    # and let the runtime apply the same actor scale to both mesh and boxes.
    island = "Parking_Approach_Island_Grass"
    if island in static_meshes and island not in anchors:
        path = asset_path(static_meshes[island])
        points, faces = mesh_surface(path)
        assignments[island]["BoxElems"].extend(surface_boxes(points, faces, .42))
        anchors[island] = ("", (0, 0, 0), path, aabb(points))
        skipped.pop(island, None)

    return anchors, assignments, skipped


def main():
    paths = [SCENE_PATH, *(PROJECT / STAGES / f"Test_C_Campus_{name}.scene" for name, *_ in PROFILES[4:])]
    scene = read_json(SCENE_PATH)["World"]["PersistentLevel"]["Actors"]
    anchors, assignments, skipped = authored_collision(scene)
    print("Unmatched semantic objects:", sorted(skipped))
    active_paths = Counter(data[2] for data in anchors.values())
    totals = Counter()
    outputs = {}
    for name, additions in assignments.items():
        _, _, path, _ = anchors[name]
        if active_paths[path] != 1:
            raise ValueError(f"Shared collision mesh: {path}")
        sidecar = Path(str(path) + ".bodysetup")
        setup = read_json(sidecar) if sidecar.is_file() else {
            "Properties": {}, "BoneName": "", "PhysicsType": 0, "bOverrideMass": False,
            "MassInKgOverride": 0, "Friction": .5, "Restitution": .1,
            "BoxElems": [], "SphereElems": [], "SphylElems": []}
        for kind, elements in additions.items():
            existing = setup.setdefault(kind, [])
            for shape in elements:
                if shape not in existing:
                    existing.append(shape)
            totals[kind] += len(elements)
        for shape in setup["BoxElems"]:
            if any(shape[axis] <= 0 for axis in "XYZ"):
                raise ValueError(f"BodySetup contains a degenerate box: {path} {shape}")
        variant = path
        if not path.stem.endswith(PROP_COLLISION_SUFFIX):
            variant = path.with_stem(path.stem.removesuffix("_LandscapeCollision") + PROP_COLLISION_SUFFIX)
            copyfile(path, variant)
        write_json(Path(str(variant) + ".bodysetup").relative_to(PROJECT), setup)
        outputs[name] = variant.relative_to(PROJECT).as_posix()
    for path in paths:
        document = read_json(path)
        actors = document["World"]["PersistentLevel"]["Actors"]
        found = set()
        for actor in actors:
            if actor["Name"] in assignments:
                actor["Properties"]["bActorEnableCollision"] = True
                for component in actor["Components"]:
                    if component["Class"] == "UStaticMeshComponent":
                        if asset_path(component["Properties"]["StaticMesh"]) != anchors[actor["Name"]][2]:
                            raise ValueError(f"Different collision mesh in {path}: {actor['Name']}")
                        component["Properties"].update(StaticMesh=outputs[actor["Name"]], bBlockComponent=True)
                        found.add(actor["Name"])
        if found != assignments.keys():
            raise ValueError(f"Missing collision meshes in {path}: {assignments.keys() - found}")
        write_json(path.relative_to(PROJECT), document)
    print(f"{len(assignments)} static meshes with {dict(totals)} across {len(paths)} scenes")


if __name__ == "__main__":
    main()
