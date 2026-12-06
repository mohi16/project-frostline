extends GutTest

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const CAMPFIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const SHELTER: BuildingDef = preload("res://data/buildings/basic_shelter.tres")
const GEOTHERMAL: BuildingDef = preload("res://data/buildings/geothermal_station.tres")
const RELAY: BuildingDef = preload("res://data/buildings/heat_relay.tres")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const TICKS_PER_MINUTE: int = 600

var _sim: Simulation
var _heat: HeatNetwork
var _ledger: ResourceLedger


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	_heat = _sim.heat
	_ledger = _sim.ledger
	_ledger.add_capacity(STORAGE, "wood", 1000000)


func test_campfire_without_fuel_is_out_and_holds_no_zone() -> void:
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_heat.refresh()
	assert_false(_heat.is_source_lit("fire"))
	assert_false(_heat.is_point_heated(Vector2(1, 0)))


func test_lit_campfire_heats_its_radius_and_burns_nothing_without_demand() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_run_ticks(TICKS_PER_MINUTE)
	assert_true(_heat.is_point_heated(Vector2(7.9, 0)))
	assert_false(_heat.is_point_heated(Vector2(8.1, 0)))
	assert_eq(_heat.output, 0.0)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 10000)


func test_fuel_burn_matches_actual_output_exactly() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("shelter", SHELTER, Vector2(3, 0))
	_run_ticks(TICKS_PER_MINUTE)
	assert_eq(_heat.output, 1.0)
	assert_eq(_heat.fuel_per_minute["wood"], 1500)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 8500, "1 heat x 1.5 wood/min for 1 minute")
	assert_eq(_ledger.total_consumed["wood"], CAMPFIRE.cost_milli["wood"] + SHELTER.cost_milli["wood"] + 1500, "construction + fuel")
	assert_true(_heat.is_building_heated("shelter"))


func test_three_heat_settlement_burns_four_and_a_half_wood_per_minute() -> void:
	_fuel(50000)
	_build("fire_a", CAMPFIRE, Vector2.ZERO)
	_build("fire_b", CAMPFIRE, Vector2(1, 0))
	for i: int in 3:
		_build("shelter_%d" % i, SHELTER, Vector2(2, i))
	_heat.refresh()
	assert_eq(_heat.demand, 3.0)
	assert_eq(_heat.fuel_per_minute["wood"], 4500, "spec 11: ~3-heat settlement burns ~4.5 wood/min")


func test_sources_never_exceed_capacity() -> void:
	_fuel(50000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	for i: int in 3:
		_build("shelter_%d" % i, SHELTER, Vector2(2, i))
	_heat.refresh()
	assert_eq(_heat.capacity, 2.0)
	assert_eq(_heat.output, 0.0, "a zone is heated whole or not at all: 3 shelters in one zone need 3")
	assert_eq(_heat.deficit, 1.0)
	assert_eq(_heat.get_unheated_buildings().size(), 3)


func test_geothermal_comes_first_and_removes_wood_use() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("geo", GEOTHERMAL, Vector2(4, 0))
	_build("shelter", SHELTER, Vector2(2, 0))
	_run_ticks(TICKS_PER_MINUTE)
	assert_eq(_heat.get_source_output("geo"), 1.0)
	assert_eq(_heat.get_source_output("fire"), 0.0)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 10000, "no wood burned while geothermal covers demand")
	assert_true(_heat.is_source_lit("geo"))


func test_relay_extends_the_frost_line_and_costs_upkeep() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("relay", RELAY, Vector2(7, 0))
	_heat.refresh()
	assert_true(_heat.is_point_heated(Vector2(16, 0)), "relay zone reaches 10 m beyond its centre")
	assert_eq(_heat.demand, 0.5, "10 m relay = 0.5 heat upkeep")
	assert_eq(_heat.output, 0.5)


func test_relay_outside_the_frost_line_is_not_connected() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("relay", RELAY, Vector2(9, 0))
	_heat.refresh()
	assert_false(_heat.is_point_heated(Vector2(12, 0)))
	assert_eq(_heat.demand, 0.0)


func test_relay_chains_need_every_link() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("relay_a", RELAY, Vector2(7, 0))
	_build("relay_b", RELAY, Vector2(16, 0))
	_heat.refresh()
	assert_true(_heat.is_point_heated(Vector2(25, 0)))
	assert_eq(_heat.get_zones()["relay_b"]["depth"], 2)
	assert_eq(_heat.get_zones()["relay_b"]["parent"], "relay_a")


func test_shortage_cuts_empty_outermost_zones_first_and_keeps_shelters() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("relay_a", RELAY, Vector2(7, 0))
	_build("relay_b", RELAY, Vector2(16, 0))
	_build("relay_c", RELAY, Vector2(-7, 0))
	_build("home", SHELTER, Vector2(20, 0)) # covered only by relay_b
	_heat.refresh()
	# Demand: 3 relays x 0.5 + shelter 1 = 2.5 > campfire 2.
	assert_eq(_heat.demand, 2.5)
	var zones: Dictionary = _heat.get_zones()
	assert_true(zones["relay_b"]["heated"], "the shelter's zone (residential) is kept")
	assert_true(zones["relay_a"]["heated"], "and the chain it hangs on")
	assert_false(zones["relay_c"]["heated"], "the empty zone is cut")
	assert_true(_heat.is_building_heated("home"))
	assert_eq(_heat.output, 2.0)


func test_inner_empty_zone_outlasts_outer_empty_zone() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	for i: int in 4:
		_build("relay_%d" % i, RELAY, Vector2(7 + 9 * i, 0))
	_build("relay_x", RELAY, Vector2(-7, 0))
	_heat.refresh()
	# 5 relays x 0.5 = 2.5 > 2: one zone must go, the outermost.
	var zones: Dictionary = _heat.get_zones()
	assert_false(zones["relay_3"]["heated"])
	assert_true(zones["relay_x"]["heated"])
	assert_true(zones["relay_2"]["heated"])


func test_running_out_of_fuel_puts_the_fire_out() -> void:
	_fuel(100)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("shelter", SHELTER, Vector2(2, 0))
	_run_ticks(TICKS_PER_MINUTE)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 0)
	assert_false(_heat.is_source_lit("fire"))
	assert_false(_heat.is_building_heated("shelter"))
	assert_false(_heat.is_point_heated(Vector2(1, 0)))


func test_building_outside_frost_line_is_unheated_and_not_in_demand() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("far_shelter", SHELTER, Vector2(30, 0))
	_heat.refresh()
	assert_eq(_heat.demand, 0.0)
	assert_eq(_heat.get_unheated_buildings(), ["far_shelter"] as Array[String])


func test_weather_multiplies_demand() -> void:
	_heat.demand_multiplier = 2.0
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("shelter", SHELTER, Vector2(2, 0))
	_heat.refresh()
	assert_eq(_heat.demand, 2.0)


func test_fuel_minutes_left() -> void:
	_fuel(15000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("shelter", SHELTER, Vector2(2, 0))
	_heat.refresh()
	assert_almost_eq(_heat.fuel_minutes_left(STORAGE), 10.0, 0.001)


# FB-18: a fire out of fuel stops burning; endurance must read 0, not "lasts forever".
func test_fuel_minutes_left_is_zero_when_the_fuel_ran_out() -> void:
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("shelter", SHELTER, Vector2(2, 0))
	_heat.refresh()
	assert_false(_heat.is_source_lit("fire"))
	assert_eq(_heat.fuel_minutes_left(STORAGE), 0.0)
	_fuel(15000)
	_heat.refresh()
	assert_almost_eq(_heat.fuel_minutes_left(STORAGE), 10.0, 0.001)
	_ledger.consume(STORAGE, "wood", 15000)
	_heat.refresh()
	assert_eq(_heat.fuel_minutes_left(STORAGE), 0.0, "burned out after burning")


func test_result_does_not_depend_on_registration_order() -> void:
	var outputs: Array[float] = []
	for order: Array in [["a", "b", "c"], ["c", "a", "b"]]:
		_sim = Simulation.new(BALANCE)
		_heat = _sim.heat
		_ledger = _sim.ledger
		_fuel(10000)
		_build("fire", CAMPFIRE, Vector2.ZERO)
		for name: String in order:
			_build("relay_" + name, RELAY, Vector2(7, 0) if name == "a" else (Vector2(-7, 0) if name == "b" else Vector2(0, 7)))
		_build("relay_d", RELAY, Vector2(15, 0))
		_build("relay_e", RELAY, Vector2(0, -7))
		_heat.refresh()
		outputs.append(_heat.output)
		assert_false(_heat.get_zones()["relay_d"]["heated"], "same zone cut in every order")
	assert_eq(outputs[0], outputs[1])


func test_conservation_with_fuel_burn() -> void:
	_fuel(5000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("shelter", SHELTER, Vector2(2, 0))
	_run_ticks(TICKS_PER_MINUTE * 5)
	var expected: int = _ledger.starting_stock.get("wood", 0) + _ledger.total_produced["wood"] - _ledger.total_consumed["wood"] - _ledger.total_lost.get("wood", 0)
	assert_eq(_ledger.get_resource_total("wood"), expected)
	assert_true(_ledger.get_amount(STORAGE, "wood") >= 0)


func test_save_round_trip_keeps_fuel_remainder() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("shelter", SHELTER, Vector2(2, 0))
	_run_ticks(7)
	var restored: Simulation = Simulation.new(BALANCE)
	restored.construction.register_site("fire", CAMPFIRE)
	restored.construction.register_site("shelter", SHELTER)
	restored.heat.register_site("fire", CAMPFIRE, Vector2.ZERO)
	restored.heat.register_site("shelter", SHELTER, Vector2(2, 0))
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	for i: int in TICKS_PER_MINUTE:
		_sim.tick()
		restored.tick()
	assert_eq(restored.ledger.get_amount(STORAGE, "wood"), _ledger.get_amount(STORAGE, "wood"))


func _build(site_id: String, def: BuildingDef, position: Vector2) -> void:
	_sim.construction.register_site(site_id, def)
	_sim.heat.register_site(site_id, def, position)
	_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var amount: int = def.cost_milli[resource_id]
		while amount > 0:
			var chunk: int = mini(amount, BALANCE.backpack_capacity_milli)
			_ledger.produce(PLAYER, resource_id, chunk)
			_sim.construction.deliver(site_id, PLAYER, resource_id, chunk)
			amount -= chunk


func _fuel(milli: int) -> void:
	_ledger.produce(STORAGE, "wood", milli)


func _run_ticks(count: int) -> void:
	for i: int in count:
		_heat.tick()


func test_wood_counts_as_fuel_only_once_a_campfire_stands() -> void:
	_sim.construction.register_site("fire", CAMPFIRE)
	_heat.register_site("fire", CAMPFIRE, Vector2.ZERO)
	assert_false(_heat.is_fuel("wood"))
	_build_registered("fire", CAMPFIRE)
	assert_true(_heat.is_fuel("wood"))
	assert_false(_heat.is_fuel("stone"))


func _build_registered(site_id: String, def: BuildingDef) -> void:
	_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		_ledger.produce(PLAYER, resource_id, def.cost_milli[resource_id])
		_sim.construction.deliver(site_id, PLAYER, resource_id, def.cost_milli[resource_id])


## Overlapping zones must not count a building's demand twice or add upkeep for overlap.
func test_overlapping_zones_count_each_demand_once() -> void:
	_fuel(10000)
	_build("fire_a", CAMPFIRE, Vector2.ZERO)
	_build("fire_b", CAMPFIRE, Vector2(3, 0))
	_build("relay_a", RELAY, Vector2(1, 4))
	_build("relay_b", RELAY, Vector2(2, -4))
	_build("home", SHELTER, Vector2(1.5, 0)) # inside all four zones
	_heat.refresh()
	assert_eq(_heat.demand, 2.0, "shelter 1 + two relays 0.5 each, overlap adds nothing")
	assert_eq(_heat.output, 2.0)
	assert_eq(_heat.fuel_per_minute["wood"], 3000)
	assert_eq(_heat.capacity, 4.0, "overlapping sources keep their own capacity, no more")


## Territory is never free from relays: full upkeep even when a relay mostly overlaps another zone.
func test_relay_pays_full_upkeep_even_when_overlapping() -> void:
	_fuel(10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("relay", RELAY, Vector2(1, 0))
	_heat.refresh()
	assert_eq(_heat.demand, 0.5)
