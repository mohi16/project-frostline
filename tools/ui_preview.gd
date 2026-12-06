extends Node
## Opt-in rendered QA only (QOL-H): opens a window, saves frames of the storage and inventory panels
## and the game and start menus
## at the logical sizes the HUD supports, then exits. Run only with user permission (AGENTS.md).
## Output stays under ignored .godot/ui_qa/.

const OUTPUT_DIR: String = "res://.godot/ui_qa"
const SETTLE_FRAMES: int = 45
const WINDOW_SETTLE_FRAMES: int = 5
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const UNIT: int = ResourceLedger.MILLI_PER_UNIT

@export var player: CharacterBody3D


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("UI preview needs a real renderer, not headless/dummy output.")
		get_tree().quit(1)
		return
	Sim.set_process(false)
	await get_tree().process_frame
	# Fixture changes must not trigger controller rumble or camera punches.
	get_parent().get_node("Feedback").free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var sim: Simulation = Sim.simulation
	var menus: GameMenus = get_parent().get_node("GameMenus")
	player.global_position = get_parent().get_node("StorageDepot").global_position + Vector3(2.5, 0, 2.0)
	player.reset_physics_interpolation()
	# The campfire burns: the fuel section has a reserve and an endurance to show.
	sim.ledger.produce(PLAYER, "wood", 8 * UNIT)
	sim.construction.deliver("bld_campfire", PLAYER, "wood", 8 * UNIT)
	sim.heat.refresh()
	sim.heat.tick()
	_set_amount(STORAGE, "wood", 14 * UNIT)
	_set_amount(STORAGE, "stone", 6 * UNIT)
	_set_amount(STORAGE, "food", 20 * UNIT)
	_set_amount(PLAYER, "stone", 12 * UNIT)
	# P1: the permanent HUD with the prompt for each device (never both), standing at the depot.
	var at_depot: Vector3 = player.global_position
	player.global_position = get_parent().get_node("StorageDepot").global_position + Vector3(1.2, 0, 1.0)
	player.reset_physics_interpolation()
	InputPrompts.set_device(InputPrompts.Device.KEYBOARD_MOUSE)
	await _capture("00_hud_keyboard", Vector2i(1280, 800))
	InputPrompts.set_device(InputPrompts.Device.GAMEPAD)
	await _capture("00_hud_gamepad", Vector2i(1280, 800))
	InputPrompts.set_device(InputPrompts.Device.KEYBOARD_MOUSE)
	player.global_position = at_depot
	player.reset_physics_interpolation()
	menus.open_storage()
	await _capture("01_storage", Vector2i(1280, 800))
	# Hover on a card, and a refused withdrawal of the fuel reserve with its override.
	_set_amount(STORAGE, "wood", sim.fuel_reserve_milli("wood"))
	menus.transfer("wood", "withdraw", 1)
	await _capture("02_storage_reserve_refusal_hover", Vector2i(1422, 800), menus.storage_panel.find_child("Card_storage_food", true, false))
	# A full backpack: the storage cards are disabled.
	_set_amount(PLAYER, "stone", 0)
	_set_amount(PLAYER, "food", 24 * UNIT)
	menus.open_storage()
	await _capture("03_storage_backpack_full", Vector2i(1280, 1024))
	menus.open_inventory()
	await _capture("04_inventory", Vector2i(1280, 800))
	# Phase 10 game menu (Esc). Opened only: saving here would write the user's real save slots.
	menus.open_system()
	await _capture("05_game_menu", Vector2i(1280, 800))
	await _capture("06_game_menu", Vector2i(1920, 1080))
	# Start menu (shown at launch); opened by hand because this tool is not the launched game.
	menus.close()
	for i: int in 20:
		await get_tree().process_frame
	var start: StartMenu = StartMenu.new()
	start.auto_open = false
	get_parent().add_child(start)
	start.open()
	await _capture("07_start_menu", Vector2i(1280, 800))
	await _capture("08_start_menu", Vector2i(1920, 1080))
	get_tree().paused = false
	InputPrompts.set_device(InputPrompts.Device.KEYBOARD_MOUSE)
	print("UI frames saved under .godot/ui_qa/.")
	get_tree().quit()


func _capture(file_name: String, size: Vector2i, hover: Control = null) -> void:
	var window: Window = get_window()
	window.unresizable = true
	window.mode = Window.MODE_WINDOWED
	window.size = size
	for i: int in WINDOW_SETTLE_FRAMES:
		await get_tree().process_frame
	window.size = size
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	if hover != null:
		var motion: InputEventMouseMotion = InputEventMouseMotion.new()
		motion.position = hover.get_global_rect().get_center()
		motion.global_position = motion.position
		get_viewport().push_input(motion)
		for i: int in 3:
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image.get_size() != size:
		print("Note: %s rendered at %s, not %s." % [file_name, image.get_size(), size])
	image.save_png(OUTPUT_DIR.path_join("%s_%dx%d.png" % [file_name, image.get_size().x, image.get_size().y]))


func _set_amount(inventory_id: String, resource_id: String, amount: int) -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	var current: int = ledger.get_amount(inventory_id, resource_id)
	if current > amount:
		ledger.consume(inventory_id, resource_id, current - amount)
	elif current < amount:
		ledger.produce(inventory_id, resource_id, amount - current)
