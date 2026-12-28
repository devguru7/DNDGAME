"""Remove the baked anchor below the old gauntlet and rebuild the body strips."""

import argparse
import json
from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import EMPTY, NEAREST, PREVIEW, ROOT, lineup, spec, split_frames, stone, write_ready
from enemy_motion import assemble, previews


def main():
    name="monsters/keeper.png"
    folder=ROOT/"art_raw"/"frames"/"keeper_motion"
    original=Image.open(folder/"standing_armed_source.png").convert("RGBA")
    still=split_frames(original,spec(name))
    board=stone((64*4,64))
    for i,pose in enumerate(still):
        board.alpha_composite(pose,(i*128,0))
        pose.paste(EMPTY,(44,43,64,61))
        board.alpha_composite(pose,(i*128+64,0))
    write_ready(name,still)
    board.save(PREVIEW/"keeper_unarmed_size.png")
    board.resize((board.width*3,board.height*3),NEAREST).save(PREVIEW/"keeper_unarmed.png")
    profile=json.loads((folder.with_suffix(".json")).read_text())
    assemble("keeper",folder,profile)
    previews("keeper")
    actors=["heroes/"+hero for hero in
            "fighter wizard rogue barbarian priest ranger paladin monk warlock sorcerer bard druid".split()]
    actors+=["monsters/guard","monsters/lookout","monsters/keeper"]
    for title,scale in (("characters",3),("characters_size",1)):
        lineup(argparse.Namespace(names=[actor+".png" for actor in actors],scale=scale,name=title))


if __name__=="__main__":
    main()
