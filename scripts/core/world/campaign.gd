class_name Campaign
extends RefCounted
## The strategic game: factions, province ownership, buildings, armies, turns and the AI.
## Pure data (no nodes). The map is regenerated from config on load, so a save holds only the state.

const RESOURCES: PackedStringArray = ["gold", "wood", "stone", "food", "mana"]
const MAX_LEVEL := 4
const AI_COLORS: PackedStringArray = ["#d8443c", "#2f9b4f", "#e08a1e", "#8a52c8", "#1fa3a8", "#d6b21c", "#d4508f",
		"#7b4a26", "#a6cf2e", "#23407a", "#efe6c8", "#5c5f70", "#7a1630", "#6fd3d0", "#b9a0e8", "#f08070"]
const MAX_AI := 15   # opponents in one game (new game setup offers 1..MAX_AI)
const RECRUIT_BATCH := 10
const MP_UNIT := 2   # movement points per plain step: a road halves a step (data "move" costs are in steps)
const MOVE_POINTS := 3 * MP_UNIT
const CAPITAL_YIELD := {"gold": 12, "food": 4, "wood": 2, "stone": 2, "mana": 1, "science": 2}   # the court and its lands
const FLEET_MOVE_POINTS := 3   # sea zones a fleet sails per turn
const BOARDING_SHARE := 0.25   # soldiers aboard add this share of their power to a fleet in a naval battle
const SHIP_ROLES: PackedStringArray = ["transport", "warship", "flagship"]

var config: Dictionary = {}
var map: WorldMap
var turn: int = 1
var factions: Array[Dictionary] = []    # {id, race, color, player, alive, res: {gold..mana}, capital}
var owner: PackedInt32Array = []        # faction id or -1 (neutral)
var level: PackedInt32Array = []
var buildings: Array = []               # per province: Array of building keys
var upgraded: Array = []                # per province: Array of upgraded building keys (elite units)
var garrison: PackedInt32Array = []     # neutral defenders: their power in knights
var garrison_base: PackedInt32Array = []  # the garrison's starting strength (weekly growth is a share of it)
var garrison_race: PackedStringArray = []  # race of a free province's defenders
var traits: PackedStringArray = []         # province trait (data/traits.json) or ""
var devastated: PackedInt32Array = []      # turns a raided province still yields less
var blight: PackedFloat32Array = []        # 0..1: how far the land has turned (undead wasteland, demons' scorched earth)
var blight_kind: PackedStringArray = []    # "" / "wasteland" / "scorched" (data/campaign.json -> blight)
var week_event: String = ""                # this week's rule (data/weekly.json), "" = none
## Free-land warriors holding a kingdom's province (week event "invasion"): province -> {race, units}.
## The province yields nothing until its owner beats them.
var invaders: Dictionary = {}
var armies: Array[Dictionary] = []      # {id, faction, province, units: {kind: n}, mp, path: [provinces]}
var next_army_id: int = 1
## Fleets at sea: {id, faction, zone, ships: {kind: n}, mp, path: [zones], cargo: {kind: n}} (docs/naval.md).
## An army landing on a hostile coast is an army in the target province with "landing": fleet id until its battle.
var fleets: Array[Dictionary] = []
var next_fleet_id: int = 1
var rng := RandomNumberGenerator.new()
var winner: int = -1                    # faction id once only one is left
## AI attacks on the player waiting for the player's choice (fight / auto-resolve): [{army, province}].
## While it is not empty the turn is between begin_end_turn() and finish_end_turn().
var pending_defenses: Array[Dictionary] = []
var ending_turn: bool = false
var diplomacy: Diplomacy
## Offers from AI factions waiting for the player's answer: [{from, kind: peace|alliance|trade}]
var pending_proposals: Array[Dictionary] = []   # between begin_end_turn() and finish_end_turn() (survives save/load)
var random_events: CampaignEvents               # random events and their timed effects
var heroes: Heroes                              # heroes leading armies (scripts/core/world/heroes.gd)
var research: Research                          # technologies (scripts/core/world/research.gd)
## Soul harvest (undead race perk) after a won battle: {faction, army, pool: {kind: n}} until used or the next battle.
var pending_harvest: Dictionary = {}
## Roads per province (tech "roads"): 0 none, 1 being built (ready next turn), 2 built. A step between two road
## provinces costs half. Anyone may use them.
var roads: PackedByteArray = []
var caravans: Caravans                          # trade routes (scripts/core/world/caravans.gd)
var spies: Spies                                # spies on the map (scripts/core/world/spies.gd)
var scenario_state: Dictionary = {}             # the running scenario's state (scripts/core/world/scenarios.gd)


# ------------------------------------------------------------------ setup

## A new campaign. `pre_map`: the world already generated from this config (the start pick reuses it).
## cfg "start": the player's chosen capital; "scenario" and "modifiers": see data/scenarios.json, modifiers.json.
static func new_game(cfg: Dictionary, pre_map: WorldMap = null) -> Campaign:
	var c := Campaign.new()
	c.config = cfg.duplicate(true)
	if not c.config.has("gen"):
		c.config["gen"] = MapGenerator.VERSION   # loaded saves keep the version they were made with
	c.map = pre_map if pre_map != null else MapGenerator.generate(c.config)
	c.rng.seed = int(cfg.get("seed", 1)) * 7919 + 1
	var n := c.map.province_count
	c.owner.resize(n)
	c.owner.fill(-1)
	c.level.resize(n)
	c.level.fill(1)
	c.garrison.resize(n)
	c.garrison_race.resize(n)
	c.blight.resize(n)
	c.blight_kind.resize(n)
	c.roads.resize(n)
	for p in n:
		c.buildings.append([])
		c.upgraded.append([])
		var g := float(GameData.terrain(c.map.terrain[p]).get("garrison", 8))
		if c.has_modifier("barbarian_lands"):
			g *= 2.0
		g *= Scenarios.mod_value(c, "age_of_dragons", "garrison_mult")
		c.garrison[p] = int(round(g * c.rng.randf_range(0.8, 1.3)))
	var ai_count := clampi(int(cfg.get("ai_count", 3)), 1, MAX_AI)
	var capitals := c._pick_capitals(ai_count + 1, int(cfg.get("start", -1)), Scenarios.reserved(c))
	var ai_colors := ai_palette(GameData.table("races").get(cfg.get("race", "light"), {}).get("color", "#3f6fe0"))
	var quick := c.has_modifier("quick_start")
	for i in capitals.size():
		var race: String = cfg.get("race", "light") if i == 0 else c._ai_race(i)
		var color: String = GameData.table("races").get(race, {}).get("color", "#3f6fe0") if i == 0 else ai_colors[(i - 1) % ai_colors.size()]
		var res := {"gold": 300, "wood": 120, "stone": 100, "food": 120, "mana": 20}
		if quick:
			for k: String in res:
				res[k] *= 3
		c.factions.append({"id": i, "race": race, "color": color, "player": i == 0, "alive": true,
				"res": res, "capital": capitals[i]})
		var cap := capitals[i]
		c.owner[cap] = i
		c.level[cap] = 2
		c.buildings[cap] = ["barracks", "farm"]
		c.garrison[cap] = 0
		var army: Dictionary = (GameData.table("races")[race].get("start_army", {"knight": 20}) as Dictionary).duplicate()
		var mult := (2.0 if quick else 1.0) * Scenarios.mod_value(c, "veterans", "army_mult")
		for k: String in army:
			army[k] = int(round(int(army[k]) * mult))
		c._add_army(i, cap, army)
	for fac in c.factions:   # the undead and the demons have ruled their capitals' land for ages
		var k := c.blight_of(int(fac["id"]))
		if k != "":
			c.blight[int(fac["capital"])] = 1.0
			c.blight_kind[int(fac["capital"])] = k
	for p in n:   # after the capitals (rolled last, so the same seed still gives the same capitals)
		c.garrison_race[p] = c._roll_neutral_race(p) if c.owner[p] == -1 else c.default_neutral_race(p)
	c._roll_traits()
	Scenarios.setup_world(c)
	c.devastated.resize(n)
	c.garrison_base = c.garrison.duplicate()
	c.diplomacy = Diplomacy.new(c)
	c.diplomacy.setup(Diplomacy.PEACE)
	Scenarios.setup_diplomacy(c)
	c.random_events = CampaignEvents.new(c)
	c.heroes = Heroes.new(c)
	c.heroes.setup()
	if c.has_modifier("veterans"):   # every kingdom's first hero starts experienced
		for h in c.heroes.heroes:
			c.heroes.raise_to(h, int(Scenarios.mod_value(c, "veterans", "hero_level", 1.0)))
	c.research = Research.new(c)
	c.research.setup()
	c.caravans = Caravans.new(c)
	c.spies = Spies.new(c)
	return c


## Race of a free province's defenders: the terrain's race(s), sometimes any other.
func _roll_neutral_race(p: int) -> String:
	var rules := GameData.table("campaign")
	var own: Array = (rules["neutral_races"] as Dictionary).get(map.terrain[p], ["light"])
	if rng.randf() < float(rules["other_race_chance"]):
		var others: Array[String] = []
		for k: String in GameData.table("races"):
			if GameData.table("races")[k]["enabled"] and not own.has(k):
				others.append(k)
		if not others.is_empty():
			return others[rng.randi() % others.size()]
	return String(own[0] if own.size() == 1 or rng.randf() < 0.65 else own[rng.randi() % own.size()])


## Province traits (data/traits.json): about a third of the provinces, never a capital; ruins have a bigger garrison.
func _roll_traits() -> void:
	traits.resize(map.province_count)
	var table := GameData.table("traits")
	var chance := minf(float(table["chance"]) * Scenarios.mod_value(self, "gold_rush", "trait_mult"), 0.9)
	for p in map.province_count:
		if owner[p] >= 0 or rng.randf() >= chance:
			continue
		var total := 0.0
		var pool: Array[String] = []
		for k: String in table:
			var t: Variant = table[k]
			if t is Dictionary and ((t["terrain"] as Array).is_empty() or (t["terrain"] as Array).has(map.terrain[p])):
				pool.append(k)
				total += float(t["weight"])
		var roll := rng.randf() * total
		for k in pool:
			roll -= float(table[k]["weight"])
			if roll <= 0.0:
				traits[p] = k
				break
		if traits[p] == "" and not pool.is_empty():
			traits[p] = pool[pool.size() - 1]
		garrison[p] = int(round(garrison[p] * float(trait_data(p).get("garrison", 1.0))))


## The trait of province p ({} if none).
func trait_data(p: int) -> Dictionary:
	if p < 0 or p >= traits.size() or traits[p] == "":
		return {}
	return GameData.table("traits").get(traits[p], {})


## Distinct rare goods faction f holds (each raises its trade income).
func rare_goods(f: int) -> int:
	var seen := {}
	for p in map.province_count:
		if owner[p] == f and String(trait_data(p).get("group", "")) == "rare":
			seen[traits[p]] = true
	return seen.size()


## This week's rule (data/weekly.json), {} if none.
func week_rule() -> Dictionary:
	return GameData.table("weekly").get(week_event, {}) if week_event != "" else {}


## A multiplier of the week's rule: field "income" (with resource `res`), "neutral", "recruit" or "build".
func week_mult(field: String, res: String = "") -> float:
	var r := week_rule()
	if field == "income":
		return float((r.get("income", {}) as Dictionary).get(res, 1.0))
	return float(r.get(field, 1.0))


## A new week: roll its rule (none when random events are off); an invasion strikes every kingdom at once.
func _roll_week() -> void:
	week_event = ""
	if int(config.get("events", CampaignEvents.DEFAULT_FREQUENCY)) == 0:
		return
	var table := GameData.table("weekly")
	var pool: Array[String] = []
	var total := 0.0
	for k: String in table:
		if week() >= int(table[k].get("min_week", 2)):
			pool.append(k)
			total += float(table[k]["weight"])
	var roll := rng.randf() * total
	for k in pool:
		roll -= float(table[k]["weight"])
		if roll <= 0.0:
			week_event = k
			break
	if week_event == "" and not pool.is_empty():
		week_event = pool[pool.size() - 1]
	if week_rule().has("invasion"):
		for fac in factions:
			if fac["alive"]:
				_invade(int(fac["id"]), int(week_rule()["invasion"]))


## A band of free-land warriors seizes a province of f (not the capital, none of f's armies there). Returns it or -1.
func _invade(f: int, strength: int) -> int:
	var options: Array[int] = []
	for p in map.province_count:
		if owner[p] == f and not is_capital(p) and not invaders.has(p) and armies_in(p).is_empty():
			options.append(p)
	if options.is_empty():
		return -1
	var p := options[rng.randi() % options.size()]
	var race := default_neutral_race(p)
	for q in map.neighbors[p]:
		if owner[q] == -1:
			race = garrison_race[q]   # they come from the free land next door
			break
	var grown := strength * minf(1.0 + float(growth()["rate"]) * float(week() - 1), float(GameData.table("campaign")["growth_cap"]))
	invaders[p] = {"race": race, "units": garrison_units(int(round(grown)), race, quality_week())}
	return p


## Who fights for p against f: -1 (free land) for invaders in f's own province, else the owner.
func defender_faction(p: int, f: int) -> int:
	return -1 if invaders.has(p) and owner[p] == f else owner[p]


## The ground faction f's race turns its land into ("" = none).
func blight_of(f: int) -> String:
	if f < 0:
		return ""
	return String((GameData.table("campaign")["blight"] as Dictionary).get(String(factions[f]["race"]), ""))


## Each turn the undead's land withers and the demons' burns a step further; other land slowly heals.
func _spread_blight() -> void:
	var grow := 1.0 / float(GameData.table("campaign")["blight_turns"])
	var heal := 1.0 / float(GameData.table("campaign")["blight_recover_turns"])
	for p in map.province_count:
		var k := blight_of(owner[p])
		if k != "" and (blight_kind[p] == k or blight[p] <= 0.0):
			blight_kind[p] = k
			blight[p] = minf(1.0, blight[p] + grow)
		elif blight[p] > 0.0:   # someone else's ruin first fades (a new master's blight starts from clean land)
			blight[p] = maxf(0.0, blight[p] - heal)
			if blight[p] <= 0.0:
				blight_kind[p] = ""


## The terrain's main defender race (saves from before neutral races).
func default_neutral_race(p: int) -> String:
	return String(((GameData.table("campaign")["neutral_races"] as Dictionary).get(map.terrain[p], ["light"]) as Array)[0])


## Week of the campaign (7 turns each) and the day in it, from 1.
func week() -> int:
	return (turn - 1) / int(GameData.table("campaign")["week_turns"]) + 1


func day() -> int:
	return (turn - 1) % int(GameData.table("campaign")["week_turns"]) + 1


## Neutral growth option chosen in the new game (data/campaign.json -> growth).
func growth() -> Dictionary:
	var opts: Array = GameData.table("campaign")["growth"]
	return opts[clampi(int(config.get("neutral_growth", GameData.table("campaign")["growth_default"])), 0, opts.size() - 1)]


## The week that sets how good neutral troops are (faster or slower than the calendar by the growth option).
func quality_week() -> int:
	return 1 + int(floor(float(week() - 1) * float(growth()["quality"])))


## A new week: free provinces' garrisons regrow (by the growth rate, up to their starting strength × weeks).
func _weekly_growth() -> void:
	var g := growth()
	var rate := float(g["rate"])
	if rate <= 0.0:
		return
	var cap := minf(1.0 + rate * float(week() - 1), float(GameData.table("campaign")["growth_cap"]))
	for p in map.province_count:
		if owner[p] == -1 and garrison_base[p] > 0:
			var limit := int(round(garrison_base[p] * cap))
			garrison[p] = mini(limit, garrison[p] + maxi(1, int(round(garrison_base[p] * rate * 1.5))))


## AI races: every playable race takes turns, starting with the one the player did not pick.
func _ai_race(i: int) -> String:
	var forced := Scenarios.ai_race(self, i)
	if forced != "":
		return forced
	var races: Array[String] = []
	for k: String in GameData.table("races"):
		if GameData.table("races")[k]["enabled"]:
			races.append(k)
	var player_race: String = config.get("race", "light")
	races.sort_custom(func(a: String, b: String) -> bool: return a != player_race and b == player_race)
	return races[(i - 1) % races.size()]


## Capitals far apart: the first on a big landmass, each next one the province farthest (in steps) from the others.
## The AI colours for a game, without those too close to the player's own colour (e.g. the wood elves' green).
static func ai_palette(player_color: String) -> PackedStringArray:
	var pc := Color(player_color)
	var out := PackedStringArray()
	for h in AI_COLORS:
		var c := Color(h)
		if absf(c.r - pc.r) + absf(c.g - pc.g) + absf(c.b - pc.b) > 0.25:
			out.append(h)
	return out


func _pick_capitals(count: int, first: int = -1, reserved: Array[int] = []) -> PackedInt32Array:
	var n := map.province_count
	var candidates := start_candidates()
	candidates = candidates.filter(func(p: int) -> bool: return not reserved.has(p))
	if candidates.is_empty():
		for p in n:
			candidates.append(p)
	var chosen: PackedInt32Array = [first if first >= 0 else candidates[rng.randi() % candidates.size()]]
	var dist := _steps_from(chosen[0])
	while chosen.size() < mini(count, candidates.size()):
		var best := -1
		var best_d := -1
		for p in candidates:
			if chosen.has(p):
				continue
			if dist[p] > best_d:
				best_d = dist[p]
				best = p
		chosen.append(best)
		var d2 := _steps_from(best)
		for p in n:
			dist[p] = mini(dist[p], d2[p])
	return chosen


## Provinces a kingdom may start in: on a landmass of at least 4 provinces.
func start_candidates() -> Array[int]:
	var mass_size := {}
	for p in map.province_count:
		mass_size[map.landmass[p]] = mass_size.get(map.landmass[p], 0) + 1
	var out: Array[int] = []
	for p in map.province_count:
		if mass_size[map.landmass[p]] >= 4:
			out.append(p)
	return out


func _steps_from(start: int) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(map.province_count)
	dist.fill(1 << 20)
	dist[start] = 0
	var queue: Array[int] = [start]
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		for q in map.neighbors[p]:
			if dist[q] > dist[p] + 1:
				dist[q] = dist[p] + 1
				queue.append(q)
	return dist


# ------------------------------------------------------------------ race perks (data/perks.json)

func has_perk(f: int, key: String) -> bool:
	return f >= 0 and f < factions.size() and GameData.has_perk(String(factions[f]["race"]), key)


## The elven woods (race perk "forest_grows"): a province of the wood elves that is not a forest has one too —
## more wood and food, more forest in a battle there; it is gone when they lose the province.
func has_woods(p: int) -> bool:
	return owner[p] >= 0 and map.terrain[p] != "forest" and has_perk(owner[p], "forest_grows")


## Plunder (orcs): gold for the enemies killed (a share of their gold cost) and, taking a province, a share of
## the loser's treasury. Returns the gold taken.
func _plunder(f: int, killed: Dictionary, loser: int, took_province: bool, hero_loot: float = 0.0) -> int:
	if not has_perk(f, "plunder"):
		return 0
	var perk := GameData.perk("plunder")
	var gold := 0.0
	for k: String in killed:
		gold += float(GameData.unit(k).get("cost", {}).get("gold", 0)) * int(killed[k]) * float(perk["kill_gold_share"])
	if took_province and loser >= 0:
		var take := float(factions[loser]["res"]["gold"]) * float(perk["treasury_share"])
		factions[loser]["res"]["gold"] = float(factions[loser]["res"]["gold"]) - take
		gold += take
	gold *= 1.0 + hero_loot + (research.value(f, "plunder") if research != null else 0.0)   # a warlord hero, bloody loot
	factions[f]["res"]["gold"] = float(factions[f]["res"]["gold"]) + gold
	return int(round(gold))


## Gives back a share of the fallen: after + (before − after) × share, per kind.
static func _spare(before: Dictionary, after: Dictionary, share: float) -> Dictionary:
	var out := after.duplicate()
	for k: String in before:
		var lost := int(before[k]) - int(after.get(k, 0))
		var back := int(round(lost * share))
		if back > 0:
			out[k] = int(out.get(k, 0)) + back
	return out


static func _killed(before: Dictionary, after: Dictionary) -> Dictionary:
	var out := {}
	for k: String in before:
		var n := int(before[k]) - int(after.get(k, 0))
		if n > 0:
			out[k] = n
	return out


## Soul harvest (undead): the mana price of raising one fallen enemy of this kind — the dearer the unit, the
## much dearer its soul (gold cost ^ tier_exp).
## f: the raising faction (-1 = the one of pending_harvest; the eternal army makes souls cheaper).
func harvest_cost(kind: String, f: int = -1) -> int:
	var perk := GameData.perk("soul_harvest")
	var gold := maxf(float(GameData.unit(kind).get("cost", {}).get("gold", 1)), 1.0)
	if f < 0:
		f = int(pending_harvest.get("faction", -1))
	var cut := _tech_cut(f, "harvest_cost") if f >= 0 else 1.0
	return maxi(1, roundi(pow(gold, float(perk["tier_exp"])) * float(perk["mana_per_gold"]) * cut))


## Soul harvest (undead): the undead unit a fallen `kind` rises as (data: perks.json soul_harvest.raise_as,
## by role; an elite rises as the elite of that unit). Undead stay what they were; "" = cannot be raised.
static func raised_as(kind: String) -> String:
	var u := GameData.unit(kind)
	if u.is_empty() or u.get("structure", false):
		return ""
	if str(u.get("race", "")) == "undead":
		return kind
	var elite := kind.ends_with("_elite")
	var base := kind.trim_suffix("_elite") if elite else kind
	var into := str(GameData.perk("soul_harvest").get("raise_as", {}).get(base, ""))
	if into == "":
		return ""
	if elite:
		var up := str(GameData.unit(into).get("upgrade", ""))
		return up if up != "" else into
	return into


## After a battle won by an undead faction: a share of every fallen enemy kind can be raised for mana — as the
## undead unit of its role (raised_as).
## The AI buys at once (the strongest souls first, up to half its mana); the player gets pending_harvest.
func _offer_harvest(f: int, killed: Dictionary, army_id: int) -> bool:
	if not has_perk(f, "soul_harvest") or army_id < 0:
		return false
	var pool := {}
	var share := float(GameData.perk("soul_harvest")["share"]) + research.value(f, "harvest_share")
	for k: String in killed:
		var into := raised_as(k)
		var n := int(floor(int(killed[k]) * share))
		if n > 0 and into != "":
			pool[into] = int(pool.get(into, 0)) + n
	if pool.is_empty():
		return false
	pending_harvest = {"faction": f, "army": army_id, "pool": pool}
	if factions[f]["player"]:
		return true
	var budget := float(factions[f]["res"]["mana"]) * 0.5
	var kinds := pool.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool: return GameData.unit_power(a) > GameData.unit_power(b))
	for k: String in kinds:
		var n := mini(int(pool[k]), int(budget / harvest_cost(k, f)))
		if n > 0:
			budget -= n * harvest_cost(k, f)
			harvest(k, n)
	pending_harvest = {}
	return false


## Raises n souls of `kind` from pending_harvest into its army. False if not possible.
func harvest(kind: String, n: int) -> bool:
	if pending_harvest.is_empty() or n <= 0 or int(pending_harvest["pool"].get(kind, 0)) < n:
		return false
	var f: int = pending_harvest["faction"]
	var a := army_by_id(pending_harvest["army"])
	var cost := {"mana": harvest_cost(kind) * n}
	if a.is_empty() or not can_afford(f, cost):
		return false
	_pay(f, cost)
	a["units"][kind] = int(a["units"].get(kind, 0)) + n
	pending_harvest["pool"][kind] = int(pending_harvest["pool"][kind]) - n
	if int(pending_harvest["pool"][kind]) <= 0:
		pending_harvest["pool"].erase(kind)
	return true


## Blood sacrifice (demons): what giving up n soldiers of `kind` yields ({gold: x} or {mana: x}).
## f: the sacrificing faction (blood pacts: a better price).
func sacrifice_value(kind: String, n: int, into: String, f: int = 0) -> Dictionary:
	var gold := float(GameData.unit(kind).get("cost", {}).get("gold", 0)) * n
	var share := float(GameData.perk("blood_sacrifice").get(into, 0.0)) + (research.value(f, "sacrifice_" + into) if research != null else 0.0)
	return {into: roundi(gold * share)}


## Sacrifices n soldiers of `kind` from a demon army for gold or mana ("gold" / "mana").
func sacrifice(army_id: int, kind: String, n: int, into: String) -> bool:
	var a := army_by_id(army_id)
	if a.is_empty() or not has_perk(a["faction"], "blood_sacrifice") or n <= 0 or int(a["units"].get(kind, 0)) < n \
			or not ["gold", "mana"].has(into):
		return false
	var gain := sacrifice_value(kind, n, into, a["faction"])
	a["units"][kind] = int(a["units"][kind]) - n
	if int(a["units"][kind]) == 0:
		a["units"].erase(kind)
	var res: Dictionary = factions[a["faction"]]["res"]
	res[into] = float(res.get(into, 0)) + float(gain[into])
	if AutoBattle.count(a["units"]) == 0:
		heroes.on_army_gone(a)
		armies.erase(a)
		_update_alive()
	return true


func has_modifier(key: String) -> bool:
	return (config.get("modifiers", []) as Array).has(key)


func player() -> Dictionary:
	return factions[0]


# ------------------------------------------------------------------ economy

func province_yield(p: int) -> Dictionary:
	var out := {}
	if invaders.has(p):
		return out   # held by invaders: nothing reaches the owner
	var t := map.terrain[p]
	var base: Dictionary = GameData.terrain(t).get("yield", {})
	for k: String in base:
		out[k] = out.get(k, 0.0) + float(base[k])
	for b: String in buildings[p]:
		var bd := GameData.building(b)
		var mult := 2.0 if (bd.get("terrain_bonus", []) as Array).has(t) else 1.0
		if (bd.get("trait_bonus", []) as Array).has(traits[p] if p < traits.size() else ""):
			mult *= float(bd.get("trait_mult", 1.0))   # a mine on a gold vein or gems
		for k: String in bd.get("yield", {}):
			out[k] = out.get(k, 0.0) + float(bd["yield"][k]) * mult
		if (upgraded[p] as Array).has(b):   # an academy (an upgraded library)
			for k: String in bd.get("upgraded_yield", {}):
				out[k] = out.get(k, 0.0) + float(bd["upgraded_yield"][k]) * mult
	var o := owner[p]
	var tech := research != null and o >= 0
	if tech and (buildings[p] as Array).has("temple"):   # holy vows (light)
		out["mana"] = out.get("mana", 0.0) + research.value(o, "temple_mana")
	if tech and blight[p] > 0.0 and blight_kind[p] == blight_of(o):   # foul land (undead)
		out["mana"] = out.get("mana", 0.0) + research.value(o, "blight_mana") * blight[p]
	if has_woods(p):   # elven woods (race perk): the forest's yield on top of the land's own
		for k: String in GameData.terrain("forest").get("yield", {}):
			out[k] = out.get(k, 0.0) + float(GameData.terrain("forest")["yield"][k])
	var holy := Scenarios.extra_yield(self, p)   # the Holy City (king of the hill)
	for k: String in holy:
		out[k] = out.get(k, 0.0) + float(holy[k])
	var tr_d := trait_data(p)
	for k: String in tr_d.get("yield", {}):
		out[k] = out.get(k, 0.0) + float(tr_d["yield"][k])
	if tr_d.has("market_gold") and (buildings[p] as Array).has("market"):
		out["gold"] = out.get("gold", 0.0) + float(tr_d["market_gold"])
	if o >= 0 and has_perk(o, "mines") and (GameData.perk("mines").get("terrain", []) as Array).has(t):
		for k: String in ["stone", "gold"]:   # dwarven mines (race perk)
			out[k] = out.get(k, 0.0) * float(GameData.perk("mines").get("mult", 1.0))
	if o >= 0 and has_perk(o, "crystal_mines"):   # crystal mines (Prismborn race perk): hills and mountains
		var cm := GameData.perk("crystal_mines")
		var yields: Dictionary = (cm.get("yield", {}) as Dictionary).get(t, {})
		for k: String in yields:
			out[k] = out.get(k, 0.0) + float(yields[k]) * (1.0 + (research.value(o, "crystal_yield") if tech else 0.0))
	if tech and (t == "hills" or t == "mountains") and out.has("gold"):   # deep shafts (dwarves)
		out["gold"] *= 1.0 + research.value(o, "hill_gold")
	if o >= 0 and factions[o]["capital"] == p:
		for k: String in CAPITAL_YIELD:
			out[k] = out.get(k, 0.0) + float(CAPITAL_YIELD[k])
	if o >= 0 and level[p] > 1:   # the town hall's taxes
		out["gold"] = out.get("gold", 0.0) + float(GameData.table("campaign")["town_hall_gold"]) * (level[p] - 1)
	var lvl_mult := 1.0 + 0.5 * (level[p] - 1)
	if devastated[p] > 0:   # raided not long ago
		lvl_mult *= float(GameData.table("campaign")["raid"]["devastation_mult"])
	if blight[p] > 0.0 and out.has("food") and blight_kind[p] != blight_of(o):   # dead land feeds only its makers
		out["food"] *= lerpf(1.0, float(GameData.table("campaign")["blight_food"]), blight[p])
	var rich := (1.5 if has_modifier("rich_lands") else 1.0) * Scenarios.mod_value(self, "poor_lands", "yield_mult")
	var steward := heroes.local(p, o, "yield") if heroes != null else 0.0   # a hero with the stewardship perk
	for k: String in out:
		out[k] *= lvl_mult * rich * (1.0 + (steward if k == "gold" or k == "food" else 0.0))
		if random_events != null:
			out[k] *= random_events.province_mult(p, k)
		if k == "mana" and has_modifier("magic_storm"):
			out[k] *= 2.0
		if k == "science":
			out[k] *= Scenarios.mod_value(self, "learned", "science_mult")
		if k == "food" and Scenarios.winter(self):
			out[k] *= float(GameData.table("modifiers")["long_winter"]["food_mult"])
		if tech:
			out[k] *= 1.0 + research.value(o, "yield_" + k) + (research.value(o, "yield_all") if k != "science" else 0.0)
	if tech and research.value(o, "mana_per_province") > 0.0:   # source of power
		out["mana"] = out.get("mana", 0.0) + research.value(o, "mana_per_province")
	return out


func upkeep(f: int) -> Dictionary:
	var out := {}
	var groups: Array[Dictionary] = []   # armies, fleets' ships and the soldiers aboard
	var mults: Array[float] = []         # a hero's logistics perk feeds its army for less
	for a in armies:
		if a["faction"] == f:
			groups.append(a["units"])
			mults.append((1.0 - (heroes.army_value(a, "upkeep") if heroes != null else 0.0)) * _tech_cut(f, "upkeep"))
	for fl in fleets:
		if fl["faction"] == f:
			groups.append(fl["ships"])
			groups.append(fl["cargo"])
			mults.append(_tech_cut(f, "upkeep"))
			mults.append(_tech_cut(f, "upkeep"))
	var food_cut: Array[float] = []   # a granary where the army stands feeds it for less
	for a in armies:
		if a["faction"] == f:
			food_cut.append(1.0 - _building_value(int(a["province"]), "food_upkeep_cut"))
	for i in groups.size():
		var units: Dictionary = groups[i]
		for kind: String in units:
			var u: Dictionary = GameData.unit(kind).get("upkeep", {})
			for k: String in u:
				var m := mults[i] * (food_cut[i] if k == "food" and i < food_cut.size() else 1.0)
				out[k] = out.get(k, 0.0) + float(u[k]) * int(units[kind]) * m
	return out


## A number of a building in province p (buildings.json field; 0 without that building there).
func _building_value(p: int, field: String) -> float:
	var v := 0.0
	for b: String in buildings[p]:
		v += float(GameData.building(b).get(field, 0.0))
	return v


## Kingdom-wide effects of f's buildings (a forge: any one counts, they do not stack): the best `kingdom` value,
## plus `kingdom_upgraded` of an upgraded one. Same fields as technologies (dmg_all, armor).
func kingdom_bonus(f: int, field: String) -> float:
	if f < 0:
		return 0.0
	var best := 0.0
	for p in map.province_count:
		if owner[p] != f:
			continue
		for b: String in buildings[p]:
			var bd := GameData.building(b)
			var v := float((bd.get("kingdom", {}) as Dictionary).get(field, 0.0))
			if (upgraded[p] as Array).has(b):
				v += float((bd.get("kingdom_upgraded", {}) as Dictionary).get(field, 0.0))
			best = maxf(best, v)
	return best


## Turns of hunger f's granaries hold off desertion.
func famine_turns(f: int) -> int:
	var n := 0.0
	for p in map.province_count:
		if owner[p] == f:
			n += _building_value(p, "famine_turns")
	return int(n)


## Net change per turn (yields − upkeep); AI income is scaled by difficulty.
func income(f: int) -> Dictionary:
	var out := {}
	for k in RESOURCES:
		out[k] = 0.0
	out["science"] = 0.0   # research points: not a stock (Research.add_points)
	for p in map.province_count:
		if owner[p] == f:
			var y := province_yield(p)
			for k: String in y:
				out[k] += y[k]
	if random_events != null:
		for k: String in out:
			out[k] *= random_events.faction_mult(f, k)
	for k: String in out:
		out[k] *= week_mult("income", k)
	var corrupt := Scenarios.income_mult(self, f)   # the fallen empire's corruption
	if corrupt != 1.0:
		for k: String in out:
			out[k] *= corrupt
	if not factions[f]["player"]:
		var mult: float = [0.8, 1.0, 1.25][clampi(int(config.get("difficulty", 1)), 0, 2)]
		for k: String in out:
			out[k] *= mult
	if diplomacy != null:
		out["gold"] += diplomacy.trade_income(f)
	if caravans != null:
		out["gold"] += caravans.income(f)
	var up := upkeep(f)
	for k: String in up:
		out[k] -= up[k]
	return out


## 1 − a cost-cutting tech effect of f (guilds, drill, quartermaster...): multiply a price by it.
func _tech_cut(f: int, field: String) -> float:
	return 1.0 - research.value(f, field) if research != null else 1.0


func can_afford(f: int, cost: Dictionary) -> bool:
	var res: Dictionary = factions[f]["res"]
	for k: String in cost:
		if float(res.get(k, 0)) < float(cost[k]):
			return false
	return true


func _pay(f: int, cost: Dictionary) -> void:
	var res: Dictionary = factions[f]["res"]
	for k: String in cost:
		res[k] = float(res.get(k, 0)) - float(cost[k])


## Building slots: a capital has room for every building, other provinces level + 1.
func slots(p: int) -> int:
	if is_capital(p):
		return GameData.table("buildings").size()
	return level[p] + 1


func is_capital(p: int) -> bool:
	return owner[p] >= 0 and int(factions[owner[p]]["capital"]) == p


## Slots taken in p (a watchtower takes none).
func used_slots(p: int) -> int:
	var n := 0
	for b: String in buildings[p]:
		if not GameData.building(b).get("no_slot", false):
			n += 1
	return n


func build_options(p: int) -> Array[String]:
	var out: Array[String] = []
	var full := used_slots(p) >= slots(p)
	for b: String in GameData.table("buildings"):
		if full and not GameData.building(b).get("no_slot", false):
			continue
		if not (buildings[p] as Array).has(b) and (not GameData.building(b).get("coastal", false) or is_coastal(p)) \
				and building_terrain_ok(p, b) and building_tech_ok(owner[p], b):
			out.append(b)
	return out


## A building only some lands take (buildings.json -> terrain: the mine on hills and mountains).
func building_terrain_ok(p: int, b: String) -> bool:
	var only: Array = GameData.building(b).get("terrain", [])
	return only.is_empty() or only.has(map.terrain[p])


## A building a technology opens (buildings.json -> tech): f must know it.
func building_tech_ok(f: int, b: String) -> bool:
	var need := String(GameData.building(b).get("tech", ""))
	return need == "" or (research != null and research.unlocked(f, need))


## Does province p touch a sea zone (can it have a port)?
func is_coastal(p: int) -> bool:
	return not map.province_seas.is_empty() and not map.province_seas[p].is_empty()


## What building b costs faction f in province p (dwarven mines make the quarry cheaper; a builder hero standing
## in p, too).
func building_cost(f: int, b: String, p: int = -1) -> Dictionary:
	var cost: Dictionary = (GameData.building(b).get("cost", {}) as Dictionary).duplicate()
	if b == "quarry" and f >= 0 and has_perk(f, "mines"):
		for k: String in cost:
			cost[k] = roundi(float(cost[k]) * float(GameData.perk("mines").get("quarry_cost", 1.0)))
	if week_mult("build") != 1.0:
		for k: String in cost:
			cost[k] = roundi(float(cost[k]) * week_mult("build"))
	var builder := heroes.local(p, f, "build_cost") if heroes != null else 0.0
	if builder > 0.0:
		for k: String in cost:
			cost[k] = roundi(float(cost[k]) * (1.0 - builder))
	var cut := _tech_cut(f, "build_cost") * (_tech_cut(f, "walls_cost") if b == "walls" else 1.0)
	if cut != 1.0:
		for k: String in cost:
			cost[k] = roundi(float(cost[k]) * cut)
	return cost


func build(f: int, p: int, b: String) -> bool:
	var cost := building_cost(f, b, p)
	if owner[p] != f or not build_options(p).has(b) or not can_afford(f, cost):
		return false
	_pay(f, cost)
	(buildings[p] as Array).append(b)
	return true


## Town hall: raising it raises the province level (data/campaign.json -> town_hall). Empty at the top level.
func upgrade_cost(p: int) -> Dictionary:
	var costs: Array = GameData.table("campaign")["town_hall"]
	if level[p] >= MAX_LEVEL:
		return {}
	var out := (costs[clampi(level[p] - 1, 0, costs.size() - 1)] as Dictionary).duplicate()
	var cut := _building_value(p, "level_cost_cut")   # a granary
	if cut > 0.0:
		for k: String in out:
			out[k] = roundi(float(out[k]) * (1.0 - cut))
	return out


func upgrade(f: int, p: int) -> bool:
	if owner[p] != f or level[p] >= MAX_LEVEL or not can_afford(f, upgrade_cost(p)):
		return false
	_pay(f, upgrade_cost(p))
	level[p] += 1
	return true


## Price of `count` soldiers (or ships) of `kind`, raised in province p (-1 = anywhere: no local discount) by
## faction f (-1 = p's owner; its technologies).
func recruit_cost(kind: String, count: int, p: int = -1, f: int = -1) -> Dictionary:
	if f < 0 and p >= 0:
		f = owner[p]
	var out := {}
	var c: Dictionary = GameData.unit(kind).get("cost", {})
	var mult := 1.0
	var td := trait_data(p)
	if td.has("recruit_discount") and (GameData.unit(kind).get("requires", {}).get("buildings", []) as Array).has(
			String(td.get("discount_building", ""))):
		mult -= float(td["recruit_discount"])   # a stud farm: cheaper riders
	mult *= week_mult("recruit") * Scenarios.mod_value(self, "cheap_armies", "recruit_mult")
	if p >= 0 and heroes != null:
		mult *= 1.0 - heroes.local(p, owner[p], "recruit_cost")   # a recruiter hero stands here
	mult *= _tech_cut(f, "recruit_cost") * (_tech_cut(f, "ship_cost") if GameData.unit(kind).get("naval", false) else 1.0)
	for k: String in c:
		out[k] = float(c[k]) * count * mult * (_tech_cut(f, "recruit_gold") if k == "gold" else 1.0)
	return out


## Unit types faction f can raise (its race's list, cheapest first, each followed by its elite version).
func roster(f: int) -> Array[String]:
	var out: Array[String] = []
	for k: String in GameData.table("races").get(factions[f]["race"], {}).get("units", []):
		out.append(k)
		var elite := String(GameData.unit(k).get("upgrade", ""))
		if elite != "":
			out.append(elite)
	out.append_array(GameData.common_units())   # siege machines: every race
	return out


# ------------------------------------------------------------------ building upgrades and elite units

func can_upgrade_building(p: int, b: String) -> bool:
	return (buildings[p] as Array).has(b) and not (upgraded[p] as Array).has(b) \
			and not GameData.building(b).get("upgrade_cost", {}).is_empty() and upgrade_tech_ok(owner[p], b)


## An upgrade a technology opens (buildings.json -> upgrade_tech: the library's academy needs Writing).
func upgrade_tech_ok(f: int, b: String) -> bool:
	var need := String(GameData.building(b).get("upgrade_tech", ""))
	return need == "" or (research != null and research.known(f, need))


func upgrade_building(f: int, p: int, b: String) -> bool:
	var cost: Dictionary = GameData.building(b).get("upgrade_cost", {})
	if owner[p] != f or not can_upgrade_building(p, b) or not can_afford(f, cost):
		return false
	_pay(f, cost)
	(upgraded[p] as Array).append(b)
	return true


func is_upgraded(p: int, b: String) -> bool:
	return (upgraded[p] as Array).has(b)


## What upgrading n soldiers of `kind` to its elite version costs: the difference in price.
func unit_upgrade_cost(kind: String, n: int, p: int = -1) -> Dictionary:
	var elite := String(GameData.unit(kind).get("upgrade", ""))
	var out := {}
	if elite == "":
		return out
	var a: Dictionary = GameData.unit(kind).get("cost", {})
	var b: Dictionary = GameData.unit(elite).get("cost", {})
	var mult := 1.0 - float(trait_data(p).get("upgrade_discount", 0.0))   # a master forge
	if p >= 0:
		mult *= _tech_cut(owner[p], "elite_cost")   # the guard
	for k: String in b:
		var diff := (float(b[k]) - float(a.get(k, 0))) * n * mult
		if diff > 0.0:
			out[k] = diff
	return out


## Upgrades n soldiers of `kind` in army `army_id` (in a province of f where the elite can be raised).
func upgrade_units(army_id: int, kind: String, n: int) -> bool:
	var a := army_by_id(army_id)
	var elite := String(GameData.unit(kind).get("upgrade", ""))
	if a.is_empty() or elite == "" or n <= 0:
		return false
	var f: int = a["faction"]
	var p: int = a["province"]
	n = mini(n, int(a["units"].get(kind, 0)))
	var cost := unit_upgrade_cost(kind, n, p)
	if n <= 0 or owner[p] != f or not recruit_missing(p, elite).is_empty() or not can_afford(f, cost):
		return false
	_pay(f, cost)
	a["units"][kind] = int(a["units"][kind]) - n
	if int(a["units"][kind]) == 0:
		a["units"].erase(kind)
	a["units"][elite] = int(a["units"].get(elite, 0)) + n
	return true


## What province p still lacks to raise `kind`: [missing building keys..., "level:N"]; empty = can recruit.
func recruit_missing(p: int, kind: String) -> Array[String]:
	var out: Array[String] = []
	var req: Dictionary = GameData.unit(kind).get("requires", {})
	for b: String in req.get("buildings", []):
		if not (buildings[p] as Array).has(b):
			out.append(b)
	for b: String in req.get("upgraded", []):
		if not (upgraded[p] as Array).has(b):
			out.append("upgraded:" + b)
	if level[p] < int(req.get("level", 1)):
		out.append("level:%d" % int(req.get("level", 1)))
	return out


func can_recruit(p: int, kind: String = "") -> bool:
	if owner[p] < 0:
		return false
	if kind == "":
		return roster(owner[p]).any(func(k: String) -> bool: return recruit_missing(p, k).is_empty())
	return roster(owner[p]).has(kind) and recruit_missing(p, kind).is_empty()


func recruit(f: int, p: int, kind: String, count: int = RECRUIT_BATCH) -> bool:
	var cost := recruit_cost(kind, count, p)
	if owner[p] != f or not can_recruit(p, kind) or not can_afford(f, cost):
		return false
	_pay(f, cost)
	var a := army_of(f, p)
	if a.is_empty():
		_add_army(f, p, {kind: count})
		armies[armies.size() - 1]["mp"] = 0   # fresh recruits march next turn
	else:
		a["units"][kind] = int(a["units"].get(kind, 0)) + count
	return true


# ------------------------------------------------------------------ armies

func _add_army(f: int, p: int, units: Dictionary) -> Dictionary:
	var a := {"id": next_army_id, "faction": f, "province": p, "units": units.duplicate(), "mp": MOVE_POINTS, "path": []}
	next_army_id += 1
	armies.append(a)
	return a


func army_by_id(id: int) -> Dictionary:
	for a in armies:
		if a["id"] == id:
			return a
	return {}


func army_of(f: int, p: int) -> Dictionary:
	for a in armies:
		if a["faction"] == f and a["province"] == p:
			return a
	return {}


func armies_in(p: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in armies:
		if a["province"] == p:
			out.append(a)
	return out


## Who defends a province against faction `f`: armies of other factions there, else the garrison/militia.
func defenders(p: int, f: int) -> Dictionary:
	var units := {}
	for a in armies_in(p):
		if a["faction"] != f and (diplomacy == null or diplomacy.at_war(f, a["faction"])):
			for k: String in a["units"]:
				units[k] = int(units.get(k, 0)) + int(a["units"][k])
	if units.is_empty():
		if invaders.has(p) and owner[p] == f:   # free-land warriors in f's own province
			units = (invaders[p]["units"] as Dictionary).duplicate()
		elif owner[p] == -1:
			units = garrison_units(int(round(garrison[p] * week_mult("neutral"))), garrison_race[p], quality_week())
		elif owner[p] != f:   # militia of the owner's race
			units = garrison_units(int(GameData.table("campaign")["militia"]) * level[p],
					String(factions[owner[p]]["race"]), 1)
	return units


## Defenders worth `strength` knights of `race`, as good as week `qweek` allows (data/campaign.json ->
## garrison_tiers). Deterministic: the same numbers give the same troops.
static func garrison_units(strength: int, race: String = "light", qweek: int = 1) -> Dictionary:
	if strength <= 0:
		return {}
	var rule: Dictionary = {}
	for t: Dictionary in GameData.table("campaign")["garrison_tiers"]:
		if qweek >= int(t["week"]):
			rule = t
	var tiers := [[], [], [], [], []]
	for kind: String in GameData.table("races").get(race, GameData.table("races")["light"])["units"]:
		tiers[unit_tier(kind)].append(kind)
	var mix: Dictionary = rule["mix"]
	var elite := float(rule.get("elite", 0.0))
	var budget := float(strength) * GameData.unit_power("knight")
	var out := {}
	var carry := 0.0
	for ti in range(4, -1, -1):   # from the best tier down; what a big unit cannot use goes to the tier below
		var share := float(mix.get("t%d" % ti, 0.0))
		var kinds: Array = tiers[ti]
		var power := budget * share + carry
		carry = 0.0
		if kinds.is_empty() or power <= 0.0:
			carry = power
			continue
		var each := power / kinds.size()
		for kind: String in kinds:
			var left := each
			var up_kind := String(GameData.unit(kind).get("upgrade", ""))
			if elite > 0.0 and up_kind != "":
				var n_el := int(floor(each * elite / GameData.unit_power(up_kind)))
				if n_el > 0:
					out[up_kind] = int(out.get(up_kind, 0)) + n_el
					left -= n_el * GameData.unit_power(up_kind)
			var n := int(ceil(left / GameData.unit_power(kind))) if ti == 0 else int(floor(left / GameData.unit_power(kind)))
			if n > 0:
				out[kind] = int(out.get(kind, 0)) + n
				left -= n * GameData.unit_power(kind)
			carry += maxf(left, 0.0)
	if carry > 0.0 and not tiers[0].is_empty():   # what is left: more of the basic unit
		var k0: String = tiers[0][0]
		out[k0] = int(out.get(k0, 0)) + int(ceil(carry / GameData.unit_power(k0)))
	return out


## Tier of a base unit by what it needs: 0 = nothing, 1 = barracks, 2 = temple/stables, 3 = level 2, 4 = level 3.
static func unit_tier(kind: String) -> int:
	var req: Dictionary = GameData.unit(kind).get("requires", {})
	var lvl := int(req.get("level", 1))
	if lvl >= 3:
		return 4
	if lvl == 2:
		return 3
	var b: Array = req.get("buildings", [])
	if b.is_empty():
		return 0
	return 1 if b.has("barracks") else 2


## How much walls protect province p; `against` = the attacking army: its siege machines cut the walls' share.
func defense_bonus(p: int, against: Dictionary = {}) -> float:
	var d := float(GameData.building("walls").get("defense", 0.3)) if (buildings[p] as Array).has("walls") else 0.0
	if d > 0.0 and owner[p] >= 0 and research != null:
		d += research.value(owner[p], "walls_defense")   # thick walls
	if d > 0.0 and not against.is_empty():
		d *= 1.0 - siege_share(against)
	return d + float(trait_data(p).get("defense", 0.0))   # a natural fortress


## Share of walls an army's siege machines cancel in auto-resolve (data/campaign.json -> siege_full machines = all).
static func siege_share(units: Dictionary) -> float:
	var n := 0
	for k: String in units:
		if float(GameData.unit(k).get("siege", 1.0)) > 1.0:
			n += int(units[k])
	return clampf(float(n) / float(GameData.table("campaign").get("siege_full", 20)), 0.0, 1.0)


## Provinces faction f can march into from p in one step: the land neighbours, and for the Tidefolk (perk
## seabed_march) also every coast of the sea zones that touch p (they walk along the sea floor).
func march_neighbors(f: int, p: int) -> PackedInt32Array:
	if f < 0 or not has_perk(f, "seabed_march") or p >= map.province_seas.size():
		return map.neighbors[p]
	var out: PackedInt32Array = map.neighbors[p].duplicate()
	for z in map.province_seas[p]:
		for q in map.sea_coasts[z]:
			if q != p and not out.has(q):
				out.append(q)
	return out


func is_march_neighbor(f: int, a: int, b: int) -> bool:
	return map.are_neighbors(a, b) or march_neighbors(f, a).has(b)


## Movement points to enter `to` from `from`: the terrain's "move" cost, +1 across a sea route.
## f: the marching faction (forest paths of the elves: forest and swamp cost 1; the flying Stormwings
## (perk sky_flight): every step costs 1, a sea route too).
func step_cost(from: int, to: int, f: int = -1) -> int:
	if f >= 0 and has_perk(f, "sky_flight"):
		return MP_UNIT
	if f >= 0 and has_perk(f, "seabed_march") and (map.is_sea_route(from, to) or not map.are_neighbors(from, to)):
		# the Tidefolk walk the sea floor: a strait is a plain step, a march along a sea zone's coasts costs more
		return MP_UNIT * (1 if map.is_sea_route(from, to) else int(GameData.perk("seabed_march").get("sea_step", 2)))
	var c := int(GameData.terrain(map.terrain[to]).get("move", 1))
	if f >= 0 and research != null and research.value(f, "forest_paths") > 0.0 and ["forest", "swamp"].has(map.terrain[to]):
		c = 1
	c *= MP_UNIT
	if has_road(from) and has_road(to) and not map.is_sea_route(from, to):
		return maxi(c / 2, 1)
	return c + (MP_UNIT if map.is_sea_route(from, to) else 0)


# ------------------------------------------------------------------ roads (tech "roads")

func has_road(p: int) -> bool:
	return p < roads.size() and roads[p] == 2


func road_cost(f: int) -> Dictionary:
	var cost: Dictionary = (GameData.table("campaign")["road"]["cost"] as Dictionary).duplicate()
	var cut := _tech_cut(f, "build_cost")
	for k: String in cost:
		cost[k] = roundi(float(cost[k]) * cut)
	return cost


func can_build_road(f: int, p: int) -> bool:
	return owner[p] == f and roads[p] == 0 and research != null and research.unlocked(f, "roads") \
			and not invaders.has(p)


## Starts a road in p: it is ready at the start of the next turn.
func build_road(f: int, p: int) -> bool:
	var cost := road_cost(f)
	if not can_build_road(f, p) or not can_afford(f, cost):
		return false
	_pay(f, cost)
	roads[p] = 1
	return true


## f may attack p: free land, or a province / armies of factions f is at war with.
func can_attack(f: int, p: int) -> bool:
	if owner[p] >= 0 and owner[p] != f and not diplomacy.at_war(f, owner[p]):
		return false
	for a in armies_in(p):
		if a["faction"] != f and not diplomacy.at_war(f, a["faction"]):
			return false
	return owner[p] != f or not defenders(p, f).is_empty()


## f can walk into p without a fight: it owns p and no other faction's army stands there.
func is_friendly(f: int, p: int) -> bool:
	return owner[p] == f and defenders(p, f).is_empty()


## Cheapest route for faction f from `from` to `to`. It runs through f's own provinces; only the last step may
## enter a foreign one (that step is a battle). Returns the provinces after `from`, empty if unreachable.
func find_path(f: int, from: int, to: int) -> PackedInt32Array:
	var dist := {from: 0}
	var prev := {}
	var open: Array[int] = [from]
	while not open.is_empty():
		var best := 0
		for i in open.size():
			if dist[open[i]] < dist[open[best]]:
				best = i
		var u: int = open[best]
		open.remove_at(best)
		if u == to:
			break
		if u != from and not is_friendly(f, u):
			continue   # a battle ends the march: no passing through
		for v in march_neighbors(f, u):
			if not is_friendly(f, v) and not can_attack(f, v):
				continue   # at peace with its owner: no way through or into it
			var d: int = dist[u] + step_cost(u, v, f)
			if not dist.has(v) or d < dist[v]:
				dist[v] = d
				prev[v] = u
				if not open.has(v):
					open.append(v)
	if not prev.has(to):
		return PackedInt32Array()
	var path: PackedInt32Array = []
	var p := to
	while p != from:
		path.insert(0, p)
		p = prev[p]
	return path


## Provinces the army can reach this turn with its points (province -> points used).
func reachable(army: Dictionary) -> Dictionary:
	var f: int = army["faction"]
	var start: int = army["province"]
	var mp: int = army["mp"]
	var dist := {start: 0}
	var open: Array[int] = [start]
	while not open.is_empty():
		var u: int = open.pop_back()
		if u != start and not is_friendly(f, u):
			continue
		for v in march_neighbors(f, u):
			if not is_friendly(f, v) and not can_attack(f, v):
				continue
			var d: int = dist[u] + step_cost(u, v, f)
			if d <= mp and (not dist.has(v) or d < dist[v]):
				dist[v] = d
				open.append(v)
	dist.erase(start)
	return dist


## For each step of `path`: in which turn the army gets there (0 = this turn).
func path_turns(army: Dictionary, path: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = []
	var left: int = army["mp"]
	var turn := 0
	var from: int = army["province"]
	for p in path:
		var cost := step_cost(from, p, army["faction"])
		if cost > left:
			turn += 1
			left = heroes.move_points(army) if heroes != null else MOVE_POINTS
		left -= cost
		out.append(turn)
		from = p
	return out


func can_move(army: Dictionary, target: int) -> bool:
	return not army.is_empty() and is_march_neighbor(army["faction"], army["province"], target) \
			and int(army["mp"]) >= step_cost(army["province"], target, army["faction"]) \
			and (is_friendly(army["faction"], target) or can_attack(army["faction"], target))


## Gives an army a route and marches it as far as it can this turn (the rest continues next turns).
func order(army_id: int, path: PackedInt32Array) -> Dictionary:
	var a := army_by_id(army_id)
	if a.is_empty():
		return {}
	a["path"] = Array(path)
	return advance(army_id)


## Marches along the army's route through friendly provinces. Stops when out of points, at the end, or in
## front of a foreign province: then "battle" is that province (if the army has the points to attack it).
## Returns {moved: [provinces walked], battle: province or -1, army: id}.
func advance(army_id: int) -> Dictionary:
	var a := army_by_id(army_id)
	var walked: Array[int] = []
	var battle := -1
	while not a.is_empty() and not (a["path"] as Array).is_empty():
		var nxt: int = a["path"][0]
		var cost := step_cost(a["province"], nxt, a["faction"])
		if int(a["mp"]) < cost:
			break
		if not is_friendly(a["faction"], nxt):
			battle = nxt
			break
		a["mp"] = int(a["mp"]) - cost
		(a["path"] as Array).pop_front()
		walked.append(nxt)
		a = _enter(a, nxt)
	return {"moved": walked, "battle": battle, "army": a.get("id", army_id)}


## One step (AI, tests): walk into a friendly neighbour, or attack a foreign one (auto-resolved).
func move_army(army_id: int, target: int) -> Dictionary:
	var a := army_by_id(army_id)
	if not can_move(a, target):
		return {}
	if is_friendly(a["faction"], target):
		a["mp"] = int(a["mp"]) - step_cost(a["province"], target, a["faction"])
		a["path"] = []
		_enter(a, target)
		return {"type": "move", "province": target}
	return attack(army_id, target)


## Attacks a neighbouring foreign province. `outcome` comes from a watched battle
## ({attacker_won, attacker_left, defender_left}); empty = auto-resolve. Attacking uses up the army's turn.
## Returns {type: "battle", won, province, attacker, defender, attacker_lost, defender_lost}.
##
## raid = true: a raid for loot instead of a conquest (see _raid_won): the army stays where it is.
func attack(army_id: int, target: int, outcome: Dictionary = {}, raid: bool = false) -> Dictionary:
	var a := army_by_id(army_id)
	if a.is_empty():
		return {}
	var landing := int(a.get("landing", -1))   # an army coming ashore from a fleet: it stands in the target already
	var queued := int(a.get("queued_attack", -1)) == target and is_march_neighbor(a["faction"], a["province"], target)
	if landing >= 0:
		if int(a["province"]) != target:
			return {}
	elif not can_move(a, target) and not queued:
		return {}
	a.erase("queued_attack")
	var f: int = a["faction"]
	var def_units := defenders(target, f)
	var def_faction := defender_faction(target, f)
	if owner[target] == f:
		raid = false   # driving invaders out of your own land
	var att_hero := heroes.of_army(army_id)
	var def_hero := heroes.defending_hero(target, f)
	var r := outcome if not outcome.is_empty() else AutoBattle.resolve(a["units"], def_units, defense_bonus(target, a["units"]), rng,
			def_faction >= 0, heroes.auto_factor(att_hero) * research.auto_factor(f, a["units"]),
			heroes.auto_factor(def_hero) * research.auto_factor(def_faction, def_units))
	if outcome.is_empty() and not r["attacker_won"] and def_faction >= 0 and (buildings[target] as Array).has("walls") \
			and owner[target] == def_faction and research.value(def_faction, "fortress") > 0.0:
		r["defender_left"] = _spare(def_units, r["defender_left"], research.value(def_faction, "fortress"))   # the fortress
	a["mp"] = 0
	a["path"] = []
	var result := {"type": "battle", "won": r["attacker_won"], "province": target, "attacker": f,
			"defender": def_faction, "attacker_lost": AutoBattle.count(a["units"]) - AutoBattle.count(r["attacker_left"]),
			"defender_lost": AutoBattle.count(def_units) - AutoBattle.count(r["defender_left"])}
	if landing >= 0:
		result["landing"] = true   # came from the sea
		raid = false   # an army coming ashore fights for the land
	if raid:
		result["raid"] = true
	var killed_def := _killed(def_units, r["defender_left"])
	var killed_att := _killed(a["units"], r["attacker_left"])
	pending_harvest = {}
	if r["attacker_won"]:
		result["plunder"] = _plunder(f, killed_def, def_faction, true, heroes.value(att_hero, "loot"))
		if def_faction < 0 and has_modifier("age_of_dragons"):   # the beasts' hoard
			var hoard := 0.0
			for k: String in killed_def:
				hoard += float(GameData.unit(k).get("cost", {}).get("gold", 0)) * int(killed_def[k])
			hoard *= Scenarios.mod_value(self, "age_of_dragons", "loot_share", 0.0)
			factions[f]["res"]["gold"] = float(factions[f]["res"]["gold"]) + hoard
			result["plunder"] = int(result.get("plunder", 0)) + int(round(hoard))
	elif def_faction >= 0:
		result["plunder"] = _plunder(def_faction, killed_att, f, false, heroes.value(def_hero, "loot"))
	if r["attacker_won"] and not raid:
		invaders.erase(target)   # beaten (or swept away by a new master)
	if r["attacker_won"] and raid:
		_raid_won(a, target, r, result)
	elif r["attacker_won"]:
		var escaped: Dictionary = r.get("defender_left", {}) if r.get("defender_escape", false) else {}
		for other in armies_in(target):
			if other["faction"] != f:
				armies.erase(other)
		if not escaped.is_empty() and def_faction >= 0:
			# a defender who retreated from the battle: the survivors flee to a neighbouring friendly province
			for q in map.neighbors[target]:
				if is_friendly(def_faction, q):
					var fled := _add_army(def_faction, q, escaped)
					fled["mp"] = 0
					result["escaped_to"] = q
					break
		garrison[target] = 0
		if def_faction >= 0 and has_modifier("no_mercy") and level[target] > 1:   # a conquered town is sacked
			level[target] -= 1
		a["units"] = r["attacker_left"]
		a.erase("landing")
		if AutoBattle.count(a["units"]) == 0:
			armies.erase(a)   # a pyrrhic victory: nobody left to hold the province
		else:
			owner[target] = f
			if trait_data(target).has("treasure"):   # ancient ruins: their treasure goes to the conqueror, once
				var loot: Dictionary = trait_data(target)["treasure"]
				for k: String in loot:
					factions[f]["res"][k] = float(factions[f]["res"].get(k, 0)) + float(loot[k])
				result["treasure"] = loot.duplicate()
				traits[target] = ""
			var holder := _enter(a, target)
			result["harvest"] = _offer_harvest(f, killed_def, holder["id"])
	else:
		a["units"] = r["attacker_left"]
		if AutoBattle.count(a["units"]) == 0:
			armies.erase(a)
		elif landing >= 0:
			_reembark(a)   # the survivors row back to their ships
		var others := armies_in(target).filter(func(o: Dictionary) -> bool: return o["faction"] != f)
		if others.is_empty():
			if invaders.has(target) and owner[target] == f:
				invaders[target]["units"] = r["defender_left"]
			elif owner[target] == -1:
				garrison[target] = int(round(AutoBattle.power(r["defender_left"]) / GameData.unit_power("knight")))
		else:
			(others[0] as Dictionary)["units"] = r["defender_left"]   # the survivors gather in one army
			for i in range(1, others.size()):
				armies.erase(others[i])
			result["harvest"] = _offer_harvest(int(others[0]["faction"]), killed_att, int(others[0]["id"]))
	var knight := GameData.unit_power("knight")
	if outcome.is_empty():   # an auto-resolved battle: the heroes spent half their mana on spells
		for h: Dictionary in [att_hero, def_hero]:
			if not h.is_empty():
				h["mana"] = float(h["mana"]) * 0.5
	var xp_before := [float(att_hero.get("xp", 0.0)), float(def_hero.get("xp", 0.0))]
	heroes.after_battle(att_hero, def_hero, r["attacker_won"], AutoBattle.power(killed_def) / knight,
			AutoBattle.power(killed_att) / knight, raid)
	for side in 2:   # for the report: who led, what they learned, who fled
		var h: Dictionary = att_hero if side == 0 else def_hero
		if h.is_empty():
			continue
		var pre := "hero" if side == 0 else "defender_hero"
		result[pre] = h["id"]
		result[pre + "_xp"] = int(round(float(h["xp"]) - float(xp_before[side])))
		result[pre + "_fled"] = int(h["wounded"]) > 0
	_update_alive()
	return result


## A won raid: the defenders' survivors stay (a free garrison is weakened), the province is devastated for a few
## turns and the raider takes loot — the province's yield of a few turns, out of its owner's treasury.
func _raid_won(a: Dictionary, target: int, r: Dictionary, result: Dictionary) -> void:
	var rules: Dictionary = GameData.table("campaign")["raid"]
	var f: int = a["faction"]
	var def_faction := owner[target]
	a["units"] = r["attacker_left"]
	if AutoBattle.count(a["units"]) == 0:
		armies.erase(a)
	var others := armies_in(target).filter(func(o: Dictionary) -> bool: return o["faction"] != f)
	if not others.is_empty():
		(others[0] as Dictionary)["units"] = r["defender_left"]
		for i in range(others.size() - 1, -1, -1):
			if i > 0 or AutoBattle.count(r["defender_left"]) == 0:
				armies.erase(others[i])
	elif def_faction == -1:
		var left := AutoBattle.power(r["defender_left"]) / GameData.unit_power("knight")
		garrison[target] = int(round(left * (1.0 - float(rules["neutral_loss"]))))
	var loot := raid_loot(target)
	var hero := heroes.of_army(a["id"])   # a warlord hero carries off more and leaves the land waste longer
	for k: String in loot:
		loot[k] = roundf(float(loot[k]) * (1.0 + heroes.value(hero, "loot")))
		if def_faction >= 0:   # out of the victim's treasury
			loot[k] = minf(float(loot[k]), float(factions[def_faction]["res"].get(k, 0)))
			factions[def_faction]["res"][k] = float(factions[def_faction]["res"][k]) - float(loot[k])
		factions[f]["res"][k] = float(factions[f]["res"].get(k, 0)) + float(loot[k])
	devastated[target] = int(rules["devastation_turns"]) + int(heroes.value(hero, "devastation"))
	result["loot"] = loot


## What a raid on p would carry off: its yield (gold, food, wood, stone) over a few turns.
func raid_loot(p: int) -> Dictionary:
	var turns := float(GameData.table("campaign")["raid"]["loot_turns"])
	var y := province_yield(p)
	var out := {}
	for k in ["gold", "food", "wood", "stone"]:
		if float(y.get(k, 0.0)) > 0.0:
			out[k] = roundf(float(y[k]) * turns)
	return out


## Puts the army into `target` (an AI army merges with its faction's army there). Returns the army that is there.
func _enter(a: Dictionary, target: int) -> Dictionary:
	var there := army_of(a["faction"], target)
	# AI armies merge on arrival; the player's stay separate (they split and merge them by hand)
	if a["faction"] != 0 and not there.is_empty() and there["id"] != a["id"]:
		for k: String in a["units"]:
			there["units"][k] = int(there["units"].get(k, 0)) + int(a["units"][k])
		there["mp"] = mini(int(there["mp"]), int(a["mp"]))
		heroes.on_merge(a["id"], there["id"])
		armies.erase(a)
		return there
	a["province"] = target
	return a


func _update_alive() -> void:
	if heroes != null:
		heroes.sync()   # heroes of armies lost in battle flee home
	var alive_count := 0
	var last := -1
	for fac in factions:
		var f: int = fac["id"]
		var has_land := owner.has(f)
		var has_army := armies.any(func(a: Dictionary) -> bool: return a["faction"] == f) \
				or fleets.any(func(fl: Dictionary) -> bool: return fl["faction"] == f and not (fl["cargo"] as Dictionary).is_empty())
		fac["alive"] = has_land or has_army
		if not fac["alive"]:
			for fl in fleets.duplicate():   # empty ships of a fallen faction drift away
				if fl["faction"] == f:
					fleets.erase(fl)
		if fac["alive"]:
			alive_count += 1
			last = f
	if alive_count == 1:
		winner = last


# ------------------------------------------------------------------ turns

## Ends the turn in one go (AI, tests): AI attacks on the player are auto-resolved.
func end_turn() -> Array[Dictionary]:
	var events := begin_end_turn()
	while not pending_defenses.is_empty():
		var d: Dictionary = pending_defenses.pop_front()
		if d.has("fleet"):
			if defense_valid(d):
				var nb := naval_battle(d["fleet"], d["zone"])
				if not nb.is_empty():
					events.append(nb)
			continue
		var r := attack(d["army"], d["province"], {}, bool(d.get("raid", false)))
		if not r.is_empty():
			events.append(r)
	for p in pending_proposals:
		diplomacy.refuse_offer(p)
	pending_proposals.clear()
	answer_events_automatically()
	events.append_array(finish_end_turn())
	return events


## First half of the turn end: the AI factions act. Their attacks on the player's provinces or armies are
## not resolved but queued in `pending_defenses` for the player (fight it or auto-resolve, then finish_end_turn).
func begin_end_turn() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	ending_turn = true
	events.append_array(diplomacy.ai_turn(pending_proposals))
	var watched := watched_by(0)
	var seen_before := {}   # enemy armies already in the towers' sight
	for a in armies:
		if watched[int(a["province"])] == 1:
			seen_before[int(a["id"])] = true
	for fac in factions:
		if not fac["player"] and fac["alive"] and winner == -1:
			events.append_array(CampaignAI.play(self, fac["id"]))
	for a in armies:   # the watchtowers' alarm: an enemy army came into sight
		var g := int(a["faction"])
		if g != 0 and diplomacy.at_war(0, g) and watched[int(a["province"])] == 1 and not seen_before.has(int(a["id"])) \
				and not heroes.hidden(a):
			events.append({"type": "tower_alert", "faction": g, "province": int(a["province"]),
					"power": AutoBattle.count(a["units"])})
	return events


## Does a battle in p involve the player (their province or an army of theirs there)?
func involves_player(p: int) -> bool:
	return owner[p] == 0 or armies_in(p).any(func(a: Dictionary) -> bool: return a["faction"] == 0)


## An AI fleet attacks the player's fleets in `zone`: the player answers (fight / auto) before the turn ends.
func queue_naval_defense(fleet_id: int, zone: int) -> void:
	pending_defenses.append({"fleet": fleet_id, "zone": zone})
	var fl := fleet_by_id(fleet_id)
	fl["mp"] = 0
	fl["path"] = []


func queue_defense(army_id: int, p: int, raid: bool = false) -> void:
	pending_defenses.append({"army": army_id, "province": p, "raid": raid})
	var a := army_by_id(army_id)
	a["mp"] = 0   # the attack is its move this turn
	a["path"] = []
	a["queued_attack"] = p


## Is a queued attack still possible (the attacker alive and next to the province, or landing on it)?
func defense_valid(d: Dictionary) -> bool:
	if d.has("fleet"):   # a naval attack: the attacker afloat next to the zone, the player's fleet still there
		var fl := fleet_by_id(d["fleet"])
		var z: int = d["zone"]
		return not fl.is_empty() and (fl["zone"] == z or map.sea_neighbors[fl["zone"]].has(z)) \
				and hostile_fleets(fl["faction"], z).any(func(e: Dictionary) -> bool: return e["faction"] == 0)
	var a := army_by_id(d["army"])
	if a.is_empty() or is_friendly(a["faction"], d["province"]):
		return false
	if a.has("landing"):
		return int(a["province"]) == int(d["province"])
	return is_march_neighbor(a["faction"], a["province"], d["province"])


## Second half: income, upkeep, new turn, the player's standing orders, victory.
func finish_end_turn() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	ending_turn = false
	pending_defenses.clear()
	for fac in factions:
		if not fac["alive"]:
			continue
		var inc := income(fac["id"])
		var res: Dictionary = fac["res"]
		for k: String in inc:
			if k != "science":
				res[k] = maxf(float(res.get(k, 0)) + inc[k], 0.0)
		for key in research.add_points(fac["id"], float(inc.get("science", 0.0))):
			if fac["player"]:
				events.append({"type": "tech_done", "tech": key})
		_abyss_gate(fac["id"])
		if float(res["food"]) <= 0.0 and inc["food"] < 0.0:
			fac["famine"] = int(fac.get("famine", 0)) + 1
			if int(fac["famine"]) > famine_turns(fac["id"]):
				_desert(fac["id"])
				if fac["player"]:
					events.append({"type": "starving"})
			elif fac["player"]:
				events.append({"type": "famine_held", "turns": famine_turns(fac["id"]) - int(fac["famine"]) + 1})
		else:
			fac.erase("famine")
	Scenarios.tick(self, events)
	random_events.tick()
	for p in map.province_count:
		if devastated[p] > 0:
			devastated[p] -= 1
		if roads[p] == 1:
			roads[p] = 2   # a road begun last turn is ready
	caravans.tick()
	spies.tick()
	_spread_blight()
	for a in armies.duplicate():
		if a.has("landing"):
			_reembark(a)   # a landing nobody fought out goes back aboard
	for a in armies:
		a["mp"] = heroes.move_points(a)
	_drop_empty_deep()
	for fl in fleets:
		fl["mp"] = fleet_move_points(fl["faction"], is_deep(fl))
	turn += 1
	if day() == 1:
		_weekly_growth()
		_roll_week()
		Scenarios.on_week(self, events)
		var mine: Array = invaders.keys().filter(func(p: int) -> bool: return owner[p] == 0)
		events.append({"type": "new_week", "week": week(), "event": week_event, "invaded": mine})
	heroes.tick(day() == 1)
	# the player's standing orders continue: march through own land, stop at the border to ask
	for a in armies.duplicate():
		if a["faction"] == 0 and armies.has(a) and not (a["path"] as Array).is_empty():
			var r := advance(a["id"])
			if r["battle"] >= 0:
				events.append({"type": "army_waiting", "army": r["army"], "province": r["battle"]})
	for fl in fleets.duplicate():   # the player's fleets sail on (and stop before an enemy fleet to ask)
		if fl["faction"] == 0 and fleets.has(fl) and not (fl["path"] as Array).is_empty():
			var r := advance_fleet(fl["id"], true)
			if not (r["battle"] as Dictionary).is_empty():
				events.append(r["battle"])
			if int(r["waiting"]) >= 0:
				events.append({"type": "fleet_waiting", "fleet": r["fleet"], "zone": r["waiting"]})
	_update_alive()
	if winner == -1:
		random_events.roll()   # the player's wait in events.pending for an answer
	if winner != -1:
		events.append({"type": "victory" if winner == 0 else "defeat"})
	elif not factions[0]["alive"]:
		events.append({"type": "defeat"})
	return events


## The abyss gate (demons' tech): every few turns a free band of warriors steps out in the capital.
func _abyss_gate(f: int) -> void:
	var rule: Dictionary = Research.rules()["abyss_gate"]
	var cap := int(factions[f]["capital"])
	if research.value(f, "abyss_gate") <= 0.0 or (turn + 1) % int(rule["every"]) != 0 or owner[cap] != f:
		return
	var a := army_of(f, cap)
	if a.is_empty():
		a = _add_army(f, cap, {})
	a["units"][String(rule["unit"])] = int(a["units"].get(String(rule["unit"]), 0)) + int(rule["count"])


## The player's unanswered events get an answer (end_turn for tests and the AI-only flow): the first choice
## that can be paid.
func answer_events_automatically() -> void:
	for ev in random_events.pending:
		for i in random_events.choices(ev).size():
			if random_events.choose(ev, i):
				break
	random_events.pending.clear()


# ------------------------------------------------------------------ splitting and merging

## Moves `units` ({kind: n}) out of an army into a new army in the same province. Returns the new army's id
## (or -1 when nothing would be left behind or nothing moves).
func split_army(army_id: int, units: Dictionary) -> int:
	var a := army_by_id(army_id)
	if a.is_empty():
		return -1
	var moved := {}
	for k: String in units:
		var n := clampi(int(units[k]), 0, int(a["units"].get(k, 0)))
		if n > 0:
			moved[k] = n
	var total_moved := AutoBattle.count(moved)
	if total_moved == 0 or total_moved >= AutoBattle.count(a["units"]):
		return -1
	for k: String in moved:
		a["units"][k] = int(a["units"][k]) - int(moved[k])
		if int(a["units"][k]) == 0:
			a["units"].erase(k)
	var b := _add_army(a["faction"], a["province"], moved)
	b["mp"] = a["mp"]
	return b["id"]


## Joins army b into army a (same faction and province). The joined army keeps the lower movement points.
func merge_armies(a_id: int, b_id: int) -> bool:
	var a := army_by_id(a_id)
	var b := army_by_id(b_id)
	if a.is_empty() or b.is_empty() or a_id == b_id or a["faction"] != b["faction"] or a["province"] != b["province"]:
		return false
	for k: String in b["units"]:
		a["units"][k] = int(a["units"].get(k, 0)) + int(b["units"][k])
	a["mp"] = mini(int(a["mp"]), int(b["mp"]))
	heroes.on_merge(b_id, a_id)
	armies.erase(b)
	return true


## No food: every army of the faction loses a tenth of its soldiers.
func _desert(f: int) -> void:
	for a in armies.duplicate():
		if a["faction"] != f:
			continue
		for k: String in a["units"]:
			a["units"][k] = int(floor(int(a["units"][k]) * 0.9))
		if AutoBattle.count(a["units"]) == 0:
			heroes.on_army_gone(a)
			armies.erase(a)
	for fl in fleets:   # soldiers aboard go hungry too
		if fl["faction"] == f:
			var left := {}
			for k: String in fl["cargo"]:
				var n := int(floor(int(fl["cargo"][k]) * 0.9))
				if n > 0:
					left[k] = n
			fl["cargo"] = left


## Provinces faction f can see: its own, those with its armies, and their neighbours.
func visible_to(f: int) -> PackedByteArray:
	var vis := PackedByteArray()
	vis.resize(map.province_count)
	var seen: Array[int] = []
	var friends := func(g: int) -> bool: return g == f or (g >= 0 and diplomacy != null and diplomacy.allied(f, g))
	for p in map.province_count:
		if friends.call(owner[p]):
			seen.append(p)
	for a in armies:
		if friends.call(a["faction"]):
			seen.append(a["province"])
	var night := has_modifier("eternal_night")   # own land sees only itself, except capitals and armies
	var lit := {}
	if night:
		for a in armies:
			if friends.call(a["faction"]):
				lit[a["province"]] = true
		for fac in factions:
			if friends.call(int(fac["id"])):
				lit[int(fac["capital"])] = true
	for p in seen:
		vis[p] = 1
		if night and not lit.has(p):
			continue
		for q in map.neighbors[p]:
			vis[q] = 1
	if heroes != null:   # scouting heroes see further: rings of provinces around their army
		for a in armies:
			var rings := int(heroes.army_value(a, "sight"))
			if rings > 0 and friends.call(a["faction"]):
				reveal_rings(vis, int(a["province"]), rings + 1)
	for p in map.province_count:   # watchtowers
		if friends.call(owner[p]) and (buildings[p] as Array).has("watchtower"):
			reveal_rings(vis, p, 1 + int(GameData.building("watchtower").get("sight", 0)))
	if spies != null:
		spies.reveal(f, vis)
	for fl in fleets:   # a fleet sees its zone's coasts
		if friends.call(fl["faction"]):
			for q in map.sea_coasts[fl["zone"]]:
				vis[q] = 1
	return vis


## Marks p and `depth` rings of provinces around it as seen.
func reveal_rings(vis: PackedByteArray, p: int, depth: int) -> void:
	vis[p] = 1
	var reached := {p: true}
	var frontier: Array[int] = [p]
	for d in depth:
		var nxt: Array[int] = []
		for u in frontier:
			for q in map.neighbors[u]:
				if not reached.has(q):
					reached[q] = true
					nxt.append(q)
					vis[q] = 1
		frontier = nxt


## Provinces f's watchtowers watch (for alerts): owner f, rings of the tower's sight.
func watched_by(f: int) -> PackedByteArray:
	var vis := PackedByteArray()
	vis.resize(map.province_count)
	for p in map.province_count:
		if owner[p] == f and (buildings[p] as Array).has("watchtower"):
			reveal_rings(vis, p, 1 + int(GameData.building("watchtower").get("sight", 0)))
	return vis


## Sea zones faction f can see: those with its (or its allies') fleets and those off its coasts and armies.
func sea_visible_to(f: int) -> PackedByteArray:
	var vis := PackedByteArray()
	vis.resize(map.sea_count)
	var friends := func(g: int) -> bool: return g == f or (g >= 0 and diplomacy != null and diplomacy.allied(f, g))
	for fl in fleets:
		if friends.call(fl["faction"]):
			vis[fl["zone"]] = 1
	for p in map.province_count:
		if friends.call(owner[p]):
			for z in map.province_seas[p]:
				vis[z] = 1
	for a in armies:
		if friends.call(a["faction"]):
			for z in map.province_seas[a["province"]]:
				vis[z] = 1
	return vis


# ------------------------------------------------------------------ ships and fleets (docs/naval.md)

func is_ship(kind: String) -> bool:
	return bool(GameData.unit(kind).get("naval", false))


## Ship types faction f can build: its race's transport, warship and flagship.
func ship_roster(f: int) -> Array[String]:
	var out: Array[String] = []
	var race: String = factions[f]["race"]
	for role in SHIP_ROLES:
		for k: String in GameData.table("units"):
			var u: Dictionary = GameData.unit(k)
			if u.get("naval", false) and u.get("race", "") == race and u.get("role", "") == role:
				out.append(k)
	return out


## The sea zone of province p's harbour: the biggest zone it touches (the open sea rather than a lake); -1 inland.
func port_zone(p: int) -> int:
	var best := -1
	for z in map.province_seas[p]:
		if best < 0 or map.sea_area[z] > map.sea_area[best]:
			best = z
	return best


## What province p lacks to build ship `kind`: recruit_missing (port, upgraded port, level), "blockade" when an
## enemy fleet holds the harbour zone. Empty = can build.
func ship_missing(p: int, kind: String) -> Array[String]:
	var out := recruit_missing(p, kind)
	var z := port_zone(p)
	if z < 0:
		out.append("coast")
	elif owner[p] >= 0 and not hostile_fleets(owner[p], z).is_empty():
		out.append("blockade")
	return out


func can_build_ship(p: int, kind: String) -> bool:
	return owner[p] >= 0 and ship_roster(owner[p]).has(kind) and ship_missing(p, kind).is_empty()


## Builds `count` ships in p's port; they join f's fleet in the harbour zone (a new fleet sails next turn).
func build_ships(f: int, p: int, kind: String, count: int = 1) -> bool:
	var cost := recruit_cost(kind, count, p, f)
	if count <= 0 or owner[p] != f or not can_build_ship(p, kind) or not can_afford(f, cost):
		return false
	_pay(f, cost)
	var z := port_zone(p)
	var fl := fleet_at(f, z)
	if fl.is_empty():
		fl = _add_fleet(f, z, {kind: count})
		fl["mp"] = 0
	else:
		fl["ships"][kind] = int(fl["ships"].get(kind, 0)) + count
	return true


## Sea zones a fleet of f sails per turn (cartography adds one). deep: a Tidefolk army walking the sea floor
## (perk seabed_march -> sea_moves).
func fleet_move_points(f: int, deep: bool = false) -> int:
	if deep:
		return int(GameData.perk("seabed_march").get("sea_moves", 2))
	return FLEET_MOVE_POINTS + (int(research.value(f, "fleet_move")) if research != null else 0)


func _add_fleet(f: int, zone: int, ships: Dictionary, cargo: Dictionary = {}) -> Dictionary:
	var fl := {"id": next_fleet_id, "faction": f, "zone": zone, "ships": ships.duplicate(), "mp": fleet_move_points(f),
			"path": [], "cargo": cargo.duplicate()}
	next_fleet_id += 1
	fleets.append(fl)
	return fl


func fleet_by_id(id: int) -> Dictionary:
	for fl in fleets:
		if fl["id"] == id:
			return fl
	return {}


func fleet_at(f: int, zone: int, deep: bool = false) -> Dictionary:
	for fl in fleets:
		if fl["faction"] == f and fl["zone"] == zone and is_deep(fl) == deep:
			return fl
	return {}


func fleets_in(zone: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fl in fleets:
		if fl["zone"] == zone:
			out.append(fl)
	return out


## Fleets in `zone` of factions f is at war with. Armies on the sea floor (deep) are left out: ships cannot
## reach them, they neither block a voyage nor can be attacked.
func hostile_fleets(f: int, zone: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fl in fleets:
		if fl["zone"] == zone and fl["faction"] != f and not is_deep(fl) and (diplomacy == null or diplomacy.at_war(f, fl["faction"])):
			out.append(fl)
	return out


## Soldiers the fleet can carry.
func fleet_capacity(fl: Dictionary) -> int:
	if is_deep(fl):
		return 1 << 30   # an army on the sea floor carries itself
	var n := 0
	for k: String in fl["ships"]:
		n += int(GameData.unit(k).get("capacity", 0)) * int(fl["ships"][k])
	return n


func fleet_space(fl: Dictionary) -> int:
	return fleet_capacity(fl) - AutoBattle.count(fl["cargo"])


## Naval battle strength: the ships plus a boarding share of the soldiers aboard.
func fleet_strength(fl: Dictionary) -> float:
	if is_deep(fl):
		return AutoBattle.power(fl["cargo"])
	return AutoBattle.power(fl["ships"]) + BOARDING_SHARE * AutoBattle.power(fl["cargo"])


## Zones the fleet can reach this turn (zone -> points used). A zone with an enemy fleet can be entered (a naval
## battle) but not sailed through.
func fleet_reachable(fl: Dictionary) -> Dictionary:
	var f: int = fl["faction"]
	var start: int = fl["zone"]
	var dist := {start: 0}
	var queue: Array[int] = [start]
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		if u != start and not hostile_fleets(f, u).is_empty():
			continue
		for v in map.sea_neighbors[u]:
			var d: int = dist[u] + 1
			if d <= int(fl["mp"]) and not dist.has(v):
				dist[v] = d
				queue.append(v)
	dist.erase(start)
	return dist


## Shortest sea route for faction f (zones after `from`); only the last zone may hold an enemy fleet.
func find_fleet_path(f: int, from: int, to: int) -> PackedInt32Array:
	var prev := {from: -1}
	var queue: Array[int] = [from]
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		if u == to:
			break
		if u != from and not hostile_fleets(f, u).is_empty():
			continue
		for v in map.sea_neighbors[u]:
			if not prev.has(v):
				prev[v] = u
				queue.append(v)
	if from == to or not prev.has(to):
		return PackedInt32Array()
	var path: PackedInt32Array = []
	var z := to
	while z != from:
		path.insert(0, z)
		z = prev[z]
	return path


## For each zone of `path`: in which turn the fleet gets there (0 = this turn).
func fleet_path_turns(fl: Dictionary, path: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = []
	var left: int = fl["mp"]
	var t := 0
	for z in path:
		if left < 1:
			t += 1
			left = fleet_move_points(fl["faction"])
		left -= 1
		out.append(t)
	return out


func can_move_fleet(fl: Dictionary, zone: int) -> bool:
	return not fl.is_empty() and int(fl["mp"]) >= 1 and map.sea_neighbors[fl["zone"]].has(zone)


## Gives a fleet a route and sails it as far as it can this turn (the rest continues next turns).
func order_fleet(fleet_id: int, path: PackedInt32Array) -> Dictionary:
	var fl := fleet_by_id(fleet_id)
	if fl.is_empty():
		return {}
	fl["path"] = Array(path)
	return advance_fleet(fleet_id)


## Sails along the fleet's route. Entering a zone with an enemy fleet is a naval battle (auto-resolved); it ends
## the voyage. `ask`: stop before the battle instead (the player's fleets sailing on at a new turn: they decide).
## An AI fleet attacking a player's fleet during the AI turns is queued in pending_defenses (the player fights it or
## auto-resolves it). Returns {moved: [zones], battle: naval battle result or {}, fleet: id (gone if sunk),
## waiting: the zone of the enemy fleet it stopped before (ask), or -1}.
func advance_fleet(fleet_id: int, ask: bool = false) -> Dictionary:
	var fl := fleet_by_id(fleet_id)
	var moved: Array[int] = []
	var battle := {}
	var waiting := -1
	while not fl.is_empty() and not (fl["path"] as Array).is_empty():
		var nxt: int = fl["path"][0]
		if not can_move_fleet(fl, nxt):
			if not map.sea_neighbors[fl["zone"]].has(nxt):
				fl["path"] = []   # a broken route
			break
		var hostile := hostile_fleets(fl["faction"], nxt)
		if not hostile.is_empty():
			if ask:
				waiting = nxt
			elif ending_turn and fl["faction"] != 0 and hostile.any(func(e: Dictionary) -> bool: return e["faction"] == 0):
				queue_naval_defense(fl["id"], nxt)
			else:
				battle = naval_battle(fl["id"], nxt)
				if fleets.has(fl):
					moved.append(nxt)
			break
		fl["mp"] = int(fl["mp"]) - 1
		(fl["path"] as Array).pop_front()
		moved.append(nxt)
		fl = _enter_zone(fl, nxt)
	return {"moved": moved, "battle": battle, "fleet": fl.get("id", fleet_id), "waiting": waiting}


## One step (AI, tests): sail into a neighbouring zone (a naval battle if an enemy fleet is there).
func move_fleet(fleet_id: int, zone: int) -> Dictionary:
	var fl := fleet_by_id(fleet_id)
	if not can_move_fleet(fl, zone):
		return {}
	fl["path"] = [zone]
	var r := advance_fleet(fleet_id)
	if not (r["battle"] as Dictionary).is_empty():
		return r["battle"]
	return {"type": "sail", "zone": zone, "fleet": r["fleet"]}


## Puts the fleet into `zone` (an AI fleet joins its faction's fleet there). Returns the fleet that is there.
func _enter_zone(fl: Dictionary, zone: int) -> Dictionary:
	var there := fleet_at(fl["faction"], zone, is_deep(fl))
	if fl["faction"] != 0 and not there.is_empty() and there["id"] != fl["id"]:
		_join_fleet(there, fl)
		return there
	fl["zone"] = zone
	return fl


func _join_fleet(into: Dictionary, other: Dictionary) -> void:
	for k: String in other["ships"]:
		into["ships"][k] = int(into["ships"].get(k, 0)) + int(other["ships"][k])
	for k: String in other["cargo"]:
		into["cargo"][k] = int(into["cargo"].get(k, 0)) + int(other["cargo"][k])
	into["mp"] = mini(int(into["mp"]), int(other["mp"]))
	fleets.erase(other)


## Joins fleet b into fleet a (same faction and zone); the joined fleet keeps the lower points.
func merge_fleets(a_id: int, b_id: int) -> bool:
	var a := fleet_by_id(a_id)
	var b := fleet_by_id(b_id)
	if a.is_empty() or b.is_empty() or a_id == b_id or a["faction"] != b["faction"] or a["zone"] != b["zone"]:
		return false
	_join_fleet(a, b)
	return true


## Moves `ships` ({kind: n}) into a new empty fleet in the same zone (the cargo stays and must still fit).
## Returns the new fleet's id, or -1.
func split_fleet(fleet_id: int, ships: Dictionary) -> int:
	var fl := fleet_by_id(fleet_id)
	if fl.is_empty():
		return -1
	var moved := {}
	var cap_moved := 0
	for k: String in ships:
		var n := clampi(int(ships[k]), 0, int(fl["ships"].get(k, 0)))
		if n > 0:
			moved[k] = n
			cap_moved += n * int(GameData.unit(k).get("capacity", 0))
	if moved.is_empty() or AutoBattle.count(moved) >= AutoBattle.count(fl["ships"]) or fleet_space(fl) < cap_moved:
		return -1
	for k: String in moved:
		fl["ships"][k] = int(fl["ships"][k]) - int(moved[k])
		if int(fl["ships"][k]) == 0:
			fl["ships"].erase(k)
	var nf := _add_fleet(fl["faction"], fl["zone"], moved)
	nf["mp"] = fl["mp"]
	return nf["id"]


## The fleet attacks the enemy fleets in a neighbouring zone (or its own). The battle is the naval simulation:
## watched (`outcome` from the naval battle scene) or run here without drawing (auto-resolve, see simulate_naval).
## The winner holds the zone with the ships it has left (those it took by boarding too) and its surviving
## soldiers aboard; the loser's ships that got away (escaped transports, a draw) fall back to a free zone next to
## it, the rest went down with everyone aboard. It uses up the fleet's turn.
## outcome = {attacker_won, attacker_left, defender_left ({kind: n} ships afloat after the battle, taken ones
## included), attacker_cargo, defender_cargo (share 0..1 of the soldiers aboard still alive)}.
## Returns {type: "naval_battle", won, zone, attacker, defender, attacker_lost, defender_lost (own ships lost),
## attacker_taken, defender_taken, fleet}.
func naval_battle(fleet_id: int, zone: int, outcome: Dictionary = {}) -> Dictionary:
	var fl := fleet_by_id(fleet_id)
	if fl.is_empty() or (fl["zone"] != zone and not map.sea_neighbors[fl["zone"]].has(zone)):
		return {}
	var f: int = fl["faction"]
	var enemies := hostile_fleets(f, zone)
	if enemies.is_empty():
		return {}
	if is_deep(fl):
		return _deep_battle(fl, zone, enemies, outcome)
	var foe: int = enemies[0]["faction"]
	var their_ships := {}
	var their_cargo := {}
	for e in enemies:
		_add_units(their_ships, e["ships"])
		_add_units(their_cargo, e["cargo"])
	if outcome.is_empty():
		outcome = simulate_naval(fl["ships"], their_ships, fl["cargo"], their_cargo, zone, f, foe)
	var won := bool(outcome["attacker_won"])
	var my_ships := AutoBattle.count(fl["ships"])
	var their_count := AutoBattle.count(their_ships)
	var a_left: Dictionary = outcome.get("attacker_left", {})
	var d_left: Dictionary = outcome.get("defender_left", {})
	var a_taken := _taken(a_left, fl["ships"])
	var d_taken := _taken(d_left, their_ships)
	var result := {"type": "naval_battle", "won": won, "zone": zone, "attacker": f, "defender": foe,
			"fleet": fl["id"], "attacker_taken": a_taken, "defender_taken": d_taken,
			"attacker_lost": maxi(my_ships - (AutoBattle.count(a_left) - a_taken), 0),
			"defender_lost": maxi(their_count - (AutoBattle.count(d_left) - d_taken), 0)}
	fl["mp"] = 0
	fl["path"] = []
	fl["ships"] = a_left.duplicate()
	fl["cargo"] = AutoBattle._scale(fl["cargo"], clampf(float(outcome.get("attacker_cargo", 1.0)), 0.0, 1.0))
	_trim_cargo(fl)
	# the defenders' fleets come out of it as one
	var keep: Dictionary = enemies[0]
	for e in enemies.slice(1):
		fleets.erase(e)
	keep["ships"] = d_left.duplicate()
	keep["cargo"] = AutoBattle._scale(their_cargo, clampf(float(outcome.get("defender_cargo", 1.0)), 0.0, 1.0))
	_trim_cargo(keep)
	if won:
		if not (fl["ships"] as Dictionary).is_empty():
			fl["zone"] = zone
		_fall_back(keep, zone)
	elif fl["zone"] == zone:
		_fall_back(fl, zone)
	for x: Dictionary in [fl, keep]:
		if fleets.has(x) and AutoBattle.count(x["ships"]) == 0:
			fleets.erase(x)
	_update_alive()
	return result


## Runs a naval battle without drawing it: both fleets led by the naval AI. Returns an outcome for naval_battle.
## att_f / def_f: the sides' factions (their naval technologies; -1 = none).
func simulate_naval(attacker: Dictionary, defender: Dictionary, attacker_cargo: Dictionary, defender_cargo: Dictionary,
		zone: int, att_f: int = -1, def_f: int = -1) -> Dictionary:
	var kind := naval_terrain(zone)
	var size := NavalSim.field_size(AutoBattle.count(attacker) + AutoBattle.count(defender), kind)
	var sim := NavalSim.new(rng.randi(), size.x, size.y, kind)
	sim.load_ship_types()
	for t in 2:
		var ships := {}
		var given: Dictionary = attacker if t == 0 else defender
		for k: String in given:
			if sim.kind_index(k) >= 0 and int(given[k]) > 0:
				ships[sim.kind_index(k)] = int(given[k])
		var side := att_f if t == 0 else def_f
		sim.setup_fleet(t, ships, AutoBattle.power(attacker_cargo if t == 0 else defender_cargo) * research.boarding(side),
				research.naval_hp(side))
	sim.run_to_end([NavalAI.new(0, 1), NavalAI.new(1, 1)])
	return {"attacker_won": sim.winner == 0, "attacker_left": sim.ships_left(0), "defender_left": sim.ships_left(1),
			"attacker_cargo": sim.cargo_left(0), "defender_cargo": sim.cargo_left(1)}


## The sea of a naval battle in a zone: a lake (a zone with no other zone next to it), a coast, or open sea.
func naval_terrain(zone: int) -> String:
	if map.sea_neighbors[zone].is_empty():
		return "lake"
	return "coast" if not map.sea_coasts[zone].is_empty() else "open"


## Ships in `after` that were not in `before` (taken by boarding).
static func _taken(after: Dictionary, before: Dictionary) -> int:
	var n := 0
	for k: String in after:
		n += maxi(int(after[k]) - int(before.get(k, 0)), 0)
	return n


static func _add_units(into: Dictionary, units: Dictionary) -> void:
	for k: String in units:
		into[k] = int(into.get(k, 0)) + int(units[k])


## A beaten fleet with ships left sails off to a neighbouring zone with no enemy fleet; with nowhere to go it sinks.
func _fall_back(fl: Dictionary, from_zone: int) -> void:
	if AutoBattle.count(fl["ships"]) == 0:
		fleets.erase(fl)
		return
	for z in map.sea_neighbors[from_zone]:
		if hostile_fleets(fl["faction"], z).is_empty():
			fl["zone"] = z
			fl["mp"] = 0
			fl["path"] = []
			var other := fleet_at(fl["faction"], z)
			if not other.is_empty() and not is_same(other, fl):
				_add_units(other["ships"], fl["ships"])
				_add_units(other["cargo"], fl["cargo"])
				_trim_cargo(other)
				fleets.erase(fl)
			return
	fleets.erase(fl)


## Soldiers beyond the fleet's capacity are lost (drowned with the sunk ships).
func _trim_cargo(fl: Dictionary) -> void:
	var n := AutoBattle.count(fl["cargo"])
	var cap := fleet_capacity(fl)
	if n <= cap:
		return
	var out := {}
	for k: String in fl["cargo"]:
		var m := int(floor(float(fl["cargo"][k]) * cap / n))
		if m > 0:
			out[k] = m
	fl["cargo"] = out


# ------------------------------------------------------------------ the Tidefolk on the sea floor (deep armies)
# A Tidefolk army (perk seabed_march) can walk off a coast into a sea zone: it becomes a "deep" fleet with no ships,
# the soldiers as its cargo. It moves like a fleet (sea_moves zones a turn), lands like one, attacks enemy fleets in
# its zone or the next one (auto-resolved), and ships cannot attack it (hostile_fleets leaves it out).

static func is_deep(fl: Dictionary) -> bool:
	return bool(fl.get("deep", false))


## Sea zones the army can walk into from its coast now.
func dive_zones(army: Dictionary) -> Array[int]:
	var out: Array[int] = []
	if army.is_empty() or army.has("landing") or int(army["mp"]) <= 0 or not has_perk(army["faction"], "seabed_march") \
			or int(army["province"]) >= map.province_seas.size():
		return out
	for z in map.province_seas[army["province"]]:
		out.append(z)
	return out


func can_dive(army: Dictionary, zone: int) -> bool:
	return dive_zones(army).has(zone)


## The army walks into the sea zone. It joins its faction's deep army there (or becomes one); the move points it had
## left (less one step) carry on at sea. Enemy fleets in the zone are attacked at once (auto-resolved).
## Returns {fleet: id, battle: result or {}}, or {} if it cannot.
func dive(army_id: int, zone: int) -> Dictionary:
	var a := army_by_id(army_id)
	if not can_dive(a, zone):
		return {}
	var f: int = a["faction"]
	var mp := mini(maxi(int(a["mp"]) / MP_UNIT - 1, 0), fleet_move_points(f, true))
	var fl := fleet_at(f, zone, true)
	if fl.is_empty():
		fl = _add_fleet(f, zone, {}, a["units"])
		fl["deep"] = true
		fl["mp"] = mp
	else:
		_add_units(fl["cargo"], a["units"])
		fl["mp"] = mini(int(fl["mp"]), mp)
	heroes.on_embark(a, fl["id"])
	armies.erase(a)
	var battle := {}
	if not hostile_fleets(f, zone).is_empty():
		battle = naval_battle(fl["id"], zone)
	return {"fleet": fl["id"], "battle": battle}


## A deep army attacks the ships in `zone`: the soldiers' strength against the fleets' (the soldiers aboard them
## count as the defenders' bonus). Beaten fleets sink with their cargo; a beaten deep army keeps a tenth and stays.
func _deep_battle(fl: Dictionary, zone: int, enemies: Array[Dictionary], outcome: Dictionary) -> Dictionary:
	var f: int = fl["faction"]
	var foe: int = enemies[0]["faction"]
	var their_ships := {}
	var their_cargo := {}
	for e in enemies:
		_add_units(their_ships, e["ships"])
		_add_units(their_cargo, e["cargo"])
	var bonus := BOARDING_SHARE * AutoBattle.power(their_cargo) / maxf(AutoBattle.power(their_ships), 0.001)
	if outcome.is_empty():
		outcome = AutoBattle.resolve(fl["cargo"], their_ships, bonus, rng, false, heroes.auto_factor(heroes.of_fleet(fl["id"])))
	var won := bool(outcome["attacker_won"])
	var before := AutoBattle.count(fl["cargo"])
	var their_count := AutoBattle.count(their_ships)
	var a_left: Dictionary = outcome.get("attacker_left", {})
	var d_left: Dictionary = outcome.get("defender_left", {})
	var result := {"type": "naval_battle", "won": won, "zone": zone, "attacker": f, "defender": foe, "deep": true,
			"fleet": fl["id"], "attacker_taken": 0, "defender_taken": 0,
			"attacker_lost": maxi(before - AutoBattle.count(a_left), 0),
			"defender_lost": maxi(their_count - AutoBattle.count(d_left), 0)}
	fl["mp"] = 0
	fl["path"] = []
	fl["cargo"] = a_left.duplicate()
	if won:
		fl["zone"] = zone
		for e in enemies:
			fleets.erase(e)
	else:
		var keep: Dictionary = enemies[0]
		for e in enemies.slice(1):
			fleets.erase(e)
		keep["ships"] = d_left.duplicate()
		keep["cargo"] = their_cargo
		_trim_cargo(keep)
	if AutoBattle.count(fl["cargo"]) == 0:
		fleets.erase(fl)
	_update_alive()
	return result


## Deep armies with no soldiers left (all landed) are gone, unless a landing army may still go back to them.
func _drop_empty_deep() -> void:
	for fl in fleets.duplicate():
		if is_deep(fl) and AutoBattle.count(fl["cargo"]) == 0 \
				and not armies.any(func(a: Dictionary) -> bool: return int(a.get("landing", -1)) == int(fl["id"])):
			fleets.erase(fl)


# ------------------------------------------------------------------ embarking and landing

## The army can board the fleet: same faction, the army stands on a coast of the fleet's zone, has points left,
## and the fleet has room for all of it.
func can_embark(army: Dictionary, fl: Dictionary) -> bool:
	return not army.is_empty() and not fl.is_empty() and army["faction"] == fl["faction"] and not army.has("landing") \
			and int(army["mp"]) > 0 and map.on_coast(army["province"], fl["zone"]) \
			and fleet_space(fl) >= AutoBattle.count(army["units"])


## Boards the army (or `units` of it, {kind: n}) onto the fleet. The soldiers aboard sail with the fleet.
func embark(army_id: int, fleet_id: int, units: Dictionary = {}) -> bool:
	var a := army_by_id(army_id)
	var fl := fleet_by_id(fleet_id)
	if a.is_empty() or fl.is_empty():
		return false
	var part := {}
	for k: String in units:
		var n := clampi(int(units[k]), 0, int(a["units"].get(k, 0)))
		if n > 0:
			part[k] = n
	var whole := units.is_empty() or AutoBattle.count(part) >= AutoBattle.count(a["units"])
	if whole:
		part = (a["units"] as Dictionary).duplicate()
	if part.is_empty() or not can_embark({"faction": a["faction"], "province": a["province"], "mp": a["mp"],
			"units": part}, fl) or a.has("landing"):
		return false
	if whole:
		heroes.on_embark(a, fleet_id)
		armies.erase(a)
	else:
		for k: String in part:
			a["units"][k] = int(a["units"][k]) - int(part[k])
			if int(a["units"][k]) == 0:
				a["units"].erase(k)
	for k: String in part:
		fl["cargo"][k] = int(fl["cargo"].get(k, 0)) + int(part[k])
	return true


## The fleet can put soldiers ashore in p: it lies off p's coast, carries soldiers, and p is f's own (a march)
## or a province f may attack (a landing battle).
func can_disembark(fl: Dictionary, p: int) -> bool:
	if fl.is_empty() or (fl["cargo"] as Dictionary).is_empty() or not map.on_coast(p, fl["zone"]):
		return false
	return is_friendly(fl["faction"], p) or can_attack(fl["faction"], p)


## Coasts where the fleet can land its soldiers.
func landing_sites(fl: Dictionary) -> Array[int]:
	var out: Array[int] = []
	if fl.is_empty():
		return out
	for p in map.sea_coasts[fl["zone"]]:
		if can_disembark(fl, p):
			out.append(p)
	return out


## Puts the soldiers aboard (or `units` of them) ashore in p. Own land: a new army there, done for this turn
## ({type: "landed", army, province}). Foreign land: a landing army in p that must fight for it
## ({type: "landing", army, battle: p}) — resolve it with attack(army, p) (the same fight / auto-resolve choice
## as a land attack), or cancel_landing(army) takes it back aboard.
func disembark(fleet_id: int, p: int, units: Dictionary = {}) -> Dictionary:
	var fl := fleet_by_id(fleet_id)
	if not can_disembark(fl, p):
		return {}
	var part := {}
	if units.is_empty():
		part = (fl["cargo"] as Dictionary).duplicate()
	else:
		for k: String in units:
			var n := clampi(int(units[k]), 0, int(fl["cargo"].get(k, 0)))
			if n > 0:
				part[k] = n
	if part.is_empty():
		return {}
	var f: int = fl["faction"]
	var friendly := is_friendly(f, p)
	for k: String in part:
		fl["cargo"][k] = int(fl["cargo"][k]) - int(part[k])
		if int(fl["cargo"][k]) == 0:
			fl["cargo"].erase(k)
	var a := _add_army(f, p, part)
	a["mp"] = 0   # coming ashore takes the turn
	heroes.on_land(fleet_id, a)
	if friendly:
		a = _enter(a, p)
		_drop_empty_deep()
		return {"type": "landed", "army": a["id"], "province": p}
	a["landing"] = fleet_id
	return {"type": "landing", "army": a["id"], "battle": p}


## A landing army goes back aboard its fleet (if the fleet is still off the coast; else it is lost).
func cancel_landing(army_id: int) -> bool:
	var a := army_by_id(army_id)
	if a.is_empty() or not a.has("landing"):
		return false
	_reembark(a)
	return true


func _reembark(a: Dictionary) -> void:
	var fl := fleet_by_id(int(a.get("landing", -1)))
	var back: bool = not fl.is_empty() and fl["faction"] == a["faction"] and map.on_coast(a["province"], fl["zone"])
	heroes.on_reembark(a, int(fl["id"]) if back else -1)
	armies.erase(a)
	if not back:
		return
	for k: String in a["units"]:
		fl["cargo"][k] = int(fl["cargo"].get(k, 0)) + int(a["units"][k])
	_trim_cargo(fl)


## Lands and fights at once, auto-resolved (AI against AI, tests). Returns attack()'s result.
func land_attack(fleet_id: int, p: int, units: Dictionary = {}) -> Dictionary:
	var fl := fleet_by_id(fleet_id)
	if fl.is_empty() or is_friendly(fl["faction"], p):
		return {}
	var r := disembark(fleet_id, p, units)
	if r.is_empty():
		return {}
	return attack(r["army"], p)


# ------------------------------------------------------------------ save / load

func to_dict() -> Dictionary:
	return {"version": 4, "config": config, "turn": turn, "factions": factions, "owner": Array(owner),
			"level": Array(level), "buildings": buildings, "upgraded": upgraded, "garrison": Array(garrison), "garrison_base": Array(garrison_base),
			"garrison_race": Array(garrison_race), "traits": Array(traits),
			"devastated": Array(devastated), "blight": Array(blight), "blight_kind": Array(blight_kind),
			"week_event": week_event, "invaders": invaders, "armies": armies,
			"next_army_id": next_army_id, "rng_state": str(rng.state), "winner": winner,
			"pending_defenses": pending_defenses, "ending_turn": ending_turn, "fleets": fleets, "next_fleet_id": next_fleet_id,
			"diplomacy": diplomacy.to_dict(), "pending_proposals": pending_proposals, "events": random_events.to_dict(),
			"pending_harvest": pending_harvest, "heroes": heroes.to_dict(), "research": research.to_dict(),
			"roads": Array(roads), "caravans": caravans.to_dict(), "spies": spies.to_dict(), "scenario_state": scenario_state}


static func from_dict(d: Dictionary) -> Campaign:
	var c := Campaign.new()
	c.config = d["config"]
	c.map = MapGenerator.generate(c.config)
	c.turn = int(d["turn"])
	for fac: Dictionary in d["factions"]:
		fac["id"] = int(fac["id"])
		fac["capital"] = int(fac["capital"])
		c.factions.append(fac)
	c.owner = PackedInt32Array(d["owner"])
	c.level = PackedInt32Array(d["level"])
	c.buildings = d["buildings"]
	c.upgraded = d.get("upgraded", [])
	if c.upgraded.size() != c.buildings.size():   # saves from before building upgrades
		c.upgraded = []
		for p in c.buildings.size():
			c.upgraded.append([])
	c.garrison = PackedInt32Array(d["garrison"])
	c.garrison_base = PackedInt32Array(d.get("garrison_base", d["garrison"]))
	c.garrison_race = PackedStringArray(d.get("garrison_race", []))
	c.traits = PackedStringArray(d.get("traits", []))
	c.traits.resize(c.garrison.size())   # saves from before traits: none
	c.devastated = PackedInt32Array(d.get("devastated", []))
	c.devastated.resize(c.garrison.size())
	c.blight = PackedFloat32Array(d.get("blight", []))
	c.blight.resize(c.garrison.size())
	c.blight_kind = PackedStringArray(d.get("blight_kind", []))
	c.blight_kind.resize(c.garrison.size())
	c.week_event = String(d.get("week_event", ""))
	for k: String in d.get("invaders", {}):
		var inv: Dictionary = d["invaders"][k]
		var units := {}
		for u: String in inv["units"]:
			units[u] = int(inv["units"][u])
		c.invaders[int(k)] = {"race": String(inv["race"]), "units": units}
	if c.garrison_race.size() != c.garrison.size():   # saves from before neutral races
		c.garrison_race.resize(c.garrison.size())
		for p in c.garrison.size():
			c.garrison_race[p] = c.default_neutral_race(p)
	for a: Dictionary in d["armies"]:
		a["id"] = int(a["id"])
		a["faction"] = int(a["faction"])
		a["province"] = int(a["province"])
		a["mp"] = int(a.get("mp", a.get("moves", 1) * 3))
		if int(d.get("version", 1)) < 4:
			a["mp"] = int(a["mp"]) * MP_UNIT   # saves from before roads count plain steps
		a.erase("moves")
		var path: Array = []
		for p in a.get("path", []):
			path.append(int(p))
		a["path"] = path
		for k: String in a["units"]:
			a["units"][k] = int(a["units"][k])
		if a.has("landing"):
			a["landing"] = int(a["landing"])
		if a.has("queued_attack"):
			a["queued_attack"] = int(a["queued_attack"])
		c.armies.append(a)
	for fl: Dictionary in d.get("fleets", []):   # saves from before fleets have none
		var path: Array = []
		for z in fl.get("path", []):
			path.append(int(z))
		var ships := {}
		for k: String in fl.get("ships", {}):
			ships[k] = int(fl["ships"][k])
		var cargo := {}
		for k: String in fl.get("cargo", {}):
			cargo[k] = int(fl["cargo"][k])
		c.fleets.append({"id": int(fl["id"]), "faction": int(fl["faction"]), "zone": int(fl["zone"]), "ships": ships,
				"mp": int(fl.get("mp", FLEET_MOVE_POINTS)), "path": path, "cargo": cargo})
		if bool(fl.get("deep", false)):
			c.fleets[-1]["deep"] = true
	c.next_fleet_id = int(d.get("next_fleet_id", 1))
	c.next_army_id = int(d["next_army_id"])
	c.rng.state = int(d["rng_state"])
	c.winner = int(d.get("winner", -1))
	c.scenario_state = d.get("scenario_state", {})
	c.ending_turn = bool(d.get("ending_turn", false))
	c.diplomacy = Diplomacy.new(c)
	if d.has("diplomacy"):
		c.diplomacy.from_dict(d["diplomacy"])
	else:
		c.diplomacy.setup(Diplomacy.WAR)   # saves from before diplomacy: everybody was at war
	for pp: Dictionary in d.get("pending_proposals", []):
		c.pending_proposals.append({"from": int(pp["from"]), "kind": String(pp["kind"])})
	c.random_events = CampaignEvents.new(c)
	c.random_events.from_dict(d.get("events", {}))
	c.heroes = Heroes.new(c)
	if d.has("heroes"):
		c.heroes.from_dict(d["heroes"])
	else:
		c.heroes.setup()   # saves from before heroes: every kingdom gets its free hero
	c.research = Research.new(c)
	c.research.from_dict(d.get("research", {}))   # saves from before technologies: nothing known
	c.roads = PackedByteArray(d.get("roads", []))
	c.roads.resize(c.map.province_count)   # saves from before roads: none
	c.caravans = Caravans.new(c)
	c.caravans.from_dict(d.get("caravans", {}))
	c.spies = Spies.new(c)
	c.spies.from_dict(d.get("spies", {}))
	var ph: Dictionary = d.get("pending_harvest", {})
	if not ph.is_empty():
		var pool := {}
		for k: String in ph["pool"]:
			pool[k] = int(ph["pool"][k])
		c.pending_harvest = {"faction": int(ph["faction"]), "army": int(ph["army"]), "pool": pool}
	for pd: Dictionary in d.get("pending_defenses", []):
		if pd.has("fleet"):
			c.pending_defenses.append({"fleet": int(pd["fleet"]), "zone": int(pd["zone"])})
		else:
			c.pending_defenses.append({"army": int(pd["army"]), "province": int(pd["province"]),
					"raid": bool(pd.get("raid", false))})
	return c
