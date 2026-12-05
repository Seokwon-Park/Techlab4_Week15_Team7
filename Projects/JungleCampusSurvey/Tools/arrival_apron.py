"""Granite paving and flush nosings on the two curved roadside steps."""
from PIL import Image, ImageDraw


TEXTURE = 'Arrival_Apron_Granite.png'
TILE = 2.4
WEST, SOUTH = -7.2, -79.2
COLS, ROWS = 17, 10


def uv(x,y):
    return (x-WEST)/(COLS*TILE), (y-SOUTH)/(ROWS*TILE)


def write_texture(assets, curb, inner, upper_ring):
    # Native OBJ materials are clamped. Repeat the project's granite at
    # its real metre scale in one atlas shared by both exposed surfaces.
    px=128
    with Image.open(assets/'Granite.png') as source:
        stone=source.convert('RGB').resize((px,px),Image.Resampling.LANCZOS)
    atlas=Image.new('RGB',(px*COLS,px*ROWS))
    for j in range(ROWS):
        for i in range(COLS):
            atlas.paste(stone,(i*px,j*px))

    def pixels(points):
        return [(round((x-WEST)*px/TILE),round((y-SOUTH)*px/TILE)) for x,y in points]

    # The light coping belongs to the top of the step. A separate plane
    # above the pavers aliases against them when viewed along the frontage.
    width=round(2*.115*px/TILE)
    upper=Image.new('L',atlas.size)
    ImageDraw.Draw(upper).polygon(pixels(upper_ring),fill=255)
    for curve,mask in ((curb,None),(inner,upper)):
        face=atlas.copy() if mask is not None else atlas
        ImageDraw.Draw(face).line(pixels(curve),fill=(188,185,176),width=width,joint='curve')
        if mask is not None:
            atlas.paste(face,(0,0),mask)
    atlas.save(assets/TEXTURE,compress_level=4)
