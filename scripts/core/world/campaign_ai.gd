class_name CampaignAI
extends RefCounted
## A simple opponent: builds, upgrades, recruits, expands into neutral land and attacks weaker neighbours.
## At sea: when nothing is left to take by land it builds a port and ships, sails its army over and lands
## (a naval invasion); its fleets attack weaker enemy fleets nearby.
## config.ai_aggression (0 peaceful … 2 aggressive) sets how readily it attacks other factions;
## config.difficulty scales its income (Campaign.income) and how much stronger it wants to be to attack.

const BUILD_PREFERENCE := {"plains": "farm", "forest": "sawmill", "hills": "quarry", "mountains": "quarry",
		"desert": "market", "swamp": "farm", "snow": "mage_tower"}


static func play(c: Campaign, f: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var by_sea := c.map.sea_count > 0 and not _land_frontier(c, f)
	if by_sea:
		_shipyard(c, f)   # ships before soldiers: nothing is left to take by land
	c.heroes.ai_turn(f)   # before recruiting spends the gold
	_economy(c, f)
	_stage4(c, f, events)
	var aggression: float = [0.15, 0.5, 0.9][clampi(int(c.config.get("ai_aggression", 1)), 0, 2)]
	var needed_edge: float = [1.5, 1.25, 1.05][clampi(int(c.config.get("difficulty", 1)), 0, 2)]
	for a in c.armies.duplicate():
		if a["faction"] != f or not c.armies.has(a):
			continue
		var army: Dictionary = a
		for step in 6:   # walk while it has points; an attack ends its turn
			if army.is_empty() or int(army["mp"]) <= 0:
				break
			var target := _choose_target(c, army, aggression, needed_edge)
			if target >= 0:
				var raid := _wants_raid(c, f, target)
				if c.involves_player(target):
					c.queue_defense(army["id"], target, raid)   # the player decides how to defend
				else:
					c.attack(army["id"], target, {}, raid)
				break
			var next := _step_to_frontier(c, army)
			if next < 0 or not c.can_move(army, next):
				break
			c.move_army(army["id"], next)
			army = c.army_of(f, next)
	events.append_array(_naval(c, f, needed_edge, by_sea))
	return events


## A few siege machines for the capital's army when the kingdom has a workshop there and gold to spare.
static func _siege_train(c: Campaign, f: int, owned: Array[int]) -> void:
	if float(c.factions[f]["res"]["gold"]) < 400.0 or c.rng.randf() > 0.25:
		return
	for p in owned:
		if not (c.buildings[p] as Array).has("siege_workshop"):
			continue
		var army := c.army_of(f, p)
		if army.is_empty() or Campaign.siege_share(army["units"]) >= 0.5:
			return
		var kind: String = GameData.common_units()[c.rng.randi() % GameData.common_units().size()]
		if c.can_afford(f, c.recruit_cost(kind, Campaign.RECRUIT_BATCH, p)):
			c.recruit(f, p, kind)
		return


## Raid instead of conquest: another kingdom's land, now and then (orcs love it — they plunder anyway).
static func _wants_raid(c: Campaign, f: int, target: int) -> bool:
	if c.owner[target] < 0 or c.devastated[target] > 0:
		return false
	var chance := 0.45 if c.has_perk(f, "plunder") else 0.12
	return c.rng.randf() < chance


static func _economy(c: Campaign, f: int) -> void:
	var owned: Array[int] = []
	for p in c.map.province_count:
		if c.owner[p] == f:
			owned.append(p)
	if owned.is_empty():
		return
	var inc := c.income(f)
	# keep food positive: farms first when starving
	var capital: int = c.factions[f]["capital"]
	if c.owner[capital] != f:
		capital = owned[0]
	# science before soldiers: a library in the capital, an academy once Writing is known
	if not (c.buildings[capital] as Array).has("library") and float(c.factions[f]["res"]["gold"]) > 150.0:
		c.build(f, capital, "library")
	if float(c.factions[f]["res"]["gold"]) > 250.0 and c.can_upgrade_building(capital, "library"):
		c.upgrade_building(f, capital, "library")
	# recruit while rich: the best unit it can raise and afford, sometimes a cheaper one for numbers
	var tries := 0
	while tries < 4 and inc["food"] > 2.0 and float(c.factions[f]["res"]["gold"]) > 220.0:
		tries += 1
		var done := false
		for p in [capital] + owned:
			var options: Array[String] = []
			for kind in c.roster(f):
				if String(GameData.unit(kind).get("race", "")) == "any":
					continue   # siege machines: below, only a few
				if c.can_recruit(p, kind) and c.can_afford(f, c.recruit_cost(kind, Campaign.RECRUIT_BATCH, p)):
					options.append(kind)
			if options.is_empty():
				continue
			var kind: String = options[options.size() - 1] if c.rng.randf() < 0.6 else options[c.rng.randi() % options.size()]
			done = c.recruit(f, p, kind)
			break
		if not done:
			break
		inc = c.income(f)
	_siege_train(c, f, owned)
	# build one thing per turn
	var options: Array[int] = owned.duplicate()
	for i in range(options.size() - 1, 0, -1):   # shuffle with the campaign rng (Array.shuffle is not seeded)
		var j := c.rng.randi_range(0, i)
		var tmp := options[i]
		options[i] = options[j]
		options[j] = tmp
	# rich: upgrade a military building of the capital, then the capital army's soldiers to elites
	var gold := float(c.factions[f]["res"]["gold"])
	if gold > 500.0:
		for b in ["barracks", "stables", "temple"]:
			if c.can_upgrade_building(capital, b) and c.upgrade_building(f, capital, b):
				break
	var army := c.army_of(f, capital)
	if not army.is_empty() and float(c.factions[f]["res"]["gold"]) > 300.0:
		for kind: String in army["units"].keys():
			if c.upgrade_units(army["id"], kind, mini(int(army["units"][kind]), Campaign.RECRUIT_BATCH)):
				break
	# room for another hero: a tavern in the capital; a mage tower there teaches the heroes spells
	if not owned.any(func(q: int) -> bool: return c.heroes.has_tavern(q)) \
			and float(c.factions[f]["res"]["gold"]) > 200.0 and c.build(f, capital, "tavern"):
		return
	if not (c.buildings[capital] as Array).has("mage_tower") and float(c.factions[f]["res"]["gold"]) > 130.0 \
			and c.build(f, capital, "mage_tower"):
		return
	if gold > 450.0 and c.can_upgrade_building(capital, "mage_tower"):
		c.upgrade_building(f, capital, "mage_tower")
	# the forge arms every army; a granary and a siege workshop in the capital once rich
	for want: Array in [["forge", 300.0], ["granary", 350.0], ["siege_workshop", 450.0]]:
		if not (c.buildings[capital] as Array).has(want[0]) and float(c.factions[f]["res"]["gold"]) > float(want[1]) \
				and c.build(f, capital, want[0]):
			return
	if gold > 550.0 and c.can_upgrade_building(capital, "forge"):
		c.upgrade_building(f, capital, "forge")
	if float(c.factions[f]["res"]["gold"]) > 350.0:   # a second library in a grown province
		for p in owned:
			if p != capital and c.level[p] >= 2 and c.build_options(p).has("library") \
					and not owned.any(func(q: int) -> bool: return q != capital and (c.buildings[q] as Array).has("library")):
				if c.build(f, p, "library"):
					return
				break
	for p in options:
		var want: String = "farm" if inc["food"] < 3.0 else BUILD_PREFERENCE.get(c.map.terrain[p], "farm")
		if want == "quarry" and c.build_options(p).has("mine") \
				and ((c.buildings[p] as Array).has("quarry") or c.rng.randf() < 0.5):
			want = "mine"   # gold from the hills once mining is known
		if c.build_options(p).has(want) and c.build(f, p, want):
			break
		if not (c.buildings[p] as Array).has("barracks") and c.rng.randf() < 0.15 and c.build(f, p, "barracks"):
			break
		for extra in ["stables", "temple"]:   # unlock better units now and then
			if c.rng.randf() < 0.08 and c.build(f, p, extra):
				break
	if c.rng.randf() < 0.3:
		c.upgrade(f, capital)
	elif c.rng.randf() < 0.15 and not options.is_empty():   # town halls in the other provinces
		c.upgrade(f, options[c.rng.randi() % options.size()])


static func _choose_target(c: Campaign, a: Dictionary, aggression: float, needed_edge: float) -> int:
	var f: int = a["faction"]
	var mine := AutoBattle.power(a["units"])
	var best := -1
	var best_score := 0.0
	for q in c.march_neighbors(f, a["province"]):
		if c.is_friendly(f, q) or not c.can_move(a, q):
			continue
		var own_invaded := c.owner[q] == f and c.invaders.has(q)
		var enemy := c.owner[q] != -1 and not own_invaded
		if enemy and c.rng.randf() > aggression:
			continue
		var theirs := AutoBattle.power(c.defenders(q, f), c.owner[q] >= 0) * (1.0 + c.defense_bonus(q, a["units"]))
		if mine < theirs * needed_edge:
			continue
		var score := 1.0 / (1.0 + theirs) + (0.5 if enemy else 0.0) + (2.0 if own_invaded else 0.0) + c.level[q] * 0.1 \
				+ c.rng.randf() * 0.2
		if q == int(c.scenario_state.get("hill", -1)):
			score += 3.0   # king of the hill: everybody wants the Holy City
		if score > best_score:
			best_score = score
			best = q
	return best


## Moves an idle army one step towards the nearest province it does not own.
static func _step_to_frontier(c: Campaign, a: Dictionary) -> int:
	var f: int = a["faction"]
	var start: int = a["province"]
	var prev := {start: -1}
	var queue: Array[int] = [start]
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		if (c.owner[p] != f or c.invaders.has(p)) and c.can_attack(f, p):
			var step := p
			while prev[step] != start:
				step = prev[step]
			return step if c.is_friendly(f, step) else -1   # never walk into an unbeatable province
		if c.owner[p] != f and p != start:
			continue   # do not plan through other factions' land
		for q in c.map.neighbors[p]:
			if not prev.has(q):
				prev[q] = p
				queue.append(q)
	return -1


# ------------------------------------------------------------------ at sea

const MAX_SHIPS := 8          # per faction
const MAX_TRANSPORTS := 5
const SHIP_GOLD_RESERVE := 30.0


## A port on a useful sea (built if missing) and ships for it.
static func _shipyard(c: Campaign, f: int) -> void:
	var port := _port_province(c, f)
	if port < 0:
		_build_port(c, f)
	else:
		_build_fleet(c, f, port)


static func _naval(c: Campaign, f: int, needed_edge: float, by_sea: bool) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if c.map.sea_count == 0:
		return events
	if by_sea:
		var port := _port_province(c, f)
		if port >= 0:
			_gather_and_embark(c, f, port, needed_edge)
	for fl in c.fleets.duplicate():
		if fl["faction"] != f or not c.fleets.has(fl):
			continue
		if (fl["cargo"] as Dictionary).is_empty():
			_hunt(c, fl, needed_edge, events)
		else:
			_invade(c, fl, needed_edge, events)
	return events


## Is there land f can still take (or must still fight for) without ships: a foreign province next to its own?
static func _land_frontier(c: Campaign, f: int) -> bool:
	for p in c.map.province_count:
		if c.owner[p] != f:
			continue
		for q in c.map.neighbors[p]:
			if c.owner[q] != f and c.can_attack(f, q):
				return true
	return false


## Sea distance (in zones) from `zone` to every zone, not through zones held by enemy fleets.
static func _sea_dist(c: Campaign, f: int, zone: int) -> Dictionary:
	var dist := {zone: 0}
	var queue: Array[int] = [zone]
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		if u != zone and not c.hostile_fleets(f, u).is_empty():
			continue
		for v in c.map.sea_neighbors[u]:
			if not dist.has(v):
				dist[v] = int(dist[u]) + 1
				queue.append(v)
	return dist


## Does the sea from `zone` lead to a coast f could attack?
static func _useful_zone(c: Campaign, f: int, zone: int) -> bool:
	if zone < 0:
		return false
	for z: int in _sea_dist(c, f, zone):
		for q in c.map.sea_coasts[z]:
			if c.owner[q] != f and c.can_attack(f, q):
				return true
	return false


## f's harbour: a province with a port on a useful sea (the capital first).
static func _port_province(c: Campaign, f: int) -> int:
	var capital: int = c.factions[f]["capital"]
	var order: Array[int] = []
	if c.owner[capital] == f:
		order.append(capital)
	for p in c.map.province_count:
		if c.owner[p] == f and p != capital:
			order.append(p)
	for p in order:
		if (c.buildings[p] as Array).has("port") and _useful_zone(c, f, c.port_zone(p)):
			return p
	return -1


static func _build_port(c: Campaign, f: int) -> void:
	var capital: int = c.factions[f]["capital"]
	var best := -1
	var best_power := -1.0
	for p in c.map.province_count:
		if c.owner[p] != f or not c.build_options(p).has("port") or not _useful_zone(c, f, c.port_zone(p)):
			continue
		var pw := AutoBattle.power(c.army_of(f, p).get("units", {})) + (1e6 if p == capital else 0.0)
		if pw > best_power:
			best_power = pw
			best = p
	if best >= 0:
		c.build(f, best, "port")


## Enough transports for f's biggest army, a warship for every two transports, a flagship when rich.
static func _build_fleet(c: Campaign, f: int, port: int) -> void:
	var roster := c.ship_roster(f)
	if roster.size() < 2:
		return
	var counts := {}
	var total := 0
	for fl in c.fleets:
		if fl["faction"] == f:
			for k: String in fl["ships"]:
				counts[k] = int(counts.get(k, 0)) + int(fl["ships"][k])
				total += int(fl["ships"][k])
	if total >= MAX_SHIPS:
		return
	var biggest := 0
	for a in c.armies:
		if a["faction"] == f:
			biggest = maxi(biggest, AutoBattle.count(a["units"]))
	var transport := roster[0]
	var warship := roster[1]
	var cap := maxi(int(GameData.unit(transport).get("capacity", 40)), 1)
	var want_transports := clampi(int(ceil(float(biggest) / cap)), 1, MAX_TRANSPORTS)
	var kind := ""
	if int(counts.get(transport, 0)) < want_transports:
		kind = transport
	elif int(counts.get(warship, 0)) * 2 < int(counts.get(transport, 0)):
		kind = warship
	elif roster.size() > 2 and float(c.factions[f]["res"]["gold"]) > 700.0:
		if not c.is_upgraded(port, "port"):
			c.upgrade_building(f, port, "port")
		kind = roster[2]
	if kind == "":
		return
	var cost := c.recruit_cost(kind, 1)
	if float(c.factions[f]["res"]["gold"]) >= float(cost.get("gold", 0)) + SHIP_GOLD_RESERVE:
		c.build_ships(f, port, kind, 1)


## Armies walk to the harbour; at the harbour they board the fleet there (all of them, or as many as fit once the
## fleet is as big as it gets).
static func _gather_and_embark(c: Campaign, f: int, port: int, needed_edge: float) -> void:
	var zone := c.port_zone(port)
	for a in c.armies.duplicate():
		if a["faction"] != f or not c.armies.has(a) or a.has("landing") or int(a["mp"]) <= 0:
			continue
		if a["province"] != port:
			var path := c.find_path(f, a["province"], port)
			if not path.is_empty() and c.is_friendly(f, path[path.size() - 1]):
				c.order(a["id"], path)
			continue
		var fl := c.fleet_at(f, zone)
		if fl.is_empty():
			continue
		var n := AutoBattle.count(a["units"])
		var space := c.fleet_space(fl)
		if space >= n:
			c.embark(a["id"], fl["id"])
		elif space >= 10:   # part of the army, if that part can already take a coast
			var part := {}
			for k: String in a["units"]:
				var m := int(floor(float(a["units"][k]) * space / n))
				if m > 0:
					part[k] = m
			var t := _landing_target(c, f, fl["zone"], AutoBattle.power(part), c.fleet_strength(fl), needed_edge)
			if t.x >= 0 or _transports(c, fl) >= MAX_TRANSPORTS:
				c.embark(a["id"], fl["id"], part)


static func _transports(c: Campaign, fl: Dictionary) -> int:
	var n := 0
	for k: String in fl["ships"]:
		if GameData.unit(k).get("role", "") == "transport":
			n += int(fl["ships"][k])
	return n


## A fleet with soldiers aboard: sail to the nearest coast the soldiers can take and land there.
static func _invade(c: Campaign, fl: Dictionary, needed_edge: float, events: Array[Dictionary]) -> void:
	var f: int = fl["faction"]
	var t := _landing_target(c, f, fl["zone"], AutoBattle.power(fl["cargo"]), c.fleet_strength(fl), needed_edge)
	var best := t.x
	var best_zone := t.y
	if best < 0:
		# nothing to take: bring the soldiers home if an own coast is in reach
		for q in c.map.sea_coasts[fl["zone"]]:
			if c.is_friendly(f, q):
				c.disembark(fl["id"], q)
				return
		return
	if best_zone != fl["zone"]:
		var r := c.order_fleet(fl["id"], c.find_fleet_path(f, fl["zone"], best_zone))
		if not (r.get("battle", {}) as Dictionary).is_empty():
			events.append(r["battle"])
		fl = c.fleet_by_id(r.get("fleet", -1))
		if fl.is_empty() or fl["zone"] != best_zone:
			return
	if not c.can_disembark(fl, best):
		return
	var land := c.disembark(fl["id"], best)
	if land.get("type", "") != "landing":
		return
	if c.involves_player(best):
		c.queue_defense(land["army"], best)   # the player decides how to meet the landing
	else:
		var res := c.attack(land["army"], best)
		if not res.is_empty():
			events.append(res)


## The nearest coast soldiers worth `power` can take, sailing from `zone` past no stronger enemy fleet:
## Vector2i(province, zone off its coast), or (-1, -1).
static func _landing_target(c: Campaign, f: int, zone: int, power: float, fleet_power: float, needed_edge: float) -> Vector2i:
	var dist := _sea_dist(c, f, zone)
	var best := Vector2i(-1, -1)
	var best_key := INF
	for z: int in dist:
		var enemy_fleet := 0.0
		for e in c.hostile_fleets(f, z):
			enemy_fleet += c.fleet_strength(e)
		if enemy_fleet * needed_edge > fleet_power:
			continue
		for q in c.map.sea_coasts[z]:
			if c.owner[q] == f or not c.can_attack(f, q):
				continue
			var theirs := AutoBattle.power(c.defenders(q, f), c.owner[q] >= 0) * (1.0 + c.defense_bonus(q))
			if power < theirs * needed_edge:
				continue
			var key := float(dist[z]) * 1000.0 + theirs * 0.01 - (5.0 if c.owner[q] >= 0 else 0.0) + q * 0.0001
			if key < best_key:
				best_key = key
				best = Vector2i(q, z)
	return best


## An empty fleet attacks a weaker enemy fleet within reach this turn.
static func _hunt(c: Campaign, fl: Dictionary, needed_edge: float, events: Array[Dictionary]) -> void:
	var f: int = fl["faction"]
	var mine := c.fleet_strength(fl)
	var best := -1
	var best_d := 1 << 20
	var reach := c.fleet_reachable(fl)
	for z: int in reach:
		var theirs := 0.0
		for e in c.hostile_fleets(f, z):
			theirs += c.fleet_strength(e)
		if theirs <= 0.0 or theirs * needed_edge > mine:
			continue
		if int(reach[z]) < best_d or (int(reach[z]) == best_d and z < best):
			best_d = reach[z]
			best = z
	if best < 0:
		return
	var r := c.order_fleet(fl["id"], c.find_fleet_path(f, fl["zone"], best))
	if not (r.get("battle", {}) as Dictionary).is_empty():
		events.append(r["battle"])


# ------------------------------------------------------------------ roads, watchtowers, caravans, spies

static func _gold(c: Campaign, f: int) -> float:
	return float(c.factions[f]["res"]["gold"])


static func _stage4(c: Campaign, f: int, events: Array[Dictionary]) -> void:
	var owned: Array[int] = []
	for p in c.map.province_count:
		if c.owner[p] == f:
			owned.append(p)
	var capital := int(c.factions[f]["capital"])
	# roads: from the capital outwards, one a turn
	if c.research.unlocked(f, "roads") and _gold(c, f) > 200.0 and c.rng.randf() < 0.5:
		for p in owned:
			if c.roads[p] == 0 and (p == capital or Array(c.map.neighbors[p]).any(func(q: int) -> bool: return c.roads[q] != 0 and c.owner[q] == f)):
				if c.can_afford(f, c.road_cost(f)):
					c.build_road(f, p)
				break
	# watchtowers on the border
	if c.research.unlocked(f, "watchtowers") and _gold(c, f) > 150.0 and c.rng.randf() < 0.3:
		for p in owned:
			if Array(c.map.neighbors[p]).any(func(q: int) -> bool: return c.owner[q] != f) and c.build_options(p).has("watchtower") \
					and c.can_afford(f, c.building_cost(f, "watchtower", p)):
				c.build(f, p, "watchtower")
				break
	# caravans from every market
	if c.caravans.unlocked(f):
		for p in owned:
			if not c.caravans.can_send(f, p) or _gold(c, f) < 120.0:
				continue
			var best := -1
			var best_v := 0.0
			for q in c.caravans.targets(f, p):
				var v := c.caravans.value(f, p, q)
				if v > best_v:
					best_v = v
					best = q
			if best >= 0:
				c.caravans.open(f, p, best)
	_spies(c, f, capital, events)


static func _spies(c: Campaign, f: int, capital: int, events: Array[Dictionary]) -> void:
	if not c.spies.unlocked(f):
		return
	var enemies := {}
	for g in c.factions.size():
		if g != f and c.factions[g]["alive"] and c.diplomacy.at_war(f, g):
			enemies[g] = true
	if enemies.is_empty():
		return
	var want := 2 if _gold(c, f) > 500.0 else 1
	if c.spies.of_faction(f).size() < want and _gold(c, f) > 250.0 and c.can_afford(f, c.spies.cost(f)):
		c.spies.recruit(f, capital)
	# distance of every province to the nearest enemy province
	var dist := {}
	var queue: Array[int] = []
	for p in c.map.province_count:
		if enemies.has(c.owner[p]):
			dist[p] = 0
			queue.append(p)
	var head := 0
	while head < queue.size():
		var u: int = queue[head]
		head += 1
		for v in c.map.neighbors[u]:
			if not dist.has(v):
				dist[v] = int(dist[u]) + 1
				queue.append(v)
	for s in c.spies.of_faction(f):
		var acts := c.spies.actions(s)
		if not acts.is_empty() and enemies.has(c.owner[int(s["province"])]):
			var g := c.owner[int(s["province"])]
			var act := "steal_science"
			if float(c.factions[g]["res"]["gold"]) > 150.0:
				act = "steal_gold"
			elif acts.has("sabotage"):
				act = "sabotage"
			var r := c.spies.act(int(s["id"]), act)
			if not r.is_empty() and g == 0:
				events.append(r)
			continue
		if int(s["rest"]) > 0 or int(s["mp"]) <= 0:
			continue
		var best := -1
		var best_score := 1 << 30
		var reach := c.spies.reachable(s)
		for q: int in reach:
			var score := int(dist.get(q, 99)) * 10 + (5 if int(reach[q]) >= int(s["mp"]) and int(dist.get(q, 99)) == 0 else 0)
			if score < best_score:
				best_score = score
				best = q
		if best >= 0 and int(dist.get(best, 99)) < int(dist.get(int(s["province"]), 99)):
			c.spies.move(int(s["id"]), best)
			var moved := c.spies.by_id(int(s["id"]))
			var acts2 := c.spies.actions(moved)
			if not acts2.is_empty() and enemies.has(c.owner[best]):
				var r2 := c.spies.act(int(s["id"]), "steal_gold" if float(c.factions[c.owner[best]]["res"]["gold"]) > 150.0 \
						else ("sabotage" if acts2.has("sabotage") else "steal_science"))
				if not r2.is_empty() and c.owner[best] == 0:
					events.append(r2)
