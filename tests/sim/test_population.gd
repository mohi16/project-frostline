extends GutTest
## Phase 8A: survivors revealed by the thaw, rescue rules (bed, food), housing, eating from storage,
## the gradual shortage, flows and saves.

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const CAMPFIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const SHELTER: BuildingDef = preload("res://data/buildings/basic_shelter.tres")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const HZ: int = 10
## Inside the campfire's zone once thawed.
const NEAR_FIRE: Vector2 = Vector2(2, 0)

var _sim: Simulation
var _ledger: ResourceLedger
var _population: Population


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	_ledger = _sim.ledger
	_population = _sim.population
	_ledger.add_capacity(STORAGE, "wood", 1000000)
	_ledger.produce(STORAGE, "wood", 50000)


func test_frozen_survivor_is_revealed_by_the_thaw() -> void:
	_population.register_survivor("srv_a", NEAR_FIRE)
	assert_eq(_population.rescue_blocker("srv_a"), Population.FROZEN)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_run(BALANCE.thaw_seconds + 0.5)
	assert_true(_sim.discoveries.is_revealed("srv_a"))
	assert_eq(_population.rescue_blocker("srv_a"), Population.NO_BED, "freed, but nowhere to sleep yet")


func test_rescue_needs_a_free_bed_and_each_shelter_houses_two() -> void:
	_thawed_camp(["srv_a", "srv_b", "srv_c"])
	_build("home", SHELTER, Vector2(-3, 0))
	assert_eq(_population.housing_capacity(), SHELTER.housing)
	assert_eq(_population.rescue("srv_a"), "")
	assert_eq(_population.rescue("srv_b"), "")
	assert_eq(_population.rescue("srv_c"), Population.NO_BED)
	assert_eq(_population.get_population(), 2)
	assert_eq(_population.rescue("srv_a"), Population.ALREADY_RESCUED, "never counted twice")


func test_rescue_needs_food_for_the_grown_settlement() -> void:
	_thawed_camp(["srv_a"])
	_build("home", SHELTER, Vector2(-3, 0))
	_ledger.consume(STORAGE, "food", _ledger.get_amount(STORAGE, "food"))
	var needed: int = _population.rescue_food_needed()
	assert_eq(needed, roundi(2 * BALANCE.food_per_person_per_minute_milli * BALANCE.rescue_food_minutes), "survivor + player")
	_ledger.produce(STORAGE, "food", needed - 1)
	assert_eq(_population.rescue("srv_a"), Population.NO_FOOD)
	_ledger.produce(STORAGE, "food", 1)
	assert_eq(_population.rescue("srv_a"), "")


func test_nobody_eats_before_the_first_survivor_joins() -> void:
	var food: int = _ledger.get_amount(STORAGE, "food")
	_tick(60.0)
	assert_eq(_ledger.get_amount(STORAGE, "food"), food)
	assert_eq(_population.eaters(), 0)


func test_settler_and_player_eat_exactly_their_share_per_minute() -> void:
	_rescued_settler()
	var food: int = _ledger.get_amount(STORAGE, "food")
	_tick(60.0)
	assert_eq(_population.eaters(), 2, "one settler and the player")
	assert_eq(food - _ledger.get_amount(STORAGE, "food"), 2 * BALANCE.food_per_person_per_minute_milli)
	assert_eq(_sim.flows.per_minute(FlowTracker.EATING, "food"), 2 * BALANCE.food_per_person_per_minute_milli)
	assert_eq(_sim.flows.per_minute(FlowTracker.HEATING, "food"), 0, "eating is not fuel")
	_assert_conserved()


func test_shortage_lowers_productivity_gradually_and_recovers() -> void:
	_rescued_settler()
	_ledger.consume(STORAGE, "food", _ledger.get_amount(STORAGE, "food"))
	_tick(BALANCE.food_shortage_ramp_seconds * 0.5)
	assert_almost_eq(_population.food_efficiency(), lerpf(1.0, BALANCE.food_shortage_min_efficiency, 0.5), 0.01, "halfway down")
	assert_false(_population.is_starving())
	_tick(BALANCE.food_shortage_ramp_seconds * 0.5 + 1.0)
	assert_almost_eq(_population.food_efficiency(), BALANCE.food_shortage_min_efficiency, 0.001, "never below the floor")
	assert_true(_population.is_starving())
	assert_eq(_population.get_population(), 1, "nobody dies of a shortage")
	_ledger.produce(STORAGE, "food", 20000)
	_tick(BALANCE.food_shortage_ramp_seconds + 1.0)
	assert_almost_eq(_population.food_efficiency(), 1.0, 0.001, "recovers once fed")
	_assert_conserved()


func test_save_round_trip_keeps_members_hunger_and_remainder() -> void:
	_rescued_settler()
	_ledger.consume(STORAGE, "food", _ledger.get_amount(STORAGE, "food"))
	_tick(30.3)
	var restored: Simulation = Simulation.new(BALANCE)
	restored.population.register_survivor("srv_a", NEAR_FIRE)
	restored.population.load_save_data(JSON.parse_string(JSON.stringify(_population.to_save_data())))
	assert_eq(restored.population.get_members(), ["srv_a"] as Array[String])
	assert_almost_eq(restored.population.get_hunger_seconds(), _population.get_hunger_seconds(), 0.0001)
	assert_eq(JSON.stringify(restored.population.to_save_data()), JSON.stringify(_population.to_save_data()))


func _rescued_settler() -> void:
	_thawed_camp(["srv_a"])
	_build("home", SHELTER, Vector2(-3, 0))
	assert_eq(_population.rescue("srv_a"), "")


func _thawed_camp(survivors: Array[String]) -> void:
	for i: int in survivors.size():
		_population.register_survivor(survivors[i], NEAR_FIRE + Vector2(0, i * 0.5))
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_run(BALANCE.thaw_seconds + 0.5)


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


# Heat and discoveries only: thaws ground without anyone eating.
func _run(seconds: float) -> void:
	for i: int in roundi(seconds * HZ):
		_sim.heat.tick()
		_sim.discoveries.tick(_sim.heat)


# Full simulation ticks.
func _tick(seconds: float) -> void:
	for i: int in roundi(seconds * HZ):
		_sim.tick()


func _assert_conserved() -> void:
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = _ledger.starting_stock.get(resource_id, 0) + _ledger.total_produced.get(resource_id, 0) \
			- _ledger.total_consumed.get(resource_id, 0) - _ledger.total_lost.get(resource_id, 0)
		assert_eq(_ledger.get_resource_total(resource_id), expected, resource_id + " conserved")
