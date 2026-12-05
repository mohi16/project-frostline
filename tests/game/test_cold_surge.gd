extends GutTest
## Surge preparation and recovery in the actual Region 1 layout, with its normal definitions.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const CORE_SITES: Array[String] = ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_geothermal", "bld_relay_1", "bld_relay_3", "bld_relay_2", "bld_outpost_north", "bld_outpost_south"]
const RESERVES: Array[String] = ["bld_reserve_fire_north", "bld_reserve_fire_south", "bld_reserve_fire_west"]

var _main: Node3D
var _sim: Simulation
var _player: CharacterBody3D


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	add_child_autofree(AutoInteract.new())
	_sim = Sim.simulation
	_player = _main.get_node("Player")
	_player.global_position = Vector3(-2, 0, -1.5)
	_player.reset_physics_interpolation()
	await wait_physics_frames(2)


func test_reserve_plots_unlock_after_storage_and_outposts_after_relays_and_the_first_surge() -> void:
	assert_eq(_sim.construction.get_state(RESERVES[0]), "")
	for site_id: String in CORE_SITES:
		if site_id.begins_with("bld_outpost") or site_id == "bld_geothermal":
			continue
		_complete(site_id)
		if site_id == "bld_storage_expansion":
			assert_eq(_sim.construction.get_state(RESERVES[0]), ConstructionLedger.ACTIVE)
			assert_eq(_sim.construction.get_state(RESERVES[1]), ConstructionLedger.ACTIVE)
			assert_eq(_sim.construction.get_state("bld_outpost_north"), "")
	assert_eq(_sim.construction.get_state("bld_outpost_north"), "", "relays done, but outposts wait for the first surge")
	assert_eq(_sim.construction.get_state("bld_outpost_south"), "")
	_until(Sim.balance.first_cold_surge_seconds + Sim.balance.cold_surge_weather.max_seconds + 1.0)
	assert_eq(_sim.cold_surge.completed_count, 1)
	assert_eq(_sim.construction.get_state("bld_outpost_north"), ConstructionLedger.ACTIVE)
	assert_eq(_sim.construction.get_state("bld_outpost_south"), ConstructionLedger.ACTIVE)


func test_warning_and_active_countdowns_are_visible_and_emergency_stove_stays_safe() -> void:
	_until(420.0)
	await wait_process_frames(2)
	var label: Label = _main.get_node("HUD").get_node("%SurgeLabel")
	assert_true(label.visible)
	assert_string_contains(label.text, "COLD SURGE in 3:00")
	assert_string_contains(label.text, "30 wood")
	_until(600.0)
	await wait_process_frames(2)
	assert_string_contains(label.text, "COLD SURGE - 3:00 left")
	_until(780.0)
	await wait_process_frames(2)
	assert_string_contains(label.text, "frost line held")
	assert_eq(_sim.survival.deaths, 0)
	assert_eq(_sim.survival.warmth, Sim.balance.max_warmth)


func test_expanded_camp_refreezes_then_recovers_without_reserve_fires() -> void:
	for site_id: String in CORE_SITES:
		_complete(site_id)
	_sim.ledger.produce(STORAGE, "wood", 30000)
	_until(599.9)
	assert_true(_sim.heat.is_building_operating("bld_outpost_north"))
	assert_true(_sim.heat.is_building_operating("bld_outpost_south"))
	_until(621.0)
	assert_eq(_sim.heat.demand, 9.0)
	assert_eq(_sim.heat.capacity, 8.0)
	assert_false(_sim.cold_surge.affected_buildings.is_empty())
	_until(780.0)
	await wait_process_frames(2)
	var label: Label = _main.get_node("HUD").get_node("%SurgeLabel")
	assert_string_contains(label.text, "buildings froze")
	assert_string_contains(label.text, "chilled")
	_until(789.0)
	assert_true(_sim.heat.is_building_operating("bld_outpost_north"))
	assert_true(_sim.heat.is_building_operating("bld_outpost_south"))
	for site_id: String in CORE_SITES:
		assert_eq(_sim.construction.get_state(site_id), ConstructionLedger.COMPLETE)
	assert_eq(_sim.survival.deaths, 0)


func test_reserve_fires_and_stockpile_protect_the_expanded_camp() -> void:
	for site_id: String in CORE_SITES:
		_complete(site_id)
	_until(420.0)
	for site_id: String in RESERVES:
		_complete(site_id)
	_sim.ledger.produce(STORAGE, "wood", 30000)
	_until(600.0)
	assert_eq(_sim.heat.capacity, 14.0, "campfire and geothermal 8, three reserve fires 2 each")
	assert_eq(_sim.heat.demand, 9.0)
	_until(780.0)
	assert_true(_sim.cold_surge.affected_buildings.is_empty())
	assert_eq(_sim.cold_surge.chilled_seconds_left(), 0.0)
	assert_gt(_sim.ledger.get_amount(STORAGE, "wood"), 0)
	assert_eq(_sim.survival.deaths, 0)


func test_storage_step_keeps_the_larger_surge_reserve() -> void:
	_complete("bld_campfire")
	_until(420.0)
	_sim.ledger.produce(STORAGE, "wood", 22000)
	_sim.ledger.produce(PLAYER, "wood", 12000)
	_player.global_position = Vector3(-3, 0, 3)
	_player.reset_physics_interpolation()
	await wait_physics_frames(120)
	assert_eq(_sim.ledger.get_amount(STORAGE, "wood"), Sim.balance.surge_fuel_reserve_milli)
	assert_eq(_sim.ledger.get_amount(PLAYER, "wood"), 4000)


func _until(seconds: float) -> void:
	while _sim.tick_count < roundi(seconds * Sim.balance.sim_tick_rate_hz):
		_sim.tick()


func _complete(site_id: String) -> void:
	var def: BuildingDef = _sim.construction.get_def(site_id)
	# Fixtures build in any order; plot unlocking (game layer) is tested separately.
	if _sim.construction.get_state(site_id).is_empty():
		_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		while remaining > 0:
			var amount: int = mini(remaining, Sim.balance.backpack_capacity_milli)
			_sim.ledger.produce(PLAYER, resource_id, amount)
			_sim.construction.deliver(site_id, PLAYER, resource_id, amount)
			remaining -= amount
