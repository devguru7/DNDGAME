"""Transfer the four-row race proportions to every upright hero movement."""

import json
from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import HEIGHT_MOVES, HEROES, NEAREST, PREVIEW, READY, hero_moves, read_ready, spec, stone, write_ready
from race_height import seam_cost
from races import DETAILS, place_head


# On these high wind-up frames the generic cut crosses a wide shoulder plate.
# Taking the neighboring seam keeps the breastplate's outline intact.
PLATE_SEAMS = {
    ("heroes/fighter_over_tall.png",1): {34,36,39,42},
    ("heroes/fighter_over_tall.png",2): {30,36,38,42},
    ("heroes/paladin_over_low.png",2): {33,35,38,42},
}


def section_rows(frame,head,hand,hat_reach):
    _,top,_,bottom = frame.getbbox()
    neck = top+12 if head is None else head[1]+hat_reach
    candidates = set(range(neck,bottom-3))-{hand[1]}
    if len(candidates)<4:
        raise ValueError("мало места ниже головы для четырёх строк")
    used = set()
    for space in (15,12,8,5):
        aim = bottom-space
        available = candidates-used
        separated = {row for row in available if all(abs(row-other)>1 for other in used)}
        row = min(separated or available,key=lambda y:(seam_cost(frame,y)+3*abs(y-aim),y))
        used.add(row)
    return used


def transfer(frame,size,sequence,dx,dy):
    image = Image.new("RGBA",size)
    for result_y,original_y in enumerate(sequence,dy):
        image.paste(frame.crop((0,original_y,frame.width,original_y+1)),(dx,result_y))
    return image


def variation(frames,info,masks,actor,label,name):
    size=spec(name).size
    dx=(size[0]-frames[0].width)//2
    _, anchor, _ = DETAILS[actor]
    hat_reach=DETAILS[actor][0][3]-anchor[1]
    art,skin,hands,heads=[],[],[],[]
    for i,(frame,head,hand) in enumerate(zip(frames,info["head"],info["hand"],strict=True)):
        rows = section_rows(frame,head,hand,hat_reach)
        rows = PLATE_SEAMS.get((name,i),rows)
        if label=="tall":
            sequence=[y for y in range(frame.height) for _ in range(2 if y in rows else 1)]
        else:
            sequence=[y for y in range(frame.height) if y not in rows]
        dy=size[1]-len(sequence)
        mapped={row:y for y,row in reversed(list(enumerate(sequence,dy)))}

        def joint(point):
            return None if point is None else [point[0]+dx,mapped[point[1]]]

        art.append(transfer(frame,size,sequence,dx,dy))
        hands.append(joint(hand))
        heads.append(joint(head))
        if masks:
            skin.append(transfer(masks[i],size,sequence,dx,dy))
        if head is not None:
            # Ensure every row of the head and any raised hand above it stayed intact.
            end=head[1]+hat_reach
            start=frame.getbbox()[1]
            shift=heads[-1][1]-head[1]
            assert frame.crop((0,start,frame.width,end)).tobytes()==art[-1].crop(
                (dx,start+shift,dx+frame.width,end+shift)).tobytes(), (name,i,"head")

    write_ready(name,art,{**info,"frame":list(size),"hand":hands,"head":heads})
    if skin:
        write_ready(name.removesuffix(".png")+"_skin.png",skin)
    return art,heads


def main():
    board=stone((6*58,6*56))
    count=0
    for row,actor in enumerate(HEROES):
        sample = "over" if "over" in hero_moves(actor) else "cast" if "cast" in hero_moves(actor) else "kick"
        for move in hero_moves(actor):
            if move not in HEIGHT_MOVES:
                continue
            stem=f"heroes/{actor}_{move}"
            frames,info=read_ready(stem+".png")
            masks=read_ready(stem+"_skin.png")[0] if (READY/(stem+"_skin.png")).is_file() else []
            index=info["hit"]
            x,y=(row//6)*174,(row%6)*56
            if move==sample:
                board.alpha_composite(frames[index],(x+63,y+55-frames[index].height))
            for col, (height,race) in enumerate((("low","dwarf"),("tall","goliath"))):
                art,heads=variation(frames,info,masks,actor,height,f"{stem}_{height}.png")
                count+=1
                if move==sample:
                    pose=art[index]
                    offset = (x+116*col+(58-pose.width)//2,y+55-pose.height)
                    if heads[index] is not None:
                        overlay=read_ready(f"heads/{actor}_{race}.png")[0][0]
                        place_head(board,pose,overlay,offset,heads[index])
                    else:
                        board.alpha_composite(pose,offset)
    print(f"Движения низкого и высокого роста: {count} лент")
    board.save(PREVIEW/"motion_height_size.png")
    board.resize((board.width*3,board.height*3),NEAREST).save(PREVIEW/"motion_height.png")


if __name__=="__main__":
    main()
