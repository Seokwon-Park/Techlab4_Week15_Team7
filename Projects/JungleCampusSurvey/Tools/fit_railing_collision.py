"""Fit railing boxes from the saved survey's named mesh parts."""

import argparse
from collections import Counter, defaultdict
import json
from math import atan2, cos, degrees, hypot, radians, sin, sqrt
from pathlib import Path
import re

from check_interiors import local_rotation
from verify_scene import PROJECT, asset_path, read_json


PARTS = re.compile(r"^(?:Dark top rail|Roof guard rail|.*handrail|Public_Stair_(?:Lower_)?Rail_.*|"
                   r"Forecourt bank rail|Court_Edge_Rail_.*)$", re.I)
PANELS = {"Dark top rail": .82, "Roof guard rail": .85}
SUFFIX = "_RailingCollision"
SCENES = ["Survey", *(f"Stage{i:02d}" for i in range(5, 10)), "Final"]


def dot(a, b):
    return sum(x*y for x, y in zip(a, b))


def average(points):
    return tuple(sum(axis)/len(points) for axis in zip(*points))


def native_vertices(path):
    with path.open(encoding="ascii") as stream:
        result = []
        for line in stream:
            if line.startswith("v "):
                u, v, w = map(float, line.split()[1:4])
                result.append((-w, u, v))
        return result


def vector(values, fields="XYZ"):
    return dict(zip(fields, (round(value, 6) for value in values)))


def fit(points, label, kind):
    # Beams export four vertices at either end. Extruded boxes list the
    # lower four corners followed by the upper four corners.
    if len(points) != 8 or kind not in ("beam", "box"):
        raise ValueError(f"Unexpected rail part: {label} ({kind}, {len(points)} vertices)")
    if kind == "beam":
        ends = average(points[:4]), average(points[4:])
        direction = tuple(b-a for a, b in zip(*ends))
    else:
        edges = [tuple(b-a for a, b in zip(points[0], corner)) for corner in (points[1], points[3])]
        direction = max(edges, key=lambda edge: hypot(*edge[:2]))
    x, y, z = direction
    yaw = atan2(y, x)
    pitch = -atan2(z, hypot(x, y))
    axes = tuple(zip(*local_rotation(pitch, yaw, 0)))
    limits = [(min(values), max(values)) for values in ([dot(p, axis) for p in points] for axis in axes)]
    # Continuous infill belongs only under the source rails that span a
    # continuous fence. Extend down without extending either end.
    height = PANELS.get(label, 2.27 if label.startswith("Court_Edge_Rail_") and label.endswith("_1") else None)
    if height is not None:
        if abs(pitch) > .002:
            raise ValueError(f"Unexpected sloped fence infill: {label}")
        limits[2] = limits[2][1]-height, limits[2][1]
    sizes = tuple(b-a for a, b in limits)
    if min(sizes) <= .008 or sizes[0] < sizes[1]:
        raise ValueError(f"Invalid rail dimensions: {label} {sizes}")
    centers = [(a+b)/2 for a, b in limits]
    center = tuple(dot(centers, axis) for axis in zip(*axes))
    return {"Center": vector(center), "Rotation": vector((degrees(pitch), degrees(yaw), 0),
                                                        ("Pitch", "Yaw", "Roll")), **vector(sizes)}


def covers(existing, candidate):
    axes = tuple(zip(*local_rotation(*(radians(existing["Rotation"][key]) for key in ("Pitch", "Yaw", "Roll")))))
    other_axes = tuple(zip(*local_rotation(*(radians(candidate["Rotation"][key]) for key in ("Pitch", "Yaw", "Roll")))))
    delta = tuple(candidate["Center"][key]-existing["Center"][key] for key in "XYZ")
    return all(abs(dot(delta, axis)) + sum(abs(dot(axis, other))*candidate[key]/2
                                         for key, other in zip("XYZ", other_axes)) <= existing[dim]/2+.003
               for dim, axis in zip("XYZ", axes))


def dump(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2)+"\n", encoding="utf-8", newline="\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    index_html = (PROJECT/"Previews/Campus-Object-Index.html").read_text(encoding="utf-8")
    index = json.loads(re.search(r'<script id="payload" type="application/json">(.*?)</script>', index_html, re.S)[1])
    rows = {}
    for row in index["rows"]:
        parts = [(index["labels"][part[0]], part[1], part[3], part[4]) for part in row[6]
                 if PARTS.fullmatch(index["labels"][part[0]])]
        if parts:
            rows[row[0]] = row[2], parts

    results, assets, stats, missing = {}, {}, Counter(), set()
    for name in SCENES:
        scene = PROJECT/f"Content/Scenes/Test_C_Campus_{name}.scene"
        world = read_json(scene)
        found = set()
        edits = 0
        for actor in world["World"]["PersistentLevel"]["Actors"]:
            entry = rows.get(actor["Name"])
            if not entry:
                continue
            found.add(actor["Name"])
            folder, parts = entry
            mesh, = [c["Properties"] for c in actor["Components"] if c["Class"] == "UStaticMeshComponent"]
            path = asset_path(mesh["StaticMesh"])
            if path.stem.endswith(SUFFIX):
                continue
            authored_path = asset_path(f"Content/Models/CampusSurvey/{actor['Name']}.obj")
            points = native_vertices(path)
            authored_points = native_vertices(authored_path)
            active = actor["Properties"].get("bActorEnableCollision") and mesh.get("bBlockComponent")
            key = path, bool(active)
            if key not in assets:
                original_setup = Path(str(path)+".bodysetup")
                setup = (read_json(original_setup) if active and original_setup.exists() else
                         {"Properties": {}, "BoneName": "", "PhysicsType": 0, "bOverrideMass": False,
                          "MassInKgOverride": 0, "Friction": .5, "Restitution": .1,
                          "BoxElems": [], "SphereElems": [], "SphylElems": []})
                assets[key] = setup, path.with_stem(path.stem + ("_Active" if active else "") + SUFFIX), 0
            setup, target, count = assets[key]
            for label, kind, first, last in parts:
                vertices = points[first-1:last]
                if vertices != authored_points[first-1:last]:
                    raise ValueError(f"{scene.name}: rail vertex mapping changed for {actor['Name']} / {label}")
                shape = fit(vertices, label, kind)
                if not any(covers(existing, shape) for existing in setup["BoxElems"]):
                    setup["BoxElems"].append(shape)
                    stats[folder] += 1
                    count += 1
            assets[key] = setup, target, count
            if count:
                mesh.update(StaticMesh=target.relative_to(PROJECT).as_posix(), bBlockComponent=True)
                actor["Properties"]["bActorEnableCollision"] = True
                edits += 1
        missing.update(rows.keys()-found)
        if edits:
            results[scene] = world
        print(f"{name}: {edits} updated actors, {len(found)} matched rail batches")

    for folder, count in sorted(stats.items()):
        print(f"{count:3d} {folder}")
    print(f"{sum(stats.values())} new boxes, {len(results)} scenes")
    if missing:
        print("Indexed batches not present in at least one scene:", ", ".join(sorted(missing)))
    if args.apply:
        for (path, _), (setup, target, count) in assets.items():
            if count:
                target.write_bytes(path.read_bytes())
                dump(Path(str(target)+".bodysetup"), setup)
        for path, world in results.items():
            dump(path, world)


if __name__ == "__main__":
    main()
