# Где что лежит (чтобы не искать заново)

Сверено на коммите `45be7d0` (25.12). Номера строк потом сдвинутся: ищи по имени.
Все пути от `game/`.

## Точки входа для 2D

| Что | Где |
| --- | --- |
| Разбор флагов запуска | `main.gd`, `_ready()` (стр. 20): `--имя=значение` → `_options` |
| Флаг `--2d` | `main.gd`, `_play()` → `in_2d` в `view/game_view.gd` (ставится до `setup`), там же `world2d` |
| Картинка мира в 2D | `view2d/world2d.gd`: `ground` (сюда класть карту и фигурки по `spot()`), `centre_on`, `to_screen`, `to_world` |
| Камера в 2D | `view2d/camera2d.gd`: за телом игрока и к курсору, числа сдвига; чья мышь — `_has_mouse()` и `_capture()` в `game_view.gd` |
| Экран игры | `view/game_view.gd` (2731 строка, читать кусками) |
| — арена и камера | `var _arena`, `var _camera` (стр. 108–109), `_build_world()` (223) |
| — снимок сервера, создание фигурок | `_on_snapshot()` (289), `Figure.new()` (309) |
| — пинг | `_send_ping()`, `_ping()`; в 2D место — `spot()` в `view2d/pointer2d.gd`, метка — `view2d/pings2d.gd` (`view.pings`): `marks`, `shown()`; проверка — `test_panels2d` |
| Чья мышь в 2D | `_has_mouse()`, `_page_open()`, `_hand_over()` в `game_view.gd`: новая страница с мышью — строка в `wants_mouse()` в `view/hud.gd` |
| — ввод и камера | `_unhandled_input()` (1424), `_update_camera()` (2090) |
| Что под курсором в 2D | `view2d/pointer2d.gd` (`view.pointer`): `look()` раз в кадр ставит `found` (`target`, `ally`, `floor` — пол, `level` и `led` — высота груди, `aim`) и `view._yaw`; `sweep()` — росчерк; дальше решает `view/aiming.gd`; проверка — `test_pointer2d` |
| Стрелки на дальних | `view2d/far2d.gd` (`view.far`): `marks`, `under()`; стрелку и слова рисуют общие `edge()`, `arrow()`, `words()` |
| Ходьба | `view/controls.gd`, `move_vector()`: в 3D от взгляда, в 2D от сторон картинки; взгляд `view._yaw` в 3D крутит `_mouse()`, в 2D — `pointer2d.gd`; проверка — `test_walk2d` |
| Берут точку через 3D-камеру | остались `floats.gd`, `hand_zone.gd` (в 2D вместо него `blow2d.gd`), `shot_zone.gd` (в 2D не виден, П4.2), `wardrobe.gd` (своё окно); место в окне для обоих показов — `to_screen()` в `game_view.gd` |
| Карта | `core/map.gd`: `height_at`, `walkable`, `stone`; полы, стены, ступени и перила — `core/blocks.gd`, тела из них делает `sim/arena.gd` |
| Карта в 2D | `view2d/ground2d.gd`: рисует `core/blocks.gd` один раз в картинку `Land`, первый ребёнок `world2d.ground` |
| Шаги игрока на сервере | `net/inputs.gd` (`[номер, move, yaw, running]`), move в осях мира x/z; залежавшиеся шаги выбрасывает `take()`: стоя скоро, на ходу позже, в перекате никогда |
| Общее у 3D-фигурки и 2D | `view/body.gd`: поля, ход за снимками (`trail`), препятствие для своего шага, имя и состояние словами (`title`, `senses`), пустые жесты; от него `view/figure.gd` и `view2d/actor2d.gd`, создаёт `new_figure()` в `game_view.gd` |
| Тело в 2D | `view2d/actor2d.gd`: `seen_at`, `seen_yaw`, `above`, `token`, `plate`; сам невидим |
| Вид тела в 2D | `view2d/token2d.gd`: круг или картинка из `ART.md`, буквы и цвета (`LOOKS`), клин взгляда, тень, полоса здоровья; лежит в `world2d.bodies` |
| Расы в 2D | `layers()` в `view2d/token2d.gd`: кадр, кожа, голова; цвета кожи `SKINS`, точки стоек `anchors()` в `art2d.gd` |
| Предметы места в 2D | `view2d/props2d.gd`: что стоит (`_stand`, среди тел в `world2d.bodies`) и что на воде (`_wet`); места берёт из `Decor.things`, `Decor.lamps`, `core/map.gd`; плитки — `_tiles`, `variant` в `ground2d.gd`, вода — `sea2d.gdshader` |
| Стены, штабели, решётка в 2D | `_raise` в `ground2d.gd`, `stack` и `_shut` в `props2d.gd`; тело из плиток — `Art.built`; папка героя, врага или жителя — `Art.folder`; тест «без ленты» — `Art.still` |
| Картинки в 2D | `view2d/art2d.gd`: `picture("heroes/fighter")` или null, `grip()` — точка хвата; `off` — как без картинок (`only=test_x:bare`); файлы приносит `tools/art.sh`, проверяет `test_art2d` |
| Движения по кадрам в 2D | `view2d/motion2d.gd` (`token.motion`): какая лента и кадр (`deed`, `frame`), след (`trail`), поворот оружия `TURNS`, что в руке у врага `HOLDS`; `contact()` — через сколько будет виден удар, его ждут `when_it_lands()` в `actor2d.gd`, `say()` в `floats2d.gd`, `shake()` в `impacts2d.gd`; предел — `Feel.LATE`; проверка — `test_motion2d` |
| Середина тела в 2D | `token2d.gd`: `feet()` — место на полу, `middle()` — грудь картинки или центр круга, `half()`, `drawn()`; `chest()` — на сколько выше |
| Удар ближним в 2D | `view2d/blow2d.gd` (`view.blow`): `ground` — сектор на полу и линия удара, `circles` — круги у цели; числа из `look()` и `arm()` в `view/aiming.gd`; проверка — `test_blow2d` |
| Прицел выстрела в 2D | `view2d/shot2d.gd` (`view.aimed`): `path` — линия и чем кончится, `circles`; числа из `shot_now()`; круги, общие с ударом, — `view2d/rings2d.gd` |
| Полёты в 2D | `view2d/flights2d.gd` (`view.flights`): таблица `LOOKS` «событие → вид, скорость, цвет», `tell()`, `flying`, `ends`; цепь гарпуна; `along()`, `seen()` — путь; здесь же стрелы на полу; проверка — `test_shot2d` |
| Числа над телами в 2D | `view2d/floats2d.gd`: место в окне; когда и какие слова — `view/floats.gd`, `say()` |
| Клинок, блок и след удара в 2D | `view2d/gesture2d.gd` (`token.gesture`): `swing`, `rise`, `guard`, `met`; зовёт `actor2d.gd`; `met("hit"/"miss"/"armor"/"block", откуда)` объявлен в `view/body.gd` |
| Имя над телом в 2D | `view2d/nameplate2d.gd`: буквы в точках окна, лежит в `world2d.words`; бледнеет вместе с полоской здоровья, пока лежит на чужом теле (`_hides`) |
| Опасности на полу в 2D | `view2d/dangers2d.gd` (`view.dangers`; чем залито — `COVERS`): `LOOKS` «слово `warns` из `C.MONSTERS` → форма, цвет, имя» (новый удар врага — строка здесь), `SPREAD` — что расстелили герои (только контур, П7), `zones`, `finds()`, `called` — кто бьёт героя (для `far2d.gd`); проверка — `test_dangers2d` |
| E и колесо у цели вплотную | `view/at_hand.gd` (`view.at_hand`): `whom`, `deed`, `notch`, `words`; надпись в 2D — `view2d/offer2d.gd`; что первее — `former_deed()` в `game_view.gd`; помощь на сервере — `sim/help.gd` |
| Круг всех действий (Tab) | `view/ring.gd` (`view.ring`): `entries()` — что на нём; новое умение класса появляется само; клавиша — `HOLDS["ring"]` в `view/settings.gd` |
| Учебный двор | `view/practice.gd` — двор и ход уроков, `view/school.gd` — уроки нового боя, первые клавиши, обычная ошибка; совет — `Ease.ADVICE` |
| Жесты заклинаний | `core/games/gestures.gd` (таблица), `sling.gd`, `assign.gd`, `sim/book.gd` (`_gesture`, `fizzles`), `view/games/sling_panel.gd`, `assign_panel.gd`, `view/living_book.gd` (`by_gesture`) |
| Стойки воина и сторона замаха в 2D | `view2d/stances2d.gd` (`view.stances`); стороны — `SIDES`, `COUNTERS` в `core/hand.gd`, решает `sim/block.gd` |
| Форма опасности | `view2d/danger_shape2d.gd`: `of()` — многоугольники пола с вырезанными стенами и этажами, `filled()` — заполнение |
| Сила удара в 2D, все числа | `view2d/feel2d.gd`: тряска, стоп-кадр, вспышка, отлёт, пыль, свет ламп; выключатели — `shake` и `flashes` в `view/settings.gd` |
| Что удар делает с телом в 2D | `view2d/struck2d.gd` (`token.struck`): `aside` — сдвиг только картинки, `white`; зовут `met()`, `hold()` и `apply()` в `actor2d.gd`; `token.middle()` — всегда настоящее место; проверка — `test_feel2d` |
| Тряска и пыль в 2D | `view2d/impacts2d.gd` (`view.impacts`): `tell()` — события, `shake()` — зовёт `_jolt()` из `game_view.gd`, `dust()`; двигает картинку `world2d.shake()`, прицел и имена на месте |
| Свет ламп в 2D | `view2d/torches2d.gd`: пятно под каждой лампой из `lamps` в `view/decor.gd`, `flicker()` |
| Эффекты лентами в 2D | `view2d/effects2d.gd` (`view.effects`): таблицы «что → какая лента» (`HITS`, `ON_BODY`, `STATES`, `HARMS`), `play()`, `over()` — на теле, `burst()` и `along()` — по площади, `lands()` — конец полёта; настройка `fewer`; `test_effects2d` |
| Экран боя | `view/battle_screen.gd`: `hero_plate.gd` портрет, `deed_bar.gd` умения (`lines` — таблица кнопок), `side_plate.gd` переключатели; F1 — `key_list.gd`; курсор — `view2d/cursor2d.gd`; `test_deed_bar` |
| Рамки и окна | `view/frames.gd` — рамка по краям, `view/windows.gd` — одеть окно (`dress`, `row`, `chip`, `theme`), `view/digits.gd` — цифры, `view/die.gd` — кубик; герой в меню — `view2d/doll2d.gd`; `test_windows`, `test_die` |
| Края пола, тени, отметины | `view2d/shore2d.gd` |

## Что повторить в `view2d/actor2d.gd` (из `view/figure.gd`)

Сделано в П2.1: всё это объявлено в `view/body.gd`; жест оживает, когда `actor2d.gd` переопределит его метод. `test_actor2d` сам
сверяет список с текстом `view/`, а `test_everybody2d` зовёт каждый метод и каждое событие для всех, кто есть в таблицах `core/`.

Поля: `kind target_pos target_yaw data own predicted led solid look origin guise kin form on_map
focus busy calm backs glowing hunted cursed cursed_own coat open ghostly lift hop saddle steed perch
perch_yaw aloft shrunk echoes`.

Методы: `look_of build is_carved apply show_will set_open dreaming set_near set_first_person wear
set_ghostly cast strum defend block shove roar palm_at hand_at exhale rise arrive hurl answer glide
swing smite flinch set_cracked windup keep_up trail away_from_perch eyes_at`.

Перед работой проверь поиском по `view/`, кто что вызывает: лишнее можно сделать пустым.

## Сервер и правила

| Что | Где |
| --- | --- |
| Команда героя / мастера | `sim/match.gd`: `command()` (793), `game_master()` (625), `add_hero()` (232) |
| Проверка команд из сети | `net/server.gd`: `SCHEMA` (34), `MASTER_KINDS` (29), `_handle()` (478) |
| Сохранение | `sim/save.gd` |
| Два вида боя | `core/combat.gd` (`OLD`, `NEW`), сервер спрашивает `m.combat` |
| Помощь прицелу от бонуса | `core/hand.gd`: `GRACE` |
| Бой руками | `sim/hand.gd`, `flight.gd`, `block.gd`, `roll.gd`, `unaimed.gd`; замахи — `sim/threats.gd` |
| Числа, враги, колокол, волны | `core/config.gd`; здоровье смотрителя по числу героев — `core/finale.gd` |
| Миссия и финал | `sim/mission.gd` |
| Голос | `voice/voice.gd`, `voice/phrases.gd` |
| Группы тестов | `tests/run.gd` (`SUITES`, `GROUPS`) |

Обращения к `Combat.NEW` / `Combat.OLD` (число строк), для П5.1: `sim/` — threats 7, hand 7, roll 6,
match 6, answers 4, block 3, blows 3, lag 3; по 2: actor, flight, grimoire, harpoon, leap, quiver,
reactions, shelter, strikes; по 1: breath, charge, hound, kindred, mail, past, pets, powers, rest,
save, senses, shots, sorcerer, stance, tempo, unaimed, warlock, zone. `net/` — server 2, client 1.

## Показ по механикам (что переносить)

| Механика | Файлы `view/` |
| --- | --- |
| Заклинания и эффекты | `spellwork surge wild oath abyss trail wind` |
| Волшебник, гримуар | `grimoire_view grimoire_panel spell_page` |
| Колдун, чародей, виды | `warlock_view sorcerer_view kin_view` |
| Спутники и звери | `pets_view beast_motion bird_motion` |
| Вещи и ситуации | `gear_view situations_view wares` |
| Прицел и удар руками | `aiming hand_view hand_zone shot_zone keyed_shots block_bar turn_bar breath_bar answer_bar` |
| Комната и герой | `creator wardrobe heroes menu` |
| Мастер | `director_panel judge_panel gm_tools` |

Классы на сервере: `sim/bard.gd druid.gd monk.gd paladin.gd ranger.gd sorcerer.gd warlock.gd`;
воин, волшебник, жрец, плут, варвар — в общих `match`, `blows`, `powers`, `grimoire`, `reactions`.

## Мини-игры и книга (П5–П7)

| Что | Где |
| --- | --- |
| Какая игра у умения | `core/plays.gd` (`ALL`, `CASTS`, `of`), поле `play` в `core/abilities.gd` |
| Доли оценки | `core/hand.gd`: `SHARES`, `WORDS` |
| Поза «колдую» для друзей | команда `focus`, `sim/match.gd` |
| Книга: таблица и подготовка | `core/grimoire.gd` (`ALL`, `ROOM`, `FIRST`, `ALWAYS`, `refusal`) |
| Книга: сервер | `sim/grimoire.gd` (`cast`, `study`) |
| Книга: окна | `view/grimoire_panel.gd` (K), `view/grimoire_view.gd` (7–0) |
| Голос и Ctrl | `view/controls.gd`: `speak`, `fall_silent`, `from_book`; `voice/phrases.gd` |
| Звери друида | `core/forms.gd`: `ORDER` (wolf, bear, cat) |
| Зрение врагов (для плута) | `sim/senses.gd` |
| Свой огонь по герою | `caught`, `missed`, `still_leaving` в `sim/zone.gd`; слова журнала — `HandView.thrown` |
| Вырваться (E держать) | `sim/wrest.gd`, срок `HandRules.wrest`, снимок `wrest`, полоска `view/wrest_bar.gd` |
| Кубик или руки | `core/ways.gd`, `sim/way.gd`, список мест `WAYS.md`, команда `ways` |
| Мини-игры | `core/games/` (колода, движки, карточки), `sim/games.gd`, `view/games/host.gd`, `panel.gd`, `<движок>_panel.gd`; открывает `Controls._plays` |
| Сложность игр, срыв | `core/games/ease.gd` (ширина, попытки, метка), `sim/games.gd` (`width`, `_slips`), оружие — `weight`, `slip` в `core/arms.gd`; проверка задержки `view/tap_check.gd` |
| Книга волшебника: листы, руны, подготовка, привал | `core/games/book.gd`, `sim/book.gd`; экран — `view/living_book.gd`, `view/games/book_panel.gd`, `view/games/leaves_panel.gd` |
| Место заклинания на полу 2D | `view2d/places2d.gd` рисует то же, что `view/marker.gd` в 3D; считает `game_view._place` |
| Проверки, спасброски, смерть, сосредоточение игрой | `sim/trials.gd`; вопрос «сменить заклинание» — `view/thread_ask.gd` |
