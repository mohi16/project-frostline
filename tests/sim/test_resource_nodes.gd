extends GutTest

## Automatic gathering is forage only since the gathering redesign; trees and rocks need tools.
const TREE: GatherNodeDef = preload("res://data/gather_nodes/forage_bush.tres")
const TICK_RATE_HZ: int = 10

var _nodes: ResourceNodes
var _ledger: ResourceLedger


func before_each() -> void:
	_nodes = ResourceNodes.new(TICK_RATE_HZ)
	_ledger = ResourceLedger.new()
	_ledger.add_inventory("bag", {}, 12000)
	_nodes.add_node("tree_1", TREE)


func test_gather_moves_yield_from_node_to_inventory() -> void:
	var result: TransactionResult = _nodes.gather("tree_1", _ledger, "bag")
	assert_eq(result.accepted, TREE.yield_per_cycle_milli)
	assert_eq(_ledger.get_amount("bag", "food"), TREE.yield_per_cycle_milli)
	assert_eq(_nodes.get_remaining("tree_1"), TREE.capacity_milli - TREE.yield_per_cycle_milli)


func test_rejected_part_stays_in_node() -> void:
	_ledger.produce("bag", "stone", 11500)
	var result: TransactionResult = _nodes.gather("tree_1", _ledger, "bag")
	assert_eq(result.accepted, 500)
	assert_eq(_nodes.get_remaining("tree_1"), TREE.capacity_milli - 500)


func test_gather_respects_limit() -> void:
	var result: TransactionResult = _nodes.gather("tree_1", _ledger, "bag", 1000)
	assert_eq(result.accepted, 1000)
	assert_eq(_nodes.get_remaining("tree_1"), TREE.capacity_milli - 1000)
	assert_eq(_nodes.gather("tree_1", _ledger, "bag", 0).reason, "limited")


func test_depleted_node_rejects_gather() -> void:
	while _nodes.get_remaining("tree_1") > 0:
		_ledger = ResourceLedger.new()
		_ledger.add_inventory("bag", {}, 12000)
		_nodes.gather("tree_1", _ledger, "bag")
	assert_eq(_nodes.gather("tree_1", _ledger, "bag").reason, "depleted")


func test_duplicate_id_rejected() -> void:
	assert_false(_nodes.add_node("tree_1", TREE))
	assert_push_error("already registered")


func test_regrowth_is_exact_over_one_minute() -> void:
	_nodes.gather("tree_1", _ledger, "bag")
	for i: int in TICK_RATE_HZ * 60:
		_nodes.tick()
	assert_eq(_nodes.get_remaining("tree_1"), TREE.capacity_milli - TREE.yield_per_cycle_milli + TREE.regen_per_minute_milli)


func test_regrowth_stops_at_capacity() -> void:
	_nodes.gather("tree_1", _ledger, "bag")
	for i: int in TICK_RATE_HZ * 60 * 10:
		_nodes.tick()
	assert_eq(_nodes.get_remaining("tree_1"), TREE.capacity_milli)


func test_node_changed_only_on_whole_units() -> void:
	_nodes.gather("tree_1", _ledger, "bag")
	watch_signals(_nodes)
	_nodes.tick()
	assert_signal_not_emitted(_nodes, "node_changed")
	for i: int in TICK_RATE_HZ * 60:
		_nodes.tick()
	assert_signal_emitted(_nodes, "node_changed")


func test_save_round_trip_through_json() -> void:
	_nodes.gather("tree_1", _ledger, "bag")
	for i: int in 7:
		_nodes.tick()
	var restored: ResourceNodes = ResourceNodes.new(TICK_RATE_HZ)
	restored.add_node("tree_1", TREE)
	restored.load_save_data(JSON.parse_string(JSON.stringify(_nodes.to_save_data())))
	for i: int in TICK_RATE_HZ * 30:
		_nodes.tick()
		restored.tick()
	assert_eq(restored.get_remaining("tree_1"), _nodes.get_remaining("tree_1"))
