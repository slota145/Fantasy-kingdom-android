class_name CampaignAI
extends RefCounted
## A simple opponent: builds, upgrades, recruits, expands into neutral land and attacks weaker neighbours.
## config.ai_aggression (0 peaceful … 2 aggressive) sets how readily it attacks other factions;
## config.difficulty scales its income (Campaign.income) and how much stronger it wants to be to attack.

const BUILD_PREFERENCE := {"plains": "farm", "forest": "sawmill", "hills": "quarry", "mountains": "quarry",
		"desert": "market", "swamp": "farm", "snow": "mage_tower"}


static func play(c: Campaign, f: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	_economy(c, f)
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
				if c.involves_player(target):
					c.queue_defense(army["id"], target)   # the player decides how to defend
				else:
					c.attack(army["id"], target)
				break
			var next := _step_to_frontier(c, army)
			if next < 0 or not c.can_move(army, next):
				break
			c.move_army(army["id"], next)
			army = c.army_of(f, next)
	return events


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
	# recruit while rich: the best unit it can raise and afford, sometimes a cheaper one for numbers
	var tries := 0
	while tries < 4 and inc["food"] > 2.0 and float(c.factions[f]["res"]["gold"]) > 220.0:
		tries += 1
		var done := false
		for p in [capital] + owned:
			var options: Array[String] = []
			for kind in c.roster(f):
				if c.can_recruit(p, kind) and c.can_afford(f, c.recruit_cost(kind, Campaign.RECRUIT_BATCH)):
					options.append(kind)
			if options.is_empty():
				continue
			var kind: String = options[options.size() - 1] if c.rng.randf() < 0.6 else options[c.rng.randi() % options.size()]
			done = c.recruit(f, p, kind)
			break
		if not done:
			break
		inc = c.income(f)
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
	for p in options:
		var want: String = "farm" if inc["food"] < 3.0 else BUILD_PREFERENCE.get(c.map.terrain[p], "farm")
		if c.build_options(p).has(want) and c.build(f, p, want):
			break
		if not (c.buildings[p] as Array).has("barracks") and c.rng.randf() < 0.15 and c.build(f, p, "barracks"):
			break
		for extra in ["stables", "temple"]:   # unlock better units now and then
			if c.rng.randf() < 0.08 and c.build(f, p, extra):
				break
	if c.rng.randf() < 0.3:
		c.upgrade(f, capital)


static func _choose_target(c: Campaign, a: Dictionary, aggression: float, needed_edge: float) -> int:
	var f: int = a["faction"]
	var mine := AutoBattle.power(a["units"])
	var best := -1
	var best_score := 0.0
	for q in c.map.neighbors[a["province"]]:
		if c.is_friendly(f, q) or not c.can_move(a, q):
			continue
		var enemy := c.owner[q] != -1
		if enemy and c.rng.randf() > aggression:
			continue
		var theirs := AutoBattle.power(c.defenders(q, f)) * (1.0 + c.defense_bonus(q))
		if mine < theirs * needed_edge:
			continue
		var score := 1.0 / (1.0 + theirs) + (0.5 if enemy else 0.0) + c.level[q] * 0.1 + c.rng.randf() * 0.2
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
		if c.owner[p] != f and c.can_attack(f, p):
			var step := p
			while prev[step] != start:
				step = prev[step]
			return step if c.owner[step] == f else -1   # never walk into an unbeatable province
		if c.owner[p] != f and p != start:
			continue   # do not plan through other factions' land
		for q in c.map.neighbors[p]:
			if not prev.has(q):
				prev[q] = p
				queue.append(q)
	return -1
