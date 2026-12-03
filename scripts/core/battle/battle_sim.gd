class_name BattleSim
extends RefCounted
## Real-time mass battle as plain data (no nodes): units live in packed arrays, neighbours are found
## through a uniform grid rebuilt every tick, the step is fixed (TICK) and the result depends only on
## the seed and the casts, so the same code renders a battle, auto-resolves one and runs in tests.
##
## Hot loops read and write packed arrays through locals (faster than member access). In Godot 4.7 packed
## arrays are shared by reference (assignment and arguments do not copy), so a write through a local is a
## write to the member; the trailing `px = x` style assignments are harmless no-ops kept for clarity.

const TICK := 1.0 / 20.0
const CELL := 32.0
const RETARGET_EVERY := 8           # ticks between target searches of one unit (staggered by index)
const SEARCH_RINGS := 6             # how far (in cells) a unit looks for an enemy before marching blind
const FORMATION_GAP := 2.9         # squad formation spacing in unit radii (2.0 = shoulder to shoulder)
const MAX_PUSH_CHECKS := 10         # neighbours checked per unit for separation
const DEATH_FADE := 1.2             # seconds a dead unit stays visible

const NO_EXCLUDE := {}

const ORDER_ADVANCE := 0   # seek and fight the enemy
const ORDER_HOLD := 1      # stand at the home position; fight only what comes close
const ORDER_MOVE := 2      # march to the home position without stopping to fight, then hold there
const MOVE_ARRIVED := 24.0 # a marching unit this close to its post fights like a holding one
const HOLD_ENGAGE := 170.0 # a holding melee unit charges enemies this close
const BLOCK_SIDESTEP := 1.2  # seconds a unit waits behind a stationary ally before edging sideways

const STATE_MOVE := 0
const STATE_ATTACK := 1

# --- unit types (index = kind) ---
var kind_names: PackedStringArray = []
var k_hp: PackedFloat32Array = []
var k_dmg: PackedFloat32Array = []
var k_armor: PackedFloat32Array = []
var k_range: PackedFloat32Array = []
var k_radius: PackedFloat32Array = []
var k_speed: PackedFloat32Array = []
var k_cd: PackedFloat32Array = []
var k_proj: PackedByteArray = []
var k_proj_speed: PackedFloat32Array = []
var k_hit_time: PackedFloat32Array = []
var k_attack_len: PackedFloat32Array = []
var k_heal: PackedFloat32Array = []      # healers restore this much to an ally instead of attacking
var k_charge: PackedFloat32Array = []    # damage multiplier of the first blow after a run (1 = none)
var k_fly: PackedByteArray = []          # flyers ignore the ground (water, walls, forest, hills)...
var k_air: PackedByteArray = []          # ...and high flyers pass over ground units too (no pushing between the two);
                                         # low flyers ("low_flight", Stormwings infantry) still meet them and hold a line
var k_regen: PackedFloat32Array = []     # hp per second
var k_axe: PackedByteArray = []          # throws axes (for the impact effect)
var k_beam: PackedStringArray = []       # healers' beam colour: light / nature
var k_structure: PackedByteArray = []    # a building (the gate): never moves or fights, not counted as a soldier
var k_raise: PackedInt32Array = []       # necromancers: the kind they raise from fresh corpses (-1 = none)
var k_raise_name: PackedStringArray = []
var k_splash: PackedFloat32Array = []    # missiles that burst: damage every enemy within this radius...
var k_splash_dmg: PackedFloat32Array = []  # ...this share of the hit (default 0.4)
var k_heads: PackedByteArray = []          # many-headed (Tidefolk hydra): one blow bites this many enemies in reach
var k_regen_forest: PackedFloat32Array = []  # extra hp per second while standing in a forest (dryads, ents)
var k_poison: PackedFloat32Array = []       # its hits poison: hp per second (armour does not help)...
var k_poison_time: PackedFloat32Array = []  # ...for this many seconds
var k_fire: PackedByteArray = []            # that damage over time is fire ("burn"), not poison (orange, not green)
var k_charm_time: PackedFloat32Array = []   # succubi: an enemy within range fights for us this long...
var k_charm_max_hp: PackedFloat32Array = [] # ...if its kind has at most this much health (no charming giants)
var k_shield: PackedFloat32Array = []       # runesmiths: extra armour for allies around the target...
var k_shield_time: PackedFloat32Array = []  # ...for this long...
var k_shield_radius: PackedFloat32Array = [] # ...within this radius
var k_smoke: PackedByteArray = []           # black powder: a puff of smoke at the muzzle
var k_prism: PackedByteArray = []           # its beam splits onto this many enemies (Prismborn prismatic; 1 = no split)
var k_chain: PackedByteArray = []           # its blow is a lightning bolt that jumps on (Stormwings, perk storm_chain)
var k_gust: PackedFloat32Array = []         # wind shamans: each spell blows enemies within this radius away...
var k_gust_push: PackedFloat32Array = []    # ...this far...
var k_gust_stun: PackedFloat32Array = []    # ...and knocks them off balance this long
var k_perk: PackedByteArray = []            # the battle perk of the kind's race (PERK_*; data/perks.json)
var sheets: Array[BattleSheet] = []

# --- units ---
var count: int = 0
var px: PackedFloat32Array = []
var py: PackedFloat32Array = []
var prev_x: PackedFloat32Array = []
var prev_y: PackedFloat32Array = []
var hp: PackedFloat32Array = []
var max_hp: PackedFloat32Array = []       # full health of each unit (kind × team multiplier × perks)
var poison_t: PackedFloat32Array = []     # seconds of poison left
var poison_dps: PackedFloat32Array = []
var on_fire: PackedByteArray = []         # the damage over time is fire (for the look)
var charm_t: PackedFloat32Array = []      # seconds a charmed unit still fights for the other side
var shield_t: PackedFloat32Array = []     # seconds of runic shield left...
var shield_armor: PackedFloat32Array = [] # ...and how much armour it adds
# spell effects on a unit (BattleSpells): seconds left (_t) and the change (_v)
var spd_t: PackedFloat32Array = []        # speed (haste +, slow −)
var spd_v: PackedFloat32Array = []
var dmg_t: PackedFloat32Array = []        # damage dealt (share)
var dmg_v: PackedFloat32Array = []
var arm_t: PackedFloat32Array = []        # armour
var arm_v: PackedFloat32Array = []
var msl_t: PackedFloat32Array = []        # damage taken from missiles (share)
var msl_v: PackedFloat32Array = []
var stun_t: PackedFloat32Array = []       # cannot move or fight (fear, earthquake)
var root_t: PackedFloat32Array = []       # cannot move (roots)
var life_t: PackedFloat32Array = []       # a summoned unit vanishes when this runs out (0 = for good)
var brand: PackedByteArray = []           # branded: bursts into flames when it falls...
var brand_team: PackedByteArray = []      # ...hurting the enemies of this team
var k_machine: PackedByteArray = []       # a war machine (the engineer perk)
var k_siege: PackedFloat32Array = []      # damage multiplier against structures (1 = none; siege machines > 1)
var k_wall: PackedByteArray = []          # a wall section: not in the grid, only siege units go for it
var orig_team: PackedByteArray = []       # its own side (survivors are counted by it)
var orig_squad: PackedInt32Array = []
var cooldown: PackedFloat32Array = []
var anim_t: PackedFloat32Array = []
var death_t: PackedFloat32Array = []
var flash_t: PackedFloat32Array = []
var team: PackedByteArray = []
var kind: PackedByteArray = []
var alive: PackedByteArray = []
var state: PackedByteArray = []
var hit_done: PackedByteArray = []
var facing_left: PackedByteArray = []
var moving: PackedByteArray = []
var target: PackedInt32Array = []
var run_t: PackedFloat32Array = []       # seconds of uninterrupted movement (charge)
var squad: PackedInt32Array = []         # squad id per unit (-1: none)
var home_x: PackedFloat32Array = []      # where a holding unit stands
var home_y: PackedFloat32Array = []
var off_x: PackedFloat32Array = []       # its place in the squad's formation (from the squad centre)
var off_y: PackedFloat32Array = []
var blocked_t: PackedFloat32Array = []   # seconds spent waiting behind an ally

# --- squads (formed before the battle; the player gives them orders) ---
var squad_count: int = 0
var sq_team: PackedByteArray = []
var sq_kind: PackedByteArray = []
var sq_order: PackedByteArray = []
var charged: PackedByteArray = []        # this attack started from a run

# --- projectiles (arrows): straight line from start to end over `dur`, drawn with an arc ---
var proj_count: int = 0
# sound: blows, arrows and war-machine shots since the view last read them (Sound / AudioMix.battle_cues)
var snd_melee: int = 0
var snd_shots: int = 0
var snd_machines: int = 0
var pr_sx: PackedFloat32Array = []
var pr_sy: PackedFloat32Array = []
var pr_ex: PackedFloat32Array = []
var pr_ey: PackedFloat32Array = []
var pr_t: PackedFloat32Array = []
var pr_dur: PackedFloat32Array = []
var pr_dmg: PackedFloat32Array = []
var pr_target: PackedInt32Array = []
var pr_kind: PackedByteArray = []        # unit kind that threw it (arrow, axe...)

# --- world ---
var width: float = 2400.0
var height: float = 1300.0
var grid_w: int = 1
var grid_h: int = 1
var cell_head: PackedInt32Array = []
var cell_next: PackedInt32Array = []
# the same grid split by team (team_head[t * cells + c], team_next shared): enemy searches walk only enemies
var team_head: PackedInt32Array = []
var team_next: PackedInt32Array = []
# each team's bounding box in grid cells (x0, y0, x1, y1 per team; x0 > x1 = nobody): searches far from it stop at once
var team_box: PackedInt32Array = [1, 1, 0, 0, 1, 1, 0, 0]
var rng := RandomNumberGenerator.new()
var time: float = 0.0
var ticks: int = 0
var alive_count: PackedInt32Array = [0, 0]
var mana: PackedFloat32Array = [60.0, 60.0]
var winner: int = -1
var mana_cap: PackedFloat32Array = [MANA_MAX, MANA_MAX]   # each hero's mana pool (campaign: no regeneration)
var mana_regen: float = MANA_REGEN
var spells: BattleSpells                # the heroes' spells and battle perks (a team without a hero casts nothing)
var hero_armor: PackedFloat32Array = [0.0, 0.0]      # per team, from its hero's perks (cached by BattleSpells)
var hero_range: PackedFloat32Array = [0.0, 0.0]
var hero_frenzy: PackedFloat32Array = [0.0, 0.0]
var hero_death_mana: PackedFloat32Array = [0.0, 0.0]
var hp_mult: PackedFloat32Array = [1.0, 1.0]   # per team (walls: defenders +30 %)
var tech: Array[Dictionary] = [{}, {}]          # per team: its kingdom's technologies (Research.battle_values)
var tech_dmg: PackedFloat32Array = [0, 0, 0, 0, 0, 0, 0, 0]   # team * 4 + Research class: extra damage share
var tech_armor: PackedFloat32Array = [0.0, 0.0]
var tech_evil: PackedFloat32Array = [0.0, 0.0]  # extra damage share against the undead and demons (crusade)
var k_class: PackedByteArray = []               # Research.CLASS_* of each kind
var k_evil: PackedByteArray = []                # 1 = an undead or demon kind
var fx_events: Array[Dictionary] = []   # spells cast this tick, for the view (cleared by the view)
var terrain: BattleTerrain               # null = an open field
var gate: int = -1                       # the castle gate (a structure unit) in a siege, -1 = none
var walls: PackedInt32Array = []         # the gate and the wall sections (what siege units shoot at)
var breaches: int = 0                    # wall sections fallen this battle
var corpses: PackedInt32Array = []       # units fallen in the last CORPSE_TIME seconds, not raised yet
var raised: int = 0                      # how many dead were raised this battle
const CORPSE_TIME := 12.0
var pr_team: PackedByteArray = []        # the thrower's team (bursting missiles)
var pr_src: PackedInt32Array = []        # the thrower (Prismborn reflect a share back at it)

# race perks in battle (docs/game-design.md; numbers in data/perks.json)
const PERK_NONE := 0
const PERK_HOLY_GROUND := 1   # Light: +armour defending its own province
const PERK_FRENZY := 2        # Orcs: wounded units hit harder
const PERK_UNFEELING := 3     # Undead: no poison, no charm
const PERK_KEEN_EYE := 4      # Wood elves: archers shoot further and harder
const PERK_HELLFIRE := 5      # Demons: fire-proof, burst into flames when they fall
const PERK_STUBBORN := 6      # Dwarves: never pushed back, more health defending its own province
const PERK_STORM_CHAIN := 7   # Stormwings: lightning blows jump to more enemies
const PERK_TIDE := 8          # Tidefolk: swim across rivers and ponds anywhere; stronger in and near the water
const PERK_PRISM := 9         # Prismborn: reflect a share of missiles and spells back (and take that much less)
const MAGIC_REACH := 40.0   # a non-missile blow from further than this is a magic bolt / beam
const PERK_CODES := {"holy_ground": PERK_HOLY_GROUND, "frenzy": PERK_FRENZY, "unfeeling": PERK_UNFEELING,
		"keen_eye": PERK_KEEN_EYE, "hellfire": PERK_HELLFIRE, "stubborn": PERK_STUBBORN,
		"storm_chain": PERK_STORM_CHAIN, "tide_strength": PERK_TIDE, "prism_reflect": PERK_PRISM}
## Off: race perks do nothing (AI duels measuring a perk's worth). Set before load_unit_types.
static var perks_off: bool = false
## Not empty: only this battle perk works (measuring one perk at a time).
static var perks_only: String = ""
## The team defending its own province (holy ground, stubborn); -1 = none (an open field, a neutral province).
var home_team: int = -1
var _p_holy_armor := 0.0
var _p_frenzy_below := 0.0
var _p_frenzy_mult := 1.0
var _p_fire_taken := 1.0
var _p_blast_radius := 0.0
var _p_blast_burn := 0.0
var _p_blast_time := 0.0
var _p_stubborn_hp := 1.0
var _p_chain_jumps := 0
var _p_chain_falloff := 0.6
var _p_chain_range := 70.0
var _p_tide_damage := 1.0
var _p_tide_regen := 0.0
var _p_tide_swim := 1.0
var _p_reflect := 0.0
var _p_beam_falloff := 0.6
## Who deals the damage being dealt now, for the Prismborn reflection: a unit (missile / magic beam), -1 = a spell
## (no one to strike back at), -2 = a plain blow (no reflection).
var _ranged_src := -2

const MANA_MAX := 100.0
const MANA_REGEN := 4.0


func _init(seed_value: int = 1, field_w: float = 2400.0, field_h: float = 1300.0) -> void:
	rng.seed = seed_value
	spells = BattleSpells.new(self)
	width = field_w
	height = field_h
	grid_w = int(ceil(width / CELL))
	grid_h = int(ceil(height / CELL))
	cell_head.resize(grid_w * grid_h)
	team_head.resize(grid_w * grid_h * 2)
	_p_holy_armor = float(GameData.perk("holy_ground").get("armor", 0))
	_p_frenzy_below = float(GameData.perk("frenzy").get("below", 0))
	_p_frenzy_mult = float(GameData.perk("frenzy").get("damage", 1))
	_p_fire_taken = float(GameData.perk("hellfire").get("fire_taken", 1))
	_p_blast_radius = float(GameData.perk("hellfire").get("blast_radius", 0))
	_p_blast_burn = float(GameData.perk("hellfire").get("burn", 0))
	_p_blast_time = float(GameData.perk("hellfire").get("burn_time", 0))
	_p_stubborn_hp = float(GameData.perk("stubborn").get("hp_home", 1))
	_p_chain_jumps = int(GameData.perk("storm_chain").get("jumps", 0))
	_p_chain_falloff = float(GameData.perk("storm_chain").get("falloff", 0.6))
	_p_chain_range = float(GameData.perk("storm_chain").get("range", 70))
	var tide := GameData.perk("tide_strength")
	_p_tide_damage = float(tide.get("damage", 1.0))
	_p_tide_regen = float(tide.get("regen", 0.0))
	_p_tide_swim = float(tide.get("swim_speed", 1.0))
	_p_reflect = float(GameData.perk("prism_reflect").get("reflect", 0.0))
	_p_beam_falloff = float(GameData.perk("prism_reflect").get("beam_falloff", 0.6))


## Registers unit types from a JSON file like data/units.json. Sheets give the attack timings.
## Ships ("naval") are left out: they fight in naval battles only.
func load_unit_types(path: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for key: String in data:
		if key.begins_with("_"):
			continue
		var d: Dictionary = data[key]
		if d.get("naval", false):
			continue
		var sheet := BattleSheet.load_from(d["sheet"])
		add_unit_type(key, d, sheet)


func add_unit_type(type_name: String, d: Dictionary, sheet: BattleSheet) -> int:
	kind_names.append(type_name)
	k_hp.append(float(d["hp"]))
	k_dmg.append(float(d["damage"]))
	k_armor.append(float(d.get("armor", 0)))
	k_range.append(float(d["range"]))
	k_radius.append(float(d["radius"]))
	k_speed.append(float(d["speed"]))
	k_cd.append(float(d["cooldown"]))
	k_proj.append(1 if d.get("projectile", false) else 0)
	k_proj_speed.append(float(d.get("projectile_speed", 300)))
	k_hit_time.append(float(sheet.event_time.get(d.get("hit_event", "hit"), sheet.attack_length * 0.5)))
	k_attack_len.append(sheet.attack_length)
	k_heal.append(float(d.get("heal", 0)))
	k_charge.append(float(d.get("charge", 1.0)))
	k_fly.append(1 if d.get("fly", false) else 0)
	k_air.append(1 if d.get("fly", false) and not d.get("low_flight", false) else 0)
	k_regen.append(float(d.get("regen", 0)))
	k_axe.append(1 if d.get("missile", "arrow") == "axe" else 0)
	k_beam.append(String(d.get("beam", "light")))
	k_structure.append(1 if d.get("structure", false) else 0)
	k_raise_name.append(String(d.get("raise", "")))
	k_raise.append(-1)
	k_splash.append(float(d.get("splash", 0)))
	k_splash_dmg.append(float(d.get("splash_damage", 0.4)))
	k_heads.append(clampi(int(d.get("heads", 1)), 1, 9))
	k_regen_forest.append(float(d.get("regen_forest", 0)))
	k_poison.append(float(d.get("poison", d.get("burn", 0))))
	k_poison_time.append(float(d.get("poison_time", d.get("burn_time", 0))))
	k_fire.append(1 if d.has("burn") else 0)
	k_charm_time.append(float(d.get("charm_time", 0)))
	k_charm_max_hp.append(float(d.get("charm_max_hp", 200)))
	k_shield.append(float(d.get("shield", 0)))
	k_shield_time.append(float(d.get("shield_time", 0)))
	k_shield_radius.append(float(d.get("shield_radius", 60)))
	k_smoke.append(1 if d.get("smoke", false) else 0)
	k_chain.append(1 if d.get("chain", false) else 0)
	k_prism.append(clampi(int(d.get("prism_beams", 1)), 1, 9))
	k_gust.append(float(d.get("gust", 0)))
	k_gust_push.append(float(d.get("gust_push", 0)))
	k_gust_stun.append(float(d.get("gust_stun", 0)))
	k_machine.append(1 if d.get("machine", false) else 0)
	k_siege.append(float(d.get("siege", 1.0)))
	k_wall.append(1 if d.get("wall_section", false) else 0)
	k_class.append(Research.unit_class(type_name))
	k_evil.append(1 if ["undead", "demons"].has(String(d.get("race", ""))) else 0)
	var perk_key := GameData.race_perk(String(d.get("race", "")), "battle")
	var perk: int = 0 if perks_off or (perks_only != "" and perks_only != perk_key) else int(PERK_CODES.get(perk_key, PERK_NONE))
	k_perk.append(perk)
	if perk == PERK_KEEN_EYE and d.get("projectile", false):   # elven archers: further and harder
		k_range[k_range.size() - 1] *= float(GameData.perk("keen_eye").get("range", 1))
		k_dmg[k_dmg.size() - 1] *= float(GameData.perk("keen_eye").get("damage", 1))
	for n in kind_names.size():   # raise targets may be registered after the raiser
		if k_raise_name[n] != "":
			k_raise[n] = kind_names.find(k_raise_name[n])
	sheets.append(sheet)
	return kind_names.size() - 1


## A team's technologies ({field: value}, Research.battle_values); set before its units are added.
func set_tech(t: int, values: Dictionary) -> void:
	tech[t] = values.duplicate()
	var all := float(values.get("dmg_all", 0.0))
	tech_dmg[t * 4 + Research.CLASS_INFANTRY] = all + float(values.get("dmg_infantry", 0.0))
	tech_dmg[t * 4 + Research.CLASS_RANGED] = all + float(values.get("dmg_ranged", 0.0))
	tech_dmg[t * 4 + Research.CLASS_CAVALRY] = all + float(values.get("dmg_cavalry", 0.0))
	tech_dmg[t * 4 + Research.CLASS_OTHER] = all
	tech_armor[t] = float(values.get("armor", 0.0))
	tech_evil[t] = float(values.get("dmg_vs_evil", 0.0))


func tech_v(t: int, field: String) -> float:
	return float(tech[t].get(field, 0.0))


func kind_index(type_name: String) -> int:
	return kind_names.find(type_name)


func add_unit(unit_kind: int, unit_team: int, x: float, y: float) -> int:
	var i := count
	count += 1
	px.append(x)
	py.append(y)
	prev_x.append(x)
	prev_y.append(y)
	var full := k_hp[unit_kind] * hp_mult[unit_team]
	if k_perk[unit_kind] == PERK_STUBBORN and unit_team == home_team:
		full *= _p_stubborn_hp
	if k_machine[unit_kind] == 1:
		full *= 1.0 + spells.value(unit_team, "machines")   # an engineer hero
	if k_class[unit_kind] == Research.CLASS_CAVALRY:
		full *= 1.0 + tech_v(unit_team, "hp_cavalry")   # heavy cavalry
	hp.append(full)
	max_hp.append(full)
	cooldown.append(rng.randf() * k_cd[unit_kind])
	anim_t.append(0.0)
	death_t.append(0.0)
	flash_t.append(0.0)
	team.append(unit_team)
	kind.append(unit_kind)
	alive.append(1)
	state.append(STATE_MOVE)
	hit_done.append(0)
	facing_left.append(1 if unit_team == 1 else 0)
	moving.append(0)
	target.append(-1)
	run_t.append(0.0)
	charged.append(0)
	squad.append(-1)
	home_x.append(x)
	home_y.append(y)
	off_x.append(0.0)
	off_y.append(0.0)
	blocked_t.append(0.0)
	poison_t.append(0.0)
	poison_dps.append(0.0)
	on_fire.append(0)
	charm_t.append(0.0)
	shield_t.append(0.0)
	shield_armor.append(0.0)
	spd_t.append(0.0)
	spd_v.append(0.0)
	dmg_t.append(0.0)
	dmg_v.append(0.0)
	arm_t.append(0.0)
	arm_v.append(0.0)
	msl_t.append(0.0)
	msl_v.append(0.0)
	stun_t.append(0.0)
	root_t.append(0.0)
	life_t.append(0.0)
	brand.append(0)
	brand_team.append(0)
	orig_team.append(unit_team)
	orig_squad.append(-1)
	cell_next.append(-1)
	team_next.append(-1)
	if k_structure[unit_kind] == 0:
		alive_count[unit_team] += 1
	return i


## A siege: the castle gate of `of_team` at `at` (a structure; walls are terrain). Returns its index.
func add_gate(gate_kind: int, of_team: int, at: Vector2, gate_hp: float) -> int:
	gate = add_unit(gate_kind, of_team, at.x, at.y)
	hp[gate] = gate_hp
	max_hp[gate] = gate_hp
	facing_left[gate] = 0
	walls.append(gate)
	return gate


## A siege's whole castle front: the gate in the middle of the wall at `wall_x` and wall sections (structures only
## siege machines can break) on the terrain's chosen segments. Needs the terrain's wall (BattleTerrain._wall).
func add_walls(of_team: int, wall_x: float, gate_hp: float) -> void:
	add_gate(kind_index("gate"), of_team, Vector2(wall_x, terrain.gate_y if terrain != null else height * 0.5), gate_hp)
	var wk := kind_index("wall_section")
	if wk < 0 or terrain == null:
		return
	for y in terrain.section_ys:
		var i := add_unit(wk, of_team, wall_x, y)
		hp[i] = gate_hp * 1.5
		max_hp[i] = hp[i]
		facing_left[i] = 0
		walls.append(i)


## Can ground troops get past the wall: the gate is down or a section is breached (or there is no wall).
func wall_open() -> bool:
	return not gate_standing() or breaches > 0


## The nearest standing enemy structure (gate or wall section) of a siege unit of `of_team`, or -1.
## `sections_first`: catapults make breaches — the gate only once every section is down.
func _nearest_wall(of_team: int, from: Vector2, sections_first: bool) -> int:
	var best := -1
	var best_d := INF
	for w in walls:
		if alive[w] == 1 and team[w] != of_team:
			var d := Vector2(px[w] - from.x, py[w] - from.y).length_squared()
			if sections_first and w == gate:
				d += 1e12
			if d < best_d:
				best_d = d
				best = w
	return best


func gate_standing() -> bool:
	return gate >= 0 and alive[gate] == 1


## Places an army as one squad per unit type in a default layout inside `zone` (melee in front, ranged
## behind, fast riders and flyers on the wings). composition = {kind_index: count}. Returns the squad ids.
func spawn_army(unit_team: int, composition: Dictionary, center: Vector2, spacing: float = 26.0) -> PackedInt32Array:
	var zone := Rect2(center - Vector2(width * 0.14, height * 0.42), Vector2(width * 0.28, height * 0.84))
	return spawn_layout(unit_team, composition, zone)


func spawn_layout(unit_team: int, composition: Dictionary, zone: Rect2) -> PackedInt32Array:
	var front := 1.0 if unit_team == 0 else -1.0   # team 0 faces right
	var front_x := zone.end.x - 70.0 if unit_team == 0 else zone.position.x + 70.0
	var lines := {"front": [], "back": [], "wing": []}
	for k: int in composition:
		if int(composition[k]) <= 0:
			continue
		var line := "back" if k_proj[k] == 1 or k_range[k] >= 100.0 or k_heal[k] > 0.0 or k_raise[k] >= 0 or k_charm_time[k] > 0.0 or k_shield[k] > 0.0 else ("wing" if k_speed[k] >= 70.0 else "front")
		lines[line].append(k)
	var ids: PackedInt32Array = []
	var cy := zone.get_center().y
	var front_half := 0.0
	# the front line: one column of squads in the middle; the back line: the same, further behind
	for line: String in ["front", "back"]:
		var kinds: Array = lines[line]
		var heights: Array[float] = []
		var total := 0.0
		for k: int in kinds:
			heights.append(_formation_height(k, int(composition[k])))
			total += heights[heights.size() - 1] + 30.0
		var y := cy - total * 0.5
		var x := front_x - front * (0.0 if line == "front" else 190.0)
		for i in kinds.size():
			var k: int = kinds[i]
			ids.append(add_squad(unit_team, k, int(composition[k]), Vector2(x, y + heights[i] * 0.5)))
			y += heights[i] + 30.0
		if line == "front":
			front_half = total * 0.5
	# wings: fast riders and flyers above and below the front line
	var top := cy - front_half - 20.0
	var bottom := cy + front_half + 20.0
	for i in lines["wing"].size():
		var k: int = lines["wing"][i]
		var hgt := _formation_height(k, int(composition[k]))
		var y: float
		if i % 2 == 0:
			y = top - hgt * 0.5
			top -= hgt + 30.0
		else:
			y = bottom + hgt * 0.5
			bottom += hgt + 30.0
		y = clampf(y, zone.position.y + hgt * 0.5, zone.end.y - hgt * 0.5)
		ids.append(add_squad(unit_team, k, int(composition[k]), Vector2(front_x - front * 60.0, y)))
	return ids


func _formation_height(unit_kind: int, n: int) -> float:
	return maxi(1, int(ceil(sqrt(n * 2.5)))) * k_radius[unit_kind] * FORMATION_GAP


## A new squad of `n` units of one kind in formation around `center` (facing the enemy).
func add_squad(unit_team: int, unit_kind: int, n: int, center: Vector2) -> int:
	var id := squad_count
	squad_count += 1
	sq_team.append(unit_team)
	sq_kind.append(unit_kind)
	sq_order.append(ORDER_ADVANCE)
	for j in n:
		var u := add_unit(unit_kind, unit_team, center.x, center.y)
		squad[u] = id
	reform(id, center)
	return id


func squad_units(id: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for i in count:
		if squad[i] == id and alive[i] == 1:
			out.append(i)
	return out


## Lines the squad's units up in ranks around `center`: wide fronts, a few ranks deep.
func reform(id: int, center: Vector2) -> void:
	var units := squad_units(id)
	if units.is_empty():
		return
	var r := k_radius[sq_kind[id]]
	var spacing := r * FORMATION_GAP
	var rows := maxi(1, int(ceil(sqrt(units.size() * 2.5))))   # keep in step with _formation_height
	var cols := int(ceil(units.size() / float(rows)))
	var front := 1.0 if sq_team[id] == 0 else -1.0
	for n in units.size():
		var i := units[n]
		var c := n / rows
		var row := n % rows
		var ox := -front * (c - (cols - 1) * 0.5) * spacing
		var oy := (row - (rows - 1) * 0.5) * spacing
		off_x[i] = ox
		off_y[i] = oy
		var x := clampf(center.x + ox, 8.0, width - 8.0)
		var y := clampf(center.y + oy, 8.0, height - 8.0)
		px[i] = x
		py[i] = y
		prev_x[i] = x
		prev_y[i] = y
		home_x[i] = x
		home_y[i] = y


func squad_center(id: int) -> Vector2:
	var units := squad_units(id)
	var sum := Vector2.ZERO
	for i in units:
		sum += Vector2(px[i], py[i])
	return sum / maxi(units.size(), 1)


## Bounding box of a squad's living units (for picking and drawing).
func squad_rect(id: int) -> Rect2:
	var units := squad_units(id)
	if units.is_empty():
		return Rect2()
	var r := Rect2(Vector2(px[units[0]], py[units[0]]), Vector2.ZERO)
	for i in units:
		r = r.expand(Vector2(px[i], py[i]))
	return r.grow(k_radius[sq_kind[id]] + 4.0)


## Splits a squad in two (the second half forms a new squad just beside it). Returns the new id or -1.
func split_squad(id: int) -> int:
	var units := squad_units(id)
	if units.size() < 2:
		return -1
	var center := squad_center(id)
	var nid := squad_count
	squad_count += 1
	sq_team.append(sq_team[id])
	sq_kind.append(sq_kind[id])
	sq_order.append(sq_order[id])
	for n in range(units.size() / 2, units.size()):
		squad[units[n]] = nid
	var h := squad_rect(id).size.y * 0.5 + 16.0
	reform(id, center - Vector2(0, h * 0.5))
	reform(nid, center + Vector2(0, h * 0.5))
	return nid


## The team's deployment as data, to be remembered between battles: one entry per squad — its unit type
## (name), its share of that type's soldiers and its centre relative to the deployment zone (0..1).
func formation_of(of_team: int, zone: Rect2) -> Array:
	var per_kind := {}
	var squads: Array = []
	for id in squad_count:
		if sq_team[id] != of_team:
			continue
		var n := squad_units(id).size()
		if n == 0:
			continue
		var kname := kind_names[sq_kind[id]]
		per_kind[kname] = int(per_kind.get(kname, 0)) + n
		squads.append([id, kname, n])
	var out: Array = []
	for q: Array in squads:
		var c := (squad_center(q[0]) - zone.position) / zone.size
		out.append({"kind": q[1], "share": float(q[2]) / float(per_kind[q[1]]), "x": c.x, "y": c.y})
	return out


## Lays the team out as a remembered formation (formation_of): each unit type present in it is split into the
## same squads (by share) at the same places of `zone`; types it does not know keep their default place.
## Expects one squad per type (as spawn_layout makes them).
func apply_formation(of_team: int, formation: Array, zone: Rect2) -> void:
	var by_kind := {}
	for e in formation:
		if e is Dictionary and kind_names.has(String(e.get("kind", ""))):
			if not by_kind.has(e["kind"]):
				by_kind[e["kind"]] = []
			by_kind[e["kind"]].append(e)
	for id in squad_count:
		if sq_team[id] != of_team or not by_kind.has(kind_names[sq_kind[id]]):
			continue
		var units := squad_units(id)
		var entries: Array = by_kind[kind_names[sq_kind[id]]]
		var total := 0.0
		for e: Dictionary in entries:
			total += maxf(float(e.get("share", 0.0)), 0.0)
		var start := 0
		for n in entries.size():
			var e: Dictionary = entries[n]
			var take := units.size() - start if n == entries.size() - 1 \
					else int(round(units.size() * maxf(float(e.get("share", 0.0)), 0.0) / maxf(total, 0.0001)))
			take = clampi(take, 0, units.size() - start)
			if take == 0:
				continue
			var sid := id
			if start > 0:   # every further share: a new squad of the same type
				sid = squad_count
				squad_count += 1
				sq_team.append(of_team)
				sq_kind.append(sq_kind[id])
				sq_order.append(sq_order[id])
			for u in range(start, start + take):
				squad[units[u]] = sid
			start += take
			var c := zone.position + Vector2(clampf(float(e.get("x", 0.5)), 0.0, 1.0), clampf(float(e.get("y", 0.5)), 0.0, 1.0)) * zone.size
			reform(sid, c)
			# keep the whole squad inside the zone (a bigger army makes bigger blocks)
			var r := squad_rect(sid)
			var half := r.size * 0.5
			var cc := Vector2(clampf(c.x, zone.position.x + half.x, maxf(zone.end.x - half.x, zone.position.x + half.x)),
					clampf(c.y, zone.position.y + half.y, maxf(zone.end.y - half.y, zone.position.y + half.y)))
			if cc != c:
				reform(sid, cc)


## Joins squad b into squad a (same team and unit type).
func merge_squads(a: int, b: int) -> bool:
	if a == b or sq_team[a] != sq_team[b] or sq_kind[a] != sq_kind[b]:
		return false
	var center := (squad_center(a) + squad_center(b)) * 0.5
	for i in squad_units(b):
		squad[i] = a
	reform(a, center)
	return true


## Orders: ADVANCE, HOLD (stay where they stand), HOLD at `point` (walk there in formation, fighting what
## comes close), or MOVE to `point` (march there in formation without fighting, then hold).
func order_squad(id: int, order: int, point: Vector2 = Vector2.INF) -> void:
	sq_order[id] = order
	if order == ORDER_ADVANCE:
		return
	var units := squad_units(id)
	if point == Vector2.INF:
		for i in units:
			home_x[i] = px[i]
			home_y[i] = py[i]
	else:
		for i in units:
			home_x[i] = clampf(point.x + off_x[i], 8.0, width - 8.0)
			home_y[i] = clampf(point.y + off_y[i], 8.0, height - 8.0)


func is_over() -> bool:
	return winner != -1


## A hero's spell (data/spells.json, BattleSpells): resolves at once (deterministic as long as casts come
## between ticks). False if the team has no hero, does not know it or lacks the mana.
func cast(spell: StringName, at: Vector2, caster_team: int = 0) -> bool:
	_ranged_src = -1
	var ok := spells.cast(caster_team, spell, at)
	_ranged_src = -2
	return ok


func step() -> void:
	if is_over():
		return
	time += TICK
	ticks += 1
	for t in 2:
		if spells.has_hero[t] == 1:
			mana[t] = minf(mana[t] + mana_regen * TICK, maxf(mana_cap[t], mana[t]))
	_ranged_src = -1
	spells.tick(TICK)
	_ranged_src = -2
	prev_x = px.duplicate()
	prev_y = py.duplicate()
	_rebuild_grid()
	_update_units()
	_separate()
	_update_projectiles()
	_update_winner()


# ---------------------------------------------------------------- internals

func _rebuild_grid() -> void:
	cell_head.fill(-1)
	team_head.fill(-1)
	var head := cell_head
	var nxt := cell_next
	var thead := team_head
	var tnxt := team_next
	var cells := grid_w * grid_h
	var box := PackedInt32Array([grid_w, grid_h, -1, -1, grid_w, grid_h, -1, -1])
	for i in count:
		if alive[i] == 0 or k_wall[kind[i]] == 1:
			continue
		var cx := clampi(int(px[i] / CELL), 0, grid_w - 1)
		var cy := clampi(int(py[i] / CELL), 0, grid_h - 1)
		var c := cy * grid_w + cx
		nxt[i] = head[c]
		head[c] = i
		var t := team[i]
		var tc := t * cells + c
		tnxt[i] = thead[tc]
		thead[tc] = i
		var b := t * 4
		if cx < box[b]:
			box[b] = cx
		if cy < box[b + 1]:
			box[b + 1] = cy
		if cx > box[b + 2]:
			box[b + 2] = cx
		if cy > box[b + 3]:
			box[b + 3] = cy
	cell_head = head
	cell_next = nxt
	team_head = thead
	team_next = tnxt
	team_box = box


func _cell_of(x: float, y: float) -> int:
	var cx := clampi(int(x / CELL), 0, grid_w - 1)
	var cy := clampi(int(y / CELL), 0, grid_h - 1)
	return cy * grid_w + cx


func _update_units() -> void:
	# team centroids: where units with no enemy in sight march to
	var sum := [Vector2.ZERO, Vector2.ZERO]
	var n := [0, 0]
	for i in count:
		if alive[i] == 1:
			sum[team[i]] += Vector2(px[i], py[i])
			n[team[i]] += 1
	var centroid := [sum[0] / maxi(n[0], 1), sum[1] / maxi(n[1], 1)]

	var x := px
	var y := py
	var cd := cooldown
	var at := anim_t
	var tg := target
	var st := state
	var hd := hit_done
	var fl := facing_left
	var mv := moving
	var phase := ticks % RETARGET_EVERY
	var has_terrain := terrain != null
	var has_river := has_terrain and terrain.has_river()
	var tcells := terrain.cells if has_terrain else PackedByteArray()
	var tgw := terrain.gw if has_terrain else 1
	var tgh := terrain.gh if has_terrain else 1
	var inv_tc := 1.0 / BattleTerrain.CELL
	var rx := terrain.river_x if has_river else PackedFloat32Array()
	var gate_closed := gate_standing() and breaches == 0
	var wall_x: float = terrain.river_x[0] if has_terrain and terrain.wall else -1.0
	var r_half := terrain.river_half + 8.0 if has_river else 0.0
	for i in count:
		if alive[i] == 0:
			death_t[i] += TICK
			continue
		if flash_t[i] > 0.0:
			flash_t[i] -= TICK
		var k := kind[i]
		if k_structure[k] == 1:
			continue
		var regen := k_regen[k]
		if k_regen_forest[k] > 0.0 and has_terrain and tcells[clampi(int(y[i] * inv_tc), 0, tgh - 1) * tgw \
				+ clampi(int(x[i] * inv_tc), 0, tgw - 1)] == BattleTerrain.FOREST:
			regen += k_regen_forest[k]   # the wood heals its own
		elif k_regen_forest[k] > 0.0:
			regen += k_regen_forest[k] * float(tech[team[i]].get("regen_anywhere", 0.0))   # the forest song
		if k_perk[k] == PERK_TIDE and has_terrain and terrain.wet_at(x[i], y[i]):
			regen += _p_tide_regen   # the Tidefolk heal in and by the water
		if regen > 0.0:
			hp[i] = minf(hp[i] + regen * TICK, max_hp[i])
		if poison_t[i] > 0.0:
			poison_t[i] -= TICK
			_damage(i, poison_dps[i] * TICK, true)
			if alive[i] == 0:
				continue
		if shield_t[i] > 0.0:
			shield_t[i] -= TICK
		if charm_t[i] > 0.0:
			charm_t[i] -= TICK
			if charm_t[i] <= 0.0:
				_uncharm(i)
		if spd_t[i] > 0.0:
			spd_t[i] -= TICK
		if dmg_t[i] > 0.0:
			dmg_t[i] -= TICK
		if arm_t[i] > 0.0:
			arm_t[i] -= TICK
		if msl_t[i] > 0.0:
			msl_t[i] -= TICK
		if root_t[i] > 0.0:
			root_t[i] -= TICK
		if life_t[i] > 0.0:
			life_t[i] -= TICK
			if life_t[i] <= 0.0:
				_vanish(i)   # a summoned soldier's time is up
				continue
		if stun_t[i] > 0.0:   # frightened / knocked down: no moving, no fighting
			stun_t[i] -= TICK
			mv[i] = 0
			st[i] = STATE_MOVE
			continue
		cd[i] -= TICK
		if k_shield[k] > 0.0 and st[i] != STATE_ATTACK:
			_update_healer(i, centroid[team[i]], phase)   # walks to the wounded like a healer; its spell shields
			continue
		if k_charm_time[k] > 0.0 and st[i] != STATE_ATTACK:
			_update_charmer(i, centroid[team[i]], phase)
			continue
		if k_raise[k] >= 0 and st[i] != STATE_ATTACK:
			_update_raiser(i, centroid[team[i]], phase)
			continue
		if k_heal[k] > 0.0 and st[i] != STATE_ATTACK:
			_update_healer(i, centroid[team[i]], phase)
			continue
		if st[i] == STATE_ATTACK:
			at[i] += TICK
			if hd[i] == 0 and at[i] >= k_hit_time[k]:
				hd[i] = 1
				var j := tg[i]
				if k_shield[k] > 0.0:
					if j >= 0 and alive[j] == 1:
						_shield_around(i, j)
				elif k_charm_time[k] > 0.0:
					if j >= 0 and alive[j] == 1 and team[j] != team[i]:
						_charm(i, j)
				elif k_raise[k] >= 0:
					if j >= 0:
						_raise(i, j)   # the target is a corpse
				elif j >= 0 and alive[j] == 1:
					if k_heal[k] > 0.0:
						if team[j] == team[i]:
							hp[j] = minf(hp[j] + k_heal[k] * (1.0 + tech_v(team[i], "heal")), max_hp[j])
							fx_events.append({"spell": &"beam", "from": Vector2(x[i], y[i] - 30.0),
									"to": Vector2(x[j], y[j] - 18.0), "kind": k_beam[k]})
						if k_gust[k] > 0.0:
							_gust(i)
					elif k_proj[k] == 1:
						_spawn_arrow(i, j)
					else:
						var reach := k_range[k] + k_radius[k] + k_radius[kind[j]] + 8.0
						if Vector2(x[j] - x[i], y[j] - y[i]).length_squared() <= reach * reach:
							var charge: float = (1.0 + (k_charge[k] - 1.0) * (1.0 + spells.value(team[i], "charge"))) if charged[i] == 1 else 1.0
							var blow := k_dmg[k] * charge * _height_bonus(i, j) * _frenzy(i) * _out(i, j)
							var magic := k_range[k] > MAGIC_REACH   # a bolt / beam from afar: Prismborn reflect it
							if magic:
								_ranged_src = i
							_damage(j, blow)
							_poison(j, k)
							if k_prism[k] > 1:
								_prism_split(i, j, blow, reach)
							_ranged_src = -2
							snd_melee += 1
							if k_chain[k] == 1:
								_chain(i, j, blow)
							if k_heads[k] > 1:   # the other heads bite the nearest other enemies in reach
								var bitten := 1
								for u in _units_in_radius(Vector2(x[i], y[i]), reach):
									if bitten >= k_heads[k]:
										break
									if team[u] != team[i] and u != j and k_structure[kind[u]] == 0:
										_damage(u, blow)
										bitten += 1
							if k_splash[k] > 0.0:   # a sweeping blow: the enemies around the target too
								for u in _units_in_radius(Vector2(x[j], y[j]), k_splash[k]):
									if team[u] != team[i] and u != j:
										_damage(u, blow * k_splash_dmg[k])
										_poison(u, k)
								fx_events.append({"spell": &"impact", "pos": Vector2(x[j], y[j]), "hit": true, "axe": false,
										"burst": k_splash[k], "poison": k_poison[k] > 0.0, "fire": k_fire[k] == 1})
			if at[i] >= k_attack_len[k]:
				st[i] = STATE_MOVE
			mv[i] = 0
			continue
		# search only on this unit's turn, or right after its target died; a failed search waits for
		# the next turn (tg = -2) instead of scanning the whole neighbourhood again every tick
		var order := sq_order[squad[i]] if squad[i] >= 0 else ORDER_ADVANCE
		var holding := order != ORDER_ADVANCE
		var j := tg[i]
		var lost := j >= 0 and alive[j] == 0
		var dxh := home_x[i] - x[i]
		var dyh := home_y[i] - y[i]
		if order == ORDER_MOVE and dxh * dxh + dyh * dyh > MOVE_ARRIVED * MOVE_ARRIVED:
			# marching: no stopping for enemies on the way, but a melee unit hits back at one in its face
			if j >= 0 and (lost or k_proj[k] == 1 or Vector2(x[j] - x[i], y[j] - y[i]).length() > k_range[k] + k_radius[k] * 2.0 + 24.0):
				j = -2
			if (i % RETARGET_EVERY) == phase and k_proj[k] == 0:
				j = _nearest_enemy_of(team[i], Vector2(x[i], y[i]), k_range[k] + k_radius[k] * 2.0 + 24.0, NO_EXCLUDE)
			tg[i] = j if j >= 0 else -2
		elif (i % RETARGET_EVERY) == phase or lost or j == -1:
			# a holding squad only reacts to enemies near its post (ranged ones: within their range)
			var reach_search := CELL * SEARCH_RINGS
			if holding:
				reach_search = _range_of(i) + 30.0 if k_proj[k] == 1 else HOLD_ENGAGE
			j = _nearest_enemy_of(team[i], Vector2(x[i], y[i]), reach_search, NO_EXCLUDE)
			tg[i] = j if j >= 0 else -2
		if j >= 0 and k_structure[kind[j]] == 1 and k_proj[k] == 1:
			var other := _nearest_enemy_of(team[i], Vector2(x[i], y[i]), _range_of(i) + 30.0, {j: true})
			if other >= 0:
				j = other   # archers shoot soldiers, not the gate, while they have any in reach
				tg[i] = j
		if gate_closed and j >= 0 and j != gate and k_fly[k] == 0 and team[i] != team[gate] \
				and (x[i] < wall_x) != (x[j] < wall_x) and k_proj[k] == 0 and k_wall[kind[j]] == 0:
			j = gate   # the wall is in the way: break the gate first
			tg[i] = j
		if k_siege[k] > 1.0 and not walls.is_empty():
			var w := _nearest_wall(team[i], Vector2(x[i], y[i]), k_proj[k] == 1)
			if w >= 0:
				j = w   # siege machines go for the walls while any stand
				tg[i] = j
		if holding and j >= 0 and k_proj[k] == 0 \
				and Vector2(x[j] - home_x[i], y[j] - home_y[i]).length() > HOLD_ENGAGE * 1.5 \
				and Vector2(x[j] - x[i], y[j] - y[i]).length() > k_range[k] + k_radius[k] + k_radius[kind[j]] + 24.0:
			j = -2   # do not chase a fleeing enemy away from the post (but always hit back at one in reach)
			tg[i] = j
		var goal: Vector2
		var dist := 0.0
		if j >= 0:
			goal = Vector2(x[j], y[j])
			var reach := (_range_of(i) if k_proj[k] == 1 else k_range[k]) + k_radius[k] + k_radius[kind[j]]
			var d := goal - Vector2(x[i], y[i])
			dist = d.length()
			fl[i] = 1 if d.x < 0.0 else 0
			if dist <= reach:
				mv[i] = 0
				if cd[i] <= 0.0:
					st[i] = STATE_ATTACK
					at[i] = 0.0
					hd[i] = 0
					cd[i] = k_cd[k] * rng.randf_range(0.9, 1.15)
					charged[i] = 1 if run_t[i] >= 0.8 else 0
				run_t[i] = 0.0
				continue
		elif holding:
			goal = Vector2(home_x[i], home_y[i])   # back to (or on to) the post
			dist = goal.distance_to(Vector2(x[i], y[i]))
			if dist < 3.0:
				mv[i] = 0
				continue
		elif n[1 - team[i]] == 0:
			mv[i] = 0
			continue
		else:
			goal = centroid[1 - team[i]]
			dist = goal.distance_to(Vector2(x[i], y[i]))
			if dist < 1.0:
				mv[i] = 0
				continue
		if root_t[i] > 0.0:   # held by roots
			mv[i] = 0
			run_t[i] = 0.0
			continue
		var ground := has_terrain and k_fly[k] == 0
		var ground_t := 0
		if ground:
			ground_t = tcells[clampi(int(y[i] * inv_tc), 0, tgh - 1) * tgw + clampi(int(x[i] * inv_tc), 0, tgw - 1)]
		var crossing := false
		var swim := k_perk[k] == PERK_TIDE
		if ground and has_river and not (swim and not terrain.wall):   # cheap test first: both on the same bank, away from the water
			var rf: float = rx[clampi(int(y[i] * inv_tc), 0, tgh - 1)]
			var rg: float = rx[clampi(int(goal.y * inv_tc), 0, tgh - 1)]
			crossing = absf(x[i] - rf) <= r_half or (x[i] < rf) != (goal.x < rg)
		if crossing:   # round the river through a ford
			var routed := terrain.route(Vector2(x[i], y[i]), goal)
			if routed != goal:
				goal = routed
				dist = goal.distance_to(Vector2(x[i], y[i]))
		var dir := (goal - Vector2(x[i], y[i])) / maxf(dist, 0.001)
		# ranks: a ground melee unit going for an enemy waits behind a standing (fighting) ally in front of it
		# instead of pushing into it; after a while it edges sideways to find a gap at the end of the line
		if j >= 0 and k_proj[k] == 0 and k_air[k] == 0 and _blocked(i, dir):
			blocked_t[i] += TICK
			if blocked_t[i] < BLOCK_SIDESTEP:
				mv[i] = 0
				run_t[i] = 0.0
				continue
			var side := 1.0 if (i % 2) == 0 else -1.0
			dir = Vector2(-dir.y, dir.x) * side * 0.7 + dir * 0.15
		else:
			blocked_t[i] = 0.0
		var mult := 1.0
		if ground and ground_t != BattleTerrain.OPEN:
			mult = _ground_speed(i)
		if spd_t[i] > 0.0:
			mult *= maxf(1.0 + spd_v[i], 0.1)   # haste / slow
		var stepv := dir * minf(k_speed[k] * TICK * mult, dist)
		if ground:
			# fast path: the ground a little ahead (3 steps ≈ 6 px) and the next step are passable; else turn aside
			var ahead: int = tcells[clampi(int((y[i] + stepv.y * 3.0) * inv_tc), 0, tgh - 1) * tgw \
					+ clampi(int((x[i] + stepv.x * 3.0) * inv_tc), 0, tgw - 1)]
			var next: int = tcells[clampi(int((y[i] + stepv.y) * inv_tc), 0, tgh - 1) * tgw \
					+ clampi(int((x[i] + stepv.x) * inv_tc), 0, tgw - 1)]   # no cutting a corner into the water
			if _blocks(ahead, swim) or _blocks(next, swim) or _blocks(ground_t, swim):
				stepv = _avoid_obstacles(i, stepv)
		x[i] += stepv.x
		y[i] += stepv.y
		if absf(stepv.x) > 0.05:
			fl[i] = 1 if stepv.x < 0.0 else 0
		mv[i] = 1
		run_t[i] += TICK
	px = x
	py = y
	cooldown = cd
	anim_t = at
	target = tg
	state = st
	hit_done = hd
	facing_left = fl
	moving = mv


# ---------------------------------------------------------------- terrain

## Attack range of unit i: archers on a hill shoot further.
## A hero's archery / marksman perk adds its share.
func _range_of(i: int) -> float:
	var k := kind[i]
	var r := k_range[k] * (1.0 + hero_range[team[i]]) if k_proj[k] == 1 else k_range[k]
	if terrain != null and k_proj[k] == 1 and k_fly[k] == 0 and _high(terrain.at(px[i], py[i])):
		return r * BattleTerrain.HILL_RANGE
	return r


## Damage share of unit i hitting j from spells and its hero's perks (1 = none).
func _out(i: int, j: int) -> float:
	var m := 1.0 + (dmg_v[i] if dmg_t[i] > 0.0 else 0.0)
	var t := team[i]
	m += tech_dmg[t * 4 + k_class[kind[i]]]   # technologies
	if j >= 0 and k_evil[kind[j]] == 1:
		m += tech_evil[t]
	if j >= 0 and k_structure[kind[j]] == 1:
		m *= k_siege[kind[i]]   # siege machines smash walls and gates
	if k_perk[kind[i]] == PERK_TIDE and terrain != null and terrain.wet_at(px[i], py[i]):
		m *= _p_tide_damage   # the Tidefolk in or by the water
	if spells.has_hero[t] == 0:
		return maxf(m, 0.1)
	var pv: Dictionary = spells.perks[t]
	m += float(pv.get("damage", 0.0))
	if k_proj[kind[i]] == 1:
		m += float(pv.get("ranged_damage", 0.0))
	if k_machine[kind[i]] == 1:
		m += float(pv.get("machines", 0.0))
	if j >= 0 and (k_perk[kind[j]] == PERK_UNFEELING or k_perk[kind[j]] == PERK_HELLFIRE):
		m += float(pv.get("damage_vs_evil", 0.0))
	if pv.has("ambush") and time < 20.0 and terrain != null and terrain.at(px[i], py[i]) == BattleTerrain.FOREST:
		m += float(pv["ambush"])   # an elven warden's ambush
	if j >= 0 and j == gate:
		m *= 1.0 + float(pv.get("gate_breaker", 0.0))
	return maxf(m, 0.1)


## A summoned soldier vanishes (no corpse).
func _vanish(i: int) -> void:
	if alive[i] == 0:
		return
	alive[i] = 0
	death_t[i] = DEATH_FADE
	alive_count[team[i]] -= 1
	fx_events.append({"spell": &"raise", "pos": Vector2(px[i], py[i])})


## Damage multiplier of i hitting j: from a hill down onto lower ground.
func _height_bonus(i: int, j: int) -> float:
	if terrain == null or k_fly[kind[i]] == 1:
		return 1.0
	if _high(terrain.at(px[i], py[i])) and (k_fly[kind[j]] == 1 or not _high(terrain.at(px[j], py[j]))):
		return BattleTerrain.HILL_DAMAGE
	return 1.0


## Hills and ramparts: high ground.
static func _high(t: int) -> bool:
	return t == BattleTerrain.HILL or t == BattleTerrain.RAMPART


## Speed factor of the ground under ground unit i.
func _ground_speed(i: int) -> float:
	var t := terrain.at(px[i], py[i])
	if k_perk[kind[i]] == PERK_TIDE and (t == BattleTerrain.WATER or t == BattleTerrain.FORD):
		return _p_tide_swim   # the Tidefolk swim faster than they walk
	if t == BattleTerrain.FOREST and k_speed[kind[i]] >= 70.0:
		return BattleTerrain.SPEED_RIDER_FOREST
	var s: float = BattleTerrain.SPEED[t]
	return s if s > 0.0 else 1.0   # standing in water / rock (pushed there): let it walk out


## Terrain type t stops a ground unit (swimmers, the Tidefolk, pass through water).
static func _blocks(t: int, swim: bool) -> bool:
	return BattleTerrain.BLOCKS[t] == 1 and not (swim and t == BattleTerrain.WATER)


func _passable(i: int, x: float, y: float) -> bool:
	return not _blocks(terrain.at(x, y), k_perk[kind[i]] == PERK_TIDE)


## A step that would end in water or rock turns aside (45°, then 90°; each unit has its favourite side).
func _avoid_obstacles(i: int, stepv: Vector2) -> Vector2:
	if stepv == Vector2.ZERO or not _passable(i, px[i], py[i]):
		return stepv
	var reach := stepv.normalized() * maxf(stepv.length(), 6.0)   # look a little ahead
	if _clear(i, stepv, reach):
		return stepv
	var side := 1.0 if (i % 2) == 0 else -1.0
	for a: float in [0.785, -0.785, 1.571, -1.571, 2.356, -2.356]:
		if _clear(i, stepv.rotated(a * side), reach.rotated(a * side)):
			return stepv.rotated(a * side)
	return Vector2.ZERO


func _clear(i: int, stepv: Vector2, reach: Vector2) -> bool:
	return _passable(i, px[i] + stepv.x, py[i] + stepv.y) and _passable(i, px[i] + reach.x, py[i] + reach.y) \
			and _passable(i, px[i] + reach.x * 0.5, py[i] + reach.y * 0.5)


## Is there a standing ally (fighting or waiting) right in front of unit i, in direction `dir`?
func _blocked(i: int, dir: Vector2) -> bool:
	var ri := k_radius[kind[i]]
	var cx := clampi(int(px[i] / CELL), 0, grid_w - 1)
	var cy := clampi(int(py[i] / CELL), 0, grid_h - 1)
	var checks := 0
	var base := team[i] * grid_w * grid_h   # allies only: the team's own grid
	for gy in range(maxi(cy - 1, 0), mini(cy + 1, grid_h - 1) + 1):
		for gx in range(maxi(cx - 1, 0), mini(cx + 1, grid_w - 1) + 1):
			var j := team_head[base + gy * grid_w + gx]
			while j >= 0 and checks < 14:
				if j != i and team[j] == team[i] and k_air[kind[j]] == 0 and moving[j] == 0:
					checks += 1
					var dx := px[j] - px[i]
					var dy := py[j] - py[i]
					var lim := (ri + k_radius[kind[j]]) * 1.35
					var d2 := dx * dx + dy * dy
					if d2 < lim * lim and d2 > 0.01:
						var d := sqrt(d2)
						if (dx * dir.x + dy * dir.y) / d > 0.55:
							return true
				j = team_next[j]
	return false


## Healers walk to the most wounded ally in reach and heal it (the "attack" clip, event `cast`);
## with nobody to heal they stay with their army.
func _update_healer(i: int, home: Vector2, phase: int) -> void:
	var k := kind[i]
	var j := target[i]
	# a failed search (-2) waits for this unit's turn instead of scanning again every tick
	if j == -1 or (j >= 0 and (alive[j] == 0 or team[j] != team[i] or hp[j] >= max_hp[j] * 0.95)) \
			or (i % RETARGET_EVERY) == phase:
		j = _most_wounded_ally(i, k_range[k] * 2.5)
		target[i] = j if j >= 0 else -2
	var here := Vector2(px[i], py[i])
	var goal := home
	if j >= 0:
		goal = Vector2(px[j], py[j])
		var dist := here.distance_to(goal)
		facing_left[i] = 1 if goal.x < here.x else 0
		if dist <= k_range[k]:
			moving[i] = 0
			if cooldown[i] <= 0.0:
				state[i] = STATE_ATTACK
				anim_t[i] = 0.0
				hit_done[i] = 0
				cooldown[i] = k_cd[k] * rng.randf_range(0.9, 1.15)
			return
	var d := goal.distance_to(here)
	if d < 40.0:
		moving[i] = 0
		return
	var stepv := (goal - here) / d * minf(k_speed[k] * TICK, d)
	if terrain != null and k_fly[k] == 0:
		var routed := terrain.route(here, goal)
		var dr := routed.distance_to(here)
		stepv = _avoid_obstacles(i, (routed - here) / maxf(dr, 0.001) * minf(k_speed[k] * TICK * _ground_speed(i), dr))
	px[i] += stepv.x
	py[i] += stepv.y
	facing_left[i] = 1 if stepv.x < 0.0 else 0
	moving[i] = 1


## A prismatic beam splits: besides `first`, the nearest other enemies in reach take a weaker ray each.
func _prism_split(i: int, first: int, blow: float, reach: float) -> void:
	var k := kind[i]
	fx_events.append({"spell": &"beam", "from": Vector2(px[i], py[i] - 30.0), "to": Vector2(px[first], py[first] - 18.0),
			"kind": "prism"})
	var struck := 1
	var beams := k_prism[k] + int(tech_v(team[i], "prism_beams"))   # prism lenses (tech)
	for u in _units_in_radius(Vector2(px[i], py[i]), reach):
		if struck >= beams:
			break
		if alive[u] == 1 and team[u] != team[i] and u != first and k_structure[kind[u]] == 0:
			_damage(u, blow * _p_beam_falloff)
			struck += 1
			fx_events.append({"spell": &"beam", "from": Vector2(px[i], py[i] - 30.0), "to": Vector2(px[u], py[u] - 18.0),
					"kind": "prism"})


## A lightning blow jumps on from `first` to the nearest enemies not struck yet, weaker each time
## (Stormwings; without the perk storm_chain it strikes `first` only). Draws the whole bolt.
func _chain(i: int, first: int, blow: float) -> void:
	var pts: Array = [Vector2(px[i], py[i] - 12.0), Vector2(px[first], py[first])]
	var jumps := _p_chain_jumps + int(tech_v(team[i], "chain_jumps")) if k_perk[kind[i]] == PERK_STORM_CHAIN else 0
	var struck := {first: true}
	var cur := first
	var dmg := blow
	for n in jumps:
		dmg *= _p_chain_falloff
		var best := -1
		var best_d := INF
		for u in _units_in_radius(Vector2(px[cur], py[cur]), _p_chain_range):
			if alive[u] == 1 and team[u] != team[i] and k_structure[kind[u]] == 0 and not struck.has(u):
				var d := Vector2(px[u] - px[cur], py[u] - py[cur]).length_squared()
				if d < best_d:
					best_d = d
					best = u
		if best < 0:
			break
		struck[best] = true
		_damage(best, dmg)
		pts.append(Vector2(px[best], py[best]))
		cur = best
	fx_events.append({"spell": &"lightning", "points": pts})


## The wind shaman's gust: enemies around it are blown away and stagger for a moment (dwarves stand firm).
func _gust(i: int) -> void:
	var k := kind[i]
	var at := Vector2(px[i], py[i])
	var hit := false
	for u in _units_in_radius(at, k_gust[k]):
		if alive[u] == 0 or team[u] == team[i] or k_structure[kind[u]] == 1:
			continue
		hit = true
		stun_t[u] = maxf(stun_t[u], k_gust_stun[k])
		if k_perk[kind[u]] == PERK_STUBBORN or k_machine[kind[u]] == 1:
			continue
		var away := Vector2(px[u] - at.x, py[u] - at.y)
		var to := Vector2(px[u], py[u]) + (away.normalized() if away.length_squared() > 0.01 else Vector2.RIGHT) * k_gust_push[k]
		to.x = clampf(to.x, 4.0, width - 4.0)
		to.y = clampf(to.y, 4.0, height - 4.0)
		if terrain != null and k_fly[kind[u]] == 0 and not terrain.passable(to.x, to.y):
			continue   # a wall / the water: it stays where it is
		px[u] = to.x
		py[u] = to.y
	if hit:
		fx_events.append({"spell": &"gust", "pos": at, "radius": k_gust[k]})


## The runesmith's spell: every ally around `target` gets the runic shield (extra armour for a while).
func _shield_around(i: int, target_u: int) -> void:
	var k := kind[i]
	for u in _units_in_radius(Vector2(px[target_u], py[target_u]), k_shield_radius[k]):
		if team[u] == team[i] and alive[u] == 1 and k_structure[kind[u]] == 0:
			shield_t[u] = k_shield_time[k] * (1.0 + spells.value(team[i], "rune_time"))   # a rune master hero
			shield_armor[u] = maxf(shield_armor[u] if shield_t[u] > 0.0 else 0.0,
					k_shield[k] * (1.0 + tech_v(team[i], "rune_shield")) + spells.value(team[i], "rune_armor"))
	fx_events.append({"spell": &"runes", "pos": Vector2(px[target_u], py[target_u]), "radius": k_shield_radius[k]})


## Succubi walk to the nearest enemy they can charm and cast at it (the "attack" clip, event `cast`).
func _update_charmer(i: int, home: Vector2, phase: int) -> void:
	var k := kind[i]
	var j := target[i]
	if j == -1 or (j >= 0 and (alive[j] == 0 or team[j] == team[i])) or (i % RETARGET_EVERY) == phase:
		j = _charmable_near(i, k_range[k] * 2.0)
		target[i] = j if j >= 0 else -2
	var here := Vector2(px[i], py[i])
	var goal := home
	if j >= 0:
		goal = Vector2(px[j], py[j])
		facing_left[i] = 1 if goal.x < here.x else 0
		if here.distance_to(goal) <= k_range[k]:
			moving[i] = 0
			if cooldown[i] <= 0.0:
				state[i] = STATE_ATTACK
				anim_t[i] = 0.0
				hit_done[i] = 0
				cooldown[i] = k_cd[k] * rng.randf_range(0.9, 1.15)
			return
	var d := goal.distance_to(here)
	if d < 40.0:
		moving[i] = 0
		return
	var stepv := (goal - here) / d * minf(k_speed[k] * TICK, d)
	if terrain != null and k_fly[k] == 0:
		var routed := terrain.route(here, goal)
		var dr := routed.distance_to(here)
		stepv = _avoid_obstacles(i, (routed - here) / maxf(dr, 0.001) * minf(k_speed[k] * TICK * _ground_speed(i), dr))
	px[i] += stepv.x
	py[i] += stepv.y
	facing_left[i] = 1 if stepv.x < 0.0 else 0
	moving[i] = 1


## The nearest enemy soldier succubus i can charm (not charmed already, not too big, not a building), or -1.
func _charmable_near(i: int, max_dist: float) -> int:
	var exclude := {}
	for tries in 4:
		var j := _nearest_enemy_of(team[i], Vector2(px[i], py[i]), max_dist, exclude)
		if j < 0:
			return -1
		if charm_t[j] <= 0.0 and k_structure[kind[j]] == 0 and k_hp[kind[j]] <= k_charm_max_hp[kind[i]] \
				and k_perk[kind[j]] != PERK_UNFEELING:
			return j
		exclude[j] = true
	return -1


## Enemy j fights for succubus i's side for a while.
func _charm(i: int, j: int) -> void:
	if charm_t[j] > 0.0 or k_structure[kind[j]] == 1 or k_hp[kind[j]] > k_charm_max_hp[kind[i]] \
			or k_perk[kind[j]] == PERK_UNFEELING:
		return
	alive_count[team[j]] -= 1
	team[j] = team[i]
	alive_count[team[j]] += 1
	charm_t[j] = k_charm_time[kind[i]] * (1.0 + spells.value(team[i], "charm"))   # a tempter hero
	orig_squad[j] = squad[j]
	squad[j] = -1   # it leaves its squad's orders while charmed
	target[j] = -1
	state[j] = STATE_MOVE
	fx_events.append({"spell": &"beam", "from": Vector2(px[i], py[i] - 30.0), "to": Vector2(px[j], py[j] - 18.0), "kind": "charm"})
	fx_events.append({"spell": &"charm", "pos": Vector2(px[j], py[j] - 30.0)})


## The charm wears off: back to its own side and squad.
func _uncharm(j: int) -> void:
	charm_t[j] = 0.0
	if alive[j] == 1:
		alive_count[team[j]] -= 1
		alive_count[orig_team[j]] += 1
	team[j] = orig_team[j]
	squad[j] = orig_squad[j]
	target[j] = -1


## Necromancers walk to the nearest fresh corpse in reach and raise it (the "attack" clip, event `cast`);
## with no corpse around they stay with their army.
func _update_raiser(i: int, home: Vector2, phase: int) -> void:
	var k := kind[i]
	var j := target[i]
	if j == -1 or (j >= 0 and (alive[j] == 1 or not corpses.has(j))) or (i % RETARGET_EVERY) == phase:
		j = _nearest_corpse(Vector2(px[i], py[i]), k_range[k] * 2.5)
		target[i] = j if j >= 0 else -2
	var here := Vector2(px[i], py[i])
	var goal := home
	if j >= 0:
		goal = Vector2(px[j], py[j])
		facing_left[i] = 1 if goal.x < here.x else 0
		if here.distance_to(goal) <= k_range[k]:
			moving[i] = 0
			if cooldown[i] <= 0.0:
				state[i] = STATE_ATTACK
				anim_t[i] = 0.0
				hit_done[i] = 0
				cooldown[i] = k_cd[k] * rng.randf_range(0.9, 1.15)
			return
	var d := goal.distance_to(here)
	if d < 40.0:
		moving[i] = 0
		return
	var stepv := (goal - here) / d * minf(k_speed[k] * TICK, d)
	if terrain != null and k_fly[k] == 0:
		var routed := terrain.route(here, goal)
		var dr := routed.distance_to(here)
		stepv = _avoid_obstacles(i, (routed - here) / maxf(dr, 0.001) * minf(k_speed[k] * TICK * _ground_speed(i), dr))
	px[i] += stepv.x
	py[i] += stepv.y
	facing_left[i] = 1 if stepv.x < 0.0 else 0
	moving[i] = 1


## The nearest corpse (fallen in the last CORPSE_TIME seconds, not raised yet) within `max_dist`, or -1.
## Old corpses are dropped from the list on the way.
func _nearest_corpse(from: Vector2, max_dist: float) -> int:
	var best := -1
	var best_d := max_dist * max_dist
	var n := 0
	while n < corpses.size():
		var c := corpses[n]
		if death_t[c] > CORPSE_TIME:
			corpses.remove_at(n)
			continue
		var d := from.distance_squared_to(Vector2(px[c], py[c]))
		if d < best_d:
			best_d = d
			best = c
		n += 1
	return best


## The necromancer's spell goes off: the corpse rises as a new soldier of its side.
func _raise(i: int, corpse: int) -> void:
	var at := corpses.find(corpse)
	if at < 0 or alive[corpse] == 1:
		return
	corpses.remove_at(at)
	var u := add_unit(k_raise[kind[i]], team[i], px[corpse], py[corpse])
	facing_left[u] = facing_left[i]
	raised += 1
	fx_events.append({"spell": &"beam", "from": Vector2(px[i], py[i] - 30.0), "to": Vector2(px[corpse], py[corpse] - 10.0),
			"kind": k_beam[kind[i]]})
	fx_events.append({"spell": &"raise", "pos": Vector2(px[corpse], py[corpse])})


## The ally (not `i`) with the lowest share of health under 90 % within `max_dist`, or -1.
func _most_wounded_ally(i: int, max_dist: float) -> int:
	var t := team[i]
	var from := Vector2(px[i], py[i])
	var r := int(ceil(max_dist / CELL))
	var cx := clampi(int(from.x / CELL), 0, grid_w - 1)
	var cy := clampi(int(from.y / CELL), 0, grid_h - 1)
	var best := -1
	var best_share := 0.9
	var max2 := max_dist * max_dist
	var base := t * grid_w * grid_h   # allies only: the team's own grid
	var b := t * 4
	for gy in range(maxi(cy - r, team_box[b + 1]), mini(cy + r, team_box[b + 3]) + 1):
		for gx in range(maxi(cx - r, team_box[b]), mini(cx + r, team_box[b + 2]) + 1):
			var j := team_head[base + gy * grid_w + gx]
			while j >= 0:
				if j != i and team[j] == t and k_structure[kind[j]] == 0:
					var share := hp[j] / max_hp[j]
					if share < best_share:
						var dx := px[j] - from.x
						var dy := py[j] - from.y
						if dx * dx + dy * dy <= max2:
							best_share = share
							best = j
				j = team_next[j]
	return best


## Pushes overlapping units apart (each unit moves itself by half the overlap).
func _separate() -> void:
	var x := px
	var y := py
	var head := cell_head
	var nxt := cell_next
	var tm := team
	var kd := kind
	var al := alive
	var rad := k_radius
	var air := k_air
	var struct := k_structure
	var has_terrain := terrain != null
	var tcells := terrain.cells if has_terrain else PackedByteArray()
	var tgw := terrain.gw if has_terrain else 1
	var tgh := terrain.gh if has_terrain else 1
	var inv_tc := 1.0 / BattleTerrain.CELL
	var gw := grid_w
	var gh := grid_h
	for i in count:
		if al[i] == 0:
			continue
		var ki := kd[i]
		if struct[ki] == 1:
			continue
		var ri := rad[ki]
		var air_i := air[ki]
		var ti := tm[i]
		var stubborn := k_perk[ki] == PERK_STUBBORN   # holds its ground: enemies do not push it back
		var cx := clampi(int(x[i] / CELL), 0, gw - 1)
		var cy := clampi(int(y[i] / CELL), 0, gh - 1)
		var gx0 := maxi(cx - 1, 0)
		var gx1 := mini(cx + 1, gw - 1)
		var gy1 := mini(cy + 1, gh - 1)
		var checks := 0
		var push_x := 0.0
		var push_y := 0.0
		var xi := x[i]
		var yi := y[i]
		var gy := maxi(cy - 1, 0)
		while gy <= gy1 and checks < MAX_PUSH_CHECKS:
			var gx := gx0
			while gx <= gx1:
				var j := head[gy * gw + gx]
				while j >= 0 and checks < MAX_PUSH_CHECKS:
					var kj := kd[j]
					if j != i and air[kj] == air_i and not (stubborn and tm[j] != ti):
						checks += 1
						var dx := xi - x[j]
						var dy := yi - y[j]
						var min_d := ri + rad[kj]
						var d2 := dx * dx + dy * dy
						if d2 < min_d * min_d:
							var d := sqrt(d2)
							if d < 0.01:
								# same spot: a direction from the pair, opposite for the two units
								var a := mini(i, j)
								var ang := float(((a * 73856093) ^ (maxi(i, j) * 19349663)) % 6283) / 1000.0
								var sgn := 1.0 if i == a else -1.0
								dx = cos(ang) * sgn
								dy = sin(ang) * sgn
								d = 1.0
							var overlap := (min_d - d) * (1.0 if struct[kj] == 1 else 0.5)
							push_x += dx / d * overlap
							push_y += dy / d * overlap
					j = nxt[j]
				gx += 1
			gy += 1
		if push_x == 0.0 and push_y == 0.0:
			continue
		var nx := clampf(xi + push_x, 4.0, width - 4.0)
		var ny := clampf(yi + push_y, 4.0, height - 4.0)
		if has_terrain and k_fly[ki] == 0:
			var tn: int = tcells[clampi(int(ny * inv_tc), 0, tgh - 1) * tgw + clampi(int(nx * inv_tc), 0, tgw - 1)]
			if _blocks(tn, k_perk[ki] == PERK_TIDE) and terrain.passable(xi, yi):
				continue   # the bank / the rock holds: no pushing into it
		x[i] = nx
		y[i] = ny
	px = x
	py = y


## Nearest living enemy of `of_team` within `max_dist`, ring by ring over the grid. -1 if none.
func _nearest_enemy_of(of_team: int, from: Vector2, max_dist: float, exclude: Dictionary) -> int:
	var cx := clampi(int(from.x / CELL), 0, grid_w - 1)
	var cy := clampi(int(from.y / CELL), 0, grid_h - 1)
	var rings := int(ceil(max_dist / CELL))
	# only the enemy team's grid, and only the cells inside its bounding box
	var et := 1 - of_team
	var b := et * 4
	var bx0 := team_box[b]
	var by0 := team_box[b + 1]
	var bx1 := team_box[b + 2]
	var by1 := team_box[b + 3]
	if bx0 > bx1 or cx + rings < bx0 or cx - rings > bx1 or cy + rings < by0 or cy - rings > by1:
		return -1   # no enemy within reach of the search square at all
	# no ring closer than the box can hold anything: start at the first ring touching it
	var r0 := maxi(maxi(bx0 - cx, cx - bx1), maxi(by0 - cy, cy - by1))
	var base := et * grid_w * grid_h
	var head := team_head
	var nxt := team_next
	var best := -1
	var best_d2 := max_dist * max_dist
	var found_ring := -1
	for r in range(maxi(r0, 0), rings + 1):
		if found_ring >= 0 and r > found_ring + 1:
			break
		for gy in range(maxi(cy - r, by0), mini(cy + r, by1) + 1):
			var edge_row := gy == cy - r or gy == cy + r
			var gx := cx - r
			while gx <= cx + r:
				if gx >= bx0 and gx <= bx1:
					var j := head[base + gy * grid_w + gx]
					while j >= 0:
						if team[j] != of_team and not exclude.has(j):
							var dx := px[j] - from.x
							var dy := py[j] - from.y
							var d2 := dx * dx + dy * dy
							if d2 < best_d2:
								best_d2 = d2
								best = j
								if found_ring < 0:
									found_ring = r
						j = nxt[j]
				# inner rows: only the two edge cells of the ring
				gx += 1 if edge_row or r == 0 else 2 * r
	return best


func _units_in_radius(at: Vector2, radius: float) -> PackedInt32Array:
	var out: PackedInt32Array = []
	var r2 := radius * radius
	var c0x := clampi(int((at.x - radius) / CELL), 0, grid_w - 1)
	var c1x := clampi(int((at.x + radius) / CELL), 0, grid_w - 1)
	var c0y := clampi(int((at.y - radius) / CELL), 0, grid_h - 1)
	var c1y := clampi(int((at.y + radius) / CELL), 0, grid_h - 1)
	for gy in range(c0y, c1y + 1):
		for gx in range(c0x, c1x + 1):
			var j := cell_head[gy * grid_w + gx]
			while j >= 0:
				var dx := px[j] - at.x
				var dy := py[j] - at.y
				if dx * dx + dy * dy <= r2:
					out.append(j)
				j = cell_next[j]
	return out


## A hit by a poisonous kind: the poison runs for its time again (not stacking).
func _poison(i: int, by_kind: int) -> void:
	if k_poison[by_kind] > 0.0:
		_afflict(i, k_poison[by_kind], k_poison_time[by_kind], k_fire[by_kind] == 1)


## Poison or fire on unit i, unless its race shrugs it off (undead: poison; demons: fire).
func _afflict(i: int, dps: float, secs: float, fire: bool) -> void:
	if alive[i] == 0 or k_structure[kind[i]] == 1:
		return
	var perk := k_perk[kind[i]]
	if (fire and perk == PERK_HELLFIRE) or (not fire and perk == PERK_UNFEELING):
		return
	poison_dps[i] = maxf(poison_dps[i] if poison_t[i] > 0.0 else 0.0, dps)
	poison_t[i] = secs
	on_fire[i] = 1 if fire else 0


## Frenzy: a wounded orc hits harder.
func _frenzy(i: int) -> float:
	if k_perk[kind[i]] == PERK_FRENZY and hp[i] < max_hp[i] * (_p_frenzy_below + hero_frenzy[team[i]]):
		return _p_frenzy_mult
	return 1.0


## `pierce`: armour does not help (poison).
func _damage(i: int, amount: float, pierce: bool = false) -> void:
	if alive[i] == 0:
		return
	var armour := k_armor[kind[i]] + (shield_armor[i] if shield_t[i] > 0.0 else 0.0) \
			+ (arm_v[i] if arm_t[i] > 0.0 else 0.0) + hero_armor[team[i]] + tech_armor[team[i]]
	if k_perk[kind[i]] == PERK_HOLY_GROUND and orig_team[i] == home_team:
		armour += _p_holy_armor
	if k_perk[kind[i]] == PERK_PRISM and _ranged_src != -2 and _p_reflect > 0.0:
		var back := amount * _p_reflect   # the crystal turns a share of a missile / spell away, at the shooter
		amount -= back
		var src := _ranged_src
		if src >= 0 and alive[src] == 1 and team[src] != team[i]:
			_ranged_src = -2
			_damage(src, back)
			_ranged_src = src
			fx_events.append({"spell": &"beam", "from": Vector2(px[i], py[i] - 18.0), "to": Vector2(px[src], py[src] - 18.0),
					"kind": "prism"})
	hp[i] -= amount if pierce else maxf(amount - armour, amount * 0.2)
	if not pierce:
		flash_t[i] = 0.12
	if hp[i] <= 0.0:
		alive[i] = 0
		death_t[i] = 0.0
		if k_structure[kind[i]] == 0 and k_fly[kind[i]] == 0:
			corpses.append(i)
		if k_structure[kind[i]] == 1:
			if i == gate and terrain != null:
				terrain.open_gate()
				fx_events.append({"spell": &"gate_down", "pos": Vector2(px[i], py[i])})
			elif k_wall[kind[i]] == 1 and terrain != null:
				terrain.open_breach(py[i])
				breaches += 1
				fx_events.append({"spell": &"gate_down", "pos": Vector2(px[i], py[i])})
		else:
			alive_count[team[i]] -= 1
			if k_perk[kind[i]] == PERK_HELLFIRE and _p_blast_radius > 0.0:
				_hellfire_blast(i)
			if brand[i] == 1:
				_brand_blast(i)
			for t in 2:   # a lich hero drinks the deaths
				if hero_death_mana[t] > 0.0:
					mana[t] = minf(mana[t] + hero_death_mana[t], mana_cap[t])


## A branded unit falls: it bursts and burns the enemies of the brand's caster around it.
func _brand_blast(i: int) -> void:
	brand[i] = 0
	var d := BattleSpells.data(&"brand")
	var at := Vector2(px[i], py[i])
	var t := brand_team[i]
	for u in _units_in_radius(at, float(d.get("blast", 60.0))):
		if team[u] != t and alive[u] == 1:
			_damage(u, float(d.get("blast_damage", 40.0)) * spells.power(t))
			_afflict(u, float(d.get("burn", 8.0)) * (1.0 + spells.value(t, "burn")), 4.0, true)
	fx_events.append({"spell": &"impact", "pos": at, "hit": true, "axe": false, "burst": float(d.get("blast", 60.0)),
			"poison": true, "fire": true})


## A fallen demon bursts into flames: enemies around it catch fire (no direct damage, so no chain).
func _hellfire_blast(i: int) -> void:
	var at := Vector2(px[i], py[i])
	for u in _units_in_radius(at, _p_blast_radius):
		if team[u] != team[i]:
			_afflict(u, _p_blast_burn, _p_blast_time, true)
	fx_events.append({"spell": &"impact", "pos": at, "hit": true, "axe": false, "burst": _p_blast_radius,
			"poison": true, "fire": true})


func _spawn_arrow(from: int, to: int) -> void:
	var sx := px[from]
	var sy := py[from] - 20.0
	# lead the target a little and scatter: arrows can miss
	var ex := px[to] + rng.randf_range(-10, 10)
	var ey := py[to] + rng.randf_range(-8, 8)
	var dist := Vector2(ex - sx, ey - sy).length()
	pr_sx.append(sx)
	pr_sy.append(sy)
	pr_ex.append(ex)
	pr_ey.append(ey)
	pr_t.append(0.0)
	pr_dur.append(maxf(dist / k_proj_speed[kind[from]], 0.15))
	pr_dmg.append(k_dmg[kind[from]] * _height_bonus(from, to) * _frenzy(from) * _out(from, to))
	pr_target.append(to)
	pr_kind.append(kind[from])
	pr_team.append(team[from])
	pr_src.append(from)
	if k_smoke[kind[from]] == 1:
		fx_events.append({"spell": &"smoke", "pos": Vector2(sx + (-14.0 if facing_left[from] == 1 else 14.0), sy - 4.0)})
	proj_count += 1
	if k_machine[kind[from]] == 1:
		snd_machines += 1
	else:
		snd_shots += 1


func _update_projectiles() -> void:
	var i := 0
	while i < proj_count:
		pr_t[i] += TICK
		if pr_t[i] >= pr_dur[i]:
			var j := pr_target[i]
			var hit := false
			if j >= 0 and alive[j] == 1:
				var dx := px[j] - pr_ex[i]
				var dy := py[j] - pr_ey[i]
				var r := k_radius[kind[j]] + 6.0
				var cover := false
				if terrain != null and k_fly[kind[j]] == 0:
					var tj := terrain.at(px[j], py[j])
					cover = (tj == BattleTerrain.FOREST and rng.randf() < BattleTerrain.FOREST_COVER) \
							or (tj == BattleTerrain.RAMPART and rng.randf() < BattleTerrain.RAMPART_COVER)
				if dx * dx + dy * dy <= r * r and not cover:
					_ranged_src = pr_src[i]
					_damage(j, pr_dmg[i] * (1.0 + (msl_v[j] if msl_t[j] > 0.0 else 0.0)))
					_ranged_src = -2
					_poison(j, pr_kind[i])
					hit = true
			var burst := k_splash[pr_kind[i]]
			if burst > 0.0:   # a bursting bolt: every enemy around the point of impact (grid of this tick)
				for u in _units_in_radius(Vector2(pr_ex[i], pr_ey[i]), burst):
					if team[u] != pr_team[i] and u != j:
						_damage(u, pr_dmg[i] * k_splash_dmg[pr_kind[i]])
						_poison(u, pr_kind[i])
			fx_events.append({"spell": &"impact", "pos": Vector2(pr_ex[i], pr_ey[i] - (14.0 if hit else 0.0)),
					"hit": hit, "axe": k_axe[pr_kind[i]] == 1, "burst": burst, "poison": k_poison[pr_kind[i]] > 0.0,
					"fire": k_fire[pr_kind[i]] == 1})
			_remove_projectile(i)
			continue
		i += 1


func _remove_projectile(i: int) -> void:
	var last := proj_count - 1
	pr_sx[i] = pr_sx[last]
	pr_sx.resize(last)
	pr_sy[i] = pr_sy[last]
	pr_sy.resize(last)
	pr_ex[i] = pr_ex[last]
	pr_ex.resize(last)
	pr_ey[i] = pr_ey[last]
	pr_ey.resize(last)
	pr_t[i] = pr_t[last]
	pr_t.resize(last)
	pr_dur[i] = pr_dur[last]
	pr_dur.resize(last)
	pr_dmg[i] = pr_dmg[last]
	pr_dmg.resize(last)
	pr_target[i] = pr_target[last]
	pr_target.resize(last)
	pr_kind[i] = pr_kind[last]
	pr_team[i] = pr_team[last]
	pr_team.resize(last)
	pr_src[i] = pr_src[last]
	pr_src.resize(last)
	pr_kind.resize(last)
	proj_count = last


func _update_winner() -> void:
	if alive_count[0] <= 0 and alive_count[1] <= 0:
		winner = 2
	elif alive_count[1] <= 0:
		winner = 0
	elif alive_count[0] <= 0:
		winner = 1


## Living soldiers of a team by unit type name ({"knight": 12, ...}).
func survivors(of_team: int) -> Dictionary:
	var out := {}
	for i in count:
		if alive[i] == 1 and orig_team[i] == of_team and k_structure[kind[i]] == 0:
			var k := kind_names[kind[i]]
			out[k] = int(out.get(k, 0)) + 1
	return out
