extends GutTest

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const WINTER_COAT: ClothingDef = preload("res://data/clothing/winter_coat.tres")
const INSULATED_COAT: ClothingDef = preload("res://data/clothing/insulated_coat.tres")
const CAMPFIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const Zone = PlayerSurvival.Zone
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE

var _sim: Simulation
var _survival: PlayerSurvival
var _ledger: ResourceLedger


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	_survival = _sim.survival
	_ledger = _sim.ledger


## Spec 14 balance sanity check, mandatory from Phase 4.
func test_unheated_player_reaches_zero_warmth_in_90_to_120_seconds() -> void:
	_survival.report(Zone.EXPOSED, Vector3.ZERO)
	var seconds: float = _seconds_until(func() -> bool: return _survival.warmth <= 0.0)
	assert_between(seconds, 90.0, 120.0)


func test_near_source_recovers_full_warmth_in_about_12_seconds() -> void:
	_survival.warmth = 0.0
	_survival.report(Zone.NEAR_SOURCE, Vector3.ZERO)
	assert_almost_eq(_seconds_until(func() -> bool: return _survival.warmth >= BALANCE.max_warmth), 12.5, 0.2)


func test_heated_zone_recovers_slowly_but_never_loses() -> void:
	_survival.warmth = 50.0
	_survival.report(Zone.HEATED, Vector3.ZERO)
	_run(10.0)
	assert_almost_eq(_survival.warmth, 60.0, 0.01)


func test_unheated_shelter_holds_warmth() -> void:
	_survival.warmth = 40.0
	_survival.report(Zone.SHELTER, Vector3.ZERO)
	_run(30.0)
	assert_almost_eq(_survival.warmth, 40.0, 0.001)


func test_coats_slow_warmth_loss_and_insulation_is_bounded() -> void:
	_survival.equip(WINTER_COAT)
	_survival.report(Zone.SHELTER, Vector3.ZERO)
	assert_eq(_survival.seconds_of_warmth_left(), INF, "not losing warmth in a shelter")
	_survival.report(Zone.EXPOSED, Vector3.ZERO)
	assert_almost_eq(_survival.seconds_of_warmth_left(), 125.0, 0.01)
	_survival.equip(INSULATED_COAT)
	assert_almost_eq(_survival.seconds_of_warmth_left(), 100.0 / 0.6, 0.01)
	var magic: ClothingDef = ClothingDef.new()
	magic.insulation_multiplier = 0.1
	_survival.equip(magic)
	assert_eq(_survival.insulation, BALANCE.min_insulation)


func test_zero_warmth_drains_health_then_death_after_about_50_seconds() -> void:
	_survival.warmth = 0.0
	_survival.report(Zone.EXPOSED, Vector3.ZERO)
	watch_signals(_survival)
	assert_almost_eq(_seconds_until(func() -> bool: return _survival.deaths > 0), 50.0, 0.2)
	assert_signal_emitted_with_parameters(_survival, "died", [PlayerSurvival.CAMPSITE])
	assert_eq(_survival.health, BALANCE.max_health, "respawn with full health")
	assert_eq(_survival.warmth, BALANCE.max_warmth)


func test_health_recovers_out_of_exposure() -> void:
	_survival.health = 40.0
	_survival.report(Zone.HEATED, Vector3.ZERO)
	_run(10.0)
	assert_almost_eq(_survival.health, 50.0, 0.01)


func test_death_drops_pack_where_player_fell_minus_25_percent() -> void:
	_ledger.produce(PLAYER, "wood", 8000)
	_ledger.produce(PLAYER, "stone", 3000)
	_ledger.produce(STORAGE, "wood", 10000)
	_kill_at(Vector3(20, 0, -15))
	assert_eq(_ledger.get_inventory_total(PLAYER), 0)
	assert_eq(_ledger.get_amount(PlayerSurvival.CACHE, "wood"), 6000)
	assert_eq(_ledger.get_amount(PlayerSurvival.CACHE, "stone"), 2250)
	assert_eq(_ledger.total_lost["wood"], 2000)
	assert_eq(_survival.cache_position, Vector3(20, 0, -15))
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 10000, "dying never moves resources home")
	_assert_conserved()


func test_death_keeps_buildings_and_reserved_materials() -> void:
	_sim.construction.register_site("bld_fire", CAMPFIRE)
	_sim.construction.start_site("bld_fire")
	_ledger.produce(PLAYER, "wood", 6000)
	_sim.construction.deliver("bld_fire", PLAYER, "wood", 4000)
	_kill_at(Vector3(5, 0, 5))
	assert_eq(_sim.construction.get_delivered("bld_fire", "wood"), 4000)
	assert_eq(_ledger.get_amount(PlayerSurvival.CACHE, "wood"), 1500)
	_assert_conserved()


func test_newer_death_replaces_older_pack() -> void:
	_ledger.produce(PLAYER, "wood", 4000)
	_kill_at(Vector3(10, 0, 0))
	_ledger.produce(PLAYER, "stone", 4000)
	_kill_at(Vector3(-10, 0, 0))
	assert_eq(_ledger.get_amount(PlayerSurvival.CACHE, "wood"), 0, "old pack is gone")
	assert_eq(_ledger.get_amount(PlayerSurvival.CACHE, "stone"), 3000)
	assert_eq(_survival.cache_position, Vector3(-10, 0, 0))
	assert_eq(_ledger.total_lost["wood"], 4000, "old pack counted as a documented loss")
	_assert_conserved()


func test_empty_handed_death_keeps_existing_pack() -> void:
	_ledger.produce(PLAYER, "wood", 4000)
	_kill_at(Vector3(10, 0, 0))
	_kill_at(Vector3(-10, 0, 0))
	assert_eq(_ledger.get_amount(PlayerSurvival.CACHE, "wood"), 3000)
	assert_eq(_survival.cache_position, Vector3(10, 0, 0))


func test_collecting_pack_partially_then_fully_removes_it() -> void:
	_ledger.produce(PLAYER, "wood", 8000)
	_kill_at(Vector3(3, 0, 3))
	# Room for only 4 wood, whatever the backpack's capacity.
	var stone: int = _ledger.get_total_capacity(PLAYER) - 4000
	_ledger.produce(PLAYER, "stone", stone)
	var first: TransactionResult = _survival.collect_cache("wood", 6000)
	assert_eq(first.accepted, 4000, "only what fits in the backpack")
	assert_true(_survival.has_cache())
	_ledger.add_capacity(STORAGE, "stone", stone)
	_ledger.transfer(PLAYER, STORAGE, "stone", stone)
	_survival.collect_cache("wood", 2000)
	assert_false(_survival.has_cache())
	_assert_conserved()


func test_respawn_point_follows_command() -> void:
	_survival.set_respawn_point("bld_shelter")
	_kill_at(Vector3.ZERO)
	assert_eq(_survival.respawn_point, "bld_shelter")


func test_save_round_trip_keeps_vitals_and_pack() -> void:
	_ledger.produce(PLAYER, "wood", 4000)
	_kill_at(Vector3(7, 0, -2))
	_survival.equip(WINTER_COAT)
	_survival.warmth = 33.0
	var restored: Simulation = Simulation.new(BALANCE)
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	assert_almost_eq(restored.survival.warmth, 33.0, 0.001)
	assert_eq(restored.survival.clothing_id, "winter_coat")
	assert_eq(restored.survival.cache_position, Vector3(7, 0, -2))
	assert_eq(restored.ledger.get_amount(PlayerSurvival.CACHE, "wood"), 3000)
	assert_eq(restored.ledger.total_lost["wood"], 1000)


func _kill_at(position: Vector3) -> void:
	_survival.report(Zone.EXPOSED, position)
	_survival.warmth = 0.0
	_survival.health = 0.01
	_survival.tick()


func _run(seconds: float) -> void:
	for i: int in roundi(seconds * BALANCE.sim_tick_rate_hz):
		_survival.tick()


func _seconds_until(done: Callable) -> float:
	var ticks: int = 0
	while not done.call() and ticks < 100000:
		_survival.tick()
		ticks += 1
	return float(ticks) / BALANCE.sim_tick_rate_hz


func _assert_conserved() -> void:
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = _ledger.starting_stock.get(resource_id, 0) + _ledger.total_produced.get(resource_id, 0) \
			- _ledger.total_consumed.get(resource_id, 0) - _ledger.total_lost.get(resource_id, 0)
		assert_eq(_ledger.get_resource_total(resource_id), expected, "conservation for " + resource_id)
