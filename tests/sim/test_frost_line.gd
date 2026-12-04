extends GutTest
## Thaw and refreeze of zones, paused buildings, ground speed and things revealed by the first thaw.

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const CAMPFIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const SHELTER: BuildingDef = preload("res://data/buildings/basic_shelter.tres")
const RELAY: BuildingDef = preload("res://data/buildings/heat_relay.tres")
const SMALL_CACHE: BuriedCacheDef = preload("res://data/discoveries/small_supply_cache.tres")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const HZ: int = 10

var _sim: Simulation
var _heat: HeatNetwork
var _ledger: ResourceLedger


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	_heat = _sim.heat
	_ledger = _sim.ledger
	_ledger.add_capacity(STORAGE, "wood", 1000000)


func test_heated_zone_thaws_gradually_from_the_centre() -> void:
	_ledger.produce(STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_run(BALANCE.thaw_seconds * 0.5)
	assert_true(_heat.is_point_thawed(Vector2(3.0, 0)), "half thawed: 4 m of 8")
	assert_false(_heat.is_point_thawed(Vector2(5.0, 0)))
	_run(BALANCE.thaw_seconds * 0.5 + 0.2)
	assert_true(_heat.is_point_thawed(Vector2(7.9, 0)))


func test_zone_refreezes_gradually_when_fuel_runs_out_and_rethaws_when_refuelled() -> void:
	_ledger.produce(STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_run(BALANCE.thaw_seconds + 0.5)
	_ledger.consume(STORAGE, "wood", _ledger.get_amount(STORAGE, "wood"))
	_run(BALANCE.refreeze_seconds * 0.5)
	assert_true(_heat.is_point_thawed(Vector2(3.0, 0)), "still thawed near the centre halfway through")
	assert_false(_heat.is_point_thawed(Vector2(5.0, 0)), "outer ground refreezes first")
	assert_eq(_heat.get_refreezing_zones(), ["fire"] as Array[String])
	_ledger.produce(STORAGE, "wood", 10000)
	_run(BALANCE.thaw_seconds)
	assert_true(_heat.is_point_thawed(Vector2(7.9, 0)), "reversible: heat back, ground back")
	assert_true(_heat.get_refreezing_zones().is_empty())


func test_full_refreeze_takes_about_twenty_seconds() -> void:
	_ledger.produce(STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_run(BALANCE.thaw_seconds + 0.5)
	_ledger.consume(STORAGE, "wood", _ledger.get_amount(STORAGE, "wood"))
	_run(BALANCE.refreeze_seconds - 1.0)
	assert_true(_heat.is_point_thawed(Vector2(0.1, 0)))
	_run(1.5)
	assert_false(_heat.is_point_thawed(Vector2(0.1, 0)))
	assert_true(_heat.get_thawed_circles().is_empty())


func test_cut_zone_refreezes_while_kept_zones_stay() -> void:
	_ledger.produce(STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	for i: int in 4:
		_build("relay_%d" % i, RELAY, Vector2(7 + 9 * i, 0))
	_build("relay_x", RELAY, Vector2(-7, 0))
	_run(BALANCE.thaw_seconds + 0.5)
	assert_false(_heat.get_zones()["relay_3"]["heated"])
	assert_false(_heat.is_point_thawed(Vector2(40, 0)), "a cut zone never thaws")
	assert_true(_heat.is_point_thawed(Vector2(30, 0)))


func test_building_pauses_on_refrozen_ground_and_resumes() -> void:
	_ledger.produce(STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("home", SHELTER, Vector2(5, 0))
	_run(BALANCE.thaw_seconds + 0.5)
	assert_true(_heat.is_building_operating("home"))
	_ledger.consume(STORAGE, "wood", _ledger.get_amount(STORAGE, "wood"))
	_run(BALANCE.refreeze_seconds * 0.2)
	assert_true(_heat.is_building_operating("home"), "gradual: not paused at once")
	_run(BALANCE.refreeze_seconds * 0.5)
	assert_false(_heat.is_building_operating("home"))
	_ledger.produce(STORAGE, "wood", 10000)
	_run(BALANCE.thaw_seconds)
	assert_true(_heat.is_building_operating("home"))


func test_movement_multiplier_by_ground() -> void:
	_ledger.produce(STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_sim.discoveries.register_road_segment("road_0", Vector2(-6, 0), Vector2(6, 0))
	assert_eq(_sim.movement_multiplier(Vector2(2, 0)), BALANCE.snow_speed_multiplier, "deep snow before thaw")
	_run(BALANCE.thaw_seconds + 0.5)
	assert_eq(_sim.movement_multiplier(Vector2(2, 3)), BALANCE.thawed_speed_multiplier)
	assert_eq(_sim.movement_multiplier(Vector2(2, 0.5)), BALANCE.path_speed_multiplier, "revealed road on thawed ground")
	assert_eq(_sim.movement_multiplier(Vector2(20, 0)), BALANCE.snow_speed_multiplier)


func test_cache_revealed_on_first_thaw_and_stays_revealed() -> void:
	_sim.discoveries.register_cache("c1", SMALL_CACHE, Vector2(6, 0))
	watch_signals(_sim.discoveries)
	_ledger.produce(STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_run(BALANCE.thaw_seconds * 0.5)
	assert_false(_sim.discoveries.is_revealed("c1"), "4 m thawed, cache at 6 m")
	_run(BALANCE.thaw_seconds * 0.5)
	assert_true(_sim.discoveries.is_revealed("c1"))
	assert_signal_emit_count(_sim.discoveries, "revealed", 1)
	_ledger.consume(STORAGE, "wood", _ledger.get_amount(STORAGE, "wood"))
	_run(BALANCE.refreeze_seconds + 1.0)
	assert_true(_sim.discoveries.is_revealed("c1"), "a refreeze does not bury it again")
	assert_signal_emit_count(_sim.discoveries, "revealed", 1, "revealed only once")


func test_collecting_a_cache_is_production_and_conserves() -> void:
	_sim.discoveries.register_cache("c1", SMALL_CACHE, Vector2(1, 0))
	assert_eq(_sim.discoveries.collect("c1", "wood", 1000, _ledger, PLAYER).reason, "not_revealed")
	_ledger.produce(STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_run(2.0)
	var produced_before: int = _ledger.total_produced.get("wood", 0)
	for i: int in 10:
		_sim.discoveries.collect("c1", "wood", 1000, _ledger, PLAYER)
	assert_eq(_ledger.get_amount(PLAYER, "wood"), SMALL_CACHE.contents_milli["wood"], "only what the cache held")
	assert_eq(_ledger.total_produced["wood"] - produced_before, SMALL_CACHE.contents_milli["wood"])
	assert_eq(_sim.discoveries.collect("c1", "wood", 1000, _ledger, PLAYER).reason, "empty")
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = _ledger.starting_stock.get(resource_id, 0) + _ledger.total_produced.get(resource_id, 0) \
			- _ledger.total_consumed.get(resource_id, 0) - _ledger.total_lost.get(resource_id, 0)
		assert_eq(_ledger.get_resource_total(resource_id), expected)


func test_save_round_trip_keeps_thaw_and_discoveries() -> void:
	_sim.discoveries.register_cache("c1", SMALL_CACHE, Vector2(1, 0))
	_ledger.produce(STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_run(BALANCE.thaw_seconds * 0.5)
	_sim.discoveries.collect("c1", "stone", 2000, _ledger, PLAYER)
	var restored: Simulation = Simulation.new(BALANCE)
	restored.construction.register_site("fire", CAMPFIRE)
	restored.heat.register_site("fire", CAMPFIRE, Vector2.ZERO)
	restored.discoveries.register_cache("c1", SMALL_CACHE, Vector2(1, 0))
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	assert_true(restored.heat.is_point_thawed(Vector2(3.0, 0)), "thaw level restored")
	assert_false(restored.heat.is_point_thawed(Vector2(5.0, 0)))
	assert_true(restored.discoveries.is_revealed("c1"))
	assert_eq(restored.discoveries.get_cache_amount("c1", "stone"), SMALL_CACHE.contents_milli["stone"] - 2000)


func _build(site_id: String, def: BuildingDef, position: Vector2) -> void:
	_sim.construction.register_site(site_id, def)
	_heat.register_site(site_id, def, position)
	_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var amount: int = def.cost_milli[resource_id]
		while amount > 0:
			var chunk: int = mini(amount, BALANCE.backpack_capacity_milli)
			_ledger.produce(PLAYER, resource_id, chunk)
			_sim.construction.deliver(site_id, PLAYER, resource_id, chunk)
			amount -= chunk


func _run(seconds: float) -> void:
	for i: int in roundi(seconds * HZ):
		_heat.tick()
		_sim.discoveries.tick(_heat)
