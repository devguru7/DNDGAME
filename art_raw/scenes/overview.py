"""Build the current art overview from published previews."""

from pathlib import Path
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import NEAREST, PREVIEW


def make(label, path, target_width=None, crop=None):
    image = Image.open(PREVIEW / path).convert("RGBA")
    if crop is not None:
        image = image.crop(crop(image))
    if target_width:
        image = image.resize((target_width, round(image.height*target_width/image.width)), NEAREST)
    return label, image


def overview():
    width = 1056
    sections = [
        make("Двор и причал", "lighthouse_large.png", width),
        make("Герои и враги", "characters.png", width, lambda image: (0,50,image.width,430)),
        make("Оружие", "weapons.png", width, lambda image: (0,0,image.width,image.height//3)),
    ]
    body_sections = []
    for actor, label in (("fighter","Воин"),("guard","Страж"),("wizard","Маг"),
                         ("rogue","Плут"),("barbarian","Варвар"),("priest","Жрец"),
                         ("ranger","Следопыт"),("paladin","Паладин"),("monk","Монах"),
                         ("warlock","Колдун"),("sorcerer","Чародей"),("bard","Бард"),
                         ("druid","Друид"),("lookout","Дозорный"),("keeper","Хранитель"),
                         ("mechanic","Механик")):
        filename = f"{actor}_motions.png"
        if (PREVIEW / filename).exists():
            body_sections.append(make(label,filename,(width-24)//3))
    panels = [make("Расы", "races.png", 522), make("Следы попаданий", "swings.png", 510)]
    if (PREVIEW/"decor.png").exists():
        sections.append(make("Предметы маяка", "decor.png", width,
                             lambda image: (0,0,image.width,image.height//3)))

    if (PREVIEW/"structures.png").exists():
        sections.append(make("Стены, ворота и груз", "structures.png", width))
    if (PREVIEW/"companions.png").exists():
        sections.append(make("Спутники и облики", "companions.png", width))
    if (PREVIEW/"items_size.png").exists():
        sections.append(make("Значки предметов", "items_size.png", width))
    if (PREVIEW/"window_frames_size.png").exists():
        sections.append(make("Рамки окон", "window_frames_size.png", width))
    if (PREVIEW/"race_height_size.png").exists():
        sections.append(make("Рост рас", "race_height_size.png", width))
    if (PREVIEW/"motion_height_size.png").exists():
        sections.append(make("Рост в движении", "motion_height_size.png", width))
    section_height = sum(image.height+48 for _,image in sections)
    panels_height = max(image.height for _,image in panels)+52
    animation_height = sum(max(image.height for _,image in body_sections[i:i+3])+48
                           for i in range(0,len(body_sections),3))
    canvas = Image.new("RGBA",(width+64,section_height+panels_height+animation_height+110),"#14121c")
    pen = ImageDraw.Draw(canvas)
    title = ImageFont.truetype("DejaVuSerif.ttf",36)
    caption = ImageFont.truetype("DejaVuSans.ttf",21)
    pen.text((32,22),"Третий звон",font=title,fill="#f0ece0")

    def put(x,y,label,image):
        pen.text((x,y+3),label,font=caption,fill="#e8c08a")
        canvas.alpha_composite(image,(x,y+34))

    y = 81
    for label,image in sections:
        put(32,y,label,image)
        y += image.height+48
    x=32
    for label,image in panels:
        put(x,y,label,image)
        x += image.width+24
    y += panels_height
    for i in range(0,len(body_sections),3):
        row = body_sections[i:i+3]
        x=32
        for label,image in row:
            put(x,y,label,image)
            x += image.width+12
        y += max(image.height for _,image in row)+48
    canvas.save(PREVIEW / "all.png")


if __name__ == "__main__":
    overview()
