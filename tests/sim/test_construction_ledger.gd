extends GutTest

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const CAMPFIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const SHELTER: BuildingDef = preload("res://data/buildings/basic_shelter.tres")
const STORAGE_EXPANSION: BuildingDef = preload("res://data/buildings/storage_expansion.tres")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE

var _sim: Simulation
var _ledger: ResourceLedger
var _construction: ConstructionLedger


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	_ledger = _sim.ledger
	_construction = _sim.construction
	_construction.register_site("bld_fire", CAMPFIRE)
	_construction.register_site("bld_shelter", SHELTER)
	_construction.register_site("bld_store", STORAGE_EXPANSION)


func test_partial_deliveries_accumulate_until_complete() -> void:
	_construction.start_site("bld_fire")
	_ledger.produce(PLAYER, "wood", 12000)
	for i: int in 7:
		assert_true(_construction.deliver("bld_fire", PLAYER, "wood", 1000).ok)
	assert_almost_eq(_construction.get_progress("bld_fire"), 7.0 / 8.0, 0.001)
	assert_eq(_construction.get_remaining("bld_fire", "wood"), 1000)
	assert_eq(_construction.get_state("bld_fire"), ConstructionLedger.ACTIVE)
	_construction.deliver("bld_fire", PLAYER, "wood", 1000)
	assert_eq(_construction.get_state("bld_fire"), ConstructionLedger.COMPLETE)
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 4000, "surplus stays with the player")
	assert_eq(_ledger.total_consumed["wood"], 8000)
	assert_false(_ledger.has_inventory("bld_fire"), "consumed site inventory is removed")


func test_over_delivery_is_rejected_not_lost() -> void:
	_construction.start_site("bld_fire")
	_ledger.produce(PLAYER, "wood", 12000)
	var result: TransactionResult = _construction.deliver("bld_fire", PLAYER, "wood", 12000)
	assert_eq(result.accepted, 8000)
	assert_eq(result.rejected, 4000)
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 4000)


func test_unneeded_resource_rejected() -> void:
	_construction.start_site("bld_fire")
	_ledger.produce(PLAYER, "stone", 2000)
	assert_false(_construction.deliver("bld_fire", PLAYER, "stone", 1000).ok)
	assert_eq(_ledger.get_amount(PLAYER, "stone"), 2000)


func test_delivery_to_unstarted_or_complete_site_rejected() -> void:
	_ledger.produce(PLAYER, "wood", 12000)
	assert_eq(_construction.deliver("bld_fire", PLAYER, "wood", 1000).reason, "not_active")
	_construction.start_site("bld_fire")
	_construction.deliver("bld_fire", PLAYER, "wood", 8000)
	assert_eq(_construction.deliver("bld_fire", PLAYER, "wood", 1000).reason, "not_active")
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 4000)


func test_repeated_start_and_registration_rejected() -> void:
	assert_true(_construction.start_site("bld_fire").reason.is_empty())
	assert_eq(_construction.start_site("bld_fire").reason, "already_started")
	assert_false(_construction.register_site("bld_fire", CAMPFIRE))
	assert_push_error("already registered")


func test_reserved_materials_cannot_be_spent_elsewhere() -> void:
	_construction.start_site("bld_shelter")
	_ledger.produce(PLAYER, "wood", 6000)
	_construction.deliver("bld_shelter", PLAYER, "wood", 6000)
	assert_eq(_ledger.transfer("bld_shelter", STORAGE, "wood", 1000).reason, "reserved")
	assert_eq(_ledger.transfer("bld_shelter", PLAYER, "wood", 1000).reason, "reserved")
	_construction.start_site("bld_fire")
	assert_false(_construction.deliver("bld_fire", "bld_shelter", "wood", 1000).ok, "one site cannot feed another")
	assert_eq(_construction.get_delivered("bld_shelter", "wood"), 6000)


func test_cancel_refunds_to_storage_first_then_backpack() -> void:
	_construction.start_site("bld_shelter")
	_ledger.produce(PLAYER, "wood", 10000)
	_ledger.produce(PLAYER, "stone", 2000)
	_construction.deliver("bld_shelter", PLAYER, "wood", 10000)
	_construction.deliver("bld_shelter", PLAYER, "stone", 2000)
	_ledger.produce(STORAGE, "wood", 56000)
	var result: TransactionResult = _construction.cancel("bld_shelter", [STORAGE, PLAYER] as Array[String])
	assert_eq(result.accepted, 12000)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 60000)
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 6000, "overflow goes to the backpack")
	assert_eq(_ledger.get_amount(STORAGE, "stone"), 2000)
	assert_eq(_construction.get_progress("bld_shelter"), 0.0)
	assert_eq(_construction.get_state("bld_shelter"), ConstructionLedger.ACTIVE, "site can be rebuilt")


func test_cancel_rejected_when_refund_cannot_fit_and_nothing_moves() -> void:
	_construction.start_site("bld_shelter")
	_ledger.produce(PLAYER, "wood", 10000)
	_construction.deliver("bld_shelter", PLAYER, "wood", 10000)
	_ledger.produce(STORAGE, "wood", 60000)
	# Leave less room in the backpack than the 10 wood refund needs (whatever its capacity).
	var stone: int = _ledger.get_total_capacity(PLAYER) - 4000
	_ledger.produce(PLAYER, "stone", stone)
	var result: TransactionResult = _construction.cancel("bld_shelter", [STORAGE, PLAYER] as Array[String])
	assert_eq(result.reason, "no_room_for_refund")
	assert_eq(_construction.get_delivered("bld_shelter", "wood"), 10000)
	assert_eq(_ledger.get_amount(PLAYER, "stone"), stone)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 60000)


func test_repeated_cancel_does_not_duplicate_refund() -> void:
	_construction.start_site("bld_fire")
	_ledger.produce(PLAYER, "wood", 4000)
	_construction.deliver("bld_fire", PLAYER, "wood", 4000)
	assert_true(_construction.cancel("bld_fire", [STORAGE] as Array[String]).ok)
	assert_eq(_construction.cancel("bld_fire", [STORAGE] as Array[String]).reason, "nothing_delivered")
	assert_eq(_ledger.get_resource_total("wood"), 4000)


func test_interleaved_deliveries_to_two_sites_share_one_backpack() -> void:
	_construction.start_site("bld_fire")
	_construction.start_site("bld_shelter")
	_ledger.produce(PLAYER, "wood", 12000)
	for i: int in 12:
		_construction.deliver("bld_fire" if i % 2 == 0 else "bld_shelter", PLAYER, "wood", 1000)
	assert_eq(_construction.get_delivered("bld_fire", "wood"), 6000)
	assert_eq(_construction.get_delivered("bld_shelter", "wood"), 6000)
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 0)
	assert_false(_construction.deliver("bld_fire", PLAYER, "wood", 1000).ok, "empty backpack delivers nothing")


func test_cancel_and_deliver_in_same_tick_stay_consistent() -> void:
	_construction.start_site("bld_fire")
	_ledger.produce(PLAYER, "wood", 6000)
	_construction.deliver("bld_fire", PLAYER, "wood", 4000)
	_construction.cancel("bld_fire", [STORAGE] as Array[String])
	_construction.deliver("bld_fire", PLAYER, "wood", 2000)
	assert_eq(_construction.get_delivered("bld_fire", "wood"), 2000)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 4000)
	_assert_conserved()


func test_outstanding_need_sums_active_sites() -> void:
	_construction.start_site("bld_fire")
	_construction.start_site("bld_shelter")
	assert_eq(_construction.get_outstanding("wood"), CAMPFIRE.cost_milli["wood"] + SHELTER.cost_milli["wood"])
	assert_eq(_construction.get_outstanding("stone"), SHELTER.cost_milli["stone"])


func test_storage_expansion_raises_capacity_on_completion() -> void:
	_construction.start_site("bld_store")
	var before: int = _ledger.get_capacity(STORAGE, "wood")
	_ledger.produce(PLAYER, "wood", 12000)
	_construction.deliver("bld_store", PLAYER, "wood", 12000)
	_ledger.produce(PLAYER, "wood", 3000)
	_ledger.produce(PLAYER, "stone", 5000)
	_construction.deliver("bld_store", PLAYER, "wood", 3000)
	assert_eq(_ledger.get_capacity(STORAGE, "wood"), before, "no bonus before completion")
	_construction.deliver("bld_store", PLAYER, "stone", 5000)
	assert_eq(_ledger.get_capacity(STORAGE, "wood"), before + STORAGE_EXPANSION.storage_bonus_milli["wood"])


func test_conservation_over_random_construction_commands() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 99
	var sites: Array[String] = ["bld_fire", "bld_shelter", "bld_store"]
	var resources: Array[String] = ["wood", "stone"]
	for site_id: String in sites:
		_construction.start_site(site_id)
	for i: int in 3000:
		var roll: float = rng.randf()
		var resource_id: String = resources[rng.randi() % 2]
		if roll < 0.35:
			_ledger.produce(PLAYER, resource_id, rng.randi_range(0, 3000))
		elif roll < 0.75:
			_construction.deliver(sites[rng.randi() % 3], PLAYER, resource_id, rng.randi_range(-100, 2000))
		elif roll < 0.85:
			_construction.cancel(sites[rng.randi() % 3], [STORAGE, PLAYER] as Array[String])
		else:
			_ledger.transfer(PLAYER, STORAGE, resource_id, rng.randi_range(0, 2000))
	_assert_conserved()
	for site_id: String in sites:
		for resource_id: String in resources:
			assert_true(_construction.get_delivered(site_id, resource_id) <= _construction.get_def(site_id).cost_milli.get(resource_id, 0))


func test_save_round_trip_keeps_reserved_materials() -> void:
	_construction.start_site("bld_shelter")
	_ledger.produce(PLAYER, "wood", 5000)
	_construction.deliver("bld_shelter", PLAYER, "wood", 5000)
	var restored: Simulation = Simulation.new(BALANCE)
	restored.construction.register_site("bld_fire", CAMPFIRE)
	restored.construction.register_site("bld_shelter", SHELTER)
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	assert_eq(restored.construction.get_state("bld_shelter"), ConstructionLedger.ACTIVE)
	assert_eq(restored.construction.get_delivered("bld_shelter", "wood"), 5000)
	assert_eq(restored.ledger.transfer("bld_shelter", PLAYER, "wood", 1000).reason, "reserved")
	for resource_id: String in ["wood", "stone"]:
		var remaining: int = restored.construction.get_remaining("bld_shelter", resource_id)
		while remaining > 0:
			var load: int = mini(remaining, BALANCE.backpack_capacity_milli)
			restored.ledger.produce(PLAYER, resource_id, load)
			restored.construction.deliver("bld_shelter", PLAYER, resource_id, load)
			remaining -= load
	assert_eq(restored.construction.get_state("bld_shelter"), ConstructionLedger.COMPLETE)


func test_tutorial_follows_campsite_order() -> void:
	assert_eq(Tutorial.current_step(_sim), "gather_wood")
	_ledger.produce(PLAYER, "wood", 12000)
	assert_eq(Tutorial.current_step(_sim), "build_campfire")
	_construction.start_site("bld_fire")
	_construction.deliver("bld_fire", PLAYER, "wood", 8000)
	assert_eq(Tutorial.current_step(_sim), "build_shelter")


func test_tutorial_covers_the_region_1_flow() -> void:
	var ids: Array[String] = []
	for step: Dictionary in Tutorial.STEPS:
		ids.append(step["id"])
	assert_eq(ids, ["gather_wood", "build_campfire", "build_shelter", "build_relay", "rescue_survivor", "build_lumber_camp",
		"build_storage", "survive_surge", "build_geothermal", "build_fishing_station", "reclaim_pass"] as Array[String])
	for id: String in ["rescue_survivor", "survive_surge"]:
		var step: Dictionary = Tutorial.STEPS[ids.find(id)]
		assert_false(Tutorial._is_done(_sim, step), id + " not done in a new game")
	_sim.cold_surge.completed_count = 1
	assert_true(Tutorial._is_done(_sim, Tutorial.STEPS[ids.find("survive_surge")]), "done once a surge has passed")


func _assert_conserved() -> void:
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = _ledger.starting_stock.get(resource_id, 0) + _ledger.total_produced.get(resource_id, 0) - _ledger.total_consumed.get(resource_id, 0) - _ledger.total_lost.get(resource_id, 0)
		assert_eq(_ledger.get_resource_total(resource_id), expected, "conservation for " + resource_id)
