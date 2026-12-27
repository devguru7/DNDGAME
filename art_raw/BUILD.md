# Сборка картинок захода 1

Из корня проекта запусти команды с Python 3 и Pillow. В облачной среде можно предварительно выполнить `source /workspace/.thirdbell-art-venv/bin/activate`.

```bash
python3 tools/sprites.py prepare art_raw/frames/fighter_lit.png heroes/fighter.png --content 28 29
python3 tools/sprites.py prepare art_raw/concepts/wizard_study_2.png heroes/wizard.png --content 28 29
python3 tools/sprites.py prepare art_raw/frames/guard_brass.png monsters/guard.png --content 28 29
python3 tools/sprites.py prepare art_raw/frames/longsword_long.png weapons/longsword.png
python3 tools/sprites.py strip heroes/fighter_left.png art_raw/frames/fighter_lit_left_{0,1,2,3,4,5,6}.png \
  --ms 20 50 20 30 90 60 60 --hit 4 \
  --hand 32 31 --hand 13 30 --hand 17 28 --hand 35 27 --hand 37 28 --hand 31 36 --hand 32 31 \
  --head 26,24 21,27 25,25 24,24 26,24 27,27 26,24
python3 tools/sprites.py trail
python3 tools/sprites.py check
python3 tools/sprites.py show heroes/fighter_left.png weapons/longsword.png swings/longsword_left.png
```

У стоек две картинки без JSON, как в ART.md. У анимаций число кадров, время и координаты хвата записаны в JSON рядом с PNG. Точка хвата меча в показе находится на (2, 7), ноль координат отсчитывается от левого верхнего угла. У следа точка привязки совпадает с центром холста.

Для эскизов воина сравнили два варианта с крупными пикселями и два плоских рисунка. В 32×32 у крупнопиксельных вариантов лучше сохранились плечи и плащ. Позы нарисованы по увеличенной стойке. Шлем и латунные застёжки перенесены из неё в кадры движения.
