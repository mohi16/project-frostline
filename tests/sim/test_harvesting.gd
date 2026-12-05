extends GutTest
## Gathering redesign, simulation rules: tool strikes, durability, falling trees and cracking rocks,
## ground drops as authoritative stock, cooldowns, collection, regrowth, save/load, conservation.

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const TREE: GatherNodeDef = preload("res://data/gather_nodes/tree.tres")
const ROCK: GatherNodeDef = preload("res://data/gather_nodes/rock.tres")
const BUSH: GatherNodeDef = preload("res://data/gather_nodes/forage_bush.tres")
const AXE: ToolDef = preload("res://data/tools/starting_axe.tres")
const PICKAXE: ToolDef = preload("res://data/tools/starting_pickaxe.tres")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const HZ: int = 10

var _sim: Simulation
var _harvest: Harvesting


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	_harvest = _sim.harvesting
	_sim.resource_nodes.add_node("tree", TREE, Vector2(10, 0))
	_sim.resource_nodes.add_node("rock", ROCK, Vector2(-10, 0))
	_sim.resource_nodes.add_node("bush", BUSH, Vector2(0, 10))


func test_held_swings_fell_a_tree_in_ten_strikes_and_drop_all_its_wood_as_logs() -> void:
	var strikes: int = _strike_until_broken("tree", AXE, false)
	assert_eq(strikes, ceili(TREE.durability / AXE.damage))
	var drops: Array[String] = _harvest.get_drops()
	assert_eq(drops.size(), TREE.drop_count)
	assert_eq(_drop_total(drops), TREE.capacity_milli, "every unit the tree held, nothing more")
	assert_lt(_sim.resource_nodes.get_remaining("tree"), ResourceLedger.MILLI_PER_UNIT, "a stump, regrowing from nothing")
	assert_eq(_sim.ledger.total_produced["wood"], TREE.capacity_milli, "produced when the tree fell")
	assert_false(_sim.resource_nodes.is_standing("tree"))
	_assert_conserved()


func test_logs_only_drop_when_the_tree_falls() -> void:
	for i: int in ceili(TREE.durability / AXE.damage) - 1:
		_strike("tree", AXE, false)
	assert_true(_harvest.get_drops().is_empty(), "a damaged tree still stands with all its wood")
	assert_eq(_sim.resource_nodes.get_remaining("tree"), TREE.capacity_milli)
	assert_almost_eq(_sim.resource_nodes.get_damage_ratio("tree"), 0.9, 0.001)


func test_well_timed_swings_fell_faster() -> void:
	assert_eq(_strike_until_broken("tree", AXE, true), ceili(TREE.durability / (AXE.damage * AXE.timing_damage_multiplier)))


func test_rock_cracks_progressively_into_fragments() -> void:
	var stage_strikes: int = ceili(ROCK.durability / ROCK.drop_count / PICKAXE.damage)
	for i: int in stage_strikes:
		_strike("rock", PICKAXE, false)
	assert_eq(_harvest.get_drops().size(), 1, "the first crack breaks off one fragment")
	assert_eq(_drop_total(_harvest.get_drops()), ROCK.capacity_milli / ROCK.drop_count)
	assert_true(_sim.resource_nodes.is_standing("rock"))
	_strike_until_broken("rock", PICKAXE, false)
	assert_eq(_harvest.get_drops().size(), ROCK.drop_count)
	# The last fragment takes whatever is left, including what regrew between cracks.
	assert_eq(_drop_total(_harvest.get_drops()), _sim.ledger.total_produced["stone"])
	assert_gte(_drop_total(_harvest.get_drops()), ROCK.capacity_milli)
	assert_false(_sim.resource_nodes.is_standing("rock"))
	_assert_conserved()


func test_swing_cooldown_rejects_spam_and_never_counts_twice() -> void:
	assert_true(_harvest.strike("player", "tree", AXE, false)["ok"])
	assert_eq(_harvest.strike("player", "tree", AXE, false)["reason"], "cooldown")
	assert_eq(_harvest.strike("player", "tree", AXE, true)["reason"], "cooldown", "a well-timed press does not skip the cooldown")
	assert_almost_eq(_sim.resource_nodes.get_damage_ratio("tree"), AXE.damage / TREE.durability, 0.0001)
	for i: int in roundi(AXE.swing_seconds * HZ) - 1:
		_sim.tick()
	assert_true(_harvest.strike("player", "tree", AXE, false)["ok"], "one tick of tolerance")


func test_each_actor_has_its_own_cooldown() -> void:
	assert_true(_harvest.strike("player", "tree", AXE, false)["ok"])
	assert_true(_harvest.strike("worker_1", "tree", AXE, false)["ok"], "workers will use the same rules")


func test_wrong_tool_and_old_automatic_path_are_refused() -> void:
	assert_eq(_harvest.strike("player", "rock", AXE, false)["reason"], "wrong_tool")
	assert_eq(_harvest.strike("player", "bush", AXE, false)["reason"], "wrong_tool", "forage stays automatic")
	assert_eq(_sim.resource_nodes.gather("tree", _sim.ledger, PLAYER).reason, "needs_tool")
	assert_true(_sim.resource_nodes.gather("bush", _sim.ledger, PLAYER).ok)
	assert_eq(_sim.ledger.get_amount(PLAYER, "wood"), 0)


func test_felled_tree_stands_again_once_one_log_has_regrown() -> void:
	_strike_until_broken("tree", AXE, false)
	_wait(AXE.swing_seconds)
	assert_eq(_harvest.strike("player", "tree", AXE, false)["reason"], "broken")
	var piece: int = TREE.capacity_milli / TREE.drop_count
	watch_signals(_sim.resource_nodes)
	_wait(piece / float(TREE.regen_per_minute_milli) * 60.0 + 1.0)
	assert_signal_emitted(_sim.resource_nodes, "node_restored")
	assert_true(_sim.resource_nodes.is_standing("tree"))
	assert_eq(_sim.resource_nodes.get_damage_ratio("tree"), 0.0)


func test_partly_regrown_tree_takes_fewer_swings_for_fewer_logs() -> void:
	_strike_until_broken("tree", AXE, false)
	_wait(TREE.capacity_milli / TREE.drop_count / float(TREE.regen_per_minute_milli) * 60.0 + 1.0)
	var before: int = _drop_total(_harvest.get_drops())
	var grown: int = _sim.resource_nodes.get_remaining("tree")
	var strikes: int = _strike_until_broken("tree", AXE, false)
	assert_eq(strikes, ceili(TREE.durability / TREE.drop_count / AXE.damage), "one log's worth of swings")
	assert_eq(_harvest.get_drops().size(), TREE.drop_count + 1, "one more log")
	assert_between(_drop_total(_harvest.get_drops()) - before, grown, grown + 100, "what had regrown (plus a few ticks)")
	_assert_conserved()


func test_collecting_logs_respects_capacity_and_leaves_the_rest_on_the_ground() -> void:
	_strike_until_broken("tree", AXE, false)
	_sim.ledger.produce(PLAYER, "stone", BALANCE.backpack_capacity_milli - 3000)
	var drops: Array[String] = _harvest.get_drops()
	var picked: int = 0
	for drop_id: String in drops:
		picked += _harvest.collect(drop_id, PLAYER, _harvest.get_drop_amount(drop_id)).accepted
	assert_eq(picked, 3000, "only what fits")
	assert_eq(_drop_total(_harvest.get_drops()), TREE.capacity_milli - 3000, "the rest stays where it fell")
	assert_eq(_sim.ledger.total_produced["wood"], TREE.capacity_milli, "picking up is not production")
	_assert_conserved()


func test_emptied_drop_disappears_and_cannot_be_collected_again() -> void:
	_strike_until_broken("tree", AXE, false)
	var drop_id: String = _harvest.get_drops()[0]
	var amount: int = _harvest.get_drop_amount(drop_id)
	watch_signals(_harvest)
	assert_eq(_harvest.collect(drop_id, PLAYER, amount).accepted, amount)
	assert_signal_emitted_with_parameters(_harvest, "drop_emptied", [drop_id])
	assert_eq(_harvest.collect(drop_id, PLAYER, amount).reason, "unknown_drop")
	assert_eq(_sim.ledger.get_amount(PLAYER, "wood"), amount)


func test_tool_yield_multiplier_scales_production() -> void:
	var big_axe: ToolDef = AXE.duplicate()
	big_axe.yield_multiplier = 2.0
	_strike_until_broken("tree", big_axe, false)
	assert_eq(_drop_total(_harvest.get_drops()), TREE.capacity_milli * 2)
	_assert_conserved()


func test_logs_lie_along_the_fall_line() -> void:
	_strike_until_broken("tree", AXE, false)
	var direction: Vector2 = _harvest.get_fall_direction("tree")
	assert_almost_eq(direction.length(), 1.0, 0.0001)
	for drop_id: String in _harvest.get_drops():
		var offset: Vector2 = _harvest.get_drop_position(drop_id) - Vector2(10, 0)
		assert_almost_eq(offset.normalized().dot(direction), 1.0, 0.0001, "on the line the tree fell along")


func test_fragments_land_around_the_rock_deterministically() -> void:
	_strike_until_broken("rock", PICKAXE, false)
	var other: Simulation = Simulation.new(BALANCE)
	other.resource_nodes.add_node("rock", ROCK, Vector2(-10, 0))
	var other_harvest: Harvesting = other.harvesting
	while other.resource_nodes.is_standing("rock"):
		other_harvest.strike("player", "rock", PICKAXE, false)
		for t: int in roundi(PICKAXE.swing_seconds * HZ):
			other.tick()
	for drop_id: String in _harvest.get_drops():
		assert_eq(other_harvest.get_drop_position(drop_id), _harvest.get_drop_position(drop_id))
		assert_almost_eq(_harvest.get_drop_position(drop_id).distance_to(Vector2(-10, 0)), BALANCE.drop_spread, 0.001)


func test_save_round_trip_keeps_damage_drops_and_cooldowns() -> void:
	_strike_until_broken("tree", AXE, false)
	_harvest.strike("player", "rock", PICKAXE, false) # saved straight after, cooldown still running
	var restored: Simulation = Simulation.new(BALANCE)
	restored.resource_nodes.add_node("tree", TREE, Vector2(10, 0))
	restored.resource_nodes.add_node("rock", ROCK, Vector2(-10, 0))
	restored.resource_nodes.add_node("bush", BUSH, Vector2(0, 10))
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	assert_false(restored.resource_nodes.is_standing("tree"))
	assert_almost_eq(restored.resource_nodes.get_damage_ratio("rock"), _sim.resource_nodes.get_damage_ratio("rock"), 0.0001)
	assert_eq(restored.harvesting.get_drops(), _harvest.get_drops())
	for drop_id: String in _harvest.get_drops():
		assert_eq(restored.harvesting.get_drop_amount(drop_id), _harvest.get_drop_amount(drop_id))
		assert_eq(restored.harvesting.get_drop_position(drop_id), _harvest.get_drop_position(drop_id))
	assert_eq(restored.harvesting.strike("player", "rock", PICKAXE, false)["reason"], "cooldown", "cooldown restored")


func test_saves_from_before_the_redesign_load_as_undamaged() -> void:
	var data: Dictionary = _sim.to_save_data()
	for node_id: String in data["resource_nodes"]["nodes"]:
		data["resource_nodes"]["nodes"][node_id].erase("damage")
		data["resource_nodes"]["nodes"][node_id].erase("broken")
	data.erase("harvesting")
	var restored: Simulation = Simulation.new(BALANCE)
	restored.resource_nodes.add_node("tree", TREE, Vector2(10, 0))
	restored.load_save_data(JSON.parse_string(JSON.stringify(data)))
	assert_true(restored.resource_nodes.is_standing("tree"))
	assert_true(restored.harvesting.get_drops().is_empty())


func _strike(node_id: String, tool: ToolDef, well_timed: bool) -> Dictionary:
	var result: Dictionary = _harvest.strike("player", node_id, tool, well_timed)
	_wait(tool.swing_seconds)
	return result


func _strike_until_broken(node_id: String, tool: ToolDef, well_timed: bool) -> int:
	var strikes: int = 0
	while _sim.resource_nodes.is_standing(node_id) and strikes < 100:
		assert_true(_strike(node_id, tool, well_timed)["ok"])
		strikes += 1
	return strikes


func _wait(seconds: float) -> void:
	for i: int in roundi(seconds * HZ):
		_sim.tick()


func _drop_total(drops: Array[String]) -> int:
	var total: int = 0
	for drop_id: String in drops:
		total += _harvest.get_drop_amount(drop_id)
	return total


func _assert_conserved() -> void:
	var ledger: ResourceLedger = _sim.ledger
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = ledger.starting_stock.get(resource_id, 0) + ledger.total_produced.get(resource_id, 0) \
			- ledger.total_consumed.get(resource_id, 0) - ledger.total_lost.get(resource_id, 0)
		assert_eq(ledger.get_resource_total(resource_id), expected, "conservation for " + resource_id)
