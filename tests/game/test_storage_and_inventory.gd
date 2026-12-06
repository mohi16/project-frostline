extends GutTest
## QOL-C (FB-04, FB-05, FB-06, FB-12): the storage panel (E at storage), the inventory panel (Tab),
## dropping resources, the fuel reserve shown and deliberately overridable, the plot's material
## details, and a backpack of 24.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: int = 60
const UNIT: int = ResourceLedger.MILLI_PER_UNIT

var _main: Node3D
var _sim: Simulation
var _player: CharacterBody3D
var _menus: GameMenus


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_sim = Sim.simulation
	_player = _main.get_node("Player")
	_menus = _main.get_node("GameMenus")
	await wait_physics_frames(2)


func after_each() -> void:
	for action: StringName in [&"interact", &"inventory", &"ui_cancel"]:
		Input.action_release(action)


func test_backpack_holds_24() -> void:
	assert_eq(_sim.ledger.get_total_capacity(PLAYER), 24 * UNIT, "FB-06: provisional 24")


func test_interact_at_storage_opens_the_panel_and_freezes_the_player() -> void:
	await _open_storage()
	assert_true(_menus.storage_panel.visible)
	assert_eq(_player.process_mode, Node.PROCESS_MODE_DISABLED, "the player stands still while the panel is open")
	await _tap(&"ui_cancel")
	assert_false(_menus.is_open(), "Esc / B closes it")
	assert_eq(_player.process_mode, Node.PROCESS_MODE_INHERIT)
	await wait_seconds(GameMenus.CLOSE_SECONDS + 0.1)
	assert_false(_menus.storage_panel.visible, "hidden once the closing animation ends")


func test_take_and_put_one_five_and_all() -> void:
	_sim.ledger.produce(STORAGE, "stone", 12 * UNIT)
	await _open_storage()
	_menus.transfer("stone", "withdraw", 1)
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 1 * UNIT)
	_menus.transfer("stone", "withdraw", 5)
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 6 * UNIT)
	_menus.transfer("stone", "deposit", 0)
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 0, "put all")
	_menus.transfer("stone", "withdraw", 0)
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 12 * UNIT, "take all")
	_assert_conserved()


func test_refusals_are_explained_never_silent() -> void:
	_sim.ledger.produce(PLAYER, "food", 24 * UNIT)
	_sim.ledger.produce(STORAGE, "stone", 4 * UNIT)
	await _open_storage()
	var result: TransactionResult = _menus.transfer("stone", "withdraw", 1)
	assert_false(result.ok)
	assert_string_contains(_message(), "Backpack full")
	_sim.ledger.produce(STORAGE, "food", _sim.ledger.get_free_capacity(STORAGE, "food"))
	_menus.transfer("food", "deposit", 1)
	assert_string_contains(_message(), "no room")


func test_fuel_reserve_is_shown_and_only_taken_on_purpose() -> void:
	_sim.ledger.produce(STORAGE, "wood", 8 * UNIT)
	_sim.construction.deliver("bld_campfire", STORAGE, "wood", 8 * UNIT)
	_set_storage("wood", 14 * UNIT)
	await _open_storage()
	var reserve: int = _sim.fuel_reserve_milli("wood")
	_menus.refresh()
	assert_string_contains(_menus._fuel_label.text, "%d kept for fires" % (reserve / UNIT), "the reserve is shown in the fuel section")
	var override: Button = _menus.storage_panel.find_child("TakeReserve", true, false)
	assert_false(override.visible, "no override until the player tries to take the reserve (QOL-H)")
	_menus.transfer("wood", "withdraw", 0)
	assert_eq(_sim.ledger.get_amount(STORAGE, "wood"), reserve, "the fuel reserve stays")
	assert_false(override.visible)
	var result: TransactionResult = _menus.transfer("wood", "withdraw", 1)
	assert_false(result.ok)
	assert_string_contains(_message(), "kept for the fires")
	assert_true(override.visible, "the refusal offers the override")
	_menus.take_reserve_anyway()
	assert_eq(_sim.ledger.get_amount(STORAGE, "wood"), reserve - UNIT, "taken only when asked")
	assert_false(override.visible)


func test_a_pack_full_of_food_is_swapped_for_wood_and_stone_and_delivered() -> void:
	# The acceptance case: carrying only food, deposit it, take what the shelter needs, build.
	_sim.ledger.produce(STORAGE, "wood", 8 * UNIT)
	_sim.construction.deliver("bld_campfire", STORAGE, "wood", 8 * UNIT)
	_sim.ledger.produce(PLAYER, "food", 24 * UNIT)
	_sim.ledger.produce(STORAGE, "wood", 30 * UNIT)
	_sim.ledger.produce(STORAGE, "stone", 20 * UNIT)
	await _open_storage()
	_menus.transfer("food", "deposit", 0)
	assert_lt(_sim.ledger.get_amount(PLAYER, "food"), 24 * UNIT, "food deposited as far as storage has room")
	if _sim.ledger.get_amount(PLAYER, "food") > 0:
		# Food storage is full: the rest goes on the ground (still there to pick up later).
		assert_false(StorageCommands.drop("food", 24 * UNIT, _player).is_empty())
	_menus.quick_take_for_tests()
	var stone_needed: int = _sim.construction.get_def("bld_shelter").cost_milli["stone"]
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), stone_needed, "the stone the shelter needs")
	assert_eq(_sim.ledger.get_amount(PLAYER, "wood"), _sim.ledger.get_total_capacity(PLAYER) - stone_needed, "and wood up to a full pack")
	_menus.close()
	var shelter: ConstructionSite = _site("bld_shelter")
	_teleport(shelter.global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(2)
	assert_string_contains(Hud.plot_details(shelter), "need")
	Input.action_press(&"interact")
	await wait_physics_frames(PHYSICS_HZ * 4)
	Input.action_release(&"interact")
	assert_gt(_sim.construction.get_progress("bld_shelter"), 0.5, "the shelter went up")
	_assert_conserved()


func test_take_what_open_plots_need_in_one_click() -> void:
	await _open_storage()
	assert_false((_menus.storage_panel.find_child("PlotsStrip", true, false) as Control).visible, "hidden while storage has nothing the plots need")
	_sim.ledger.produce(STORAGE, "wood", 30 * UNIT)
	await wait_process_frames(2)
	assert_true((_menus.storage_panel.find_child("PlotsStrip", true, false) as Control).visible, "shown when it applies (QOL-H)")
	var panel_button: Button = _menus.storage_panel.find_child("TakeForPlots", true, false)
	panel_button.pressed.emit()
	assert_eq(_sim.ledger.get_amount(PLAYER, "wood"), 8 * UNIT, "exactly what the campfire still needs")


func test_clicking_a_card_moves_the_chosen_amount_across() -> void:
	# QOL-H: no per-resource buttons; a card click moves the shared amount (1 / 5 / All).
	_sim.ledger.produce(STORAGE, "stone", 12 * UNIT)
	await _open_storage()
	for node: Node in _menus.storage_panel.find_children("*", "Button", true, false):
		var text: String = (node as Button).text
		assert_false(text in ["Take 1", "Take 5", "Take all", "Put 1", "Put 5", "Put all"], "no per-resource transfer buttons: " + text)
	var storage_stone: Button = _card("storage", "stone")
	var backpack_stone: Button = _card("backpack", "stone")
	assert_true(backpack_stone.disabled, "nothing carried: the backpack card is disabled")
	storage_stone.pressed.emit()
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 1 * UNIT, "the default amount is 1")
	(_menus.storage_panel.find_child("Amount_5", true, false) as Button).pressed.emit()
	storage_stone.pressed.emit()
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 6 * UNIT)
	await wait_process_frames(1)
	assert_false(backpack_stone.disabled)
	(_menus.storage_panel.find_child("Amount_all", true, false) as Button).pressed.emit()
	backpack_stone.pressed.emit()
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 0, "All puts everything back")
	_sim.ledger.produce(PLAYER, "food", 3 * UNIT)
	(_menus.storage_panel.find_child("DepositAll", true, false) as Button).pressed.emit()
	assert_eq(_sim.ledger.get_inventory_total(PLAYER), 0, "one Deposit everything action")
	await wait_process_frames(1)
	assert_true((_menus.storage_panel.find_child("DepositAll", true, false) as Button).disabled, "nothing left to deposit")
	_assert_conserved()


func test_dragging_a_card_onto_the_other_column_moves_it() -> void:
	_sim.ledger.produce(STORAGE, "stone", 12 * UNIT)
	await _open_storage()
	var data: Dictionary = {"frostline_resource": "stone", "from": "storage"}
	assert_false(_menus._can_drop(Vector2.ZERO, data, "storage"), "not onto its own column")
	assert_true(_menus._can_drop(Vector2.ZERO, data, "backpack"))
	_menus.selected_units = 5
	_menus._drop_on(Vector2.ZERO, data, "backpack")
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 5 * UNIT)
	_menus._drop_on(Vector2.ZERO, {"frostline_resource": "stone", "from": "backpack"}, "storage")
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 0)
	_assert_conserved()


func test_tab_opens_the_backpack_and_dropping_keeps_the_resource_on_the_ground() -> void:
	_sim.ledger.produce(PLAYER, "food", 5 * UNIT)
	_teleport(Vector3(-20, 0, -20))
	await wait_physics_frames(2)
	await _tap(&"inventory")
	assert_true(_menus.inventory_panel.visible)
	var drop_all: Button = null
	for node: Node in _menus.inventory_panel.find_children("*", "Button", true, false):
		if (node as Button).text == "Drop all" and drop_all == null:
			drop_all = node
	assert_not_null(drop_all, "a drop button per resource")
	var before: Array[String] = _sim.harvesting.get_drops()
	var drop_id: String = StorageCommands.drop("food", 5 * UNIT, _player)
	assert_false(drop_id.is_empty())
	assert_false(before.has(drop_id))
	assert_eq(_sim.harvesting.get_drop_amount(drop_id), 5 * UNIT, "on the ground, not deleted")
	assert_eq(_sim.ledger.get_amount(PLAYER, "food"), 0)
	await _tap(&"inventory")
	assert_false(_menus.is_open(), "Tab again closes")
	await wait_physics_frames(PHYSICS_HZ)
	assert_eq(_sim.harvesting.get_drop_amount(drop_id), 5 * UNIT, "landed beyond the pickup range: not picked straight back up")
	_assert_conserved()


func _open_storage() -> void:
	_teleport(_main.get_node("StorageDepot").global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(2)
	await _tap(&"interact")
	assert_true(_menus.storage_panel.visible, "E at storage opens the storage panel")


func _card(side: String, resource_id: String) -> Button:
	return _menus.storage_panel.find_child("Card_%s_%s" % [side, resource_id], true, false)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await wait_physics_frames(2)
	Input.action_release(action)
	await wait_process_frames(2)


func _message() -> String:
	return _menus.storage_message()


func _set_storage(resource_id: String, amount: int) -> void:
	var stored: int = _sim.ledger.get_amount(STORAGE, resource_id)
	if stored > amount:
		_sim.ledger.consume(STORAGE, resource_id, stored - amount)
	elif stored < amount:
		_sim.ledger.produce(STORAGE, resource_id, amount - stored)


func _site(site_id: String) -> ConstructionSite:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.reset_physics_interpolation()


func _assert_conserved() -> void:
	var ledger: ResourceLedger = _sim.ledger
	for resource_id: String in ["wood", "stone", "food"]:
		var expected: int = ledger.starting_stock.get(resource_id, 0) + ledger.total_produced.get(resource_id, 0) \
			- ledger.total_consumed.get(resource_id, 0) - ledger.total_lost.get(resource_id, 0)
		assert_eq(ledger.get_resource_total(resource_id), expected, resource_id + " conserved")
