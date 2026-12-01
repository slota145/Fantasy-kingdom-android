class_name Research
extends RefCounted
## Technologies of the campaign (data/techs.json, docs/game-design.md "Technologie i nowe budynki").
## Every faction gathers science points each turn (capital, libraries); they flow into the tech it researches.
## A tech's effects are numbers summed per faction (value()); Campaign, Heroes and the battles read them.

const CLASS_INFANTRY := 0
const CLASS_RANGED := 1
const CLASS_CAVALRY := 2
const CLASS_OTHER := 3
## Effects a battle reads (passed to BattleSim.set_tech as "tech0" / "tech1").
const BATTLE_FIELDS: PackedStringArray = ["armor", "dmg_all", "dmg_infantry", "dmg_ranged", "dmg_cavalry", "hp_cavalry",
		"dmg_vs_evil", "heal", "rune_shield", "regen_anywhere", "spell_cost", "chain_jumps", "prism_beams"]

var c: Campaign
var state: Array[Dictionary] = []   # per faction: {done: [keys], current: key or "", points: float}
var _cache: Dictionary = {}         # faction -> {field: summed value}


func _init(campaign: Campaign) -> void:
	c = campaign


func setup() -> void:
	state.clear()
	for fac in c.factions:
		state.append({"done": [], "current": "", "points": 0.0})
	_cache.clear()


static func rules() -> Dictionary:
	return GameData.table("techs")["rules"]


static func all() -> Dictionary:
	return GameData.table("techs")["techs"]


static func data(key: String) -> Dictionary:
	return all().get(key, {})


static func branches() -> PackedStringArray:
	return PackedStringArray(rules()["branches"])


## The common techs of a branch at a level (two of them), in data order.
static func at(branch: String, level: int) -> Array[String]:
	var out: Array[String] = []
	for k: String in all():
		var d := data(k)
		if not d.has("race") and String(d["branch"]) == branch and int(d["level"]) == level:
			out.append(k)
	return out


## The race's own techs (early first).
static func race_techs(race: String) -> Array[String]:
	var out: Array[String] = []
	for k: String in all():
		if String(data(k).get("race", "")) == race:
			out.append(k)
	out.sort_custom(func(a: String, b: String) -> bool: return int(data(a)["needs"]) < int(data(b)["needs"]))
	return out


static func cost(key: String) -> float:
	var d := data(key)
	if d.has("race"):
		return float(rules()["race_costs"][str(int(d["needs"]))])
	return float(rules()["costs"][clampi(int(d["level"]) - 1, 0, 4)])


## Battle class of a unit kind: ranged (missiles, beams), cavalry (raised in stables), infantry (other fighters).
static func unit_class(kind: String) -> int:
	var u := GameData.unit(kind)
	if u.get("machine", false) or u.get("structure", false) or u.get("naval", false):
		return CLASS_OTHER
	if u.get("projectile", false) or u.get("beam", false):
		return CLASS_RANGED
	var req: Dictionary = u.get("requires", {})
	if (req.get("buildings", []) as Array).has("stables") or (req.get("upgraded", []) as Array).has("stables"):
		return CLASS_CAVALRY
	return CLASS_INFANTRY


# ------------------------------------------------------------------ state

func _st(f: int) -> Dictionary:
	if f < 0 or f >= state.size():
		return {}
	return state[f]


func known(f: int, key: String) -> bool:
	return (_st(f).get("done", []) as Array).has(key)


func current(f: int) -> String:
	return String(_st(f).get("current", ""))


func points(f: int) -> float:
	return float(_st(f).get("points", 0.0))


func done_list(f: int) -> Array:
	return _st(f).get("done", [])


## Sum of an effect over the faction's known techs (0 for none or no faction).
func value(f: int, field: String) -> float:
	if f < 0 or f >= state.size():
		return 0.0
	if not _cache.has(f):
		var out := {}
		for k: String in state[f]["done"]:
			var fx: Dictionary = data(k).get("effects", {})
			for e: String in fx:
				out[e] = float(out.get(e, 0.0)) + float(fx[e])
		_cache[f] = out
	return float(_cache[f].get(field, 0.0))


## A tech effect plus the same effect of f's kingdom-wide buildings (the forge: dmg_all, armor).
func total(f: int, field: String) -> float:
	return value(f, field) + c.kingdom_bonus(f, field)


## Does f know a tech that unlocks `what` (an upgrade or a building)?
func unlocked(f: int, what: String) -> bool:
	for k: String in done_list(f):
		if String(data(k).get("unlock", "")) == what:
			return true
	return false


## Highest level of the branch where f knows a common tech (0 = none).
func branch_level(f: int, branch: String) -> int:
	var lvl := 0
	for k: String in done_list(f):
		var d := data(k)
		if not d.has("race") and String(d["branch"]) == branch:
			lvl = maxi(lvl, int(d["level"]))
	return lvl


## Is the tech open to f now (its race, its level reached, not known yet)?
func available(f: int, key: String) -> bool:
	var d := data(key)
	if d.is_empty() or f < 0 or f >= state.size() or known(f, key):
		return false
	if d.has("race"):
		return String(d["race"]) == String(c.factions[f]["race"]) and branch_level(f, d["branch"]) >= int(d["needs"])
	return branch_level(f, d["branch"]) >= int(d["level"]) - 1


func options(f: int) -> Array[String]:
	var out: Array[String] = []
	for k: String in all():
		if available(f, k):
			out.append(k)
	return out


## Science per turn of f (from its income: capital, libraries, academies, astrology).
func science(f: int) -> float:
	return float(c.income(f).get("science", 0.0))


## Turns until the current tech is known at this pace (-1 = nothing chosen or no science).
func turns_left(f: int) -> int:
	var key := current(f)
	var per := science(f)
	if key == "" or per <= 0.0:
		return -1
	return maxi(1, ceili((cost(key) - points(f)) / per))


func choose(f: int, key: String) -> bool:
	if not available(f, key):
		return false
	state[f]["current"] = key
	return true


## Adds the turn's science; completes techs (the rest carries over). The AI picks its next tech at once; the
## player's points wait until they choose. Returns the techs completed.
func add_points(f: int, amount: float) -> Array[String]:
	var out: Array[String] = []
	var st := _st(f)
	if st.is_empty():
		return out
	st["points"] = float(st["points"]) + maxf(amount, 0.0)
	if String(st["current"]) == "" and not c.factions[f]["player"]:
		st["current"] = ai_pick(f)
	while String(st["current"]) != "" and float(st["points"]) >= cost(st["current"]):
		var key := String(st["current"])
		st["points"] = float(st["points"]) - cost(key)
		(st["done"] as Array).append(key)
		_cache.erase(f)
		out.append(key)
		st["current"] = "" if c.factions[f]["player"] else ai_pick(f)
	return out


## The AI's choice: the race's weight of the branch per point of cost; race techs first, later-stage techs last.
func ai_pick(f: int) -> String:
	var weights: Dictionary = rules()["ai"].get(String(c.factions[f]["race"]), {})
	var best := ""
	var best_score := -1.0
	for k in options(f):
		var d := data(k)
		var score := float(weights.get(String(d["branch"]), 1.0)) / cost(k)
		if d.has("race"):
			score *= 2.0
		if d.get("soon", false):
			score *= 0.3
		if k == "writing" or k == "astrology":   # more science first: academies
			score *= 3.0
		if score > best_score:
			best_score = score
			best = k
	return best


## Battle effects of f for BattleSim.set_tech ({field: value}).
func battle_values(f: int) -> Dictionary:
	var out := {}
	for field in BATTLE_FIELDS:
		var v := total(f, field)
		if v != 0.0:
			out[field] = v
	return out


## What technologies and the Forge add to a unit `kind` ({field: value}, battle_values or BattleSim.tech):
## [{icon, key, value}] for the UI — icon = assets/ui/upgrades/<icon>.png, tr(key) % value = its text.
static func unit_upgrades(values: Dictionary, kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var u := GameData.unit(kind)
	if u.is_empty() or u.get("structure", false) or u.get("naval", false):
		return out
	var cls := unit_class(kind)
	var field: String = ["dmg_infantry", "dmg_ranged", "dmg_cavalry", ""][cls]
	var dmg := float(values.get("dmg_all", 0.0)) + (float(values.get(field, 0.0)) if field != "" else 0.0)
	var fights := float(u.get("damage", 0.0)) > 0.0 and String(u.get("raise", "")) == "" and float(u.get("charm_time", 0.0)) <= 0.0
	if fights and dmg > 0.0:
		out.append({"icon": String(["melee", "ranged", "cavalry", "melee"][cls]), "key": "UPG_DAMAGE", "value": roundi(dmg * 100.0)})
	if fights and float(values.get("dmg_vs_evil", 0.0)) > 0.0:
		out.append({"icon": "holy", "key": "UPG_VS_EVIL", "value": roundi(float(values["dmg_vs_evil"]) * 100.0)})
	if float(values.get("armor", 0.0)) > 0.0:
		out.append({"icon": "armor", "key": "UPG_ARMOR", "value": roundi(float(values["armor"]))})
	if cls == CLASS_CAVALRY and float(values.get("hp_cavalry", 0.0)) > 0.0:
		out.append({"icon": "health", "key": "UPG_HEALTH", "value": roundi(float(values["hp_cavalry"]) * 100.0)})
	if float(u.get("heal", 0.0)) > 0.0 and float(values.get("heal", 0.0)) > 0.0:
		out.append({"icon": "heal", "key": "UPG_HEAL", "value": roundi(float(values["heal"]) * 100.0)})
	if float(u.get("shield", 0.0)) > 0.0 and float(values.get("rune_shield", 0.0)) > 0.0:
		out.append({"icon": "rune", "key": "UPG_RUNE", "value": roundi(float(values["rune_shield"]) * 100.0)})
	return out


## Upgrades of a whole army (each icon once, the best value): for the army panel.
static func army_upgrades(values: Dictionary, units: Dictionary) -> Array[Dictionary]:
	var best := {}
	var order: Array[String] = []
	for k: String in units:
		for e in unit_upgrades(values, k):
			var id := String(e["icon"])
			if not best.has(id):
				order.append(id)
				best[id] = e
			elif int(e["value"]) > int(best[id]["value"]):
				best[id] = e
	var out: Array[Dictionary] = []
	for id in order:
		out.append(best[id])
	return out


## Auto-resolve worth of upgrades, measured by AI duels (docs/units.md, "Technologie w bitwie"): in real battles
## +15% damage evens out an army ×1.22 and +1 armour ×1.22 — far more than sqrt(damage × health) says.
const AUTO_QUALITY_EXP := 1.35
const AUTO_ARMOR := 0.2


## Worth of f's techs for an army in auto-resolve (power ~ sqrt(health × damage), as GameData.unit_power).
func auto_factor(f: int, units: Dictionary) -> float:
	if f < 0 or f >= state.size() or (done_list(f).is_empty() and total(f, "dmg_all") == 0.0):
		return 1.0
	var sum := 0.0
	var boosted := 0.0
	var dmg_class := [value(f, "dmg_infantry"), value(f, "dmg_ranged"), value(f, "dmg_cavalry"), 0.0]
	var armor := total(f, "armor")
	for k: String in units:
		var p := float(units[k]) * GameData.unit_power(k)
		var cls := unit_class(k)
		var dmg := 1.0 + total(f, "dmg_all") + float(dmg_class[cls])
		var hp := 1.0 + value(f, "hp_cavalry") if cls == CLASS_CAVALRY else 1.0
		sum += p
		boosted += p * pow(dmg * hp, AUTO_QUALITY_EXP) * (1.0 + AUTO_ARMOR * armor)
	var m := boosted / sum if sum > 0.0 else 1.0
	return m * (1.0 + value(f, "auto"))


## Ships' health in a naval battle (strong hulls, admiralty).
func naval_hp(f: int) -> float:
	return 1.0 + value(f, "ship_hp") + value(f, "naval_power")


## Soldiers aboard fight harder in a boarding.
func boarding(f: int) -> float:
	return 1.0 + value(f, "boarding")


# ------------------------------------------------------------------ save

func to_dict() -> Dictionary:
	return {"state": state}


func from_dict(d: Dictionary) -> void:
	state.clear()
	for s: Dictionary in d.get("state", []):
		var done: Array = []
		for k in s.get("done", []):
			if all().has(String(k)):
				done.append(String(k))
		var cur := String(s.get("current", ""))
		state.append({"done": done, "current": cur if all().has(cur) else "", "points": float(s.get("points", 0.0))})
	while state.size() < c.factions.size():
		state.append({"done": [], "current": "", "points": 0.0})
	_cache.clear()
