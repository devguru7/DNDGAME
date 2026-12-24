extends RefCounted
## The fifteen conditions of SRD 5.2.1 as data: which rules each of them brings. Nothing
## here knows about the match; who has a condition and why is in sim/ailments.gd.

## no_act: no action, bonus action or reaction. still: speed 0. limp: fails Strength and
## Dexterity saves. open: attacks against have advantage. clumsy: own attacks have
## disadvantage. weak: ability checks have it. felled: a hit from beside is critical.
const ALL := {
	"blinded": {"name": "ослеплён", "noun": "Ослепление", "page": 177, "rules": ["open", "clumsy"],
		"text": "не видит; по нему бьют точнее, сам бьёт с помехой"},
	"charmed": {"name": "очарован", "noun": "Очарование", "page": 178, "rules": [], "needs_source": true,
		"text": "не может вредить тому, кто очаровал; тому легче его убедить"},
	"deafened": {"name": "оглох", "noun": "Глухота", "page": 181, "rules": [],
		"text": "ничего не слышит"},
	"exhaustion": {"name": "истощён", "noun": "Истощение", "page": 181, "rules": [],
		"text": "за каждый уровень −2 к броскам d20 и −0,75 м/с; шестой уровень смертелен"},
	"frightened": {"name": "испуган", "noun": "Испуг", "page": 182, "rules": [], "needs_source": true,
		"text": "пока видит источник страха, атакует и проверяет навыки с помехой; не может подойти ближе"},
	"grappled": {"name": "схвачен", "noun": "Захват", "page": 182, "rules": ["still"], "derived": true, "needs_source": true,
		"text": "не может уйти; других, кроме схватившего, бьёт с помехой"},
	"incapacitated": {"name": "недееспособен", "noun": "Недееспособность", "page": 184, "rules": ["no_act"],
		"text": "не может действовать и отвечать; концентрация прервана"},
	"invisible": {"name": "невидим", "noun": "Невидимость", "page": 184, "rules": [],
		"text": "бьёт точнее, по нему бьют с помехой; заклинания, которым нужно видеть цель, его не берут"},
	"paralyzed": {"name": "парализован", "noun": "Паралич", "page": 186, "rules": ["no_act", "still", "limp", "open", "felled"],
		"text": "не двигается и не действует; удар вплотную по нему всегда критический"},
	"petrified": {"name": "окаменел", "noun": "Окаменение", "page": 186, "rules": ["no_act", "still", "limp", "open"],
		"text": "камень: не действует, любой урон вполовину, яд не берёт"},
	"poisoned": {"name": "отравлен", "noun": "Отравление", "page": 186, "rules": ["clumsy", "weak"],
		"text": "атакует и проверяет навыки с помехой"},
	"prone": {"name": "лежит", "noun": "Лёжа", "page": 186, "rules": ["clumsy"], "derived": true,
		"text": "атакует с помехой; вблизи по нему бьют точнее, издали хуже"},
	"restrained": {"name": "опутан", "noun": "Опутывание", "page": 187, "rules": ["still", "open", "clumsy"],
		"text": "не двигается; по нему бьют точнее, сам бьёт и уворачивается с помехой"},
	"stunned": {"name": "ошеломлён", "noun": "Ошеломление", "page": 189, "rules": ["no_act", "limp", "open"],
		"text": "не действует, проваливает спасброски Силы и Ловкости, по нему бьют точнее"},
	"unconscious": {"name": "без сознания", "noun": "Потеря сознания", "page": 191, "rules": ["no_act", "still", "limp", "open", "felled"],
		"text": "лежит и ничего не чувствует; удар вплотную по нему всегда критический"},
}
## Spells that bring more than the condition they name. breaks: what ends them early.
const SPELLS := {
	"hypnotic": {"name": "заворожён", "rules": ["no_act", "still"], "breaks": "damage",
		"text": "смотрит на узор и не действует; очнётся от любого урона или если его растолкают"},
	"command": {"name": "склонился", "rules": ["no_act"],
		"text": "упал на колени по приказу и до следующего раунда ничего не делает"},
	"entangle": {"name": "опутан корнями", "rules": [],
		"text": "корни держат на месте: бьёт и уворачивается с помехой; вырваться — Атлетика СЛ 15"},
	"dread": {"name": "в ужасе", "rules": [],
		"text": "каждый раунд бежит прочь от чародея и не бьёт, пока есть куда бежать; опомнится, когда перестанет его видеть"},
	"suggestion": {"name": "внял внушению", "rules": [], "breaks": "damage",
		"text": "уходит подальше и ни на кого не нападает, пока его не ранят"},
	"hold": {"name": "удержан", "rules": [],
		"text": "не шевелится; удар вплотную всегда критический; каждый раунд пробует вырваться, спасбросок МУД 15"},
	"lethargy": {"name": "обессилел", "rules": ["still"],
		"text": "Ускорение кончилось: раунд не двигается и не действует"},
	"ensnare": {"name": "опутан лозами", "rules": [],
		"text": "лозы с шипами держат на месте и ранят каждый раунд; вырваться — Атлетика СЛ 14"},
	"web": {"name": "в паутине", "rules": [],
		"text": "паутина держит на месте: бьёт и уворачивается с помехой; вырваться — Атлетика; горит от огня"},
	"hideous_laughter": {"name": "хохочет", "rules": ["still"],
		"text": "корчится от смеха на полу; опомнится, когда пройдёт спасбросок МУД: раз в раунд и от каждой раны"},
	"sleep": {"name": "усыплён", "rules": [], "breaks": "damage",
		"text": "цепенеет, а через раунд засыпает; разбудит рана или чужая рука"},
	"stinking_cloud": {"name": "задыхается", "rules": [],
		"text": "отравлен смрадом: раунд ни бить, ни колдовать, только идти"},
}
const WORST := 6 # exhaustion at this level kills
const PER_LEVEL := 2 # off every d20
const SLOWER := 5.0 / 30.0 # of the walking speed for every level


static func brings(kind: String, rule: String) -> bool:
	return rule in ALL[kind]["rules"]


## Whether the condition runs for a time: levels, a fall and a hold end in their own ways.
static func timed(kind: String) -> bool:
	return kind != "exhaustion" and not ALL[kind].has("derived")


## The same for one entry of an actor: its condition, or the spell behind it.
static func entry_brings(entry: Dictionary, rule: String) -> bool:
	return brings(entry["kind"], rule) or rule in SPELLS.get(entry.get("spell", ""), {}).get("rules", [])


## The word for a condition in this state: a spell has its own.
static func title(state: Dictionary, kind: String) -> String:
	return _source_of(state, kind).get("name", ALL[kind]["name"])


static func meaning(state: Dictionary, kind: String) -> String:
	return _source_of(state, kind).get("text", ALL[kind]["text"])


static func _source_of(state: Dictionary, kind: String) -> Dictionary:
	for entry: Array in state.get("ailments", []):
		if entry[0] == kind and entry.size() > 3 and SPELLS.has(entry[3]):
			return SPELLS[entry[3]]
	return {}


static func spellbound(state: Dictionary, spell: String) -> bool:
	return state.get("ailments", []).any(func(entry: Array) -> bool: return entry.size() > 3 and entry[3] == spell)


## Whether anything on this body brings this rule, as Actor.under() answers on the server.
static func under(state: Dictionary, rule: String) -> bool:
	for kind in present(state):
		if brings(kind, rule) or rule in _source_of(state, kind).get("rules", []):
			return true
	return false


## Why this one cannot act, or "" when it can.
static func helpless(state: Dictionary) -> String:
	for kind in present(state):
		if brings(kind, "no_act") or "no_act" in _source_of(state, kind).get("rules", []):
			return title(state, kind)
	return ""


## What a player or the master reads: derived conditions come from the state itself.
static func present(state: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for entry: Array in state.get("ailments", []):
		if entry[0] not in out:
			out.append(entry[0])
	if state.get("exhaustion", 0) > 0:
		out.append("exhaustion")
	if state.get("grappled", 0) != 0:
		out.append("grappled")
	if state.get("prone", false):
		out.append("prone")
	return out


const LONG := 600 # seconds that are still worth counting on the screen


## "отравлен (6 с), испуган": the longest of several sources is the one that matters.
static func words(state: Dictionary, tick: float, tps: float) -> PackedStringArray:
	var out := PackedStringArray()
	for kind in present(state):
		var word := title(state, kind)
		var until := 0.0
		for entry: Array in state.get("ailments", []):
			if entry[0] == kind:
				until = INF if entry[1] == 0 or until == INF else maxf(until, entry[1])
		if kind == "exhaustion":
			word += " %d" % state["exhaustion"]
		elif until > 0.0 and until < INF and until - tick <= LONG * tps: # hours would tell nobody anything
			word += " (%d с)" % maxi(1, ceili((until - tick) / tps))
		out.append(word)
	return out


## The table itself has to be sound before a match begins.
static func faults() -> PackedStringArray:
	var out := PackedStringArray()
	for kind: String in ALL:
		for field: String in ["name", "noun", "page", "rules", "text"]:
			if not ALL[kind].has(field):
				out.append("%s: нет поля %s" % [kind, field])
		for rule: String in ALL[kind].get("rules", []):
			if rule not in ["no_act", "still", "limp", "open", "clumsy", "weak", "felled"]:
				out.append("%s: неизвестное правило %s" % [kind, rule])
	return out
