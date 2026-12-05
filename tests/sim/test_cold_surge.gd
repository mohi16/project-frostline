extends GutTest

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const FIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const HOME: BuildingDef = preload("res://data/buildings/basic_shelter.tres")
const RELAY: BuildingDef = preload("res://data/buildings/heat_relay.tres")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const HZ: int = 10


func test_default_warning_arrival_duration_and_repeat_are_exact() -> void:
	var surge: ColdSurge = ColdSurge.new(BALANCE)
	watch_signals(surge)
	for i: int in 420 * HZ - 1:
		surge.tick()
	assert_false(surge.warning)
	surge.tick()
	assert_true(surge.warning)
	assert_eq(surge.seconds_until_start(), 180.0)
	for i: int in 180 * HZ - 1:
		surge.tick()
	assert_false(surge.active)
	surge.tick()
	assert_true(surge.active)
	assert_false(surge.warning)
	assert_eq(surge.seconds_left(), 180.0)
	for i: int in 180 * HZ - 1:
		surge.tick()
	assert_true(surge.active)
	surge.tick()
	assert_false(surge.active)
	assert_eq(surge.completed_count, 1)
	assert_eq(surge.seconds_until_start(), 1020.0)
	for i: int in 1020 * HZ:
		surge.tick()
	assert_true(surge.active)
	assert_signal_emit_count(surge, "warned", 2)
	assert_signal_emit_count(surge, "started", 2)
	assert_signal_emit_count(surge, "ended", 1)


func test_schedule_does_not_depend_on_tick_rate() -> void:
	var balance: Balance = BALANCE.duplicate()
	balance.sim_tick_rate_hz = 7
	var surge: ColdSurge = ColdSurge.new(balance)
	for i: int in 600 * 7:
		surge.tick()
	assert_true(surge.active)
	assert_eq(surge.seconds_left(), 180.0)


func test_surges_apply_weather_once_and_restore_regular_weather() -> void:
	var sim: Simulation = Simulation.new(_balance())
	sim.survival.report(PlayerSurvival.Zone.EXPOSED, Vector3.ZERO)
	_run(sim, 59.9)
	var previous: Dictionary = sim.weather.to_save_data()
	sim.tick()
	assert_true(sim.cold_surge.active)
	assert_eq(sim.weather.state.id, "cold_surge")
	assert_eq(sim.weather.state_seconds_left(), 180.0)
	assert_eq(sim.survival.warmth_rate(), -4.5)
	assert_eq(sim.heat.demand_multiplier, 2.0)
	_run(sim, 180.0)
	assert_false(sim.cold_surge.active)
	assert_eq(sim.weather.state.id, previous["state"])
	assert_almost_eq(sim.weather.state_seconds_left(), float(previous["state_ticks_left"]) / HZ - 0.1, 0.0001)
	assert_eq(sim.survival.weather_multiplier, sim.weather.state.exposure_multiplier)
	assert_eq(sim.heat.demand_multiplier, sim.weather.state.demand_multiplier)


func test_two_extra_fires_and_thirty_wood_keep_prepared_buildings_running() -> void:
	var sim: Simulation = _settlement()
	_run(sim, 30.0)
	assert_true(sim.cold_surge.warning)
	# Preparation uses construction commands and consumes their materials through the ledger.
	_build(sim, "reserve_a", FIRE, Vector2(-1, 0))
	_build(sim, "reserve_b", FIRE, Vector2(1, 0))
	sim.ledger.produce(STORAGE, "wood", 30000 - sim.ledger.get_amount(STORAGE, "wood"))
	_run(sim, 30.0)
	assert_eq(sim.heat.demand, 6.0)
	assert_eq(sim.heat.capacity, 8.0)
	for i: int in 180 * HZ:
		if not sim.heat.is_building_operating("home_0") or not sim.heat.get_unheated_buildings().is_empty():
			fail_test("prepared buildings froze at surge tick %d" % i)
			return
		sim.tick()
	assert_true(sim.cold_surge.affected_buildings.is_empty())
	assert_eq(sim.cold_surge.recovery_productivity_multiplier(), 1.0)
	assert_gt(sim.ledger.get_amount(STORAGE, "wood"), 0)
	assert_eq(sim.survival.deaths, 0)
	_conserved(sim)


func test_unprepared_buildings_refreeze_recover_and_chill_for_two_minutes() -> void:
	var sim: Simulation = _settlement()
	_run(sim, 59.9)
	assert_true(sim.heat.is_building_operating("home_0"))
	sim.tick()
	assert_eq(sim.heat.deficit, 2.0)
	assert_true(sim.heat.is_building_operating("home_0"), "refreeze is gradual")
	_run(sim, BALANCE.refreeze_seconds + 0.1)
	assert_false(sim.heat.is_building_operating("home_0"))
	assert_eq(sim.cold_surge.affected_buildings.size(), 3)
	while sim.cold_surge.active:
		sim.tick()
	assert_eq(sim.cold_surge.chilled_seconds_left(), 120.0)
	assert_eq(sim.cold_surge.recovery_productivity_multiplier(), 0.5)
	_run(sim, BALANCE.thaw_seconds + 0.1)
	assert_true(sim.heat.is_building_operating("home_0"))
	assert_eq(sim.construction.get_state("home_0"), ConstructionLedger.COMPLETE)
	assert_eq(sim.survival.deaths, 0, "sheltered player remains safe")
	while sim.cold_surge.chilled_seconds_left() > 0.1:
		sim.tick()
	assert_eq(sim.cold_surge.recovery_productivity_multiplier(), 0.5)
	sim.tick()
	assert_eq(sim.cold_surge.recovery_productivity_multiplier(), 1.0)
	assert_eq(sim.cold_surge.affected_buildings.size(), 3, "recovery report persists")
	_conserved(sim)


func test_empty_zone_losses_are_recorded_without_chilling_a_settlement() -> void:
	var sim: Simulation = Simulation.new(_balance())
	sim.survival.report(PlayerSurvival.Zone.NEAR_SOURCE, Vector3.ZERO)
	_build(sim, "fire", FIRE, Vector2.ZERO)
	for i: int in 3:
		_build(sim, "relay_%d" % i, RELAY, Vector2(7 + 9 * i, 0))
	sim.ledger.produce(STORAGE, "wood", 30000)
	_run(sim, 240.0)
	assert_false(sim.cold_surge.affected_zones.is_empty(), "the recovery report includes lost empty territory")
	assert_true(sim.cold_surge.affected_buildings.is_empty())
	assert_eq(sim.cold_surge.recovery_productivity_multiplier(), 1.0)
	_conserved(sim)


func test_refuelling_restores_a_settlement_that_runs_out_during_surge() -> void:
	var sim: Simulation = _settlement()
	_build(sim, "reserve", FIRE, Vector2(-1, 0))
	_run(sim, 60.0)
	sim.ledger.consume(STORAGE, "wood", sim.ledger.get_amount(STORAGE, "wood"))
	_run(sim, 21.0)
	assert_false(sim.heat.is_building_operating("home_0"))
	sim.ledger.produce(STORAGE, "wood", 30000)
	_run(sim, BALANCE.thaw_seconds + 0.1)
	assert_true(sim.heat.is_building_operating("home_0"), "can recover during the surge")
	_conserved(sim)


func test_warning_active_and_chilled_json_round_trips_continue_identically() -> void:
	for seconds: float in [40.0, 100.0, 250.0]:
		var sim: Simulation = _settlement()
		_run(sim, seconds)
		var restored: Simulation = _settlement()
		restored.load_save_data(JSON.parse_string(JSON.stringify(sim.to_save_data())))
		for i: int in 300 * HZ:
			sim.tick()
			restored.tick()
			if sim.to_save_data() != restored.to_save_data():
				var original: Dictionary = sim.to_save_data()
				var loaded: Dictionary = restored.to_save_data()
				for key: String in original:
					if original[key] != loaded[key]:
						fail_test("save at %s s diverged after %d ticks in %s: %s vs %s" % [seconds, i, key, original[key], loaded[key]])
				return
	pass_test("schedule, weather RNG, fuel, thaw and recovery continue identically")


func test_surge_reserve_only_withholds_fuel_and_only_during_warning_or_event() -> void:
	var sim: Simulation = _settlement()
	assert_eq(sim.fuel_reserve_milli("wood"), BALANCE.fuel_reserve_milli)
	assert_eq(sim.fuel_reserve_milli("stone"), 0)
	_run(sim, 30.0)
	assert_eq(sim.fuel_reserve_milli("wood"), BALANCE.surge_fuel_reserve_milli)
	_run(sim, 210.0)
	assert_eq(sim.fuel_reserve_milli("wood"), BALANCE.fuel_reserve_milli)


func _balance() -> Balance:
	var balance: Balance = BALANCE.duplicate()
	balance.first_cold_surge_seconds = 60.0
	balance.cold_surge_warning_seconds = 30.0
	return balance


func _settlement() -> Simulation:
	var sim: Simulation = Simulation.new(_balance())
	sim.survival.report(PlayerSurvival.Zone.SHELTER_HEATED, Vector3.ZERO)
	_build(sim, "fire_a", FIRE, Vector2.ZERO)
	_build(sim, "fire_b", FIRE, Vector2(20, 0))
	for i: int in 3:
		_build(sim, "home_%d" % i, HOME, Vector2(3, i))
	sim.ledger.produce(STORAGE, "wood", 30000)
	return sim


func _build(sim: Simulation, site_id: String, def: BuildingDef, position: Vector2) -> void:
	sim.construction.register_site(site_id, def)
	sim.heat.register_site(site_id, def, position)
	sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = def.cost_milli[resource_id]
		while remaining > 0:
			var amount: int = mini(remaining, BALANCE.backpack_capacity_milli)
			var result: TransactionResult = sim.ledger.produce(PLAYER, resource_id, amount)
			assert_eq(result.accepted, amount)
			assert_eq(sim.construction.deliver(site_id, PLAYER, resource_id, amount).accepted, amount)
			remaining -= amount


func _run(sim: Simulation, seconds: float) -> void:
	for i: int in roundi(seconds * HZ):
		sim.tick()


func _conserved(sim: Simulation) -> void:
	var ledger: ResourceLedger = sim.ledger
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = ledger.starting_stock.get(resource_id, 0) + ledger.total_produced.get(resource_id, 0) - ledger.total_consumed.get(resource_id, 0) - ledger.total_lost.get(resource_id, 0)
		assert_eq(ledger.get_resource_total(resource_id), expected, resource_id)


func test_schedule_next_in_moves_only_the_surge() -> void:
	var sim: Simulation = Simulation.new(BALANCE)
	var weather_before: String = sim.weather.state.id
	assert_true(sim.cold_surge.schedule_next_in(BALANCE.cold_surge_warning_seconds))
	sim.tick()
	assert_true(sim.cold_surge.warning, "warning starts at once with the full countdown")
	assert_almost_eq(sim.cold_surge.seconds_until_start(), BALANCE.cold_surge_warning_seconds - 0.1, 0.11)
	assert_eq(sim.weather.state.id, weather_before, "weather keeps its own time")
	assert_true(sim.cold_surge.schedule_next_in(0.0))
	sim.tick()
	assert_true(sim.cold_surge.active, "0 = starts on the next tick")
	assert_false(sim.cold_surge.schedule_next_in(0.0), "rejected while a surge runs")
	assert_false(Simulation.new(BALANCE).cold_surge.schedule_next_in(-1.0), "negative delay rejected")
