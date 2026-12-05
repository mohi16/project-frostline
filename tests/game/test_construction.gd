extends GutTest
## Construction through the real scene: delivery, stages, labels, interruption, cancel, priorities.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: int = 60
const IDLE_SPOT: Vector3 = Vector3(0, 0, -30)
const CAMPFIRE: String = "bld_campfire"
const SHELTER: String = "bld_shelter"
const STORAGE_EXPANSION: String = "bld_storage_expansion"

var _main: Node3D
var _player: CharacterBody3D
var _ledger: ResourceLedger
var _construction: ConstructionLedger


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	add_child_autofree(AutoInteract.new())
	_player = _main.get_node("Player")
	_ledger = Sim.simulation.ledger
	_construction = Sim.simulation.construction
	_teleport(IDLE_SPOT)
	await wait_physics_frames(2)


func after_each() -> void:
	Input.action_release(&"cancel_build")


func test_only_campfire_is_open_at_start() -> void:
	assert_eq(_construction.get_state(CAMPFIRE), ConstructionLedger.ACTIVE)
	assert_eq(_construction.get_state(SHELTER), "")
	assert_false(_site(SHELTER).visible, "later plots stay hidden until unlocked")


func test_delivery_completes_campfire_and_unlocks_shelter() -> void:
	_ledger.produce(PLAYER, "wood", 12000)
	_place_at(_site(CAMPFIRE))
	await wait_physics_frames(_frames(8 * Sim.balance.deliver_seconds_per_unit + 0.3))
	assert_eq(_construction.get_state(CAMPFIRE), ConstructionLedger.COMPLETE)
	assert_eq(_ledger.get_amount(PLAYER, "wood"), 4000)
	assert_eq(_construction.get_state(SHELTER), ConstructionLedger.ACTIVE)
	assert_true(_site(SHELTER).visible)
	assert_eq(_construction.get_state(STORAGE_EXPANSION), "", "opens only when the shelter completes, not when it starts")


func test_stages_appear_progressively() -> void:
	var site: ConstructionSite = _site(SHELTER)
	_complete(CAMPFIRE)
	var stages: Node3D = site.get_node("%Stages")
	assert_eq(_visible_stages(stages), 0)
	var wood: int = site.def.cost_milli["wood"]
	var stone: int = site.def.cost_milli["stone"]
	@warning_ignore("integer_division") # whole units of an even total
	var half: int = (wood + stone) / 2
	_deliver(SHELTER, "wood", half)
	assert_eq(_visible_stages(stages), 2, "half the materials = half of 4 stages")
	_deliver(SHELTER, "wood", wood - half)
	_deliver(SHELTER, "stone", stone - 1000)
	assert_eq(_visible_stages(stages), 3, "last stage waits for completion")
	_deliver(SHELTER, "stone", 1000)
	assert_eq(_visible_stages(stages), stages.get_child_count())


func test_label_shows_remaining_materials() -> void:
	_ledger.produce(PLAYER, "wood", 3000)
	_construction.deliver(CAMPFIRE, PLAYER, "wood", 3000)
	var site: ConstructionSite = _site(CAMPFIRE)
	_teleport(site.global_position + Vector3(1.0, 0, 0)) # QOL-D: plot text only near the player
	await wait_process_frames(2)
	assert_eq((site.get_node("%Label") as Label3D).text, "CAMPFIRE")
	assert_eq((site.get_node("Needs/Need_wood") as Label3D).text, "5 more (3/8)", "a wood icon row says what is missing")


func test_plot_rows_show_an_icon_per_material_and_the_heat_a_building_uses() -> void:
	_construction.deliver(CAMPFIRE, PLAYER, "wood", 0)
	_ledger.produce(PLAYER, "wood", 8000)
	_construction.deliver(CAMPFIRE, PLAYER, "wood", 8000)
	var shelter: ConstructionSite = _site(SHELTER)
	_teleport(shelter.global_position + Vector3(1.0, 0, 0)) # QOL-D: plot text only near the player
	await wait_process_frames(2)
	var icons: Array[String] = []
	for child: Node in shelter.get_node("Needs").get_children():
		if child is Sprite3D:
			icons.append((child as Sprite3D).texture.resource_path.get_file())
	assert_eq(icons, ["stone.svg", "wood.svg", "heat.svg"] as Array[String], "materials in id order, then heat")
	assert_eq((shelter.get_node("Needs/Need_heat") as Label3D).text, "uses 1.0 heat")


func test_interrupted_delivery_keeps_partial_progress() -> void:
	_ledger.produce(PLAYER, "wood", 8000)
	_place_at(_site(CAMPFIRE))
	await wait_physics_frames(_frames(3.5 * Sim.balance.deliver_seconds_per_unit))
	_teleport(IDLE_SPOT)
	await wait_physics_frames(10)
	var delivered: int = _construction.get_delivered(CAMPFIRE, "wood")
	assert_between(delivered, 3000, 4000)
	assert_eq(_ledger.get_amount(PLAYER, "wood") + delivered, 8000, "nothing lost or duplicated")
	_place_at(_site(CAMPFIRE))
	await wait_physics_frames(_frames(8 * Sim.balance.deliver_seconds_per_unit))
	assert_eq(_construction.get_state(CAMPFIRE), ConstructionLedger.COMPLETE)


func test_hold_cancel_refunds_once() -> void:
	var before: int = _ledger.get_resource_total("wood")
	_ledger.produce(PLAYER, "wood", 4000)
	_construction.deliver(CAMPFIRE, PLAYER, "wood", 4000)
	_place_at(_site(CAMPFIRE))
	Input.action_press(&"cancel_build")
	await wait_physics_frames(_frames(0.5))
	assert_eq(_construction.get_delivered(CAMPFIRE, "wood"), 4000, "a short press does not cancel")
	await wait_physics_frames(_frames(InteractionComponent.CANCEL_HOLD_SECONDS))
	assert_eq(_construction.get_delivered(CAMPFIRE, "wood"), 0)
	assert_eq(_ledger.get_amount(STORAGE, "wood"), 4000, "refund goes to storage first")
	await wait_physics_frames(_frames(InteractionComponent.CANCEL_HOLD_SECONDS * 2))
	assert_eq(_ledger.get_resource_total("wood"), before + 4000, "holding longer does not refund again")


func test_cancel_blocked_when_refund_has_no_room() -> void:
	_ledger.produce(PLAYER, "wood", 4000)
	_construction.deliver(CAMPFIRE, PLAYER, "wood", 4000)
	_ledger.produce(STORAGE, "wood", _ledger.get_capacity(STORAGE, "wood"))
	_ledger.produce(PLAYER, "stone", Sim.balance.backpack_capacity_milli)
	_place_at(_site(CAMPFIRE))
	Input.action_press(&"cancel_build")
	await wait_physics_frames(_frames(InteractionComponent.CANCEL_HOLD_SECONDS + 0.2))
	assert_eq(_construction.get_delivered(CAMPFIRE, "wood"), 4000)
	await wait_process_frames(2)
	assert_string_contains((_site(CAMPFIRE).get_node("Needs/Hint") as Label3D).text, "No room to refund")


func test_hud_storage_line_has_icons_and_the_h_panel_the_net_change_per_minute() -> void:
	_ledger.produce(STORAGE, "stone", 6000)
	await wait_physics_frames(12)
	var storage: RichTextLabel = _main.get_node("HUD").get_node("%StorageLabel")
	assert_string_contains(storage.text, Icons.path("wood"))
	assert_string_contains(storage.text, Icons.path("stone"))
	# QOL-D: flows moved from the top bar to the details panel (H).
	var details: RichTextLabel = _main.get_node("HUD").get_node("%HeatLabel")
	assert_string_contains(details.get_parsed_text(), "+6.0/min", "stone produced in the last minute")


func test_delivery_beats_storage_and_gathering_when_reaches_overlap() -> void:
	var site: ConstructionSite = _site(CAMPFIRE)
	var depot: Node3D = _main.get_node("StorageDepot")
	depot.global_position = site.global_position + Vector3(2.0, 0, 0)
	var bush: GatherNode = _nearest_node("food")
	bush.global_position = site.global_position + Vector3(-1.5, 0, 0)
	_ledger.produce(PLAYER, "wood", 2000)
	_ledger.produce(PLAYER, "stone", 2000)
	_teleport(site.global_position + Vector3(0.5, 0, 0))
	await wait_physics_frames(1)
	var interaction: InteractionComponent = _player.get_node("InteractionComponent")
	assert_eq(interaction.action, InteractionComponent.Action.DELIVER)
	assert_eq(_ledger.get_amount(STORAGE, "stone"), 0, "storage waits while delivery has work")
	await wait_physics_frames(_frames(0.5))
	assert_eq(_construction.get_delivered(CAMPFIRE, "wood"), 2000)
	assert_eq(_ledger.get_amount(STORAGE, "stone"), 2000, "then storage takes the unneeded stone")
	await wait_physics_frames(5)
	assert_eq(interaction.action, InteractionComponent.Action.GATHER, "then foraging resumes")


func test_cancel_beats_delivery() -> void:
	_ledger.produce(PLAYER, "wood", 8000)
	_construction.deliver(CAMPFIRE, PLAYER, "wood", 2000)
	_place_at(_site(CAMPFIRE))
	Input.action_press(&"cancel_build")
	await wait_physics_frames(3)
	assert_eq((_player.get_node("InteractionComponent") as InteractionComponent).action, InteractionComponent.Action.CANCEL)
	assert_eq(_construction.get_delivered(CAMPFIRE, "wood"), 2000, "no delivery while cancelling")


func test_storage_expansion_raises_storage_capacity() -> void:
	_complete(CAMPFIRE)
	_complete(SHELTER)
	var before: int = _ledger.get_capacity(STORAGE, "wood")
	_complete(STORAGE_EXPANSION)
	assert_gt(_ledger.get_capacity(STORAGE, "wood"), before)


func _complete(site_id: String) -> void:
	var def: BuildingDef = _construction.get_def(site_id)
	for resource_id: String in def.cost_milli:
		var amount: int = _construction.get_remaining(site_id, resource_id)
		while amount > 0:
			var chunk: int = mini(amount, Sim.balance.backpack_capacity_milli)
			_ledger.produce(PLAYER, resource_id, chunk)
			_construction.deliver(site_id, PLAYER, resource_id, chunk)
			amount -= chunk


func _site(site_id: String) -> ConstructionSite:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null


func _nearest_node(resource_id: String) -> GatherNode:
	var best: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if candidate.def.resource_id == resource_id and (best == null or candidate.global_position.length() < best.global_position.length()):
			best = candidate
	return best


func _visible_stages(stages: Node3D) -> int:
	var count: int = 0
	for stage: Node in stages.get_children():
		if (stage as Node3D).visible:
			count += 1
	return count


func _place_at(site: Node3D) -> void:
	_teleport(site.global_position + Vector3(1.0, 0, 0))


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.reset_physics_interpolation()


func _frames(seconds: float) -> int:
	return ceili(seconds * PHYSICS_HZ)


## Delivers by command in backpack-sized loads (costs can exceed one load).
func _deliver(site_id: String, resource_id: String, amount: int) -> void:
	while amount > 0:
		var load: int = mini(amount, Sim.balance.backpack_capacity_milli)
		_ledger.produce(PLAYER, resource_id, load)
		_construction.deliver(site_id, PLAYER, resource_id, load)
		amount -= load

