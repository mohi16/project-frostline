class_name HeadlessRun
extends RefCounted
## Headless economy simulation (spec 15 steps 1 and 2, spec 16.3): the real level, data and rules without
## rendering or physics. A scripted manual player decides where to walk; it moves in straight lines
## at player speed x Simulation.movement_multiplier (terrain and weather), with no collisions. The
## game's own ExposureSensor and InteractionComponent run every 1/60 s and the simulation ticks at
## its own rate, exactly as in the game. Same seed and policy give the same result.
## shortcut: straight-line travel ignores trees and rocks; Phase 7B calibrates it against the
## physics bot's measured round trips (ECONOMY.md calibration log).

enum Policy {
	## Builds every plot in order, keeps the fire fuelled, and during the Cold Surge warning builds the
	## reserve campfires and stocks the surge fuel reserve first.
	PREPARES,
	## The same player who never reacts to the warning: keeps building and expanding as usual, but
	## skips the reserve campfires (the surge preparation the warning recommends) until the surge
	## has passed, and keeps only the ordinary fuel reserve.
	IGNORES_WARNING,
	## Phase 9 archetypes (spec 15 step 2).
	## PREPARES at a slower walk (CASUAL_SPEED): a player who wanders and takes their time.
	CASUAL,
	## Never fuels anything and ignores the warning: relies on the campsite stove (spec 14 no death spirals).
	IGNORES_HEATING,
	## PREPARES, but once the shelter stands keeps storage wood at STOCKPILE_SHARE of its capacity first.
	STOCKPILES,
	## Phase 9B. PREPARES, but lets the workers gather: takes materials from storage whenever it has
	## them, and waits by a fire instead of gathering when nothing is open to build.
	AUTOMATION_HEAVY,
	## Phase 9B. PREPARES, but builds housing first and stores food only to make the next rescue
	## possible, never a reserve to eat from (spec 14: no death spirals).
	OVER_RECRUITS,
}

const POLICY_NAMES: Dictionary[Policy, String] = {
	Policy.PREPARES: "prepares", Policy.IGNORES_WARNING: "ignores_warning", Policy.CASUAL: "casual",
	Policy.IGNORES_HEATING: "ignores_heating", Policy.STOCKPILES: "stockpiles",
	Policy.AUTOMATION_HEAVY: "automation_heavy", Policy.OVER_RECRUITS: "over_recruits",
}
const CASUAL_SPEED: float = 0.7
const STOCKPILE_SHARE: float = 0.75
## Warnings (spec 15 step 2) when a share of the run's ticks crosses these.
const PERSISTENT_SHARE: float = 0.25
const BOTTLENECK_SHARE: float = 0.1
const LOW_UTILIZATION: float = 0.5
## P2: a stretch this long without meaningful progress is listed in the report.
const LONG_GAP_SECONDS: float = 120.0
## The plot that concludes Region 1 (P3B); its time is the region's completion time (P6).
const REGION_GOAL: String = "bld_pass_waystation"
## Only what storage feeds (fuel, eating) can run short; stone goes straight into plots.
const SHORTAGE_RESOURCES: Array[String] = ["wood", "food"]
## Every player keeps the settlement fed (the HUD warns when food runs out): below FOOD_LOW_MINUTES of
## eating in storage they forage or fish until FOOD_TARGET_MINUTES are stored.
const FOOD_LOW_MINUTES: float = 1.0
const FOOD_TARGET_MINUTES: float = 3.0

## Loaded at setup, not preloaded: a preload compiles the game scripts while this tool script is
## parsed, before the Sim autoload exists when run from the command line.
const MAIN_SCENE_PATH: String = "res://game/world/main.tscn"
const PHYSICS_HZ: int = 60
const REACH_MARGIN: float = 0.5
## Distance past the wanted tree or rock, away from the one the tool targets instead, to walk to.
const CLOSE_REACH: float = 1.0
## Leftover logs or fragments are fetched only if at most this much farther than the nearest standing
## node (about what felling a tree costs in walking time).
const DROP_DETOUR: float = 10.0
const COLD_THRESHOLD: float = 35.0
const WARM_ENOUGH: float = 95.0
const SAMPLE_SECONDS: float = 10.0
const MAX_VIOLATIONS: int = 20
const RESOURCES: Array[String] = ["wood", "stone", "food", "planks", "iron"]
const RESERVE_FIRES: Array[String] = ["bld_reserve_fire_north", "bld_reserve_fire_south", "bld_reserve_fire_west"]
## Tutorial steps from which the scripted players also build the new areas' plots (P3): before that
## they follow the objective's main chain, as a player reading the goals does.
## P3: nodes that pay off with upgraded tools; the scripted players chop and mine ordinary ones first.
const ADVANCED_NODES: Array[String] = ["old_pine", "iron_vein"]
const EXPLORING_STEPS: Array[String] = ["survive_surge", "build_geothermal", "build_fishing_station", "reclaim_pass", ""]
## The find the geothermal station needs (P4); explorers fetch it first.
const REGULATOR: String = "geothermal_regulator"
## The plots the objectives lead through (Region 1 before P3). Like a player following the goals, the
## scripted players build these first and the new areas' plots (P3) when none of these is open.
const CORE_SITES: Array[String] = ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_geothermal", "bld_relay_1", "bld_relay_2",
	"bld_relay_3", "bld_reserve_fire_north", "bld_reserve_fire_south", "bld_reserve_fire_west", "bld_lumber_camp", "bld_fishing_station",
	"bld_outpost_north", "bld_outpost_south"]
## Sound-making presentation nodes. Removed: the runner needs rules, not sound, and a cue still
## playing when the run quits is reported as a leaked playback.
const SOUND_NODES: Array[String] = ["Feedback", "HarvestFeedback", "WeatherAudio", "Music"]
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE

## Totals and milestones, filled while running.
var summary: Dictionary = {}
## One row every SAMPLE_SECONDS of game time.
var samples: Array[Dictionary] = []
## Broken invariants (empty = all held every tick).
var violations: Array[String] = []

var _policy: Policy
## P2: also empty revealed supply caches (off by default, so the balance-check archetypes are unchanged).
var loot_caches: bool = false
var _main: Node3D
var _player: CharacterBody3D
var _sensor: ExposureSensor
var _interaction: InteractionComponent
var _harvest: HarvestComponent
var _scheduler: TaskScheduler
## Set by _gather_step for this step: hold the tool (chopping or mining).
var _tool_held: bool = false
var _sim: Simulation
var _balance: Balance
var _step: int = 0
var _warming: bool = false
var _refueling: bool = false
## Carrying fuel wood home: keeps going until it is unloaded, even if a slot frees up on the way
## (passing a plot takes materials), instead of turning back for one more log.
var _hauling_home: bool = false
var _feeding: bool = false
var _warming_seconds: float = 0.0
var _completed: Dictionary = {}
var _first_resource: float = -1.0
var _surge: Dictionary = {}
var _heating_total: Dictionary = {}
var _construction_total: Dictionary = {}
var _warm_shelter_s: float = -1.0
var _first_cache_s: float = -1.0
## Wood produced and burned for heat up to the moment geothermal was finished (spec 14 check).
var _pre_geothermal: Dictionary = {}
## Heat consumers working and zones heated when the surge was announced; recovery waits for all.
var _pre_surge_buildings: Array[String] = []
var _pre_surge_zones: Array[String] = []
var _recovery_s: float = -1.0
var _probe_progress: float = 0.0
var _first_survivor_s: float = -1.0
var _first_worker_s: float = -1.0
## Per-tick economy counters (spec 15 step 2).
var _ticks: int = 0
var _zero_ticks: Dictionary = {}
var _full_ticks: Dictionary = {}
var _stored_sum: Dictionary = {}
var _heat_short_ticks: int = 0
var _food_short_ticks: int = 0
var _employed_ticks: int = 0
var _working_ticks: int = 0
## P2 (FB-20): stretches with no meaningful achievable objective, {from_s, to_s, seconds, cause}.
var _bottlenecks: Array[Dictionary] = []
var _open_bottleneck: Dictionary = {}
## P2: meaningful progress, {t, what}: a building finished, a survivor rescued, a cache emptied, a surge survived.
var _progress_events: Array[Dictionary] = []
var _rescued_seen: int = 0
var _open_caches_seen: Array[String] = []
var _surge_end_seen: bool = false
## P2: tree depletion near the camp: fewest standing trees, farthest nearest standing tree from the depot.
var _fewest_standing_trees: int = -1
var _farthest_nearest_tree_m: float = 0.0


## Loads the level under parent with a fresh simulation and stops the real-time tick.
func setup(parent: Node, policy: Policy) -> void:
	_policy = policy
	Sim.reset()
	Sim.set_process(false)
	_sim = Sim.simulation
	_balance = Sim.balance
	_main = (load(MAIN_SCENE_PATH) as PackedScene).instantiate()
	parent.add_child(_main)
	for node_name: String in SOUND_NODES:
		_main.get_node(node_name).free()
	_player = _main.get_node("Player")
	# The runner moves the body and steps sensor and interaction itself.
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_sensor = _player.get_node("ExposureSensor")
	_interaction = _player.get_node("InteractionComponent")
	_harvest = _player.get_node("HarvestComponent")
	_interaction.storage_opens_panel = false
	_interaction.takes_salvage = loot_caches
	# Workers step with the runner's clock, not the engine's.
	_scheduler = _main.get_node("TaskScheduler")
	_scheduler.manual_step = true
	_sim.construction.site_completed.connect(func(site_id: String) -> void: _completed[site_id] = _seconds())
	_sim.cold_surge.warned.connect(_on_surge_warned)
	_sim.cold_surge.started.connect(_on_surge_started)
	_sim.discoveries.revealed.connect(func(discovery_id: String) -> void:
		if _first_cache_s < 0.0 and discovery_id.begins_with("cache"):
			_first_cache_s = _seconds())
	_sim.cold_surge.ended.connect(_on_surge_ended)
	_sim.ledger.consumed.connect(func(inventory: String, resource_id: String, amount: int) -> void:
		if inventory == STORAGE and resource_id == Population.FOOD:
			return # eaten, not burned (Phase 8A)
		if inventory == Processing.INVENTORY:
			return # sawn into planks (P3B), neither heating nor construction
		var totals: Dictionary = _heating_total if inventory == STORAGE else _construction_total
		totals[resource_id] = totals.get(resource_id, 0) + amount)


## Plays the given game seconds.
func run(seconds: float) -> void:
	var dt: float = 1.0 / PHYSICS_HZ
	@warning_ignore("integer_division") # 60 physics steps per second over a 10 Hz tick = 6
	var steps_per_tick: int = PHYSICS_HZ / _balance.sim_tick_rate_hz
	var sample_steps: int = roundi(SAMPLE_SECONDS * PHYSICS_HZ)
	for i: int in roundi(seconds * PHYSICS_HZ):
		_tool_held = false
		_decide(dt)
		_sensor._physics_process(dt)
		# The scripted player wants every interaction: holds interact, lets go when a held one ends,
		# and uses storage's quick step rather than its panel.
		_interaction.step(dt, not _interaction.awaiting_release, false, false)
		# The relaxed player: holds the tool at trees and rocks, never taps for timing bonuses.
		_harvest.step(dt, _tool_held, false)
		_scheduler.step(dt)
		_step += 1
		if _first_resource < 0.0 and _sim.ledger.get_inventory_total(PLAYER) > 0:
			_first_resource = _seconds()
		if _step % steps_per_tick == 0:
			_sim.tick()
			_check_invariants()
			_track_milestones()
			_track_economy()
		if _step % sample_steps == 0:
			samples.append(_sample())
			_track_objectives()
	_close_bottleneck()
	_summarize()


## Frees the level and hands the tick back to the Sim autoload with a fresh game.
## The callbacks connected in setup keep this run alive through the old simulation, so references
## are dropped here to break that cycle.
func teardown() -> void:
	_main.free()
	_main = null
	_player = null
	_sensor = null
	_interaction = null
	_harvest = null
	_scheduler = null
	_sim = null
	Sim.reset()
	Sim.set_process(true)


static func policy_name(policy: Policy) -> String:
	return POLICY_NAMES[policy]


## The policy with that name, or PREPARES.
static func policy_named(policy_id: String) -> Policy:
	for policy: Policy in POLICY_NAMES:
		if POLICY_NAMES[policy] == policy_id:
			return policy
	return Policy.PREPARES


func _ignores_warning() -> bool:
	return _policy == Policy.IGNORES_WARNING or _policy == Policy.IGNORES_HEATING


func _decide(dt: float) -> void:
	# P4: after the tutorial chain, a goal-following player also explores (searches salvage sites).
	_interaction.takes_salvage = loot_caches or _exploring()
	_make_room()
	if _shelter_step(dt) or _warm_up_step(dt) or _prepare_step(dt) or _fuel_step(dt) or _food_step(dt) or _rescue_step(dt) or _equip_step(dt) or _loot_step(dt) or _stockpile_step(dt):
		return
	var active: Array[String] = _sim.construction.get_active_sites()
	if _ignores_warning() and not _surge.has("ended_s"):
		active.assign(active.filter(func(site_id: String) -> bool: return not RESERVE_FIRES.has(site_id)))
	# Like a player following the goals: a workplace waits until a settler is free to work there.
	var idle_settlers: int = _sim.population.get_population() - _sim.workforce.get_workers().size()
	active.assign(active.filter(func(site_id: String) -> bool: return idle_settlers > 0 or _sim.construction.get_def(site_id).worker_slots == 0))
	if _policy == Policy.OVER_RECRUITS:
		var housing: Array[String] = active.filter(func(site_id: String) -> bool: return _sim.construction.get_def(site_id).housing > 0)
		if not housing.is_empty():
			active.assign(housing)
	var core: Array[String] = active.filter(func(site_id: String) -> bool: return CORE_SITES.has(site_id))
	if not core.is_empty() or not EXPLORING_STEPS.has(Tutorial.current_step(_sim)):
		active = core
	if not active.is_empty():
		# Like a player: sustainable heat first once it opens, then the workshop (upgrades), then plots in id order.
		var target: String = active[0]
		for first: String in ["bld_workshop", "bld_geothermal"]:
			if active.has(first):
				target = first
		# Area plots (after the main chain): deliver what is carried first; storage keeps it in the
		# pack while a plot needs it, so working elsewhere would stall.
		var carried_for: String = _site_needing_carried(target)
		if not CORE_SITES.has(target) and active.has(carried_for):
			target = carried_for
		_build_step(target, dt)
	elif _policy == Policy.AUTOMATION_HEAVY:
		_go_to_heat(dt)
	elif _sim.ledger.get_free_capacity(PLAYER, "wood") > 0 and _sim.ledger.get_free_capacity(STORAGE, "wood") > 0:
		_gather_step("wood", dt)
	else:
		_go_to(_depot().global_position, _balance.deposit_range - REACH_MARGIN, dt)


func _storage_takes_carried() -> bool:
	for resource_id: String in _sim.ledger.get_resources(PLAYER):
		if _sim.ledger.get_amount(PLAYER, resource_id) > 0 and _sim.ledger.get_free_capacity(STORAGE, resource_id) >= ResourceLedger.MILLI_PER_UNIT:
			return true
	return false


## A pack filling up with what neither storage nor any open plot takes (storage full of wood or
## food): drop that load on the ground, as a player would from the backpack panel, instead of
## standing at storage or gathering one unit at a time.
func _make_room() -> void:
	if _sim.ledger.get_inventory_total(PLAYER) * 4 < _sim.ledger.get_total_capacity(PLAYER) * 3:
		return
	for resource_id: String in _sim.ledger.get_resources(PLAYER):
		var amount: int = _sim.ledger.get_amount(PLAYER, resource_id)
		if amount > 0 and not _plot_needs(resource_id) \
				and _sim.ledger.get_free_capacity(STORAGE, resource_id) < ResourceLedger.MILLI_PER_UNIT:
			StorageCommands.drop(resource_id, amount, _player)
			return


## Any player waits out a running surge by a fire.
func _shelter_step(dt: float) -> bool:
	if not _sim.cold_surge.active:
		return false
	_go_to_heat(dt)
	return true


func _warm_up_step(dt: float) -> bool:
	var warmth: float = _sim.survival.warmth
	if not _warming and warmth > COLD_THRESHOLD:
		return false
	_warming = warmth < WARM_ENOUGH
	if not _warming:
		return false
	_go_to_heat(dt)
	_warming_seconds += dt
	return true


func _food_step(dt: float) -> bool:
	if _policy == Policy.OVER_RECRUITS:
		return _rescue_food_step(dt)
	var per_minute: int = _sim.population.food_per_minute_milli()
	if per_minute <= 0:
		return false
	var stored: int = _sim.ledger.get_amount(STORAGE, Population.FOOD)
	var target: int = mini(roundi(per_minute * FOOD_TARGET_MINUTES), _sim.ledger.get_capacity(STORAGE, Population.FOOD))
	if stored < per_minute * FOOD_LOW_MINUTES:
		_feeding = true
	elif stored >= target:
		_feeding = false
	# A pack that (all but) finishes a plot is delivered first, while there is still food in storage.
	if not _feeding or (stored > 0 and _carries_plot_finish()):
		return false
	_haul(Population.FOOD, target, dt)
	return true


## Whether the pack holds all an open plot still needs, short of less than a unit of each resource.
func _carries_plot_finish() -> bool:
	for site_id: String in _sim.construction.get_active_sites():
		var covered: bool = true
		for resource_id: String in _sim.construction.get_def(site_id).cost_milli:
			covered = covered and _sim.construction.get_remaining(site_id, resource_id) \
					- _sim.ledger.get_amount(PLAYER, resource_id) < ResourceLedger.MILLI_PER_UNIT
		if covered:
			return true
	return false


## OVER_RECRUITS: food only while a freed survivor waits for it, and only as much as the rescue needs.
func _rescue_food_step(dt: float) -> bool:
	for node: Node in _main.get_tree().get_nodes_in_group(SurvivorSpot.GROUP):
		if _sim.population.rescue_blocker((node as SurvivorSpot).survivor_id) == Population.NO_FOOD:
			_haul(Population.FOOD, mini(_sim.population.rescue_food_needed(), _sim.ledger.get_capacity(STORAGE, Population.FOOD)), dt)
			return true
	return false


## Every player walks up to a survivor who can join now (the goal line asks for it).
func _rescue_step(dt: float) -> bool:
	for node: Node in _main.get_tree().get_nodes_in_group(SurvivorSpot.GROUP):
		var spot: SurvivorSpot = node
		if _sim.population.rescue_blocker(spot.survivor_id).is_empty():
			_go_to(spot.global_position, _balance.rescue_range - REACH_MARGIN, dt)
			return true
	return false


## P5: an upgrade that can be made now is made at the workshop (walks there, then the command).
func _equip_step(dt: float) -> bool:
	# Upgrades come after the camp's heat: the geothermal station first, like the goal recommendation.
	if _sim.cold_surge.warning or not _sim.construction.is_building_complete(Equipment.WORKSHOP) \
			or _sim.construction.get_state("bld_geothermal") != ConstructionLedger.COMPLETE:
		return false
	for def: EquipmentDef in Equipment.DEFS:
		var reason: String = _sim.equipment.blocker(def.id)
		if reason.is_empty():
			var workshop: Node3D = _site("bld_workshop")
			if _distance(workshop.global_position) > _balance.site_range:
				_go_to(workshop.global_position, _balance.site_range - REACH_MARGIN, dt)
			else:
				_sim.equipment.make(def.id)
			return true
		if reason != Equipment.REASON_MATERIALS:
			continue
		# Gathers what the upgrade lacks into storage; planks come from the sawmill, not by hand. Storage
		# keeps in the pack what an open plot needs, so plots come first for a shared material.
		for resource_id: String in def.cost_milli:
			var short: int = def.cost_milli[resource_id] - _sim.equipment.spare(resource_id)
			var target: int = _sim.ledger.get_amount(STORAGE, resource_id) + short
			if short > 0 and _nearest_gatherable(resource_id) != null and target <= _sim.ledger.get_capacity(STORAGE, resource_id) \
					and not _plot_needs(resource_id):
				_haul(resource_id, target, dt)
				return true
	return false


## With loot_caches: walk to the nearest revealed cache with loot while the backpack has room for it.
func _exploring() -> bool:
	return EXPLORING_STEPS.has(Tutorial.current_step(_sim))


func _loot_step(dt: float) -> bool:
	if not loot_caches and not _exploring():
		return false
	var best: Vector3 = Vector3.INF
	var reach: float = _balance.cache_pickup_range
	if not loot_caches:
		# A goal-following explorer builds open plots first, and fetches the geothermal regulator before other ruins.
		if _sim.construction.get_active_sites().any(func(site_id: String) -> bool: return CORE_SITES.has(site_id)):
			return false
		for cache_id: String in _sim.discoveries.get_open_caches():
			if _sim.discoveries.is_salvage(cache_id) and _sim.discoveries.has_unfound(cache_id) \
					and _sim.discoveries.get_cache_def(cache_id).finds.has(REGULATOR):
				var at_lab: Vector2 = _sim.discoveries.get_cache_position(cache_id)
				_go_to(Vector3(at_lab.x, 0.0, at_lab.y), _balance.salvage_reach - REACH_MARGIN, dt)
				return true
	for cache_id: String in _sim.discoveries.get_open_caches():
		var room: bool = false
		for resource_id: String in _sim.discoveries.get_cache_resources(cache_id):
			# The pickup rule: a whole unit of room in the pack, and somewhere for it to go (a plot or storage).
			room = room or (_sim.ledger.get_free_capacity(PLAYER, resource_id) >= ResourceLedger.MILLI_PER_UNIT \
					and _sim.construction.get_outstanding(resource_id) - _sim.ledger.get_amount(PLAYER, resource_id) \
					+ _sim.ledger.get_free_capacity(STORAGE, resource_id) >= ResourceLedger.MILLI_PER_UNIT)
		if not room:
			continue
		var at: Vector2 = _sim.discoveries.get_cache_position(cache_id)
		var point: Vector3 = Vector3(at.x, 0.0, at.y)
		if best == Vector3.INF or _distance(point) < _distance(best):
			best = point
			reach = _balance.salvage_reach if _sim.discoveries.is_salvage(cache_id) else _balance.cache_pickup_range
	if best == Vector3.INF:
		return false
	_go_to(best, reach - REACH_MARGIN, dt)
	return true


## STOCKPILES only: once the shelter stands, tops storage wood up to STOCKPILE_SHARE of its capacity
## before building on. Wood a plot needs stays in the pack (storage step), so it is delivered first.
func _stockpile_step(dt: float) -> bool:
	if _policy != Policy.STOCKPILES or not _sim.construction.is_building_complete("basic_shelter") \
			or not _site_needing_carried().is_empty():
		return false
	var target: int = roundi(_sim.ledger.get_capacity(STORAGE, "wood") * STOCKPILE_SHARE)
	if _sim.ledger.get_amount(STORAGE, "wood") >= target and not _hauling_home:
		return false
	_haul("wood", target, dt)
	return true


## Preparing players only: during the warning, reserve campfires first, then the surge fuel reserve.
func _prepare_step(dt: float) -> bool:
	if _ignores_warning() or not _sim.cold_surge.warning:
		return false
	for site_id: String in RESERVE_FIRES:
		if _sim.construction.get_state(site_id) == ConstructionLedger.ACTIVE:
			_build_step(site_id, dt)
			return true
	if _sim.ledger.get_amount(STORAGE, "wood") < _balance.surge_fuel_reserve_milli:
		_haul("wood", _balance.surge_fuel_reserve_milli, dt)
		return true
	return false


## Keeps the fire fuelled: below half the reserve, fetch wood until the reserve is full.
func _fuel_step(dt: float) -> bool:
	if not _sim.heat.is_fuel("wood") or _policy == Policy.IGNORES_HEATING:
		return false
	var reserve: int = _balance.fuel_reserve_milli if _ignores_warning() else _sim.fuel_reserve_milli("wood")
	var stored: int = _sim.ledger.get_amount(STORAGE, "wood")
	if stored < reserve * 0.5:
		_refueling = true
	elif stored >= reserve:
		_refueling = false
	if not _refueling:
		return false
	_haul("wood", reserve, dt)
	return true


func _haul(resource_id: String, target_milli: int, dt: float) -> void:
	var missing: int = target_milli - _sim.ledger.get_amount(STORAGE, resource_id)
	var carried: int = _sim.ledger.get_amount(PLAYER, resource_id)
	var full: bool = _sim.ledger.get_free_capacity(PLAYER, resource_id) == 0
	var site_id: String = _site_needing_carried()
	if full and carried == 0 and not site_id.is_empty():
		# A pack full of materials storage keeps for construction: deliver them to make room.
		_go_to(_site(site_id).global_position, _balance.site_range - REACH_MARGIN, dt)
	elif carried >= missing or full or _interaction.action == InteractionComponent.Action.STORAGE or (_hauling_home and carried > 0):
		# Stays while storage is still unloading, not just for the first unit.
		_hauling_home = carried > 0
		_go_to(_depot().global_position, _balance.deposit_range - REACH_MARGIN, dt)
	else:
		_hauling_home = false
		_gather_step(resource_id, dt)


## What storage can hand out for construction: everything above the fuel reserve.
func _storage_spare(resource_id: String) -> int:
	var reserve: int = _sim.fuel_reserve_milli(resource_id) if _sim.heat.is_fuel(resource_id) else 0
	return _sim.ledger.get_amount(STORAGE, resource_id) - reserve


## An active site that needs something the player carries, or "".
func _plot_needs(resource_id: String) -> bool:
	return _sim.construction.get_active_sites().any(func(site_id: String) -> bool: return _sim.construction.get_remaining(site_id, resource_id) > 0)


## The first open plot that needs something in the pack; `preferred` first when it does.
func _site_needing_carried(preferred: String = "") -> String:
	var sites: Array[String] = _sim.construction.get_active_sites()
	if sites.has(preferred):
		sites.erase(preferred)
		sites.push_front(preferred)
	for site_id: String in sites:
		for resource_id: String in _sim.ledger.get_resources(PLAYER):
			if _sim.construction.get_remaining(site_id, resource_id) > 0 and _sim.ledger.get_amount(PLAYER, resource_id) > 0:
				return site_id
	return ""


func _build_step(site_id: String, dt: float) -> void:
	var def: BuildingDef = _sim.construction.get_def(site_id)
	var lacking: String = ""
	var carries_needed: bool = false
	var keys: Array[String] = Array(def.cost_milli.keys(), TYPE_STRING, &"", null)
	keys.sort()
	for resource_id: String in keys:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		var carried: int = _sim.ledger.get_amount(PLAYER, resource_id)
		carries_needed = carries_needed or (remaining > 0 and carried > 0)
		if lacking.is_empty() and remaining - carried > 0:
			lacking = resource_id
	var at_site: bool = _distance(_site(site_id).global_position) <= _balance.site_range
	# Pieces come in whole units: less room than one means the pack is full for gathering.
	var can_gather: bool = not lacking.is_empty() and _sim.ledger.get_free_capacity(PLAYER, lacking) >= ResourceLedger.MILLI_PER_UNIT
	if carries_needed and (at_site or not can_gather):
		# Once there, stay until everything carried that the site needs is delivered.
		_go_to(_site(site_id).global_position, _balance.site_range - REACH_MARGIN, dt)
	elif can_gather and _storage_spare(lacking) >= ResourceLedger.MILLI_PER_UNIT \
			and (_policy == Policy.AUTOMATION_HEAVY or _nearest_gatherable(lacking) == null):
		# Storage hands out what construction needs above the fuel reserve: the workers' output, and
		# what nobody gathers by hand (planks from the sawmill, P3B).
		_go_to(_depot().global_position, _balance.deposit_range - REACH_MARGIN, dt)
	elif can_gather and _nearest_gatherable(lacking) == null:
		# Nothing to gather and none in storage yet (planks): feed the sawmill with wood meanwhile.
		_gather_step("wood", dt)
	elif can_gather and _interaction.action != InteractionComponent.Action.STORAGE:
		_gather_step(lacking, dt)
	else:
		# Backpack full of something else: unload it at storage, or, when storage is full, deliver it
		# to a plot that needs it.
		var elsewhere: String = "" if _storage_takes_carried() else _site_needing_carried()
		if not elsewhere.is_empty():
			_go_to(_site(elsewhere).global_position, _balance.site_range - REACH_MARGIN, dt)
		else:
			_go_to(_depot().global_position, _balance.deposit_range - REACH_MARGIN, dt)


## Picks up logs or fragments of the resource first, else walks to the nearest node and, at a tree
## or rock, holds the tool.
func _gather_step(resource_id: String, dt: float) -> void:
	var drop: String = _nearest_drop(resource_id)
	var best: GatherNode = _nearest_gatherable(resource_id)
	if not drop.is_empty() and (best == null or _distance(_drop_point(drop)) <= _distance(best.global_position) + DROP_DETOUR):
		_go_to(_drop_point(drop), _balance.drop_pickup_range - REACH_MARGIN, dt)
		return
	if best != null:
		_approach(best, dt)
		_tool_held = best.needs_tool() and _harvest.target == best


## Walks into reach of a node; for tree/rock nodes keeps closing in until it is the tool's target
## (the tool strikes the nearest node, and chopping a neighbouring tree would collect its logs).
func _approach(node: GatherNode, dt: float) -> void:
	var other: GatherNode = _harvest.target
	if node.needs_tool() and other != null and other != node:
		# Another tree or rock is the target: step round to the side of the wanted one facing away from it.
		var away: Vector3 = node.global_position - other.global_position
		away.y = 0.0
		_go_to(node.global_position + away.normalized() * CLOSE_REACH, 0.05, dt)
	else:
		_go_to(node.global_position, _balance.gather_range - REACH_MARGIN, dt)


func _go_to_heat(dt: float) -> void:
	var best: HeatSource = null
	for node: Node in _main.get_tree().get_nodes_in_group(HeatSource.GROUP):
		var source: HeatSource = node
		if source.is_active() and (best == null or source.distance_to(_player.global_position) < best.distance_to(_player.global_position)):
			best = source
	_go_to(best.global_position, best.def.near_radius - REACH_MARGIN, dt)


## Straight-line walk at player speed x movement multiplier (spec 16.3 travel model).
func _go_to(point: Vector3, stop_distance: float, dt: float) -> void:
	var from: Vector3 = _player.global_position
	var offset: Vector2 = Vector2(point.x - from.x, point.z - from.z)
	var distance: float = offset.length()
	if distance <= stop_distance:
		return
	var speed: float = _balance.player_move_speed * _sim.player_movement_multiplier(Vector2(from.x, from.z)) \
		* (CASUAL_SPEED if _policy == Policy.CASUAL else 1.0)
	var step: float = minf(speed * dt, distance - stop_distance)
	var move: Vector2 = offset / distance * step
	_player.global_position = Vector3(from.x + move.x, from.y, from.z + move.y)


func _check_invariants() -> void:
	var ledger: ResourceLedger = _sim.ledger
	for resource_id: String in RESOURCES:
		var expected: int = ledger.starting_stock.get(resource_id, 0) + ledger.total_produced.get(resource_id, 0) \
			- ledger.total_consumed.get(resource_id, 0) - ledger.total_lost.get(resource_id, 0)
		if ledger.get_resource_total(resource_id) != expected:
			_violation("conservation %s: %d held, %d expected" % [resource_id, ledger.get_resource_total(resource_id), expected])
		if ledger.get_amount(STORAGE, resource_id) > ledger.get_capacity(STORAGE, resource_id):
			_violation("storage over capacity: " + resource_id)
		for inventory_id: String in [PLAYER, STORAGE]:
			if ledger.get_amount(inventory_id, resource_id) < 0:
				_violation("negative %s in %s" % [resource_id, inventory_id])
	if ledger.get_inventory_total(PLAYER) > ledger.get_total_capacity(PLAYER):
		_violation("backpack over capacity")
	for site_id: String in _sim.construction.get_active_sites():
		var def: BuildingDef = _sim.construction.get_def(site_id)
		for resource_id: String in def.cost_milli:
			if _sim.construction.get_delivered(site_id, resource_id) > def.cost_milli[resource_id]:
				_violation("over-delivered %s to %s" % [resource_id, site_id])


func _violation(text: String) -> void:
	if violations.size() < MAX_VIOLATIONS:
		violations.append("%.1fs: %s" % [_seconds(), text])


func _sample() -> Dictionary:
	var flows: FlowTracker = _sim.flows
	var row: Dictionary = {
		"t": snappedf(_seconds(), 0.1),
		"weather": _sim.weather.state.id,
		"surge": "surge" if _sim.cold_surge.active else ("warning" if _sim.cold_surge.warning else "calm"),
		"warmth": snappedf(_sim.survival.warmth, 0.1),
		"health": snappedf(_sim.survival.health, 0.1),
		"heat_demand": snappedf(_sim.heat.demand, 0.01),
		"heat_capacity": snappedf(_sim.heat.capacity, 0.01),
		"heat_output": snappedf(_sim.heat.output, 0.01),
		"carried": _sim.ledger.get_inventory_total(PLAYER),
		"options": " ".join(meaningful_options()),
		"found": " ".join(_sim.discoveries.get_found()),
		"x": snappedf(_player.global_position.x, 0.1),
		"z": snappedf(_player.global_position.z, 0.1),
	}
	for resource_id: String in RESOURCES:
		row[resource_id + "_stored"] = _sim.ledger.get_amount(STORAGE, resource_id)
		row[resource_id + "_production_per_min"] = flows.per_minute(FlowTracker.PRODUCTION, resource_id)
		row[resource_id + "_construction_per_min"] = flows.per_minute(FlowTracker.CONSTRUCTION, resource_id)
		row[resource_id + "_heating_per_min"] = flows.per_minute(FlowTracker.HEATING, resource_id)
		row[resource_id + "_net_per_min"] = flows.net_per_minute(resource_id)
	return row


# Pre-surge production = what worked when the surge was announced (spec 14 check 5).
func _on_surge_warned() -> void:
	_surge["warned_s"] = _seconds()
	_pre_surge_buildings = _working_buildings()
	_pre_surge_zones = _heated_zones()


func _on_surge_started() -> void:
	_surge["started_s"] = _seconds()


func _on_surge_ended() -> void:
	_surge["ended_s"] = _seconds()
	_surge["frozen_buildings"] = _sim.cold_surge.affected_buildings.duplicate()
	_surge["lost_zones"] = _sim.cold_surge.affected_zones.duplicate()


func _track_milestones() -> void:
	var ledger: ResourceLedger = _sim.ledger
	if _warm_shelter_s < 0.0:
		for site_id: String in _working_buildings():
			if _sim.construction.get_def(site_id).shelter_radius > 0.0:
				_warm_shelter_s = _seconds()
	if _pre_geothermal.is_empty() and _sim.construction.is_building_complete("geothermal_station"):
		_pre_geothermal = _wood_income_snapshot()
	if _surge.has("ended_s") and _recovery_s < 0.0 and not _sim.cold_surge.active:
		var working: Array[String] = _working_buildings()
		var heated: Array[String] = _heated_zones()
		var recovered: bool = true
		for site_id: String in _pre_surge_buildings:
			recovered = recovered and working.has(site_id)
		for zone_id: String in _pre_surge_zones:
			recovered = recovered and heated.has(zone_id)
		if recovered:
			_recovery_s = _seconds() - float(_surge["ended_s"])


## P2 (FB-20), every sample: is there something meaningful the player can achieve now? If not, why
## not (the bottleneck's cause). Also records meaningful progress and tree depletion near the camp.
func _track_objectives() -> void:
	var options: Array[String] = meaningful_options()
	var cause: String = "" if not options.is_empty() else bottleneck_cause()
	if cause != String(_open_bottleneck.get("cause", "")):
		_close_bottleneck()
		if not cause.is_empty():
			_open_bottleneck = {"from_s": snappedf(_seconds(), 0.1), "cause": cause}
	for site_id: String in _sim.construction.get_completed_sites():
		if not _progress_events.any(func(event: Dictionary) -> bool: return event["what"] == "built " + site_id):
			_progress_events.append({"t": snappedf(_seconds(), 0.1), "what": "built " + site_id})
	if _sim.population.get_population() > _rescued_seen:
		_rescued_seen = _sim.population.get_population()
		_progress_events.append({"t": snappedf(_seconds(), 0.1), "what": "rescued settler %d" % _rescued_seen})
	var open_caches: Array[String] = _sim.discoveries.get_open_caches()
	for cache_id: String in _open_caches_seen:
		if not open_caches.has(cache_id):
			_progress_events.append({"t": snappedf(_seconds(), 0.1), "what": "emptied " + cache_id})
	_open_caches_seen = open_caches
	for equipment_id: String in _sim.equipment.get_owned():
		if not _progress_events.any(func(event: Dictionary) -> bool: return event["what"] == "made " + equipment_id):
			_progress_events.append({"t": snappedf(_seconds(), 0.1), "what": "made " + equipment_id})
	if _surge.has("ended_s") and not _surge_end_seen:
		_surge_end_seen = true
		_progress_events.append({"t": snappedf(float(_surge["ended_s"]), 0.1), "what": "survived the Cold Surge"})
	var standing: int = 0
	var nearest: float = INF
	var depot: Vector3 = _depot().global_position
	for node: Node in _main.get_tree().get_nodes_in_group(GatherNode.GROUP):
		var gather: GatherNode = node
		if gather.def.id == "tree" and _sim.resource_nodes.is_standing(gather.node_id):
			standing += 1
			nearest = minf(nearest, Vector2(gather.global_position.x - depot.x, gather.global_position.z - depot.z).length())
	_fewest_standing_trees = standing if _fewest_standing_trees < 0 else mini(_fewest_standing_trees, standing)
	if nearest != INF:
		_farthest_nearest_tree_m = maxf(_farthest_nearest_tree_m, nearest)


## What the player could meaningfully do now: build an open plot, rescue a freed survivor (missing
## food counts: food can be gathered; a missing bed counts only while a housing plot is open), empty
## a revealed cache. Gathering alone is not on the list: it only matters when it leads to one of these.
func meaningful_options() -> Array[String]:
	var options: Array[String] = []
	var housing_open: bool = false
	for site_id: String in _sim.construction.get_active_sites():
		options.append("build " + site_id)
		housing_open = housing_open or _sim.construction.get_def(site_id).housing > 0
	for node: Node in _main.get_tree().get_nodes_in_group(SurvivorSpot.GROUP):
		var survivor_id: String = (node as SurvivorSpot).survivor_id
		var blocker: String = _sim.population.rescue_blocker(survivor_id)
		if blocker.is_empty() or blocker == Population.NO_FOOD or (blocker == Population.NO_BED and housing_open):
			options.append("rescue " + survivor_id)
	for cache_id: String in _sim.discoveries.get_open_caches():
		options.append("loot " + cache_id)
	for def: EquipmentDef in Equipment.DEFS:
		var blocker: String = _sim.equipment.blocker(def.id)
		if blocker.is_empty() or (blocker == Equipment.REASON_MATERIALS and _materials_obtainable(def)):
			options.append("make " + def.id)
	return options


# Materials the player can gather or produce now (wood, stone, food; planks once the sawmill stands; iron).
func _materials_obtainable(def: EquipmentDef) -> bool:
	for resource_id: String in def.cost_milli:
		if resource_id == "planks" and not _sim.construction.is_building_complete("logging_outpost"):
			return false
	return true


## Why nothing meaningful is achievable: plots waiting for a Cold Surge, survivors waiting for a bed
## with no housing to build, or everything built (with what is still out there).
func bottleneck_cause() -> String:
	var surge_locked: int = 0
	var site_locked: int = 0
	var unbuilt: int = 0
	for node: Node in _main.get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if site.get_state() == ConstructionLedger.COMPLETE:
			continue
		unbuilt += 1
		if _sim.cold_surge.completed_count < site.requires_surges:
			surge_locked += 1
		elif not site.requires_site.is_empty() and _sim.construction.get_state(site.requires_site) != ConstructionLedger.COMPLETE:
			site_locked += 1
	if surge_locked > 0:
		return "waiting for a Cold Surge to end (%d plots locked)" % surge_locked
	if site_locked > 0:
		return "plots locked behind unbuilt plots (%d)" % site_locked
	var frozen: int = 0
	var bedless: int = 0
	for node: Node in _main.get_tree().get_nodes_in_group(SurvivorSpot.GROUP):
		var blocker: String = _sim.population.rescue_blocker((node as SurvivorSpot).survivor_id)
		frozen += 1 if blocker == Population.FROZEN else 0
		bedless += 1 if blocker == Population.NO_BED else 0
	if bedless > 0:
		return "survivors waiting for a bed, no housing to build (%d)" % bedless
	if unbuilt == 0:
		return "everything built (%d survivors still frozen out of reach)" % frozen if frozen > 0 else "everything built, nothing left to find"
	return "other"


func _close_bottleneck() -> void:
	if _open_bottleneck.is_empty():
		return
	_open_bottleneck["to_s"] = snappedf(_seconds(), 0.1)
	_open_bottleneck["seconds"] = snappedf(float(_open_bottleneck["to_s"]) - float(_open_bottleneck["from_s"]), 0.1)
	_bottlenecks.append(_open_bottleneck)
	_open_bottleneck = {}


## P2 report section: the bottlenecks, their total by cause, and the gaps between meaningful progress.
func progression_report() -> Dictionary:
	var by_cause: Dictionary = {}
	var total: float = 0.0
	var longest: float = 0.0
	for bottleneck: Dictionary in _bottlenecks:
		var cause: String = String(bottleneck["cause"]).get_slice(" (", 0)
		by_cause[cause] = snappedf(float(by_cause.get(cause, 0.0)) + float(bottleneck["seconds"]), 0.1)
		total += float(bottleneck["seconds"])
		longest = maxf(longest, float(bottleneck["seconds"]))
	var events: Array[Dictionary] = _progress_events.duplicate()
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
	var gaps: Array[Dictionary] = []
	var previous: float = 0.0
	var longest_gap: float = 0.0
	for event: Dictionary in events:
		var gap: float = float(event["t"]) - previous
		longest_gap = maxf(longest_gap, gap)
		if gap >= LONG_GAP_SECONDS:
			gaps.append({"from_s": snappedf(previous, 0.1), "to_s": event["t"], "seconds": snappedf(gap, 0.1), "ended_by": event["what"]})
		previous = float(event["t"])
	var tail: float = _seconds() - previous
	if tail >= LONG_GAP_SECONDS:
		gaps.append({"from_s": snappedf(previous, 0.1), "to_s": snappedf(_seconds(), 0.1), "seconds": snappedf(tail, 0.1), "ended_by": "(end of run)"})
	longest_gap = maxf(longest_gap, tail)
	var last_event_s: float = float(events[-1]["t"]) if not events.is_empty() else 0.0
	return {"no_objective_seconds": snappedf(total, 0.1), "no_objective_share": snappedf(total / maxf(_seconds(), 1.0), 0.001),
		"longest_bottleneck_s": snappedf(longest, 0.1), "by_cause_s": by_cause, "bottlenecks": _bottlenecks.duplicate(true),
		"progress_events": events, "last_progress_s": snappedf(last_event_s, 0.1), "longest_progress_gap_s": snappedf(longest_gap, 0.1),
		"long_progress_gaps": gaps, "fewest_standing_trees": _fewest_standing_trees, "farthest_nearest_tree_m": snappedf(_farthest_nearest_tree_m, 0.1)}


func _track_economy() -> void:
	_ticks += 1
	for resource_id: String in RESOURCES:
		var stored: int = _sim.ledger.get_amount(STORAGE, resource_id)
		_stored_sum[resource_id] = _stored_sum.get(resource_id, 0) + stored
		if stored == 0:
			_zero_ticks[resource_id] = _zero_ticks.get(resource_id, 0) + 1
		elif stored >= _sim.ledger.get_capacity(STORAGE, resource_id):
			_full_ticks[resource_id] = _full_ticks.get(resource_id, 0) + 1
	if _sim.heat.deficit > 0.0:
		_heat_short_ticks += 1
	if _sim.population.food_efficiency() < 1.0:
		_food_short_ticks += 1
	if _first_survivor_s < 0.0 and _sim.population.get_population() > 0:
		_first_survivor_s = _seconds()
	for settler_id: String in _sim.workforce.get_workers():
		_employed_ticks += 1
		if _sim.workforce.state(settler_id) == Workforce.WORKING:
			_working_ticks += 1
			if _first_worker_s < 0.0:
				_first_worker_s = _seconds()


func _share(ticks: int) -> float:
	return snappedf(ticks / float(maxi(_ticks, 1)), 0.001)


## Persistent shortages, large surpluses and bottlenecks over the run (spec 15 step 2).
func _warnings(storage: Dictionary, utilization: float) -> Array[String]:
	var warnings: Array[String] = []
	for resource_id: String in storage:
		if SHORTAGE_RESOURCES.has(resource_id) and storage[resource_id]["zero_share"] > PERSISTENT_SHARE:
			warnings.append("shortage: %s storage empty %d%% of the time" % [resource_id, roundi(storage[resource_id]["zero_share"] * 100.0)])
		if storage[resource_id]["full_share"] > PERSISTENT_SHARE:
			warnings.append("surplus: %s storage full %d%% of the time" % [resource_id, roundi(storage[resource_id]["full_share"] * 100.0)])
	if _share(_heat_short_ticks) > BOTTLENECK_SHARE:
		warnings.append("bottleneck: heat short %d%% of the time" % roundi(_share(_heat_short_ticks) * 100.0))
	if _share(_food_short_ticks) > BOTTLENECK_SHARE:
		warnings.append("bottleneck: food shortage %d%% of the time" % roundi(_share(_food_short_ticks) * 100.0))
	if _employed_ticks > 0 and utilization < LOW_UTILIZATION:
		warnings.append("bottleneck: workers working only %d%% of their time" % roundi(utilization * 100.0))
	# P6: no forced waiting over 2 minutes before the region is reclaimed.
	var concluded: float = float(_completed.get(REGION_GOAL, INF))
	for bottleneck: Dictionary in _bottlenecks:
		if float(bottleneck["seconds"]) > LONG_GAP_SECONDS and float(bottleneck["from_s"]) < concluded:
			warnings.append("forced waiting: %ds from %ds (%s) before the region's conclusion" % [
				roundi(float(bottleneck["seconds"])), roundi(float(bottleneck["from_s"])), bottleneck["cause"]])
	return warnings


## Finished heat consumers whose ground is thawed (they work), sorted.
func _working_buildings() -> Array[String]:
	var ids: Array[String] = []
	for node: Node in _main.get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if site.def.heat_demand > 0.0 and site.get_state() == ConstructionLedger.COMPLETE \
				and _sim.heat.is_building_operating(site.site_id):
			ids.append(site.site_id)
	ids.sort()
	return ids


## Zones heated and fully thawed, sorted.
func _heated_zones() -> Array[String]:
	var ids: Array[String] = []
	var zones: Dictionary = _sim.heat.get_zones()
	for zone_id: String in zones:
		if zones[zone_id]["heated"]:
			ids.append(zone_id)
	ids.sort()
	return ids


func _wood_income_snapshot() -> Dictionary:
	return {"at_s": snappedf(_seconds(), 0.1), "wood_produced": _sim.ledger.total_produced.get("wood", 0),
		"wood_heating": _heating_total.get("wood", 0)}


## Manual round trips in early-game snow from a fresh start (spec 12): walk to the nearest node of
## the resource, gather until the backpack is full, walk back to storage and unload. Unloading is a
## plain transfer plus the game's per-unit deposit time, so open plots cannot keep the load.
## Returns {"units_per_minute": float, "trip_seconds": Array}.
func measure_round_trips(resource_id: String, trips: int) -> Dictionary:
	var dt: float = 1.0 / PHYSICS_HZ
	@warning_ignore("integer_division") # 60 physics steps per second over a 10 Hz tick = 6
	var steps_per_tick: int = PHYSICS_HZ / _balance.sim_tick_rate_hz
	var start: float = _seconds()
	var trip_seconds: Array = []
	var delivered: int = 0
	var depot: Vector3 = _depot().global_position
	var unload_reach: float = _balance.deposit_range + REACH_MARGIN
	for trip: int in trips:
		var trip_start: float = _seconds()
		var unloading: bool = false
		var wait_steps: int = 0
		while true:
			if unloading:
				if wait_steps == 0:
					break
				wait_steps -= 1
			elif _sim.ledger.get_free_capacity(PLAYER, resource_id) > 0:
				_probe_gather(resource_id, dt)
			elif _distance(depot) > unload_reach:
				_go_to(depot, unload_reach - 0.1, dt)
			else:
				var load: int = _sim.ledger.get_amount(PLAYER, resource_id)
				delivered += _sim.ledger.transfer(PLAYER, STORAGE, resource_id, load).accepted
				_sim.ledger.add_capacity(STORAGE, resource_id, load)
				unloading = true
				@warning_ignore("integer_division") # whole units
				wait_steps = roundi(load / ResourceLedger.MILLI_PER_UNIT * _balance.deposit_seconds_per_unit * PHYSICS_HZ)
				continue
			_sensor._physics_process(dt)
			_step += 1
			if _step % steps_per_tick == 0:
				_sim.tick()
		trip_seconds.append(snappedf(_seconds() - trip_start, 0.1))
	var minutes: float = (_seconds() - start) / 60.0
	return {"units_per_minute": snappedf(delivered / float(ResourceLedger.MILLI_PER_UNIT) / minutes, 0.1), "trip_seconds": trip_seconds}


# Probe-only gathering with the same timings as the game, without InteractionComponent's
# delivery/storage priorities interfering: pick up drops of the resource (one unit per
# drop_seconds_per_unit), else chop or mine through HarvestComponent (held, no timing taps), or
# forage one cycle per cycle_seconds.
func _probe_gather(resource_id: String, dt: float) -> void:
	var drop: String = _nearest_drop(resource_id)
	if not drop.is_empty():
		var at: Vector3 = _drop_point(drop)
		if _distance(at) > _balance.drop_pickup_range:
			_probe_progress = 0.0
			_go_to(at, _balance.drop_pickup_range - REACH_MARGIN, dt)
			return
		_probe_progress += dt
		if _probe_progress >= _balance.drop_seconds_per_unit:
			_probe_progress = 0.0
			var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, _sim.ledger.get_free_capacity(PLAYER, resource_id))
			_sim.harvesting.collect(drop, PLAYER, amount)
		return
	var best: GatherNode = _nearest_gatherable(resource_id)
	if best == null:
		return
	if _distance(best.global_position) > _balance.gather_range:
		_probe_progress = 0.0
		_go_to(best.global_position, _balance.gather_range - REACH_MARGIN, dt)
		return
	if best.needs_tool():
		_approach(best, dt)
		_harvest.step(dt, _harvest.target == best, false)
		return
	_probe_progress += dt
	if _probe_progress >= best.def.cycle_seconds:
		_probe_progress = 0.0
		_sim.resource_nodes.gather(best.node_id, _sim.ledger, PLAYER)


func _nearest_drop(resource_id: String) -> String:
	var best: String = ""
	for drop_id: String in _sim.harvesting.get_drops():
		if _sim.harvesting.get_drop_resource(drop_id) == resource_id \
				and (best.is_empty() or _distance(_drop_point(drop_id)) < _distance(_drop_point(best))):
			best = drop_id
	return best


func _drop_point(drop_id: String) -> Vector3:
	var at: Vector2 = _sim.harvesting.get_drop_position(drop_id)
	return Vector3(at.x, 0.0, at.y)


## Nearest ordinary node of the resource; advanced nodes (P3: ancient pines, deposits) only when no
## ordinary one is usable, as a player gathering for a nearby build does.
func _nearest_gatherable(resource_id: String) -> GatherNode:
	var ordinary: GatherNode = _nearest_of(resource_id, false)
	return ordinary if ordinary != null else _nearest_of(resource_id, true)


func _nearest_of(resource_id: String, advanced: bool) -> GatherNode:
	var best: GatherNode = null
	for node: Node in _main.get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if ADVANCED_NODES.has(candidate.def.id) != advanced:
			continue
		var usable: bool = candidate.is_standing() if candidate.needs_tool() else candidate.get_remaining() >= ResourceLedger.MILLI_PER_UNIT
		if candidate.def.resource_id == resource_id and usable \
				and (best == null or _distance(candidate.global_position) < _distance(best.global_position)):
			best = candidate
	return best


func _summarize() -> void:
	var ledger: ResourceLedger = _sim.ledger
	var produced: Dictionary = {}
	var stored: Dictionary = {}
	for resource_id: String in RESOURCES:
		produced[resource_id] = ledger.total_produced.get(resource_id, 0)
		stored[resource_id] = ledger.get_amount(STORAGE, resource_id)
	summary = {
		"policy": policy_name(_policy),
		"seconds": snappedf(_seconds(), 0.1),
		"weather_seed": _balance.weather_seed,
		"first_resource_s": snappedf(_first_resource, 0.1),
		"completed_s": _completed.duplicate(),
		"surge": _surge.duplicate(true),
		"deaths": _sim.survival.deaths,
		"warming_s": snappedf(_warming_seconds, 0.1),
		"produced_milli": produced,
		"heating_milli": _heating_total.duplicate(),
		"construction_milli": _construction_total.duplicate(),
		"lost_milli": ledger.total_lost.duplicate(),
		"stored_milli": stored,
		"invariant_violations": violations.size(),
		"warm_shelter_s": snappedf(_warm_shelter_s, 0.1),
		"first_cache_s": snappedf(_first_cache_s, 0.1),
		"pre_geothermal": _pre_geothermal if not _pre_geothermal.is_empty() else _wood_income_snapshot(),
		"geothermal_built": not _pre_geothermal.is_empty(),
		"surge_recovery_s": snappedf(_recovery_s, 0.1),
		"first_survivor_s": snappedf(_first_survivor_s, 0.1),
		"first_worker_s": snappedf(_first_worker_s, 0.1),
		"population": _sim.population.get_population(),
	}
	var storage: Dictionary = {}
	for resource_id: String in RESOURCES:
		storage[resource_id] = {"average_milli": roundi(_stored_sum.get(resource_id, 0) / float(maxi(_ticks, 1))),
			"zero_share": _share(_zero_ticks.get(resource_id, 0)), "full_share": _share(_full_ticks.get(resource_id, 0))}
	var utilization: float = snappedf(_working_ticks / float(_employed_ticks), 0.001) if _employed_ticks > 0 else 0.0
	summary["storage"] = storage
	summary["heat_shortage_share"] = _share(_heat_short_ticks)
	summary["food_shortage_share"] = _share(_food_short_ticks)
	summary["worker_utilization"] = utilization
	summary["progression"] = progression_report()
	summary["region_complete_s"] = _completed.get(REGION_GOAL, -1.0)
	summary["warnings"] = _warnings(storage, utilization)


func _seconds() -> float:
	return float(_step) / PHYSICS_HZ


func _distance(point: Vector3) -> float:
	return Vector2(point.x - _player.global_position.x, point.z - _player.global_position.z).length()


func _depot() -> Node3D:
	return _main.get_node("StorageDepot")


func _site(site_id: String) -> Node3D:
	for node: Node in _main.get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null
