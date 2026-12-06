extends GutTest
## Gathering and deposit through the real scene: chopping and mining with the tool, collecting
## logs and fragments by walking over them, automatic forage, limits, storage.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: int = 60
## Far from every prop and the depot.
const IDLE_SPOT: Vector3 = Vector3(0, 0, -30)

var _main: Node3D
var _player: CharacterBody3D
var _ledger: ResourceLedger
## The storm-felled logs every new game starts with; tests about felling look only at newer drops.
var _start_drops: Array[String] = []


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	add_child_autofree(AutoInteract.new())
	_player = _main.get_node("Player")
	_ledger = Sim.simulation.ledger
	_start_drops = Sim.simulation.harvesting.get_drops()
	await wait_physics_frames(2)


func after_each() -> void:
	Input.action_release(&"tool_action")


func test_holding_the_tool_fells_a_tree_and_walking_over_logs_collects_them() -> void:
	var tree: GatherNode = _node_of("wood")
	var axe: ToolDef = HarvestComponent.tool_for("axe")
	_place_beside(tree)
	Input.action_press(&"tool_action")
	var swings: int = ceili(tree.def.durability / axe.damage)
	await wait_physics_frames(_frames(axe.swing_seconds * (swings - 1)) + 5)
	Input.action_release(&"tool_action")
	assert_false(tree.is_standing(), "felled after durability / damage held swings")
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 0, "chopping alone puts nothing in the backpack")
	var drops: Array[String] = _new_drops()
	assert_eq(drops.size(), tree.def.drop_count, "the trunk breaks into logs")
	for drop_id: String in drops:
		var at: Vector2 = Sim.simulation.harvesting.get_drop_position(drop_id)
		_teleport(Vector3(at.x, 0.0, at.y))
		await wait_physics_frames(_frames(Sim.balance.drop_seconds_per_unit * 3 + 0.1))
	assert_eq(_ledger.get_amount(PLAYER, "wood"), tree.def.capacity_milli, "walking over the logs picks them all up")
	assert_true(_new_drops().is_empty())


func test_rock_cracks_into_fragments_while_mining() -> void:
	var rock: GatherNode = _node_of("stone")
	var pickaxe: ToolDef = HarvestComponent.tool_for("pickaxe")
	_place_beside(rock)
	Input.action_press(&"tool_action")
	var per_fragment: int = ceili(rock.def.durability / rock.def.drop_count / pickaxe.damage)
	await wait_physics_frames(_frames(pickaxe.swing_seconds * (per_fragment - 1)) + 5)
	Input.action_release(&"tool_action")
	assert_true(rock.is_standing(), "the rock still stands")
	# The fragment may land within pickup range and be collected at once: check production.
	@warning_ignore("integer_division") # milli-units divide exactly
	assert_eq(_ledger.total_produced.get("stone", 0), rock.def.capacity_milli / rock.def.drop_count, "but one fragment has cracked off")
	assert_eq(_ledger.get_amount(PLAYER, "stone") + _drop_total("stone"), _ledger.total_produced.get("stone", 0), "on the ground or in the pack")


func test_forage_stays_automatic() -> void:
	var bush: GatherNode = _node_of("food")
	_place_beside(bush)
	await wait_physics_frames(_frames(bush.def.cycle_seconds) + 5)
	assert_eq(_ledger.get_amount(PLAYER, "food"), bush.def.yield_per_cycle_milli, "no input needed")


func test_trees_and_rocks_need_the_tool() -> void:
	for resource_id: String in ["wood", "stone"]:
		var node: GatherNode = _node_of(resource_id)
		_place_beside(node)
		await wait_physics_frames(_frames(node.def.cycle_seconds * 2.0))
		assert_eq(_ledger.get_amount(PLAYER, resource_id), 0, resource_id)
		assert_eq(Sim.simulation.resource_nodes.get_damage_ratio(node.node_id), 0.0, resource_id)


func test_mashing_never_swings_faster_than_the_tool() -> void:
	var tree: GatherNode = _node_of("wood")
	var axe: ToolDef = HarvestComponent.tool_for("axe")
	var harvest: HarvestComponent = _player.get_node("HarvestComponent")
	_place_beside(tree)
	var start: int = Engine.get_physics_frames()
	for i: int in roundi(axe.swing_seconds * 3.5 * PHYSICS_HZ * 0.5):
		Input.action_press(&"tool_action")
		await wait_physics_frames(1)
		Input.action_release(&"tool_action")
		await wait_physics_frames(1)
	# One awaited frame can span two engine frames: count the engine's.
	var elapsed: float = (Engine.get_physics_frames() - start) / float(PHYSICS_HZ)
	assert_lte(harvest.swings, floori(elapsed / axe.swing_seconds) + 1, "one swing per swing time, however fast the presses")
	var expected_max: float = harvest.swings * axe.damage * axe.timing_damage_multiplier
	assert_lte(Sim.simulation.resource_nodes.get_damage_ratio(tree.node_id) * tree.def.durability, expected_max)


func test_letting_go_mid_swing_awards_nothing_extra() -> void:
	var tree: GatherNode = _node_of("wood")
	var axe: ToolDef = HarvestComponent.tool_for("axe")
	_place_beside(tree)
	# Felling swings minus one, then release halfway through the last swing's wind-up.
	Input.action_press(&"tool_action")
	var swings: int = ceili(tree.def.durability / axe.damage)
	await wait_physics_frames(_frames(axe.swing_seconds * (swings - 2) + axe.swing_seconds * 0.5))
	Input.action_release(&"tool_action")
	await wait_physics_frames(_frames(axe.swing_seconds * 2.0))
	assert_true(tree.is_standing())
	assert_true(_new_drops().is_empty(), "nothing drops until the strike that fells it")
	assert_eq(_ledger.total_produced.get("wood", 0), _start_logs_total())


func test_well_timed_taps_fell_faster_than_holding() -> void:
	var tree: GatherNode = _node_of("wood")
	var axe: ToolDef = HarvestComponent.tool_for("axe")
	var harvest: HarvestComponent = _player.get_node("HarvestComponent")
	harvest.process_mode = Node.PROCESS_MODE_DISABLED
	_place_beside(tree)
	await wait_physics_frames(1)
	var dt: float = 1.0 / PHYSICS_HZ
	# Tap once at the start, then once each time the ring enters the last half of the window.
	harvest.step(dt, false, true)
	var tap_at: float = axe.swing_seconds - axe.timing_window_seconds * 0.5
	var since: float = 0.0
	var tapped: bool = false
	while tree.is_standing() and harvest.swings < 20:
		since += dt
		var tap: bool = not tapped and since >= tap_at
		tapped = tapped or tap
		var before: int = harvest.swings
		harvest.step(dt, false, tap)
		if harvest.swings > before:
			since = 0.0
			tapped = false
		await wait_physics_frames(1)
	assert_false(tree.is_standing())
	assert_eq(harvest.swings, ceili(tree.def.durability / (axe.damage * axe.timing_damage_multiplier)),
		"every tap after the first lands in the window")
	assert_lt(harvest.swings, ceili(tree.def.durability / axe.damage), "fewer swings than holding")


func test_full_backpack_leaves_logs_on_the_ground() -> void:
	_ledger.produce(PLAYER, "stone", Sim.balance.backpack_capacity_milli - 2000)
	var tree: GatherNode = _node_of("wood")
	var axe: ToolDef = HarvestComponent.tool_for("axe")
	_place_beside(tree)
	Input.action_press(&"tool_action")
	await wait_physics_frames(_frames(axe.swing_seconds * (ceili(tree.def.durability / axe.damage) - 1)) + 5)
	Input.action_release(&"tool_action")
	for drop_id: String in _new_drops():
		var at: Vector2 = Sim.simulation.harvesting.get_drop_position(drop_id)
		_teleport(Vector3(at.x, 0.0, at.y))
		await wait_physics_frames(_frames(Sim.balance.drop_seconds_per_unit * 3 + 0.1))
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 2000, "only what fits")
	var on_ground: int = 0
	for drop_id: String in _new_drops():
		on_ground += Sim.simulation.harvesting.get_drop_amount(drop_id)
	assert_eq(on_ground, tree.def.capacity_milli - 2000, "the rest waits on the ground")


func test_deposit_moves_unneeded_resources_into_storage() -> void:
	_teleport(IDLE_SPOT)
	_ledger.produce(PLAYER, "stone", 2000)
	_ledger.produce(PLAYER, "food", 2000)
	_place_beside(_depot())
	await wait_physics_frames(_frames(Sim.balance.deposit_seconds_per_unit * 4 + 0.2))
	assert_eq(_ledger.get_inventory_total(PLAYER), 0)
	assert_eq(_ledger.get_amount(STORAGE, "stone"), 2000)
	assert_eq(_ledger.get_amount(STORAGE, "food"), 22000)


func test_deposit_keeps_what_construction_still_needs() -> void:
	_teleport(IDLE_SPOT)
	_ledger.produce(PLAYER, "wood", 12000)
	_place_beside(_depot())
	await wait_physics_frames(_frames(1.0))
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 8000, "campfire still needs 8 wood")
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 4000)


func test_storage_hands_out_what_construction_needs() -> void:
	_teleport(IDLE_SPOT)
	_ledger.produce(STORAGE, "wood", 20000)
	_place_beside(_depot())
	await wait_physics_frames(_frames(1.5))
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 8000)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 12000)


func test_full_storage_keeps_items_in_backpack() -> void:
	_teleport(IDLE_SPOT)
	var stone_cap: int = _ledger.get_capacity(STORAGE, "stone")
	_ledger.produce(STORAGE, "stone", stone_cap)
	_ledger.produce(PLAYER, "stone", 2000)
	_place_beside(_depot())
	await wait_physics_frames(_frames(1.0))
	assert_eq(_ledger.get_amount(PLAYER, "stone"), 2000)
	assert_eq(_ledger.get_amount(STORAGE, "stone"), stone_cap)


func test_never_gathers_what_has_nowhere_to_go() -> void:
	var food_cap: int = _ledger.get_capacity(STORAGE, "food")
	_ledger.produce(STORAGE, "food", food_cap - _ledger.get_amount(STORAGE, "food") - 1000)
	var bush: GatherNode = _node_of("food")
	_place_beside(bush)
	await wait_physics_frames(_frames(bush.def.cycle_seconds * 3.0))
	assert_eq(_ledger.get_amount(PLAYER, "food"), 1000, "only the one unit storage can still take")
	var interaction: InteractionComponent = _player.get_node("InteractionComponent")
	assert_eq(interaction.blocked_resource, "food")
	assert_lt(_ledger.get_inventory_total(PLAYER), Sim.balance.backpack_capacity_milli, "backpack never fills with stuck food")


func test_backpack_shows_countable_pieces() -> void:
	# Character C: one resource-shaped piece per three units, per resource.
	_teleport(IDLE_SPOT)
	_ledger.produce(PLAYER, "wood", 7000)
	_ledger.produce(PLAYER, "food", 1000)
	assert_eq(_player.get_node("BackpackStack").get_child_count(), LoadPieces.pieces(7) + LoadPieces.pieces(1))
	assert_eq(LoadPieces.pieces(24), 8, "a full pack is eight pieces")
	assert_eq(LoadPieces.pieces(0), 0)


func _node_of(resource_id: String) -> GatherNode:
	# Nearest to spawn, so it is one of the guaranteed campsite props.
	var best: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if candidate.def.resource_id == resource_id and (best == null or candidate.global_position.length() < best.global_position.length()):
			best = candidate
	return best


func _depot() -> Node3D:
	return _main.get_node("StorageDepot")


## Puts the player just outside the target, on the side facing the map centre.
func _place_beside(target: Node3D) -> void:
	var away: Vector3 = -target.global_position
	away.y = 0.0
	_teleport(target.global_position + away.normalized() * 1.5)


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.reset_physics_interpolation()


func _frames(seconds: float) -> int:
	return ceili(seconds * PHYSICS_HZ)


func test_buried_cache_does_not_block_gathering_next_to_it() -> void:
	var cache: BuriedCache = _main.get_node("CacheNorth")
	var tree: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if candidate.def.resource_id == "wood" and (tree == null or candidate.global_position.distance_to(cache.global_position) < tree.global_position.distance_to(cache.global_position)):
			tree = candidate
	assert_false(Sim.simulation.discoveries.is_revealed(cache.cache_id))
	# Stand within reach of both the buried cache and the tree.
	_teleport((cache.global_position + tree.global_position) * 0.5)
	Input.action_press(&"tool_action")
	var axe: ToolDef = HarvestComponent.tool_for("axe")
	await wait_physics_frames(_frames(axe.swing_seconds * (ceili(tree.def.durability / axe.damage) - 1)) + 5)
	Input.action_release(&"tool_action")
	await wait_physics_frames(_frames(1.0))
	var interaction: InteractionComponent = _player.get_node("InteractionComponent")
	assert_ne(interaction.action, InteractionComponent.Action.PICKUP, "an unrevealed cache is not a pickup target")
	assert_false(tree.is_standing(), "chopping goes on next to the buried cache")


func test_new_game_starts_with_storm_felled_logs_by_camp() -> void:
	assert_eq(_start_drops.size(), 2)
	for drop_id: String in _start_drops:
		assert_eq(Sim.simulation.harvesting.get_drop_resource(drop_id), "wood")
		assert_lt(Sim.simulation.harvesting.get_drop_position(drop_id).length(), 6.0, "a few steps from the spawn")


## Drops made during the test (not the starting logs).
func _new_drops() -> Array[String]:
	var drops: Array[String] = []
	for drop_id: String in Sim.simulation.harvesting.get_drops():
		if not _start_drops.has(drop_id):
			drops.append(drop_id)
	return drops


func _start_logs_total() -> int:
	var total: int = 0
	for drop_id: String in _start_drops:
		total += Sim.simulation.harvesting.get_drop_amount(drop_id)
	return total


func _drop_total(resource_id: String) -> int:
	var total: int = 0
	for drop_id: String in _new_drops():
		if Sim.simulation.harvesting.get_drop_resource(drop_id) == resource_id:
			total += Sim.simulation.harvesting.get_drop_amount(drop_id)
	return total
