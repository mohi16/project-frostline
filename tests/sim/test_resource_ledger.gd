extends GutTest

const BAG: String = "bag"
const STORE: String = "store"

var _ledger: ResourceLedger


func before_each() -> void:
	_ledger = ResourceLedger.new()
	_ledger.add_inventory(BAG, {}, 12000)
	_ledger.add_inventory(STORE, {"wood": 60000, "food": 40000}, ResourceLedger.NO_LIMIT, {"food": 20000})


func test_produce_accepts_up_to_free_capacity() -> void:
	_ledger.produce(BAG, "wood", 11000)
	var result: TransactionResult = _ledger.produce(BAG, "stone", 2000)
	assert_eq(result.accepted, 1000)
	assert_eq(result.rejected, 1000)
	assert_eq(result.reason, "full")
	assert_eq(_ledger.get_inventory_total(BAG), 12000)


func test_produce_rejected_when_full() -> void:
	_ledger.produce(BAG, "wood", 12000)
	var result: TransactionResult = _ledger.produce(BAG, "wood", 1000)
	assert_false(result.ok)
	assert_eq(result.rejected, 1000)
	assert_eq(_ledger.total_produced["wood"], 12000)


func test_invalid_amount_and_unknown_inventory_rejected() -> void:
	assert_eq(_ledger.produce(BAG, "wood", 0).reason, "invalid_amount")
	assert_eq(_ledger.produce(BAG, "wood", -5).reason, "invalid_amount")
	assert_eq(_ledger.produce("nope", "wood", 1000).reason, "unknown_inventory")
	assert_eq(_ledger.transfer(BAG, BAG, "wood", 1000).reason, "unknown_inventory")
	assert_eq(_ledger.get_inventory_total(BAG), 0)


func test_store_rejects_resource_it_does_not_hold() -> void:
	_ledger.produce(BAG, "stone", 2000)
	assert_eq(_ledger.transfer(BAG, STORE, "stone", 2000).reason, "destination_full")
	assert_eq(_ledger.get_amount(BAG, "stone"), 2000)


func test_transfer_moves_without_counting_production() -> void:
	_ledger.produce(BAG, "wood", 4000)
	var result: TransactionResult = _ledger.transfer(BAG, STORE, "wood", 4000)
	assert_eq(result.accepted, 4000)
	assert_eq(_ledger.get_amount(BAG, "wood"), 0)
	assert_eq(_ledger.get_amount(STORE, "wood"), 4000)
	assert_eq(_ledger.total_produced["wood"], 4000)


func test_transfer_partial_when_destination_nearly_full() -> void:
	_ledger.produce(STORE, "wood", 59000)
	_ledger.produce(BAG, "wood", 3000)
	var result: TransactionResult = _ledger.transfer(BAG, STORE, "wood", 3000)
	assert_eq(result.accepted, 1000)
	assert_eq(result.reason, "destination_full")
	assert_eq(_ledger.get_amount(BAG, "wood"), 2000, "rejected part stays with the carrier")


func test_transfer_rejected_when_source_empty() -> void:
	var result: TransactionResult = _ledger.transfer(BAG, STORE, "wood", 1000)
	assert_false(result.ok)
	assert_eq(result.reason, "source_empty")


func test_repeated_transfer_cannot_duplicate() -> void:
	_ledger.produce(BAG, "wood", 1000)
	assert_true(_ledger.transfer(BAG, STORE, "wood", 1000).ok)
	assert_false(_ledger.transfer(BAG, STORE, "wood", 1000).ok)
	assert_eq(_ledger.get_resource_total("wood"), 1000)


func test_conservation_and_no_negatives_over_random_commands() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42
	var inventories: Array[String] = [BAG, STORE]
	var resources: Array[String] = ["wood", "food", "stone"]
	for i: int in 2000:
		var resource_id: String = resources[rng.randi() % resources.size()]
		var amount: int = rng.randi_range(-500, 5000)
		if rng.randf() < 0.4:
			_ledger.produce(inventories[rng.randi() % 2], resource_id, amount)
		else:
			_ledger.transfer(inventories[rng.randi() % 2], inventories[rng.randi() % 2], resource_id, amount)
	for resource_id: String in resources:
		var expected: int = _ledger.starting_stock.get(resource_id, 0) + _ledger.total_produced.get(resource_id, 0)
		assert_eq(_ledger.get_resource_total(resource_id), expected, "conservation for " + resource_id)
		for inventory_id: String in inventories:
			assert_true(_ledger.get_amount(inventory_id, resource_id) >= 0)
	assert_true(_ledger.get_inventory_total(BAG) <= 12000)
	assert_true(_ledger.get_amount(STORE, "wood") <= 60000)


func test_changed_signal_reports_new_amount() -> void:
	watch_signals(_ledger)
	_ledger.produce(BAG, "wood", 2000)
	assert_signal_emitted_with_parameters(_ledger, "changed", [BAG, "wood", 2000])


func test_save_round_trip_through_json() -> void:
	_ledger.produce(BAG, "wood", 3000)
	_ledger.transfer(BAG, STORE, "wood", 1000)
	var restored: ResourceLedger = ResourceLedger.new()
	restored.load_save_data(JSON.parse_string(JSON.stringify(_ledger.to_save_data())))
	assert_eq(restored.get_amount(BAG, "wood"), 2000)
	assert_eq(restored.get_amount(STORE, "wood"), 1000)
	assert_eq(restored.get_amount(STORE, "food"), 20000)
	assert_eq(restored.get_free_capacity(BAG, "wood"), 10000)
	assert_eq(restored.total_produced["wood"], 3000)
	assert_typeof(restored.get_amount(BAG, "wood"), TYPE_INT)
