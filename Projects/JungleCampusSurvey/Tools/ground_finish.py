"""Bake one surveyed surface mask into the native landscape and the alternative OBJ."""

from math import pi

import numpy as np
from PIL import Image
import deck_paving
import crossing_paving
import court_garden
import arrival_markings
import nest

from hitori_scene import MODELS, PROJECT, rgba


TILE_SIZE = 256
TILES_PER_METER = 1 / 2.4
MASK_SIZE = (1024, 768)
BAKE_SIZE = (4096, 3072)


def swatches(grass, stone, road, garden):
    """Create seamless turf and the three stone surfaces visible outdoors."""
    row, col = np.indices((TILE_SIZE, TILE_SIZE))
    rng = np.random.default_rng(2701)
    grain = rng.normal(0, 1, row.shape)
    turf = 1.8 * np.sin(2*pi*(3*row+col)/TILE_SIZE) + 1.2*np.cos(2*pi*(row-4*col)/TILE_SIZE)
    turf += grain * 2.6
    course = row // 32
    offset = col + (course % 2) * 32
    blocks = rng.uniform(-5, 5, (8,4))[course, (offset // 64) % 4]
    joints = np.minimum(row % 32, offset % 64)
    granite = blocks + grain * 2.2 - np.where(joints == 0, 20, np.where(joints == 1, 5, 0))
    small_course = row // 16
    small_block = (col + (small_course % 2) * 16) // 32 % 8
    lighter_setts = rng.uniform(0, 1, (16,8))[small_course, small_block] > .74
    road_stone = grain*2.2 + lighter_setts*23 - (joints==0)*9
    # Rust, buff and grey paving units are visible together at the B1 door
    # and on the transverse approach. Preserve their individual outlines.
    garden_blocks = rng.uniform(-13,12,(8,4))[course,(offset//64)%4]
    garden_stone = garden_blocks + grain*1.9 - np.where(joints<2,19,0)
    def tint(color, variation):
        return np.clip(255*np.array(rgba(color)[:3]) + variation[:,:,None], 0, 255).round().astype("uint8")
    return tint(grass,turf), tint(stone,granite), tint(road,road_stone), tint(garden,garden_stone)


def sample_tile(tile, x, y):
    # The Hitori landscape uses tiled UV = world XY * TileScale. In drawing
    # coordinates X and Y are reversed relative to Hitori. PNG row 0 is top.
    u = (y * TILES_PER_METER % 1) * TILE_SIZE - 0.5
    v = (x * TILES_PER_METER % 1) * TILE_SIZE - 0.5
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    a, b = (u-i)[...,None], (v-j)[...,None]
    def pixel(du,dv):
        return tile[(j+dv) % TILE_SIZE,(i+du) % TILE_SIZE]
    return (1-b)*((1-a)*pixel(0,0)+a*pixel(1,0)) + b*((1-a)*pixel(0,1)+a*pixel(1,1))


def build(grounds):
    assets = PROJECT / MODELS
    nest.write_cladding_texture(assets)
    deck_paving.write_texture(assets)
    crossing_paving.write_texture(assets)
    court_garden.write_textures(assets)
    arrival_markings.write_textures(assets)
    tiles = swatches(grounds.GROUND, grounds.GARDEN_PAVING, grounds.ROAD_PAVING, grounds.GARDEN_TERRACE_PAVING)
    names = ("Turf.png", "Granite.png", "Road_Setts.png", "Garden_Paving.png")
    for name, tile in zip(names,tiles):
        Image.fromarray(tile).save(assets / name)
    ox, oy, _ = grounds.ORIGIN
    span_x = (grounds.COLUMNS - 1) * grounds.CELL
    span_y = (grounds.ROWS - 1) * grounds.CELL
    w,h = MASK_SIZE
    width,height = BAKE_SIZE
    weights = np.empty((h,w,4), dtype="uint8")
    for row in range(h):
        x = ox + span_x*(row+0.5)/h
        for col in range(w):
            y = oy+span_y*(col+0.5)/w
            road = round(255*grounds.road_paving(x,y))
            paved = max(road,round(255*grounds.garden_paving(x,y)))
            terrace = min(paved-road,round(255*grounds.garden_terrace_paving(x,y)))
            weights[row,col] = (255-paved,paved-road-terrace,road,terrace)
    Image.fromarray(weights).save(assets / "Garden_Weights.png")

    # Sample the mask at the same half-texel centers and in the same linear
    # color space as LandscapeSplat.hlsli. Work in strips to bound peak memory.
    baked = np.empty((height,width,3), dtype="uint8")
    y = oy + span_y*(np.arange(width)+0.5)/width
    cols = np.clip((np.arange(width)+0.5)*w/width-0.5,0,w-1)
    i = cols.astype(int)
    k = np.minimum(i+1,w-1)
    for first in range(0,height,32):
        batch = np.arange(first,min(first+32,height))[:,None]
        x = ox + span_x*(batch+0.5)/height
        rows = np.clip((batch+0.5)*h/height-0.5,0,h-1)
        j = rows.astype(int)
        l = np.minimum(j+1,h-1)
        a,b = (cols-i)[:,None],(rows-j)[...,None]
        blend = ((1-b)*((1-a)*weights[j,i]+a*weights[j,k])
                 + b*((1-a)*weights[l,i]+a*weights[l,k]))/255
        linear = np.zeros((len(batch),width,3),dtype=float)
        for index,tile in enumerate(tiles):
            if np.any(blend[...,index]):
                color = sample_tile(tile,x,y)/255
                linear += blend[...,index,None]*color**2.2
        rgb = linear**(1/2.2)
        baked[first:first+len(batch)] = (255*rgb).round().astype("uint8")
    Image.fromarray(baked).save(assets / "Garden_Surface.png", compress_level=3)
    result = {f"Albedo{i}": (MODELS/name).as_posix() for i,name in enumerate(names)}
    result.update({f"Normal{i}": "" for i in range(4)})
    result.update(SplatMap=(MODELS/"Garden_Weights.png").as_posix(), TileScale=TILES_PER_METER)
    return result
