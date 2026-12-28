"""Keep the drawn undead crowns at the same native size through an attack."""

from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import BEAST_MOVES, EMPTY, NEAREST, PREVIEW, ROOT, fit, load_image, read_ready, stone
from fighter_motion import in_canvas
from motion_gallery import gallery
from pet_motion import atlas_parts, motions, pack, roster, travel


ATLAS = ROOT/"art_raw"/"concepts"/"pets_undead_grid.png"
CROWNS = {
    "zombie": ((24,18,32,26),((25,18),(24,20),(23,18))),
    "skeleton": ((23,18,31,25),((25,18),(24,20),(23,18))),
}


def fit_keys(actor,source,row):
    frames = ROOT/"art_raw"/"frames"/f"pets_{actor}_motion"
    standing = read_ready(f"pets/{actor}.png")[0][0]
    rest = in_canvas(standing)
    box,positions = CROWNS[actor]
    crown = rest.crop(box)
    keys = [rest]
    for label,original,size,point in zip(("rush","load","strike"),atlas_parts(source,row,2)[1:4],
                                        ((31,29),(32,27),(39,29)),positions,strict=True):
        pose=fit(original,(48,48),size,"feet")
        x,y=point
        pose.paste(EMPTY,(x,y,x+crown.width,y+crown.height))
        pose.alpha_composite(crown,point)
        pose.save(frames/f"matched_{label}.png")
        keys.append(pose)
    return keys


def attack_keys(actor):
    folder=ROOT/"art_raw"/"frames"/f"pets_{actor}_motion"
    return [in_canvas(read_ready(f"pets/{actor}.png")[0][0])] + [
        load_image(folder/f"matched_{label}.png") for label in ("rush","load","strike")]


def main():
    source = Image.open(ATLAS).convert("RGBA")
    motions("pets","zombie",source,0,2)
    board = stone((6*48,2*48))
    for row,actor in enumerate(CROWNS):
        rest,rush,load,strike=fit_keys(actor,source,row)
        frames=[rest,load,travel(strike,-2,0),strike,travel(strike,1,0),rest]
        pack(f"pets/{actor}","attack",frames,[45,75,45,120,65,65],3)
        board.alpha_composite(rest,(0,row*48))
        for i,pose in enumerate(frames[1:],1):
            board.alpha_composite(pose,(i*48,row*48))
        gallery("pets",actor,BEAST_MOVES)
    roster()
    board.save(PREVIEW/"undead_motion_size.png")
    board.resize((board.width*3,board.height*3),NEAREST).save(PREVIEW/"undead_motion.png")


if __name__=="__main__":
    main()
