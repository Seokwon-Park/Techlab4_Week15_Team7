"""Report shared wall collision candidates without changing scene or mesh data."""

from math import radians
import sys

from check_interiors import local_rotation
from organize_campus_actors import bounds
from restore_nest_planting import PROJECT, mesh, mesh_path, read_json, read_mesh, sidecar


def box_bounds(shape):
    axes = local_rotation(*(radians(shape["Rotation"][key]) for key in ("Pitch", "Yaw", "Roll")))
    half = [sum(abs(value) * shape[key] / 2 for value, key in zip(row, "XYZ")) for row in axes]
    return tuple((shape["Center"][key] - value, shape["Center"][key] + value)
                 for key, value in zip("XYZ", half))


def main():
    wide = "--survey-wide" in sys.argv
    survey = read_json(PROJECT / "Content/Scenes/Test_C_Campus_Survey.scene")
    oversized = 0
    affected = 0
    for entry in survey["World"]["PersistentLevel"]["Actors"]:
        name = entry["Name"]
        properties = entry["Properties"]
        if not properties.get("bActorEnableCollision"):
            continue
        if wide:
            folder = properties.get("FolderPath", "")
            if not folder.startswith(("Base Camp/", "Nest Camp/")) or not name.startswith(
                ("Interior_", "Slabs_", "Exterior_", "End_Elevations_")
            ):
                continue
        elif not name.startswith(("Wall_", "Glass_")):
            continue
        path = mesh_path(entry)
        if not wide and path.parent.name != "Editable":
            continue
        setup = sidecar(path)
        if not mesh(entry)["Properties"].get("bBlockComponent") or not setup.exists():
            continue
        _, points = read_mesh(path)
        mesh_bounds = bounds([(-z, x, y) for x, y, z in points])
        threshold = 1.0 if wide else .15
        count = 0
        for shape in read_json(setup)["BoxElems"]:
            margin = max(max(lo - a, b - hi, 0) for (a, b), (lo, hi) in zip(box_bounds(shape), mesh_bounds))
            count += margin > threshold
        oversized += count
        affected += count > 0

    # The default character sweep excludes standalone shape components.
    # Keep these boxes on the visible mesh BodySetup.
    print(oversized, "oversized boxes across", affected, "wall modules")


if __name__ == "__main__":
    main()
