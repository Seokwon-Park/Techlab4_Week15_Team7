"""Staggered light stone courses for the arrival deck and upper court."""
import numpy as np
from PIL import Image


TEXTURE = "Upper_Court_Stone.png"
WEST, EAST, SOUTH, NORTH = 0., 21., -57., 1.


def uv(x,y):
    return (x-WEST)/(EAST-WEST),(y-SOUTH)/(NORTH-SOUTH)


def write_texture(assets):
    # The Hitori static material defaults to a clamp sampler. Map both
    # surfaces to the same metre-scaled atlas so courses cross the seam.
    width,height = 1024,2048
    dx,dy = (EAST-WEST)/width,(NORTH-SOUTH)/height
    x = WEST+(np.arange(width)+.5)*dx
    y = SOUTH+(np.arange(height)[:,None]+.5)*dy
    course,stone_length = .24,.91
    rows = np.floor((x-WEST)/course).astype(int)
    offset_y = y-SOUTH+(rows%2)*stone_length/2
    stones = np.floor(offset_y/stone_length).astype(int)
    rng = np.random.default_rng(8334)
    tone = rng.uniform(-5,5,(rows.max()+1,stones.max()+1))[rows,stones]
    # Filter the thin mortar joints over a texel to preserve them obliquely.
    def joint(coordinate,period,filter_width):
        distance = abs((coordinate+period/2)%period-period/2)
        return np.clip((.007+filter_width/2-distance)/filter_width,0,1)
    seams = np.maximum(joint(x-WEST,course,dx),joint(offset_y,stone_length,dy))
    brightness = tone-32*seams+rng.normal(0,1.8,(height,width))
    pixels = np.clip(np.array((202,197,185))+brightness[:,:,None],0,255).round().astype("uint8")
    Image.fromarray(pixels).save(assets/TEXTURE,compress_level=3)
