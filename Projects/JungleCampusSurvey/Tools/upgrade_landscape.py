"""Rebuild the native 22.5 cm heightfield and retain the painted terrain weights."""

import numpy as np
from PIL import Image

from build_stage_worlds import PROFILES, STAGES, terrain_variants, write_json
from fit_grade_collision import terrain_sampler
from hitori_scene import MODELS
from site_ground import NATIVE_CELL, NATIVE_COLUMNS, NATIVE_ROWS, NATIVE_ORIGIN, NATIVE_TERRAIN_NAME, native_elevations
from verify_scene import PROJECT, SCENE_PATH, asset_path, read_json


WEIGHT_SIZE = (4096, 3072)
OLD_COVER = "Foundation_Exterior_Grade_Closure"


def set_grade_origin_and_remove_cover(actors, landscape):
    location = landscape["Components"][0]["Properties"]["Transform"]["Location"]
    location.update(X=NATIVE_ORIGIN[1],Y=NATIVE_ORIGIN[0],Z=NATIVE_ORIGIN[2])
    verify_perimeter(actors)
    actors[:] = [actor for actor in actors if actor["Name"] != OLD_COVER]


def main():
    survey = read_json(SCENE_PATH)
    landscape = next(a for a in survey["World"]["PersistentLevel"]["Actors"] if a["Class"] == "ALandscape")
    props = landscape["Properties"]
    weights = MODELS / "Crossing_Weights_4096.png"
    old_x = landscape["Components"][0]["Properties"]["Transform"]["Location"]["Y"]
    offset = (NATIVE_ORIGIN[0]-old_x)*WEIGHT_SIZE[1]/((NATIVE_COLUMNS-1)*NATIVE_CELL)
    with Image.open(asset_path(props["Material"]["SplatMap"])) as source:
        channels = source.convert("RGBA").split()
    channels = tuple(c.resize(WEIGHT_SIZE, Image.Resampling.BILINEAR) for c in channels)
    if abs(offset) > 1e-3:
        # Extend the last row before moving the map by one or two pixels.
        # Remap channels independently so the fourth layer remains a weight.
        shifted = []
        for channel in channels:
            pad = Image.new("L", (WEIGHT_SIZE[0],WEIGHT_SIZE[1]+2))
            pad.paste(channel,(0,0))
            pad.paste(channel.crop((0,WEIGHT_SIZE[1]-1,WEIGHT_SIZE[0],WEIGHT_SIZE[1])).resize((WEIGHT_SIZE[0],2)),
                      (0,WEIGHT_SIZE[1]))
            shifted.append(pad.transform(WEIGHT_SIZE,Image.Transform.AFFINE,(1,0,0,0,1,offset),
                                         Image.Resampling.BILINEAR))
        channels = shifted
    Image.merge("RGBA", channels).save(PROJECT / weights, compress_level=3)

    heights = np.asarray(native_elevations()).reshape(NATIVE_ROWS, NATIVE_COLUMNS)
    rel = MODELS / f"{NATIVE_TERRAIN_NAME}.r16"
    np.rint(heights.T*128+32768).astype("<u2").tofile(PROJECT / rel)
    coordinates = dict(props["Coordinates"], SizeX=NATIVE_ROWS, SizeY=NATIVE_COLUMNS, CellSize=NATIVE_CELL*100)
    props.update(HeightmapPath=rel.as_posix(), Coordinates=coordinates)
    landscape["Name"] = NATIVE_TERRAIN_NAME
    props["Material"]["SplatMap"] = weights.as_posix()
    set_grade_origin_and_remove_cover(survey["World"]["PersistentLevel"]["Actors"],landscape)
    write_json(SCENE_PATH.relative_to(PROJECT), survey)

    low, high, raised_weights = terrain_variants(landscape)
    for index, (suffix,*_) in enumerate(PROFILES[4:], start=4):
        path = STAGES / f"Test_C_Campus_{suffix}.scene"
        scene = read_json(PROJECT / path)
        entry = next(a for a in scene["World"]["PersistentLevel"]["Actors"] if a["Class"] == "ALandscape")
        props = entry["Properties"]
        props.update(HeightmapPath=high if index==9 else low, Coordinates=coordinates)
        entry["Name"] = NATIVE_TERRAIN_NAME
        props["Material"]["SplatMap"] = raised_weights if index==9 else weights.as_posix()
        set_grade_origin_and_remove_cover(scene["World"]["PersistentLevel"]["Actors"],entry)
        write_json(path, scene)
    print(f"Heightfield: {NATIVE_ROWS} × {NATIVE_COLUMNS}; {NATIVE_CELL*100:g} cm; material weights: {WEIGHT_SIZE}")


def verify_perimeter(actors):
    landscape = next(a for a in actors if a["Class"] == "ALandscape")
    props = landscape["Properties"]
    coords = props["Coordinates"]
    assert (coords["SizeX"], coords["SizeY"], coords["CellSize"]) == (1025, 769, 22.5)
    assert asset_path(props["HeightmapPath"]).stat().st_size == 1025*769*2
    with Image.open(asset_path(props["Material"]["SplatMap"])) as weights:
        assert weights.size == WEIGHT_SIZE and weights.mode == "RGBA"
    sample = terrain_sampler(landscape)
    # A capsule centre outside the shell should see the public grade,
    # while the samples just inside the wall remain under the B1 floor.
    outside = [sample(y,sign*(33+offset)) for sign in (-1,1)
               for y in np.arange(-55.55,-.31,.225) for offset in (.22,.42,.64,1.3)]
    outside += [sample(y,x) for y in (-57.25,-56.65,-56.22,-56.08)
                for x in np.arange(-32.7,32.71,.225)]
    outside += [sample(y,sign*33) for sign in (-1,1) for y in np.arange(-55.55,-.31,.225)]
    outside += [sample(-56.0,x) for x in np.arange(-32.7,32.71,.225)]
    inside = [sample(y,sign*32.69) for sign in (-1,1) for y in np.arange(-55.55,-.31,.225)]
    inside += [sample(-55.65,x) for x in np.arange(-32.65,32.66,.225)]
    assert min(outside) >= -.31, min(outside)
    assert max(inside) <= -5.42, max(inside)
    print(f"Perimeter: {len(outside):,} exterior samples remain at public grade and "
          f"{len(inside):,} protected interior samples sit below the basement floor")


if __name__ == "__main__":
    main()
