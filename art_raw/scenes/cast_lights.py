"""Add a palette-colored spark at the palms on release and recoil."""

from pathlib import Path
import sys

from PIL import ImageDraw

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import PREVIEW, ROOT, hero_moves, read_ready, stone, write_ready, NEAREST
from motion_gallery import gallery


COLORS = {
    "priest":"#f0c850", "paladin":"#f0c850", "ranger":"#5ac878", "warlock":"#d278dc",
    "sorcerer":"#d278dc", "bard":"#f0c850", "druid":"#5ac878",
}
OTHER_PALMS = {
    "priest": ((26,32),(26,33)),
    "paladin": ((13,22),(33,22)),
    "ranger": ((25,33),(26,33)),
    "warlock": ((33,32),(24,36)),
}


def add_cast_lights(hero, frames, hit, hands, other_palms):
    lit = list(frames)
    tone = COLORS[hero]
    white = "#f0ece0"
    for phase, other in enumerate(other_palms):
        index = hit+phase
        frame = lit[index].copy()
        pen = ImageDraw.Draw(frame)
        x,y = hands[index]
        x = min(frame.width-6,x+2)
        y = max(4,y-1)
        if phase == 0:
            pen.line([(x-2,y+2),(x,y),(x+2,y-2)],fill=tone,width=2)
            pen.line((x-1,y,x+2,y),fill=tone)
            pen.point([(x+3,y-3),(x+4,y+1),(x+1,y+3)],fill=tone)
            pen.point([(x,y),(x+1,y-1),(x+1,y)],fill=white)
        else:
            pen.line((x-1,y+1,x+1,y-1),fill=tone)
            pen.point((x+3,y-2),fill=tone)
            pen.point((x,y),fill=white)
        if other is not None:
            u,v = other
            u = max(3,u-1) if u < x-8 else min(frame.width-4,u+1)
            v = max(3,v-1)
            if phase==0 and hero in ("sorcerer","bard","druid"):
                pen.line((u-2,v+1,u+1,v-2),fill=tone)
                pen.point((u-2,v-2),fill=tone)
            pen.point([(u-1,v),(u+1,v-1)],fill=tone)
            pen.point((u,v),fill=white if phase==0 else tone)
        lit[index] = frame
    return lit


def refresh():
    folder = ROOT/"art_raw"/"frames"/"cast_lights"
    folder.mkdir(exist_ok=True)
    sheet = stone((6*48,4*48))
    for row,(hero,other) in enumerate(OTHER_PALMS.items()):
        relative = f"heroes/{hero}_cast.png"
        frames,meta = read_ready(relative)
        frames = add_cast_lights(hero,frames,meta["hit"],meta["hand"],other)
        for col,frame in enumerate(frames):
            sheet.alpha_composite(frame,(col*48,row*48))
            if col in (meta["hit"],meta["hit"]+1):
                frame.save(folder/f"{hero}_{col+1}.png")
        write_ready(relative,frames,meta)
        gallery("heroes",hero,hero_moves(hero))
    sheet.save(PREVIEW/"cast_lights_size.png")
    sheet.resize((sheet.width*3,sheet.height*3),NEAREST).save(PREVIEW/"cast_lights.png")


if __name__=="__main__":
    refresh()
