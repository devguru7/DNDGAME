"""Show the source poses and play finished movements without a game build."""

import argparse
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import NEAREST, PREVIEW, gif_durations, read_ready, stone


def gallery(folder, name, moves):
    prefix = f"{folder}_{name}" if folder in ("pets","forms") else name
    sides = [name + "_" + move for move in moves]
    assets = [read_ready(f"{folder}/{stem}.png") for stem in sides]
    width = max(76, assets[0][0][0].width+16)
    height = width
    panel = stone((width * max(len(frames) for frames, _ in assets), height * len(assets)))
    for row, ((frames, info), stem) in enumerate(zip(assets, sides)):
        sequence = []
        for i, pose in enumerate(frames):
            x = (width - pose.width) // 2
            y = height - pose.height - 12
            background = stone((width, height))
            background.alpha_composite(pose, (x, y))
            panel.alpha_composite(background, (i * width, row * height))
            sequence.append(background.resize((width * 3, height * 3), NEAREST))
        durations = info["ms"]
        if stem.endswith("_windup"):
            sequence = sequence + sequence[-2:] * 3
            durations = durations + durations[-2:] * 3
        suffix = stem[len(name):]
        sequence[0].save(PREVIEW / f"{prefix}{suffix}_body.gif", save_all=True,
                         append_images=sequence[1:], loop=0, duration=gif_durations(durations), disposal=2)
    panel.resize((panel.width * 2, panel.height * 2), NEAREST).save(PREVIEW / f"{prefix}_motions.png")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", choices=("heroes", "monsters", "npc"))
    parser.add_argument("name")
    parser.add_argument("moves", nargs="+")
    args = parser.parse_args()
    gallery(args.folder, args.name, args.moves)
