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
## Distance past the wanted tree or rock, away from the one the tool targets instead, to walk to
## (the collider may stop the bot short of it).
const CLOSE_REACH: float = 1.0
## Leftover logs or fragments are fetched only if at most this much farther than the nearest node.
const DROP_DETOUR: float = 10.0
## Generous upper bound: failing it means a softlock, not slow play.
const PLAYTHROUGH_LIMIT_SECONDS: float = 1200.0
const ROUND_TRIPS: int = 3
const SITES: Array[String] = ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_geothermal", "bld_relay_1", "bld_relay_3", "bld_relay_2", "bld_reserve_fire_north", "bld_reserve_fire_south", "bld_reserve_fire_west", "bld_lumber_camp", "bld_fishing_station", "bld_outpost_north", "bld_outpost_south"]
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
## Set by _gather_step for this frame: hold the tool (chopping or mining).
var _want_tool: bool = false
## Carrying fuel wood home: keeps going until unloaded, even if passing a plot frees a slot.
var _hauling_home: bool = false


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	add_child_autofree(AutoInteract.new())
	_player = _main.get_node("Player")
	_pilot = Autopilot.new(_player, _main.get_node("Camera"))
	_sim = Sim.simulation
	await wait_physics_frames(2)
	_start_frame = Engine.get_physics_frames()
	_clock = 0.0


func after_each() -> void:
	_pilot.call(&"release")
	_pilot.call(&"hold_tool", false)


func test_new_game_to_finished_campsite() -> void:
	var first_resource: float = -1.0
	var completed: Dictionary[String, float] = {}
	_sim.construction.site_completed.connect(func(site_id: String) -> void: completed[site_id] = _clock)
	while _clock < PLAYTHROUGH_LIMIT_SECONDS:
		if first_resource < 0.0 and _sim.ledger.get_inventory_total(PLAYER) > 0:
			first_resource = _clock
		# The campsite's plots (P3's new areas come after, like a player following the goals).
		var active: Array[String] = _sim.construction.get_active_sites().filter(func(site_id: String) -> bool: return SITES.has(site_id))
		if active.is_empty() and completed.keys().filter(func(site_id: String) -> bool: return SITES.has(site_id)).size() == SITES.size():
			break
		# Walking past ruins does not search them; only the trip for the regulator does (P4).
		_interaction().takes_salvage = false
		if not _warm_up_step() and not _fuel_step():
			if active.is_empty() and not _sim.discoveries.has_found("geothermal_regulator") \
					and _sim.construction.is_building_complete("storage_expansion"):
				# P4: the geothermal station needs the regulator from the research outpost: fetch it.
				_interaction().takes_salvage = true
				_pilot.call(&"go_to", _main.get_node("SalvageResearchLab").global_position, Sim.balance.salvage_reach - REACH_MARGIN, STEP)
			elif active.is_empty():
				# Nothing open right now: wait at storage, inside the warm area.
				_pilot.call(&"go_to", _depot().global_position, Sim.balance.deposit_range - REACH_MARGIN, STEP)
			else:
				# Like a player: sustainable heat first once it opens, then plots in id order.
				_build_step("bld_geothermal" if active.has("bld_geothermal") else active[0])
		await _tick()
	var report: String = "first resource %.1fs, campfire %.1fs, shelter %.1fs, storage expansion %.1fs, geothermal %.1fs, all plots %.1fs, %.1fs spent warming up, %d deaths, %.1f wood burned as fuel" % [
		first_resource, completed.get("bld_campfire", -1.0), completed.get("bld_shelter", -1.0), completed.get("bld_storage_expansion", -1.0),
		completed.get("bld_geothermal", -1.0), _clock, _warming_seconds, _sim.survival.deaths, _fuel_burned() / 1000.0]
	print("PLAYTHROUGH: ", report)
	gut.p(report)
	assert_eq(completed.keys().filter(func(site_id: String) -> bool: return SITES.has(site_id)).size(), SITES.size(), "campsite, relays, outposts and reserve fires complete (no softlock)")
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
			and _sim.construction.get_state("bld_reserve_fire_west") == ConstructionLedger.COMPLETE \
			and _sim.ledger.get_amount(STORAGE, "wood") >= Sim.balance.surge_fuel_reserve_milli
		if ready:
			break
		if not _warm_up_step() and not _fuel_step():
			var active: Array[String] = _sim.construction.get_active_sites().filter(func(site_id: String) -> bool: return SITES.has(site_id))
			if not active.is_empty():
				_build_step(active[0])
		await _tick()
	print("SURGE PREPARATION: %.1fs for 30 stored wood and all three reserve fires, %d deaths" % [_clock, _sim.survival.deaths])
	assert_lt(_clock, Sim.balance.cold_surge_warning_seconds, "all preparation fits inside the warning")
	assert_eq(_sim.construction.get_state("bld_reserve_fire_north"), ConstructionLedger.COMPLETE)
	assert_eq(_sim.construction.get_state("bld_reserve_fire_south"), ConstructionLedger.COMPLETE)
	assert_eq(_sim.construction.get_state("bld_reserve_fire_west"), ConstructionLedger.COMPLETE)
	assert_gte(_sim.ledger.get_amount(STORAGE, "wood"), Sim.balance.surge_fuel_reserve_milli)
	assert_eq(_sim.survival.deaths, 0)
	_assert_conserved()


func test_manual_round_trip_rates() -> void:
	_finish_campsite_by_command()
	# P5: the workshop opens after the geothermal station; open, the holding bot stalls at its plot.
	_build_by_command("bld_workshop")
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
		print("ROUND TRIPS: ", report, ")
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
	var carried: int = _sim.ledger.get_amount(PLAYER, "wood")
	var full: bool = _sim.ledger.get_free_capacity(PLAYER, "wood") == 0
	var active: Array[String] = _sim.construction.get_active_sites()
	if full and carried == 0 and not active.is_empty():
		# A pack full of materials storage keeps for construction: deliver them to make room.
		_build_step(active[0])
	elif carried >= reserve - _sim.ledger.get_amount(STORAGE, "wood") or full \
			or (_player.get_node("InteractionComponent") as InteractionComponent).action == InteractionComponent.Action.STORAGE \
			or (_hauling_home and carried > 0):
		_hauling_home = carried > 0
		_pilot.call(&"go_to", _depot().global_position, Sim.balance.deposit_range - REACH_MARGIN, STEP)
	else:
		_hauling_home = false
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
	var at_site: bool = _distance(_site(site_id)) <= Sim.balance.site_range
	# Pieces come in whole units: less room than one means the pack is full for gathering.
	var can_gather: bool = not lacking.is_empty() and _sim.ledger.get_free_capacity(PLAYER, lacking) >= ResourceLedger.MILLI_PER_UNIT
	if carries_needed and (at_site or not can_gather):
		# Once there, stay until everything carried that the site needs is delivered.
		_pilot.call(&"go_to", _site(site_id).global_position, Sim.balance.site_range - REACH_MARGIN, STEP)
	elif can_gather and (_player.get_node("InteractionComponent") as InteractionComponent).action != InteractionComponent.Action.STORAGE:
		_gather_step(lacking)
	else:
		# Backpack full of something this site does not need (cache food, another site's stone):
		# storage takes what no site needs and makes room.
		_pilot.call(&"go_to", _depot().global_position, Sim.balance.deposit_range - REACH_MARGIN, STEP)


## Picks up logs or fragments of the resource first, else walks to the nearest node and, at a tree
## or rock, holds the tool (never timing taps: the relaxed player).
func _gather_step(resource_id: String) -> void:
	var harvesting: Harvesting = _sim.harvesting
	var drop: String = _nearest_drop(resource_id)
	var node: GatherNode = _nearest_node(resource_id)
	if not drop.is_empty():
		var at: Vector2 = harvesting.get_drop_position(drop)
		var drop_distance: float = Vector2(at.x - _player.global_position.x, at.y - _player.global_position.z).length()
		if node == null or drop_distance <= _distance(node) + DROP_DETOUR:
			_pilot.call(&"go_to", Vector3(at.x, 0.0, at.y), Sim.balance.drop_pickup_range - REACH_MARGIN, STEP)
			return
	if node != null:
		# The tool strikes the nearest tree or rock: close in until that is the one wanted, or the
		# bot chops a neighbour and walks over its logs.
		var target: GatherNode = (_player.get_node("HarvestComponent") as HarvestComponent).target
		if node.needs_tool() and target != null and target != node:
			var away: Vector3 = node.global_position - target.global_position
			away.y = 0.0
			_pilot.call(&"go_to", node.global_position + away.normalized() * CLOSE_REACH, 0.3, STEP)
		else:
			_pilot.call(&"go_to", node.global_position, Sim.balance.gather_range - REACH_MARGIN, STEP)
		_want_tool = node.needs_tool() and target == node


func _nearest_drop(resource_id: String) -> String:
	var harvesting: Harvesting = _sim.harvesting
	var best: String = ""
	var best_distance: float = INF
	for drop_id: String in harvesting.get_drops():
		var at: Vector2 = harvesting.get_drop_position(drop_id)
		var distance: float = Vector2(at.x - _player.global_position.x, at.y - _player.global_position.z).length()
		if harvesting.get_drop_resource(drop_id) == resource_id and distance < best_distance:
			best = drop_id
			best_distance = distance
	return best


func _nearest_node(resource_id: String) -> GatherNode:
	var best: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		var usable: bool = candidate.is_standing() if candidate.needs_tool() else candidate.get_remaining() >= ResourceLedger.MILLI_PER_UNIT
		# P3: ordinary trees and rocks, as a player gathering for a nearby build (HeadlessRun.ADVANCED_NODES).
		if candidate.def.resource_id == resource_id and usable and not HeadlessRun.ADVANCED_NODES.has(candidate.def.id) \
				and (best == null or _distance(candidate) < _distance(best)):
			best = candidate
	return best


func _interaction() -> InteractionComponent:
	return _player.get_node("InteractionComponent")


func _finish_campsite_by_command(include_reserves: bool = true) -> void:
	for site_id: String in SITES:
		if not include_reserves and site_id.begins_with("bld_reserve_fire"):
			continue
		# A pre-surge fixture leaves out its heat demand (in play it opens from its relay, P4).
		if not include_reserves and site_id == "bld_fishing_station":
			continue
		_build_by_command(site_id)
	# Fixture players walk past ruins without searching them (P3 salvage sites).
	_interaction().takes_salvage = false


func _build_by_command(site_id: String) -> void:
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
	_pilot.call(&"hold_tool", _want_tool)
	_want_tool = false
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
