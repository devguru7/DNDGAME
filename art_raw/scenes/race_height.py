"""Change stance height by four artwork rows while keeping the head at native size."""

import json
from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import HEROES, NEAREST, PREVIEW, READY, read_ready, stone, write_ready
from races import DETAILS, place_head


def seam_cost(frame,y):
    px = frame.load()
    return sum((px[x,y]!=px[x,y-1])+(px[x,y]!=px[x,y+1]) for x in range(frame.width))


def choose_rows(frame,head_bottom):
    rows = set()
    for first,last in ((max(14,head_bottom),21),(22,28)):
        candidates=sorted(range(first,last),key=lambda y:(seam_cost(frame,y),y))
        rows.add(candidates[0])
        rows.add(next(y for y in candidates[1:] if abs(y-candidates[0])>1))
    return rows


def splice(frame,bounds,rows,variant):
    top,bottom = bounds
    sequence = [y for y in range(top,bottom) if variant=="tall" or y not in rows]
    if variant=="tall":
        sequence = [y for y in sequence for _ in range(2 if y in rows else 1)]
    side = 36 if variant=="tall" else 32
    x,y = (side-frame.width)//2,side-1-len(sequence)
    result = Image.new("RGBA",(side,side))
    for i,source_y in enumerate(sequence):
        result.paste(frame.crop((0,source_y,frame.width,source_y+1)),(x,y+i))
    return result,(x,y-top)


def main():
    file = READY/"heads"/"anchors.json"
    document = json.loads(file.read_text())
    variants = document["heights"] = {}
    board = stone((6*42,6*43))
    for index,actor in enumerate(HEROES):
        standing = read_ready(f"heroes/{actor}.png")[0]
        base_mask = READY/"heroes"/f"{actor}_skin.png"
        masks = read_ready(f"heroes/{actor}_skin.png")[0] if base_mask.exists() else ()
        box,_,_ = DETAILS[actor]
        rows = choose_rows(standing[0],box[3])
        width=3*42
        left,top=(index//6)*width,(index%6)*43
        board.alpha_composite(standing[0],(left+42+5,top+7))
        for variant,race,col in (("low","dwarf",0),("tall","goliath",2)):
            frames,anchors,skin = [],[],[]
            for i,frame in enumerate(standing):
                _, crown_top, _, boot_bottom = frame.getbbox()
                bounds = crown_top,boot_bottom
                resized,(dx,dy)=splice(frame,bounds,rows,variant)
                full_head = (box[0]+dx,box[1]+dy,box[2]+dx,box[3]+dy)
                assert resized.crop(full_head).tobytes()==frame.crop(box).tobytes(), (actor,variant)
                frames.append(resized)
                ax,ay=document["heroes"][actor][i]
                anchors.append([ax+dx,ay+dy])
                if masks:
                    skin.append(splice(masks[i],bounds,rows,variant)[0])
            name = f"{actor}_{variant}"
            write_ready(f"heroes/{name}.png",frames)
            if any(mask.getbbox() for mask in skin):
                write_ready(f"heroes/{name}_skin.png",skin)
            variants[name] = anchors
            head = read_ready(f"heads/{actor}_{race}.png")[0][0]
            offset = (left+col*42+(42-frames[0].width)//2,top+39-frames[0].height)
            place_head(board,frames[0],head,offset,anchors[0])
    file.write_text(json.dumps(document,indent=2)+"\n")
    board.save(PREVIEW/"race_height_size.png")
    board.resize((board.width*3,board.height*3),NEAREST).save(PREVIEW/"race_height.png")


if __name__=="__main__":
    main()
