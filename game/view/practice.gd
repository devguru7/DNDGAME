extends Node
## The practice yard: one player, a local room and nobody who hits back. The usual server
## runs the usual rules; this node only puts things back in place: the dummy heals, the
## load hangs again, spell slots return. Lessons watch what the server reports, so a step
## is done only when it really happened, by voice or by key.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Settings := preload("res://view/settings.gd")
const SpellPage := preload("res://view/spell_page.gd")
const Phrases := preload("res://voice/phrases.gd")
const Combat := preload("res://core/combat.gd")
const Reach := preload("res://core/reach.gd")
const School := preload("res://view/school.gd")

const FRIEND := 4
const HERE := Vector3(-3.0, 0, 3.2) # the dummy, the rope and the friend are all in sight
const PLACES := {100: Vector3(4.6, 0, 3.4), FRIEND: Vector3(1.0, 0, 7.0)}
const DUMMY := 200 # HP of the dummy: the luckiest fireball must not end the scene in the middle of a lesson
const REHANG := 5.0 # seconds the fallen load stays on the floor
const AGAIN := 100 # ticks between the blows of the dummy
const WALK := 3.0 # metres that are enough for the first lesson
const AWAY := 9.0 # and the dummy may stay where it was chased

## [what to do, the event that proves it, a condition on its data]. "%s" is the spoken way.
const LESSONS := {
	"wizard": [
		["Наведите прицел на стража. %s", "fire_bolt", "attack", "guard"],
		["Смените цель: светящаяся верёвка под краном. %s", "fire_bolt", "attack", "rope"],
		["Посмотрите на пол в нескольких шагах. %s", "misty_step", "misty", ""],
		["Позовите помощника: сова сядет на плечо. %s", "find_familiar", "pet_come", ""],
		["Прицел на стража, и помощник помешает ему: следующий удар точнее. %s", "familiar_attack", "pet", "guard"],
		["Отмена: зажмите %m, скажите что-нибудь и нажмите Esc", "", "cancel", ""],
		["Наведите на Асю и огонь спросит согласия: ЛКМ — бросить, ПКМ — отмена. %s", "fireball", "ask", ""]],
	"priest": [
		["Наведите прицел на стража. %s", "sacred_flame", "flame", ""],
		["Ася ранена: посмотрите на неё. %s", "healing_word", "heal", "friend"],
		["Снова на Асю. %s", "shield_of_faith", "faith", "friend"],
		["Отмена: зажмите %m, скажите что-нибудь и нажмите Esc", "", "cancel", ""]],
	"fighter": [["Подойдите к стражу и ударьте: ЛКМ", "", "attack", "guard"], ["Толкните его под груз: %1", "", "shove", ""],
		["Подойдите к столбу с верёвкой и перережьте её: %e", "", "rope_cut", ""]],
	"barbarian": [["Разозлитесь: %2. Ярость держит удар и бьёт сильнее, пока вы атакуете", "", "rage", ""],
		["Подойдите к стражу и ударьте: ЛКМ", "", "attack", "guard"],
		["%3 включает безрассудный удар: и вам, и по вам бьют точнее. Метните топорик в стража: %4", "", "hatchet", ""],
		["Срежьте секирой верёвку под краном: ЛКМ или %e", "", "rope_cut", ""]],
	"paladin": [["Подойдите к стражу и ударьте: ЛКМ", "", "attack", "guard"],
		["Держите кару наготове и ударьте: ячейка уйдёт только за попадание. Shift+%1 меняет кару. %s", "divine_smite", "attack", "smite"],
		["Ася ранена: подойдите к ней вплотную и посмотрите на неё. %s", "lay_on_hands", "lay", "friend"],
		["Освятите меч. %s", "sacred_weapon", "hallowed", ""],
		["Прикажите стражу упасть на колени. %s", "command", "command", "guard"],
		["Прикройте Асю. %s", "vow_faith", "faith", "friend"],
		["Позовите скакуна: посмотрите на пол в двух шагах. %s", "find_steed", "pet_come", ""],
		["Подойдите к скакуну и сядьте в седло: %e. В седле %r — галоп, %e — спешиться", "", "saddle", "up"],
		["Отмена: зажмите %m, скажите что-нибудь и нажмите Esc", "", "cancel", ""]],
	"monk": [["Подойдите к стражу и ударьте: ЛКМ. Каждый удар другой: кулак, ладонь, нога", "", "attack", "guard"],
		["Шквал: %1. Очко сосредоточения и бонусное действие дают ещё два удара. Shift+%1 меняет приём, он виден слева", "", "open_hand", ""],
		["%3 готовит оглушение: следующее попадание его проверит. Включите и ударьте", "", "stun_try", ""],
		["Уйдите от врага шагом ветра: %2", "", "wind_step", ""],
		["Метните кинжал в стража: %4", "", "dagger", ""],
		["Подойдите к столбу с верёвкой и перережьте её кинжалом: %e", "", "rope_cut", ""]],
	"bard": [
		["Наведите прицел на стража. %s", "vicious_mockery", "mock", "guard"],
		["Дайте Асе кость вдохновения: посмотрите на неё. %s", "bardic_inspiration", "bardic", "friend"],
		["Ася ранена: снова на неё. %s", "bard_healing", "heal", "friend"],
		["Прогоните стража. %s", "dissonant_whispers", "whispers", "guard"],
		["Заворожите стража: квадрат на полу не должен задеть вас и Асю. %s", "hypnotic_pattern", "pattern", ""],
		["Отмена: зажмите %m, скажите что-нибудь и нажмите Esc", "", "cancel", ""]],
	"druid": [
		["Наведите прицел на стража. %s", "starry_wisp", "attack", "guard"],
		["Опутайте стража: посмотрите на пол у его ног. %s", "entangle", "entangle", ""],
		["Ася ранена: подойдите к ней вплотную и посмотрите на неё. %s", "cure_wounds", "heal", "friend"],
		["Обернитесь зверем (Shift+%1 меняет выбор). %s", "wild_shape", "wild_shape", ""],
		["Подбегите к стражу и ударьте: ЛКМ", "", "attack", "guard"],
		["Вернитесь в свой облик: %1", "", "wild_end", ""],
		["Позовите молнию на стража, потом ещё раз — уже без ячейки. %s", "call_lightning", "lightning", ""]],
	"ranger": [
		["Наведите прицел на стража: ЛКМ. Издали это лук, вплотную — клинки", "", "attack", "guard"],
		["Пометьте добычу: каждое попадание сильнее на 1d6, а с павшего врага метка переходит даром. %s", "hunters_mark", "mark", "guard"],
		["Держите лозы наготове и попадите в стража. %s", "ensnare", "snare", "guard"],
		["Засейте пол шипами: посмотрите на пол за стражем, они ранят любого, кто по ним идёт. %s", "spike_growth", "spikes", ""],
		["Ася ранена: подойдите к ней вплотную и посмотрите на неё. %s", "ranger_healing", "heal", "friend"],
		["Прочтите следы: %e там, где рядом ходил враг", "", "tracks", ""],
		["Пошлите собаку на стража. %s", "hound_attack", "pet", "guard"],
		["Отмена: зажмите %m, скажите что-нибудь и нажмите Esc", "", "cancel", ""]],
	"warlock": [
		["Наведите прицел на стража: полетят два луча, один за другим. %s", "eldritch_blast", "attack", "guard"],
		["Каждый луч можно направить отдельно: ЛКМ по стражу и сразу, пока ждёт второй, ЛКМ по светящейся верёвке", "", "attack", "rope"],
		["Сглазьте стража: +1d6 к каждому вашему попаданию. Shift+%1 — чему он помешает. %s", "hex", "hex", "guard"],
		["Накройте стража тьмой: внутрь видите только вы. Сглаз при этом спадёт. %s", "darkness", "darkness", ""],
		["Удержите стража: он человек. %s", "hold_person", "hold", ""],
		["Призовите клинок договора, потом тем же знаком вернёте лучи. %s", "pact_blade", "forge", ""],
		["Откройте договор: Shift+%4. Там толчок лучей, урон клинка, воззвания и обряд, который возвращает ячейку", "", "pact", ""],
		["Отмена: зажмите %m, скажите что-нибудь и нажмите Esc", "", "cancel", ""]],
	"sorcerer": [
		["Соберите силу в ладони и метните в стража. %s", "sorcerous_burst", "burst", ""],
		["Смените стихию: Shift+%1. У каждой свой цвет, вид и звук, и у врагов бывают слабости. Потом бросьте сферу в стража. %s", "chromatic_orb", "orb", "guard"],
		["Приготовьте приём метамагии: %4. Золотое кольцо в ладонях — следующее подходящее заклинание изменится. Удержите %3 и увидите, кого сбережёт пламя. %s", "sorcerer_fireball", "craft", ""],
		["Превратите очки чародейства в ячейку: Shift+%4, потом цифра 1", "", "font", ""],
		["Возьмите в грудь дыхание дракона. %s", "dragon_breath", "breath", ""],
		["Подойдите к стражу на четыре метра и выдохните: %2", "", "exhale", ""],
		["Высвободите врождённую магию. %s", "innate_sorcery", "unleash", ""],
		["Отмена: зажмите %m, скажите что-нибудь и нажмите Esc", "", "cancel", ""]],
	"rogue": [["Наведите прицел на стража и выстрелите: ЛКМ", "", "attack", "guard"], ["Смените оружие: %1", "", "swap", ""],
		["Попадите в светящуюся верёвку или перережьте её: %e", "", "rope_cut", ""]],
}

var server: Node
var view: Node
var client: Node
var step := 0
var school := School.new()

var _new := false # the new way: in the flat picture
var _rows: Array = []
var _first := false # the basics have not been gone through yet
var _walked := 0.0
var _was := Vector3.INF
var _bonus := true
var _blow_at := 0

var _kind := ""
var _lying := 0.0
var _hurt := 0.0
var _astray := 0.0
var _held := 0.0
var _grown := 0.0
var _set := false


func setup(game_server: Node, game_view: Node, game_client: Node, kind: String) -> void:
	server = game_server
	view = game_view
	client = game_client
	_kind = kind
	_new = view.world2d != null
	_first = _new and not Settings.read("schooled")
	view._games.graded.connect(func(engine: String, game: Dictionary, inputs: Array) -> void:
		school.saw(engine, game, inputs)
		if school.played >= School.GAMES:
			_did("graded", {}))
	view._living.thrown.connect(func() -> void: _did("thrown", {}))
	client.event_received.connect(_on_event)
	view._abyss.opened.connect(func() -> void: _did("pact", {}))
	view._spoken.ended.connect(func(how: String) -> void:
		if how in ["cancel", "ask"]:
			_did(how, {}))


func lessons() -> Array:
	if not _new:
		return LESSONS[_kind]
	if _rows.is_empty():
		_rows = School.lessons(_kind, _first, _kind not in ["priest", "bard", "druid"], LESSONS[_kind])
	return _rows


## Whether only the first keys are shown.
func novice() -> bool:
	return _first and step < School.BASICS.size()


## The key of readiness: the next lesson, whether this one has come off or not.
func skip() -> void:
	if _new and step < lessons().size():
		_next()


func _next() -> void:
	step += 1
	_walked = 0.0
	school.played = 0
	if _first and step == School.BASICS.size():
		Settings.put("schooled", true)
		Settings.store()


## The word of the lesson there is now, see view/school.gd.
func _word() -> String:
	return lessons()[step][4] if step < lessons().size() and lessons()[step].size() > 4 else ""


func text() -> String:
	if step >= lessons().size():
		return "Готово! Пробуйте что угодно: силы, груз и цель восстанавливаются. Esc — меню" + ("" if not _new else "\nВплотную страж бьёт в ответ" + ("" if school.advice() == "" else "\n" + school.advice()))
	var lesson: Array = lessons()[step]
	var line: String = lesson[0]
	line = line.replace("%m", Settings.key_name("magic")).replace("%1", Settings.key_name("skill1")).replace("%2", Settings.key_name("skill2")).replace("%3", Settings.key_name("skill3")).replace("%4", Settings.key_name("skill4")).replace("%e", Settings.key_name("use")).replace("%r", Settings.key_name("run"))
	if lesson[1] != "":
		var by_key := SpellPage.key_of(lesson[1], view.quick_spells())
		var ready: bool = view._spoken.voice != null and view._spoken.voice.state == "ready"
		var phrases: Array = Phrases.entry(lesson[1])["voice"]
		line = line.replace("%s", ("Зажмите %s, скажите «%s» или «%s» и отпустите. Без голоса: %s" % [Settings.key_name("magic"), phrases[0], phrases[1], by_key]) if ready
			else "Нажмите %s. Чтобы произносить формулы, включите микрофон: Esc, «Настройки», «Голос»" % by_key)
	if _new:
		line = School.spelled(line, _kind) + "\n%s — дальше" % "Enter" + ("" if school.advice() == "" else "\n" + school.advice())
	return "Тренировка %d из %d. %s" % [step + 1, lessons().size(), line]


func _did(what: String, data: Dictionary) -> void:
	if step >= lessons().size():
		return
	var lesson: Array = lessons()[step]
	if lesson[2] != what:
		return
	var goal: Variant = data.get("target", 0)
	if (lesson[3] == "guard" and not (goal is int and goal == 100)) or (lesson[3] == "rope" and not (goal is String and goal == "rope")) or (lesson[3] == "friend" and not (goal is int and goal == FRIEND)) \
			or (lesson[3] == "smite" and not data.has("smite")) or (lesson[3] == "up" and data["what"] != "up") \
			or lesson[3] in ["kept", "counter"] and not data.get(lesson[3], false):
		return
	_next()


func _on_event(event: Dictionary) -> void:
	var data: Dictionary = event["data"]
	if data.get("actor", client.seat) == client.seat:
		_did(event["kind"], data)
		if _new and event["kind"] in School.STRIKES:
			_did("strike", {"target": data.get("target", 100)})
			if data.get("crit", false):
				_did("open", {})


func _physics_process(delta: float) -> void:
	if not is_instance_valid(server) or client.seat < 1:
		return
	var sim: Node = server.sim
	var hero: Node = sim.actors.get(client.seat)
	if hero == null:
		return
	if sim.phase == "lobby":
		if _new:
			sim.game_master("combat", {"value": Combat.NEW})
		sim.game_master("start", {"scene": "yard"})
		_set = false
	elif sim.phase == "ended":
		sim.game_master("replay", {})
		_set = false
	if not _set:
		_set = true
		sim.brains.clear()
		sim.guard_attacks = false
		if not sim.actors.has(FRIEND):
			sim.add_hero(FRIEND, "fighter" if _kind != "fighter" else "priest", "Ася")
		hero.position = Vector3(HERE.x, Map.height_at(HERE.x, HERE.z), HERE.z)
		hero.face_towards(PLACES[100])
		for id: int in PLACES:
			var at: Vector3 = PLACES[id]
			sim.actors[id].position = Vector3(at.x, Map.height_at(at.x, at.z), at.z)
			sim.actors[id].face_towards(hero.position)
		sim.actors[FRIEND].hp = sim.actors[FRIEND].max_hp - 15
		_hurt = 0.0
		sim.actors[100].max_hp = DUMMY
		sim.actors[100].hp = DUMMY
	if step < lessons().size(): # somebody has called and mounted before being told to
		var lesson: Array = lessons()[step]
		if lesson[2] == "pet_come" and not sim.Pets.owned(sim, hero.id, lesson[1]).is_empty() or lesson[2] == "saddle" and hero.mount != 0:
			step += 1
	if _new:
		_watch(sim, hero)
	hero.refill(sim.combat)
	hero.blade_until = 0 if hero.blade_until > 0 and hero.blade_until < sim.tick + C.BLADE_TICKS - int(REHANG * C.TPS) else hero.blade_until # so that it can be hallowed again
	_grown = _grown + delta if hero.conc.get("kind", "") == "spikes" else 0.0
	if _grown > AWAY: # the next lessons walk over the same floor
		sim.Powers.end_concentration(sim, hero, "")
	if hero.hp <= hero.max_hp / 2:
		hero.hp = hero.max_hp
	var guard: Node = sim.actors.get(100)
	if guard != null and guard.hp <= DUMMY / 2:
		guard.hp = guard.max_hp
	if guard != null: # chased or pushed away, the dummy comes back to its place
		_astray = _astray + delta if guard.flee_until <= sim.tick and guard.flat_distance(PLACES[100]) > 3.0 else 0.0
		if _astray > AWAY:
			guard.position = Vector3(PLACES[100].x, Map.height_at(PLACES[100].x, PLACES[100].z), PLACES[100].z)
			guard.face_towards(hero.position)
	var friend: Node = sim.actors.get(FRIEND)
	if friend != null: # always a little hurt, never lost
		_hurt += delta
		if friend.hp <= 5 or (friend.hp >= friend.max_hp - 4 and _hurt > 6.0):
			friend.hp = friend.max_hp - 15
			_hurt = 0.0
		_held = _held + delta if friend.bardic_until > 0 else 0.0
		if _held > REHANG: # so that the die can be given again
			friend.bardic_until = 0
	_lying = _lying + delta if sim.cargo == "landed" else 0.0
	if _lying > REHANG:
		sim.cargo = "intact"
		sim.rope_hp = C.ROPE_HP
		sim.cargo_hit_at = 0


## The new way: what is not an event of the server, and the blows of the dummy.
func _watch(sim: Node, hero: Node) -> void:
	if _was.is_finite():
		_walked += hero.flat_distance(_was)
	_was = hero.position
	if _walked >= WALK:
		_did("walked", {})
	var bonus: bool = sim.Tempo.bonus_ready(sim, hero)
	if _bonus and not bonus: # it has just been spent
		_did("quick", {})
	_bonus = bonus
	match view._living.stage:
		"runes":
			_did("leaf", {})
		"leaf":
			_did("leaf", {})
		"aim":
			_did("laid", {})
	if view._living.halt.visible:
		_did("halt", {})
	if _word() == "hurt" and hero.hp == hero.max_hp:
		hero.hp = hero.max_hp - 10
	if hero.form != "" and step < lessons().size() and lessons()[step][2] == "graded":
		sim.Druid.leave(sim, hero, true)
	var guard: Node = sim.actors.get(100)
	if guard == null:
		return
	var strikes := _word() == "blows" or step >= lessons().size()
	sim.guard_attacks = strikes or guard.windup_until > 0
	if strikes and sim.tick >= _blow_at and guard.windup_until == 0 and guard.can_act() and hero.in_fight() and Reach.near(guard.position, hero.position, hero.radius):
		_blow_at = sim.tick + AGAIN
		sim.Tempo.hurry_main(sim, guard)
		sim.Threats.start_swing(sim, guard, hero)
