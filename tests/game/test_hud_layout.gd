extends GutTest
## QOL-D (FB-01, FB-02, FB-03): the HUD fits every screen without clipping or overlapping, the
## permanent HUD is compact, details wait in the H panel, the heating overlay is off by default, and
## world labels show only near the player.
##
## The project scales the UI from a 1280x800 base (stretch canvas_items, aspect expand), so every
## window maps to a logical size at least 1280 wide and 800 high: 1280x800 (16:10, Steam Deck),
## 1422x800 (16:9: 1280x720, 1920x1080, 2560x1440), taller windows such as 1280x1024.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const LOGICAL_SIZES: Array[Vector2i] = [Vector2i(1280, 800), Vector2i(1422, 800), Vector2i(1280, 1024)]

var _viewport: SubViewport
var _main: Node3D


func after_each() -> void:
	ViewOptions.heat_overlay = false
	if is_instance_valid(_viewport):
		_viewport.free()


func test_hud_fits_and_does_not_overlap_at_every_logical_size() -> void:
	for size: Vector2i in LOGICAL_SIZES:
		await _load_busy_game(size)
		var hud: CanvasLayer = _main.get_node("HUD")
		var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(size))
		for control: Control in _visible_leaves(hud):
			var rect: Rect2 = control.get_global_rect()
			assert_true(screen.grow(1.0).encloses(rect), "%s fits inside %s (got %s)" % [control.name, size, rect])
		var top: Array[Control] = _visible_leaves(hud.get_node("Margin"))
		var survival: Array[Control] = _visible_leaves(hud.get_node("Survival"))
		var bottom: Array[Control] = _visible_leaves(hud.get_node("%BottomCenter"))
		var details: Array[Control] = _visible_leaves(hud.get_node("%Heat"))
		assert_false(details.is_empty(), "the H panel is open in this test")
		assert_true((hud.get_node("%Tip") as Control).visible, "a tip is showing in this test (QOL-F)")
		for pair: Array in [[top, details], [survival, bottom], [details, bottom], [top, bottom], [top, survival], [survival, details]]:
			for a: Control in pair[0]:
				for b: Control in pair[1]:
					assert_false(a.get_global_rect().grow(-1.0).intersects(b.get_global_rect().grow(-1.0)),
						"%s and %s overlap at %s" % [a.name, b.name, size])
		_viewport.free()


func test_storage_panel_fits_every_logical_size() -> void:
	# QOL-H: the storage panel at its fullest (plots strip, a refusal with the reserve override).
	for size: Vector2i in LOGICAL_SIZES:
		await _load_busy_game(size)
		var menus: GameMenus = _main.get_node("GameMenus")
		Sim.simulation.ledger.produce(STORAGE, "stone", 20000)
		Sim.simulation.ledger.consume(PLAYER, "food", Sim.simulation.ledger.get_amount(PLAYER, "food"))
		menus.open_storage()
		menus._show_message(StorageCommands.reason_text(TransactionResult.rejection(1000, StorageCommands.FUEL_RESERVE), "wood"))
		menus._reserve_button.visible = true
		await wait_seconds(GameMenus.OPEN_SECONDS + 0.1)
		var panel: Rect2 = menus.storage_panel.get_global_rect()
		assert_true(Rect2(Vector2.ZERO, Vector2(size)).encloses(panel), "the storage panel fits %s (got %s)" % [size, panel])
		assert_true((menus.storage_panel.find_child("PlotsStrip", true, false) as Control).visible, "worst case: the plots strip shows")
		for control: Control in _visible_leaves(menus.storage_panel):
			assert_true(panel.grow(1.0).encloses(control.get_global_rect()), "%s inside the panel at %s" % [control.name, size])
		_viewport.free()


func test_game_menu_fits_every_logical_size() -> void:
	# Phase 10: the Esc menu with a message showing.
	for size: Vector2i in LOGICAL_SIZES:
		await _load_busy_game(size)
		var menus: GameMenus = _main.get_node("GameMenus")
		menus.open_system()
		menus._system_message.text = "Could not load Slot 1: save: not valid JSON (line 1); backup: sim.weather.state: unknown weather state"
		await wait_seconds(GameMenus.OPEN_SECONDS + 0.1)
		var panel: Rect2 = menus.system_panel.get_global_rect()
		assert_true(Rect2(Vector2.ZERO, Vector2(size)).encloses(panel), "the game menu fits %s (got %s)" % [size, panel])
		for control: Control in _visible_leaves(menus.system_panel):
			assert_true(panel.grow(1.0).encloses(control.get_global_rect()), "%s inside the menu at %s" % [control.name, size])
		_viewport.free()


func test_start_menu_fits_every_logical_size() -> void:
	for size: Vector2i in LOGICAL_SIZES:
		await _load_busy_game(size)
		var menu: StartMenu = StartMenu.new()
		menu.auto_open = false
		_main.add_child(menu)
		menu.open()
		menu.message.text = "Could not continue: save: not valid JSON (line 1); backup: sim.weather.state: unknown weather state"
		# Measured unpaused so the layout settles under the test runner; the menu stays up.
		get_tree().paused = false
		await wait_process_frames(3)
		var panel: Rect2 = menu.panel.get_global_rect()
		assert_true(Rect2(Vector2.ZERO, Vector2(size)).encloses(panel), "the start menu fits %s (got %s)" % [size, panel])
		for control: Control in _visible_leaves(menu.panel):
			assert_true(panel.grow(1.0).encloses(control.get_global_rect()), "%s inside the start menu at %s" % [control.name, size])
		StartMenu.shown = false
		_viewport.free()


func test_permanent_hud_is_compact_and_details_wait_for_h() -> void:
	await _load_busy_game(Vector2i(1280, 800))
	ViewOptions.heat_overlay = false
	await wait_process_frames(2)
	var hud: CanvasLayer = _main.get_node("HUD")
	assert_false((hud.get_node("%Heat") as Control).visible, "details hidden until H")
	var top: RichTextLabel = hud.get_node("%StorageLabel")
	assert_eq(top.get_parsed_text().count("\n"), 0, "one top bar line at 1280")
	assert_false(top.get_parsed_text().contains("/min"), "no flow rates in the permanent HUD")
	assert_false(top.get_parsed_text().contains("Backpack"), "P1: the backpack has its own corner")
	assert_false(top.get_parsed_text().contains("Settlers"), "P1: settlers are in the Tab panel")
	var carry: RichTextLabel = hud.get_node("%CarryLabel")
	assert_string_contains(carry.get_parsed_text(), "Backpack", "bottom right: the backpack load")
	var viewport_size: Vector2 = Vector2(1280, 800)
	assert_gt(carry.get_global_rect().position.x, viewport_size.x * 0.5, "in the right half")
	assert_gt(carry.get_global_rect().position.y, viewport_size.y * 0.75, "at the bottom")
	for line: String in ["Fuel", "demand", "Net"]:
		assert_false(top.get_parsed_text().contains(line), line + " belongs to the H panel")
	Input.action_press(&"heat_overlay")
	await wait_process_frames(2)
	Input.action_release(&"heat_overlay")
	await wait_process_frames(2)
	assert_true(ViewOptions.heat_overlay, "H toggles the overlay")
	var details: String = (hud.get_node("%HeatLabel") as RichTextLabel).get_parsed_text()
	for line: String in ["HEAT", "Fuel", "SETTLEMENT", "Net"]:
		assert_string_contains(details, line)


func test_heating_overlay_is_off_by_default_and_shows_coverage_on_h() -> void:
	await _load_busy_game(Vector2i(1280, 800))
	ViewOptions.heat_overlay = false
	await wait_process_frames(2)
	var source: HeatSource = null
	for node: Node in get_tree().get_nodes_in_group(HeatSource.GROUP):
		if (node as HeatSource).is_active() and node.get_parent() is ConstructionSite:
			source = node
	assert_not_null(source)
	assert_false(source._disc.visible, "no warm circles in the normal view")
	assert_false((_main.get_node("HeatOverlay") as Node3D).visible)
	ViewOptions.heat_overlay = true
	await wait_process_frames(2)
	assert_true(source._disc.visible, "the overlay shows them")
	assert_true((_main.get_node("HeatOverlay") as Node3D).visible, "and the coverage rings")


func test_world_labels_show_only_near_the_player() -> void:
	await _load_busy_game(Vector2i(1280, 800))
	var player: Node3D = _main.get_node("Player")
	var far: ConstructionSite = _site("bld_relay_1")
	player.global_position = far.global_position + Vector3(ConstructionSite.NAME_DISTANCE + 4.0, 0, 0)
	await wait_process_frames(2)
	assert_false((far.get_node("%Label") as Label3D).visible, "a distant plot shows no text")
	player.global_position = far.global_position + Vector3(ConstructionSite.ROWS_NEAR + 2.0, 0, 0)
	await wait_process_frames(2)
	assert_true((far.get_node("%Label") as Label3D).visible, "its name shows nearer")
	assert_false((far.get_node("Needs") as Node3D).visible, "the material rows only right next to it")
	player.global_position = far.global_position + Vector3(1.0, 0, 0)
	await wait_process_frames(2)
	assert_true((far.get_node("Needs") as Node3D).visible)


# A game with everything the HUD can show at once: storage, heat, settlers, a full backpack and its
# warning, an open plot highlighted with its materials and prompt, the objective with its
# sub-objectives, a tip (fuel), and the H panel open.
func _load_busy_game(size: Vector2i) -> void:
	Sim.reset()
	_viewport = SubViewport.new()
	_viewport.size = size
	add_child(_viewport)
	_main = MAIN_SCENE.instantiate()
	_viewport.add_child(_main)
	await wait_physics_frames(2)
	var sim: Simulation = Sim.simulation
	for site_id: String in ["bld_campfire", "bld_shelter"]:
		var def: BuildingDef = sim.construction.get_def(site_id)
		for resource_id: String in def.cost_milli:
			sim.ledger.produce(STORAGE, resource_id, def.cost_milli[resource_id])
			sim.construction.deliver(site_id, STORAGE, resource_id, def.cost_milli[resource_id])
	sim.ledger.produce(STORAGE, "wood", 20000) # fuel: the fires burn
	sim.population.register_survivor("srv_layout", Vector2(0, 2))
	sim.ledger.produce(PLAYER, "food", sim.ledger.get_total_capacity(PLAYER))
	var relay: ConstructionSite = _site("bld_relay_1")
	var player: Node3D = _main.get_node("Player")
	player.global_position = relay.global_position + Vector3(1.0, 0, 0)
	ViewOptions.heat_overlay = true
	await wait_physics_frames(4)
	await wait_process_frames(4)


func _visible_leaves(root: Node) -> Array[Control]:
	var leaves: Array[Control] = []
	for node: Node in root.find_children("*", "Control", true, false):
		var control: Control = node
		if not control.is_visible_in_tree() or control is Container or control.get_global_rect().size == Vector2.ZERO:
			continue
		if control is Label and (control as Label).text.is_empty():
			continue
		if control is RichTextLabel and (control as RichTextLabel).text.is_empty():
			continue
		leaves.append(control)
	return leaves


func _site(site_id: String) -> ConstructionSite:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null


func test_workshop_panel_fits_every_logical_size() -> void:
	# P5: every upgrade row with a cost and a status, and a message.
	for size: Vector2i in LOGICAL_SIZES:
		await _load_busy_game(size)
		var menus: GameMenus = _main.get_node("GameMenus")
		menus.open_workshop()
		menus._workshop_message.text = "Not enough in storage"
		await wait_seconds(GameMenus.OPEN_SECONDS + 0.1)
		var panel: Rect2 = menus.workshop_panel.get_global_rect()
		assert_true(Rect2(Vector2.ZERO, Vector2(size)).encloses(panel), "the workshop panel fits %s (got %s)" % [size, panel])
		for control: Control in _visible_leaves(menus.workshop_panel):
			assert_true(panel.grow(1.0).encloses(control.get_global_rect()), "%s inside the workshop at %s" % [control.name, size])
		_viewport.free()
