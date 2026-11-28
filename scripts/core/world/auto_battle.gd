class_name AutoBattle
extends RefCounted
## Instant battle result for the campaign (Lanchester's square law on army power).
## Watching a battle uses BattleSim; this is for the AI and quick resolution.


static func power(units: Dictionary) -> float:
	var p := 0.0
	for k: String in units:
		p += float(units[k]) * GameData.unit_power(k)
	return p


static func count(units: Dictionary) -> int:
	var n := 0
	for k: String in units:
		n += int(units[k])
	return n


## Returns {attacker_won, attacker_left, defender_left}. The loser is routed: an attacker keeps 10 % (retreat),
## a defender nothing. `defense` is a bonus for the defender (walls: 0.3 = +30 %).
static func resolve(attacker: Dictionary, defender: Dictionary, defense: float, rng: RandomNumberGenerator) -> Dictionary:
	var pa := power(attacker) * rng.randf_range(0.85, 1.15)
	var pd := power(defender) * (1.0 + defense) * rng.randf_range(0.85, 1.15)
	if count(defender) == 0:
		return {"attacker_won": true, "attacker_left": attacker.duplicate(), "defender_left": {}}
	if count(attacker) == 0:
		return {"attacker_won": false, "attacker_left": {}, "defender_left": defender.duplicate()}
	var won := pa >= pd
	var strong := pa if won else pd
	var weak := pd if won else pa
	var left := sqrt(maxf(1.0 - (weak / strong) * (weak / strong), 0.0))
	left = maxf(left, 0.08)
	var winner_left := _scale(attacker if won else defender, left)
	var fallen := count(attacker) + count(defender) - count(winner_left) - (0 if won else count(_scale(attacker, 0.1)))
	_raise_dead(winner_left, fallen)
	if won:
		return {"attacker_won": true, "attacker_left": winner_left, "defender_left": {}}
	return {"attacker_won": false, "attacker_left": _scale(attacker, 0.1), "defender_left": winner_left}


## Necromancers among the winners raise some of the fallen (as in a watched battle): each up to 3,
## at most a quarter of the dead.
static func _raise_dead(units: Dictionary, fallen: int) -> void:
	for k: String in units.keys():
		var raise := String(GameData.unit(k).get("raise", ""))
		if raise == "":
			continue
		var n := mini(int(units[k]) * 3, fallen / 4)
		if n > 0:
			units[raise] = int(units.get(raise, 0)) + n
			fallen -= n


static func _scale(units: Dictionary, f: float) -> Dictionary:
	var out := {}
	for k: String in units:
		var n := int(round(float(units[k]) * f))
		if n > 0:
			out[k] = n
	return out
