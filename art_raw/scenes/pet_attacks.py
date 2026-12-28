"""Rebuild the allies' attack strips from their already drawn key poses."""

from pathlib import Path
import sys

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import BEAST_MOVES, FORMS, NEAREST, PETS, PREVIEW, ROOT, load_image, stone
from motion_gallery import gallery
from pet_motion import attack, pack, roster
from undead_motion import CROWNS, attack_keys


def main():
    board = stone((6*64*2,7*64))
    index = 0
    for folder,names in (("pets",PETS),("forms",FORMS)):
        for actor in names:
            source=ROOT/"art_raw"/"frames"/f"{folder}_{actor}_motion"
            keys = attack_keys(actor) if actor in CROWNS else [
                load_image(source/f"key_{label}.png") for label in ("stand","walk","load","strike")]
            rest,step,loading,strike=keys
            blows,timing=attack(actor,rest,step,loading,strike,form=folder=="forms")
            blows=pack(f"{folder}/{actor}","attack",blows,timing,3)
            gallery(folder,actor,BEAST_MOVES)
            x,y = (index//7)*6*64,(index%7)*64
            for i,pose in enumerate(blows):
                board.alpha_composite(pose,(x+i*64+(64-pose.width)//2,y+64-pose.height))
            index += 1
    roster()
    board.save(PREVIEW/"pet_attacks_size.png")
    board.resize((board.width*2,board.height*2),NEAREST).save(PREVIEW/"pet_attacks.png")


if __name__=="__main__":
    main()
