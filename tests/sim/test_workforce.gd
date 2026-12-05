extends GutTest
## Phase 8B: idle settlers take worker slots, worker states, bounded productivity, worker inventories
## and saves. Harvesting at a worker's speed. Phase 8C: weather scales outdoor productivity; a worker on
## frozen ground during a Cold Surge shelters until it ends.

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const CAMPFIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const SHELTER: BuildingDef = preload("res://data/buildings/basic_shelter.tres")
const LUMBER_CAMP: BuildingDef = preload("res://data/buildings/lumber_camp.tres")
const TREE: GatherNodeDef = preload("res://data/gather_nodes/tree.tres")
const AXE: ToolDef = preload("res://data/tools/starting_axe.tres")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const HZ: int = 10

var _sim: Simulation
var _ledger: ResourceLedger
var _workforce: Workforce


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	_ledger = _sim.ledger
	_workforce = _sim.workforce
	_ledger.add_capacity(STORAGE, "wood", 1000000)
	_ledger.add_capacity(STORAGE, "food", 1000000)
	_ledger.produce(STORAGE, "wood", 60000)
	_ledger.produce(STORAGE, "food", 100000)
	for i: int in 3:
		_sim.population.register_survivor("srv_%d" % i, Vector2(2, i * 0.5))
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("home", SHELTER, Vector2(-3, 0))
	_tick(BALANCE.thaw_seconds + 0.5)


func test_settlers_take_free_slots_and_the_rest_stay_idle() -> void:
	_rescue(["srv_0", "srv_1"])
	_tick(0.2)
	assert_eq(_workforce.state("srv_0"), Workforce.IDLE, "no workplace yet")
	_build("camp", LUMBER_CAMP, Vector2(3, 3))
	_tick(BALANCE.thaw_seconds)
	assert_eq(_workforce.get_job("srv_0"), "camp", "first to join, first employed")
	assert_eq(_workforce.get_job("srv_1"), "", "one slot")
	assert_eq(_workforce.state("srv_1"), Workforce.IDLE)
	assert_eq(_workforce.state("srv_0"), Workforce.WORKING)
	assert_true(_ledger.has_inventory(Workforce.inventory_for("srv_0")), "carries in its own inventory")


func test_productivity_is_bounded_and_zero_unless_working() -> void:
	_rescue(["srv_0"])
	_build("camp", LUMBER_CAMP, Vector2(3, 3))
	_tick(BALANCE.thaw_seconds)
	assert_almost_eq(_workforce.productivity("srv_0"), BALANCE.worker_base_productivity, 0.0001)
	assert_eq(_workforce.productivity("srv_1"), 0.0, "not employed")
	_ledger.consume(STORAGE, "food", _ledger.get_amount(STORAGE, "food"))
	_tick(BALANCE.food_shortage_ramp_seconds * 0.5)
	assert_almost_eq(_workforce.productivity("srv_0"), BALANCE.worker_base_productivity * _sim.population.food_efficiency(), 0.0001)
	_tick(BALANCE.food_shortage_ramp_seconds)
	assert_eq(_workforce.state("srv_0"), Workforce.STARVING, "a state, not a multiplier")
	assert_eq(_workforce.productivity("srv_0"), 0.0)


func test_frozen_workplace_stops_work() -> void:
	_rescue(["srv_0"])
	_build("camp", LUMBER_CAMP, Vector2(3, 3))
	_tick(BALANCE.thaw_seconds)
	_ledger.consume(STORAGE, "wood", _ledger.get_amount(STORAGE, "wood"))
	_tick(BALANCE.refreeze_seconds + 2.0)
	assert_eq(_workforce.state("srv_0"), Workforce.NO_HEAT)
	assert_eq(_workforce.productivity("srv_0"), 0.0)


func test_worker_swings_at_its_productivity_and_produces_once() -> void:
	_sim.resource_nodes.add_node("tree", TREE, Vector2(10, 0))
	var produced_before: int = _ledger.total_produced.get("wood", 0)
	var speed: float = 0.5
	var ticks: int = 0
	while _sim.resource_nodes.is_standing("tree") and ticks < 10000:
		_sim.harvesting.strike("wkr_x", "tree", AXE, false, speed)
		_sim.tick()
		ticks += 1
	var swings: int = ceili(TREE.durability / AXE.damage)
	# The cooldown allows one tick of slack per swing (input and tick never align exactly).
	var interval: int = roundi(AXE.swing_seconds / speed * HZ) - Harvesting.COOLDOWN_TOLERANCE_TICKS
	assert_eq(ticks, interval * (swings - 1) + 1, "a swing every swing_seconds / speed")
	assert_eq(_ledger.total_produced.get("wood", 0) - produced_before, TREE.capacity_milli, "produced once, when the tree fell")
	assert_eq(_sim.harvesting.strike("wkr_x", "tree", AXE, false, 0.0)["reason"], "broken")


func test_worker_inventory_counts_in_conservation_and_saves() -> void:
	_rescue(["srv_0"])
	_build("camp", LUMBER_CAMP, Vector2(3, 3))
	_tick(BALANCE.thaw_seconds)
	var carried: String = Workforce.inventory_for("srv_0")
	_ledger.transfer(STORAGE, carried, "wood", 5000)
	assert_eq(_ledger.get_amount(carried, "wood"), 5000)
	assert_eq(_ledger.transfer(STORAGE, carried, "wood", 5000).accepted, BALANCE.worker_carry_capacity_milli - 5000, "carry limit")
	_assert_conserved()
	var restored: Simulation = Simulation.new(BALANCE)
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	assert_eq(restored.workforce.get_job("srv_0"), "camp")
	assert_eq(restored.ledger.get_amount(carried, "wood"), BALANCE.worker_carry_capacity_milli)


func test_weather_scales_productivity_and_the_surge_quarters_it() -> void:
	_rescue(["srv_0"])
	_build("camp", LUMBER_CAMP, Vector2(3, 3))
	_tick(BALANCE.thaw_seconds)
	assert_almost_eq(_workforce.productivity("srv_0"), BALANCE.worker_base_productivity * _sim.weather.state.outdoor_productivity, 0.0001)
	_sim.cold_surge.schedule_next_in(0.0)
	_tick(1.0)
	assert_true(_sim.cold_surge.active)
	assert_eq(_workforce.state("srv_0"), Workforce.WORKING, "inside the frost line: still working")
	assert_almost_eq(_workforce.productivity("srv_0"), BALANCE.worker_base_productivity * 0.25, 0.0001, "spec 10: 0.25x during the surge")


func test_worker_on_frozen_ground_during_a_surge_shelters_until_it_ends() -> void:
	_rescue(["srv_0"])
	_build("camp", LUMBER_CAMP, Vector2(3, 3))
	_tick(BALANCE.thaw_seconds)
	_workforce.report_position("srv_0", Vector2(40, 40))
	_tick(0.5)
	assert_eq(_workforce.state("srv_0"), Workforce.WORKING, "frozen ground alone does not stop work")
	_sim.cold_surge.schedule_next_in(0.0)
	_tick(0.5)
	assert_eq(_workforce.state("srv_0"), Workforce.SHELTERING)
	assert_eq(_workforce.productivity("srv_0"), 0.0, "a state, not a multiplier")
	_workforce.report_position("srv_0", Vector2(0, 0))
	_tick(0.5)
	assert_eq(_workforce.state("srv_0"), Workforce.SHELTERING, "stays sheltered until the surge ends")
	var restored: Simulation = Simulation.new(BALANCE)
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	# The restored sim has no buildings registered (the game layer does that), so check the saved set.
	assert_eq(restored.workforce.to_save_data()["sheltering"], ["srv_0"], "saved")
	var limit: int = _sim.tick_count + 600 * HZ
	while _sim.cold_surge.active and _sim.tick_count < limit:
		_sim.tick()
	_tick(0.2)
	assert_ne(_workforce.state("srv_0"), Workforce.SHELTERING, "back out once the surge is over")


func _rescue(ids: Array[String]) -> void:
	for survivor_id: String in ids:
		assert_eq(_sim.population.rescue(survivor_id), "", survivor_id)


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


func _tick(seconds: float) -> void:
	for i: int in roundi(seconds * HZ):
		_sim.tick()


func _assert_conserved() -> void:
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = _ledger.starting_stock.get(resource_id, 0) + _ledger.total_produced.get(resource_id, 0) \
			- _ledger.total_consumed.get(resource_id, 0) - _ledger.total_lost.get(resource_id, 0)
		assert_eq(_ledger.get_resource_total(resource_id), expected, resource_id + " conserved")
