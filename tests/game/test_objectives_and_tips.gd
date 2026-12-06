extends GutTest
## QOL-F (FB-08, FB-15): the objective lists sub-objectives with real quantities and the next
## priority; its place is highlighted and pointed at when off screen; contextual tips show once when
## they matter, close when the player does the thing or dismisses them, and the fuel tip shows the
## fuel endurance until the player stores wood.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE

var _main: Node3D
var _sim: Simulation
var _tips: Tips
var _marker: ObjectiveMarker
var _player: Node3D


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_sim = Sim.simulation
	_tips = _main.get_node("Tips")
	_marker = _main.get_node("ObjectiveMarker")
	_player = _main.get_node("Player")
	await wait_physics_frames(2)


func after_each() -> void:
	Input.action_release(&"dismiss_tip")
	Input.action_release(&"highlight_objective")


func test_objective_shows_quantities_and_what_is_still_missing() -> void:
	_sim.ledger.produce(STORAGE, "wood", 1000)
	_complete("bld_campfire")
	await wait_process_frames(2)
	assert_eq(Objectives.current_step(), "build_shelter")
	var shelter: ConstructionSite = Objectives.site_for(get_tree(), "basic_shelter")
	assert_not_null(shelter)
	# Wood: the backpack and storage's spare cover it; stone: nothing anywhere.
	var wood_cost: int = shelter.def.cost_milli["wood"]
	var carried: int = mini(wood_cost, _sim.ledger.get_total_capacity(PLAYER))
	_sim.ledger.produce(PLAYER, "wood", carried)
	_sim.ledger.produce(STORAGE, "wood", Sim.balance.fuel_reserve_milli + wood_cost - carried)
	var text: String = _plain("\n".join(Objectives.site_lines(shelter)))
	assert_string_contains(text, "Next: Gather %d stone" % _u(shelter.def.cost_milli["stone"]), "stone is what is missing")
	assert_false(text.contains("wood"), "the backpack and spare storage cover the wood: not part of the next action")
	_sim.ledger.produce(STORAGE, "stone", shelter.def.cost_milli["stone"])
	InputPrompts.set_device(InputPrompts.Device.KEYBOARD_MOUSE)
	text = "\n".join(Objectives.site_lines(shelter))
	assert_string_contains(_plain(text), "Next: Hold", "everything is at hand: deliver")
	assert_string_contains(text, InputPrompts.KEYBOARD_DIR + "keyboard_e.svg", "with the interact glyph")
	await wait_process_frames(2)
	var hud_text: String = (_main.get_node("HUD/%ObjectiveLabel") as RichTextLabel).get_parsed_text()
	assert_string_contains(hud_text, "Build the shelter  0/%d" % _u(wood_cost + shelter.def.cost_milli["stone"]), "title with compact progress")
	assert_false(hud_text.contains("delivered"), "P1: per-material counts live on the plot and its card, not in the objective")
	var card: String = Hud.plot_details(shelter)
	assert_string_contains(_plain(card), "need %d  -  carrying %d" % [_u(wood_cost), _u(carried)], "the focused plot's card has the breakdown")


func test_a_plot_not_open_yet_says_what_opens_it() -> void:
	var geothermal: ConstructionSite = Objectives.site_for(get_tree(), "geothermal_station")
	var text: String = "\n".join(Objectives.site_lines(geothermal))
	assert_string_contains(text, "Opens after: build the Storage Expansion, search the Research Station", "P4: found, not waited for")


func test_objective_place_is_highlighted_and_pointed_at_off_screen() -> void:
	_sim.ledger.produce(STORAGE, "wood", 1000)
	await wait_process_frames(2)
	assert_eq(_marker.target, Objectives.site_for(get_tree(), "campfire") as Node3D, "the campfire plot")
	assert_true(_marker.is_highlighted(), "a new goal highlights its place")
	assert_false(_marker.is_arrow_shown(), "on screen: no arrow")
	_player.global_position = _marker.target.global_position + Vector3(80, 0, 80)
	await wait_physics_frames(30)
	await wait_process_frames(2)
	assert_true(_marker.is_arrow_shown(), "off screen: an arrow at the edge points to it")
	_marker._show_until_msec = 0
	await wait_process_frames(2)
	assert_false(_marker.is_highlighted())
	Input.action_press(&"highlight_objective")
	await wait_process_frames(2)
	assert_true(_marker.is_highlighted(), "O highlights it again")


func test_tips_show_once_and_close_when_done_or_dismissed() -> void:
	await wait_process_frames(2)
	assert_eq(_tips.current, "gather", "the first tip: how to gather")
	assert_string_contains((_main.get_node("HUD/%TipLabel") as RichTextLabel).get_parsed_text(), "GATHERING")
	_sim.ledger.produce(PLAYER, "wood", 1000)
	await wait_process_frames(2)
	assert_true(_tips.seen.has("gather"), "doing it closes the tip")
	assert_eq(_tips.current, "deliver", "carrying what the campfire needs: how to deliver")
	Input.action_press(&"dismiss_tip")
	await wait_process_frames(2)
	assert_true(_tips.seen.has("deliver"), "X dismisses it")
	assert_ne(_tips.current, "deliver", "and it does not come back")


func test_fuel_tip_explains_storage_fuel_and_waits_for_the_player_to_store_wood() -> void:
	_sim.ledger.produce(STORAGE, "wood", 1000)
	_complete("bld_campfire")
	_sim.ledger.produce(STORAGE, "wood", Sim.balance.fuel_reserve_milli)
	for i: int in 3:
		_sim.tick()
	await wait_process_frames(3)
	assert_eq(_tips.current, "fuel", "the fuel tip comes when the first fire burns")
	var body: String = _tips.body("fuel")
	assert_string_contains(body, "from STORAGE, not from your backpack")
	assert_string_contains(body, "lasts", "shows how long the stored wood lasts")
	await wait_process_frames(2)
	assert_eq(_tips.current, "fuel", "enough wood already stored: still explained")
	_sim.ledger.produce(PLAYER, "wood", 2000)
	assert_true(StorageCommands.deposit("wood", 2000).accepted > 0)
	await wait_process_frames(2)
	assert_true(_tips.seen.has("fuel"), "closes once the player stored wood")


# FB-18: with no wood in storage the fuel tip said "0 wood stored - lasts many min".
func test_fuel_tip_says_fires_are_out_when_storage_has_no_wood() -> void:
	_sim.ledger.produce(STORAGE, "wood", 1000)
	_complete("bld_campfire")
	_sim.ledger.consume(STORAGE, "wood", _sim.ledger.get_amount(STORAGE, "wood"))
	_sim.tick()
	var body: String = _tips.body("fuel")
	assert_string_contains(body, "0 wood stored - fires are out")
	assert_false(body.contains("many"))


func _complete(site_id: String) -> void:
	_sim.construction.start_site(site_id)
	var def: BuildingDef = _sim.construction.get_def(site_id)
	for resource_id: String in def.cost_milli:
		_sim.ledger.produce(STORAGE, resource_id, def.cost_milli[resource_id])
		_sim.construction.deliver(site_id, STORAGE, resource_id, def.cost_milli[resource_id])


func _u(milli: int) -> int:
	return floori(milli / 1000.0)


# Rich text without tags (images vanish), for wording checks.
func _plain(bbcode: String) -> String:
	var regex: RegEx = RegEx.create_from_string("\\[[^\\]]*\\]")
	return regex.sub(bbcode, "", true)
