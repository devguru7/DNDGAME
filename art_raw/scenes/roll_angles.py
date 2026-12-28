"""Turn the approved tucked pose through two readable stages of a forward roll."""

import json
import math
from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import NEAREST, PREVIEW, ROOT, hero_moves, read_ready, spec, split_frames, stone, write_ready
from fighter_motion import clamp_hand
from motion_gallery import gallery


ACTORS = ("barbarian","wizard","priest")
SOURCE = ROOT/"art_raw"/"frames"/"roll_angles"


def turn(frame, hand, degrees, advance=0, mask=None):
    left,top,right,bottom = frame.getbbox()
    center = (left+right)/2, (top+bottom)/2
    spun = frame.rotate(degrees,NEAREST,center=center)
    shift = advance, frame.height-1-spun.getbbox()[3]
    result = Image.new("RGBA",frame.size)
    result.alpha_composite(spun,shift)
    angle = math.radians(degrees)
    x,y = (value+.5-pivot for value,pivot in zip(hand,center))
    hand = (round(center[0]+x*math.cos(angle)+y*math.sin(angle)+shift[0]-.5),
            round(center[1]-x*math.sin(angle)+y*math.cos(angle)+shift[1]-.5))
    skin = None
    if mask is not None:
        skin = Image.new("RGBA",mask.size)
        skin.alpha_composite(mask.rotate(degrees,NEAREST,center=center),shift)
    return result,clamp_hand(result,hand),skin


def main():
    pane = stone((5*48,3*48))
    for row, actor in enumerate(ACTORS):
        name = f"{actor}_roll"
        path = f"heroes/{name}.png"
        mask_path = f"heroes/{name}_skin.png"
        original = Image.open(SOURCE/f"{name}.png").convert("RGBA")
        originals = split_frames(original,spec(path))
        frames = list(originals)
        metadata = json.loads((SOURCE/f"{name}.json").read_text())
        source_masks = Image.open(SOURCE/f"{name}_skin.png").convert("RGBA")
        masks = split_frames(source_masks,spec(mask_path))
        hand = metadata["hand"][2]
        original_mask = masks[2]
        for index,degrees,advance in ((2,14,0),(3,-49,2)):
            frames[index],metadata["hand"][index],masks[index] = turn(
                originals[2], hand,degrees,advance,original_mask)
            metadata["head"][index] = None
        write_ready(path,frames,metadata)
        write_ready(mask_path,masks)
        for col,frame in enumerate(frames):
            pane.alpha_composite(frame,(col*48,row*48))
        gallery("heroes",actor,hero_moves(actor))
    pane.save(PREVIEW/"roll_angles_size.png")
    pane.resize((pane.width*3,pane.height*3),NEAREST).save(PREVIEW/"roll_angles.png")


if __name__=="__main__":
    main()
