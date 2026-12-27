"""Put the blue-white spell cue between the wizard's drawn open palms."""

from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import ROOT, load_image, read_ready, write_ready
from fighter_motion import clamp_hand, in_canvas
from races import SKINTONES


def main():
    base = ROOT / "art_raw" / "frames"
    key = base / "repair_keys"
    out = base / "action_repair"
    out.mkdir(parents=True,exist_ok=True)
    one,two,three,four = [load_image(key / f"wizard_cast_wide_{i}.png") for i in range(1,5)]
    frames = [in_canvas(read_ready("heroes/wizard.png")[0][0]),one,two.copy(),three,four,two]
    hands = [(31,33),(29,34),(32,31),(35,23),(34,27),(32,32)]
    other = [(22,32),(23,34),(24,32),(24,30),(23,32),(24,33)]
    heads = [[26,25],[26,26],[25,25],[25,25],[25,25],[25,25]]
    glow, flash = "#50a0e6", "#f0ece0"
    skin_colors = {tuple(bytes.fromhex(tone[1:])): rgb for tone,rgb in SKINTONES.items()}
    masks = []
    for pose, (x,y), (u,v) in zip(frames,hands,other):
        mask = Image.new("RGBA",pose.size)
        for cx,cy in ((x,y),(u,v)):
            for dy in range(-1,2):
                for dx in range(-2,3):
                    pixel = pose.getpixel((cx+dx,cy+dy))
                    if pixel[3] and pixel[:3] in skin_colors:
                        mask.putpixel((cx+dx,cy+dy),skin_colors[pixel[:3]])
        masks.append(mask)

    gather = ImageDraw.Draw(frames[2])
    gather.point([(31,33),(32,31)],fill=glow)
    gather.point((31,32),fill=flash)
    release = ImageDraw.Draw(frames[3])
    release.line([(29,30),(32,29),(33,26),(35,25)],fill=glow,width=2)
    release.line([(30,30),(32,28),(33,26)],fill=flash)
    release.point([(31,27),(33,29),(36,24),(30,31),(36,28)],fill=glow)
    release.point((34,27),fill=flash)
    recoil = ImageDraw.Draw(frames[4])
    recoil.line([(32,29),(34,28),(35,26)],fill=glow)
    recoil.point([(37,26),(35,27)],fill=flash)
    recoil.point((37,29),fill=glow)

    for index,image in enumerate(frames,1):
        image.save(out / f"wizard_cast_{index}.png")
    write_ready("heroes/wizard_cast.png",frames,{
        "frame":[48,48],"ms":[20,50,30,100,60,50],"hit":3,
        "hand":[clamp_hand(im, hand) for im,hand in zip(frames,hands)],
        "head":heads,
    })
    write_ready("heroes/wizard_cast_skin.png",masks)


if __name__ == "__main__":
    main()
