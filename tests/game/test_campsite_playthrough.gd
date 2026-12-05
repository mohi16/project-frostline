extends GutTest
## A bot plays through the real scene with real movement input: new game to finished campsite,
## then measures manual round trips. Times are game seconds (physics frames / 60).
## Results are printed for ECONOMY.md; assertions guard the pacing targets and softlocks.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const Autopilot: GDScript = preload("res://tests/support/autopilot.gd")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: float = 60.0
const STEP: float = 1.0 / PHYSICS_HZ
## Stop this far inside a reach so standing still is never on the edge.
const REACH_MARGIN: float = 0.5
## Generous upper bound: failing it means a softlock, not slow play.
const PLAYTHROUGH_LIMIT_SECONDS: float = 1200.0
const ROUND_TRIPS: int = 3
const SITES: Array[String] = ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_geothermal", "bld_relay_1", "bld_relay_3", "bld_relay_2", "bld_reserve_fire_north", "bld_reserve_fire_south", "bld_outpost_north", "bld_outpost_south"]
## Like a careful player: head back to a fire at this warmth, leave once warmed to WARM_ENOUGH.
const COLD_THRESHOLD: float = 35.0
const WARM_ENOUGH: float = 95.0

var _main: Node3D
var _player: CharacterBody3D
var _pilot: RefCounted
var _sim: Simulation
var _clock: float = 0.0
var _start_frame: int = 0
var _warming: bool = false
var _warming_seconds: float = 0.0
var _refueling: bool = false


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_player = _main.get_node("Player")
	_pilot = Autopilot.new(_player, _main.get_node("Camera"))
	_sim = Sim.simulation
	await wait_physics_frames(2)
	_start_frame = Engine.get_physics_frames()
	_clock = 0.0


func after_each() -> void:
	_pilot.call(&"release")


func test_new_game_to_finished_campsite() -> void:
	var first_resource: float = -1.0
	var completed: Dictionary[String, float] = {}
	_sim.construction.site_completed.connect(func(site_id: String) -> void: completed[site_id] = _clock)
	while _clock < PLAYTHROUGH_LIMIT_SECONDS:
		if first_resource < 0.0 and _sim.ledger.get_inventory_total(PLAYER) > 0:
			first_resource = _clock
		var active: Array[String] = _sim.construction.get_active_sites()
		if active.is_empty() and completed.size() == SITES.size():
			break
		if not _warm_up_step() and not _fuel_step():
			if active.is_empty():
				# Nothing open until the first surge has passed (geothermal): wait at storage, inside the warm area.
				_pilot.call(&"go_to", _depot().global_position, Sim.balance.deposit_range - REACH_MARGIN, STEP)
			else:
				_build_step(active[0])
		await _tick()
	var report: String = "first resource %.1fs, campfire %.1fs, shelter %.1fs, storage expansion %.1fs, geothermal %.1fs, all plots %.1fs, %.1fs spent warming up, %d deaths, %.1f wood burned as fuel" % [
		first_resource, completed.get("bld_campfire", -1.0), completed.get("bld_shelter", -1.0), completed.get("bld_storage_expansion", -1.0),
		completed.get("bld_geothermal", -1.0), _clock, _warming_seconds, _sim.survival.deaths, _fuel_burned() / 1000.0]
	print("PLAYTHROUGH: ", report)
	gut.p(report)
	assert_eq(completed.size(), SITES.size(), "campsite, relays, outposts and reserve fires complete (no softlock)")
	assert_eq(_sim.survival.deaths, 0, "a careful player never freezes")
	assert_between(first_resource, 0.0, 10.0, "first resource < 10 s")
	assert_between(completed.get("bld_campfire", INF), 0.0, 60.0, "first construction < 1 min")
	_assert_conserved()


func test_warning_allows_manual_fuel_stockpile_and_both_reserve_fires() -> void:
	_finish_campsite_by_command(false)
	while _sim.tick_count < roundi(Sim.balance.first_cold_surge_seconds * Sim.balance.sim_tick_rate_hz) - roundi(Sim.balance.cold_surge_warning_seconds * Sim.balance.sim_tick_rate_hz):
		_sim.tick()
	while _clock < Sim.balance.cold_surge_warning_seconds:
		var ready: bool = _sim.construction.get_state("bld_reserve_fire_north") == ConstructionLedger.COMPLETE \
			and _sim.construction.get_state("bld_reserve_fire_south") == ConstructionLedger.COMPLETE \
			and _sim.ledger.get_amount(STORAGE, "wood") >= Sim.balance.surge_fuel_reserve_milli
		if ready:
			break
		if not _warm_up_step() and not _fuel_step():
			var active: Array[String] = _sim.construction.get_active_sites()
			if not active.is_empty():
				_build_step(active[0])
		await _tick()
	print("SURGE PREPARATION: %.1fs for 30 stored wood and both reserve fires, %d deaths" % [_clock, _sim.survival.deaths])
	assert_lt(_clock, Sim.balance.cold_surge_warning_seconds, "all preparation fits inside the warning")
	assert_eq(_sim.construction.get_state("bld_reserve_fire_north"), ConstructionLedger.COMPLETE)
	assert_eq(_sim.construction.get_state("bld_reserve_fire_south"), ConstructionLedger.COMPLETE)
	assert_gte(_sim.ledger.get_amount(STORAGE, "wood"), Sim.balance.surge_fuel_reserve_milli)
	assert_eq(_sim.survival.deaths, 0)
	_assert_conserved()


func test_manual_round_trip_rates() -> void:
	_finish_campsite_by_command()
	for resource_id: String in ["wood", "stone"]:
		var delivered_before: int = _sim.ledger.get_amount(STORAGE, resource_id)
		var start: float = _clock
		var trips: PackedStringArray = []
		for trip: int in ROUND_TRIPS:
			var trip_start: float = _clock
			while _sim.ledger.get_free_capacity(PLAYER, resource_id) > 0 and _clock - start < PLAYTHROUGH_LIMIT_SECONDS:
				if not _warm_up_step():
					_gather_step(resource_id)
				await _tick()
			while _sim.ledger.get_inventory_total(PLAYER) > 0 and _clock - start < PLAYTHROUGH_LIMIT_SECONDS:
				_pilot.call(&"go_to", _depot().global_position, Sim.balance.deposit_range - REACH_MARGIN, STEP)
				await _tick()
			trips.append("%.1fs" % (_clock - trip_start))
		var units: float = (_sim.ledger.get_amount(STORAGE, resource_id) - delivered_before) / float(ResourceLedger.MILLI_PER_UNIT)
		var rate: float = units / (_clock - start) * 60.0
		var report: String = "%s: %d units in %.1fs = %.1f/min; round trips %s (warming included; %.1fs warming so far, %d deaths)" % [
			resource_id, units, _clock - start, rate, ", ".join(trips), _warming_seconds, _sim.survival.deaths]
		print("ROUND TRIPS: ", report)
		gut.p(report)
		assert_gt(rate, 0.0, resource_id)
		assert_eq(_sim.survival.deaths, 0)


## Walks to the nearest active heat source while cold. Returns true while warming up.
func _warm_up_step() -> bool:
	var warmth: float = _sim.survival.warmth
	if not _warming and warmth > COLD_THRESHOLD:
		return false
	_warming = warmth < WARM_ENOUGH
	if not _warming:
		return false
	var best: HeatSource = null
	for node: Node in get_tree().get_nodes_in_group(HeatSource.GROUP):
		var source: HeatSource = node
		if source.is_active() and (best == null or source.distance_to(_player.global_position) < best.distance_to(_player.global_position)):
			best = source
	_pilot.call(&"go_to", best.global_position, best.def.near_radius - REACH_MARGIN, STEP)
	_warming_seconds += STEP
	return true


## Keeps the campfire fuelled like a player reading the heat panel: once stored fuel falls below
## half the reserve, fetch wood and unload it until the reserve is full. Returns true while doing so.
func _fuel_step() -> bool:
	var reserve: int = _sim.fuel_reserve_milli("wood")
	var stored: int = _sim.ledger.get_amount(STORAGE, "wood")
	if not _sim.heat.is_fuel("wood"):
		return false
	if stored < reserve * 0.5:
		_refueling = true
	elif stored >= reserve:
		_refueling = false
	if not _refueling:
		return false
	if _sim.ledger.get_amount(PLAYER, "wood") >= reserve - _sim.ledger.get_amount(STORAGE, "wood") or _sim.ledger.get_free_capacity(PLAYER, "wood") == 0:
		_pilot.call(&"go_to", _depot().global_position, Sim.balance.deposit_range - REACH_MARGIN, STEP)
	else:
		_gather_step("wood")
	return true


func _fuel_burned() -> int:
	var construction_wood: int = 0
	for site_id: String in SITES:
		if _sim.construction.get_state(site_id) == ConstructionLedger.COMPLETE:
			construction_wood += _sim.construction.get_def(site_id).cost_milli.get("wood", 0)
	return _sim.ledger.total_consumed.get("wood", 0) - construction_wood


func _build_step(site_id: String) -> void:
	var def: BuildingDef = _sim.construction.get_def(site_id)
	var lacking: String = ""
	var carries_needed: bool = false
	var keys: Array[String] = Array(def.cost_milli.keys(), TYPE_STRING, &"", null)
	keys.sort()
	for resource_id: String in keys:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		var carried: int = _sim.ledger.get_amount(PLAYER, resource_id)
		if remaining > 0 and carried > 0:
			carries_needed = true
		if lacking.is_empty() and remaining - carried > 0:
			lacking = resource_id
	if not lacking.is_empty() and _sim.ledger.get_free_capacity(PLAYER, lacking) > 0:
		_gather_step(lacking)
	elif carries_needed:
		_pilot.call(&"go_to", _site(site_id).global_position, Sim.balance.site_range - REACH_MARGIN, STEP)


func _gather_step(resource_id: String) -> void:
	var node: GatherNode = _nearest_node(resource_id)
	if node != null:
		_pilot.call(&"go_to", node.global_position, Sim.balance.gather_range - REACH_MARGIN, STEP)


func _nearest_node(resource_id: String) -> GatherNode:
	var best: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if candidate.def.resource_id == resource_id and candidate.get_remaining() >= ResourceLedger.MILLI_PER_UNIT \
				and (best == null or _distance(candidate) < _distance(best)):
			best = candidate
	return best


func _finish_campsite_by_command(include_reserves: bool = true) -> void:
	for site_id: String in SITES:
		if not include_reserves and site_id.begins_with("bld_reserve_fire"):
			continue
		var def: BuildingDef = _sim.construction.get_def(site_id)
		# Fixtures build in any order; plot unlocking (game layer) is tested separately.
		if _sim.construction.get_state(site_id).is_empty():
			_sim.construction.start_site(site_id)
		for resource_id: String in def.cost_milli:
			var amount: int = _sim.construction.get_remaining(site_id, resource_id)
			while amount > 0:
				var chunk: int = mini(amount, Sim.balance.backpack_capacity_milli)
				_sim.ledger.produce(PLAYER, resource_id, chunk)
				_sim.construction.deliver(site_id, PLAYER, resource_id, chunk)
				amount -= chunk


# The engine's own frame counter: one awaited wait can span more than one physics frame.
func _tick() -> void:
	await wait_physics_frames(1)
	_clock = (Engine.get_physics_frames() - _start_frame) / PHYSICS_HZ


func _distance(node: Node3D) -> float:
	return Vector2(node.global_position.x - _player.global_position.x, node.global_position.z - _player.global_position.z).length()


func _depot() -> Node3D:
	return _main.get_node("StorageDepot")


func _site(site_id: String) -> Node3D:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null


func _assert_conserved() -> void:
	var ledger: ResourceLedger = _sim.ledger
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = ledger.starting_stock.get(resource_id, 0) + ledger.total_produced.get(resource_id, 0) - ledger.total_consumed.get(resource_id, 0) - ledger.total_lost.get(resource_id, 0)
		assert_eq(ledger.get_resource_total(resource_id), expected, "conservation for " + resource_id)
