extends GutTest
## QOL-B (FB-04, FB-11, FB-14): walking somewhere never spends or moves resources; the interact input
## (E / gamepad A) acts on one highlighted target, holding delivers, releasing stops, and a held
## interaction never switches to another target.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: int = 60
const CAMPFIRE: String = "bld_campfire"

var _main: Node3D
var _sim: Simulation
var _player: CharacterBody3D
var _interaction: InteractionComponent


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_sim = Sim.simulation
	_player = _main.get_node("Player")
	_interaction = _player.get_node("InteractionComponent")
	await wait_physics_frames(2)


func after_each() -> void:
	Input.action_release(&"interact")


func test_walking_up_to_a_plot_delivers_nothing() -> void:
	_sim.ledger.produce(PLAYER, "wood", 8000)
	_teleport(_site(CAMPFIRE).global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(PHYSICS_HZ * 2)
	assert_eq(_sim.construction.get_delivered(CAMPFIRE, "wood"), 0, "standing there spends nothing")
	assert_eq(_interaction.focus, _site(CAMPFIRE), "but the plot is the highlighted target")
	assert_eq(_interaction.prompt_verb, "Build Campfire")
	assert_true(_interaction.prompt_hold, "delivering is held")
	InputPrompts.set_device(InputPrompts.Device.KEYBOARD_MOUSE)
	assert_eq(InputPrompts.plain(&"interact", _interaction.prompt_verb, true), "Hold E Build Campfire", "P1: one key, keyboard")
	InputPrompts.set_device(InputPrompts.Device.GAMEPAD)
	assert_eq(InputPrompts.plain(&"interact", _interaction.prompt_verb, true), "Hold A Build Campfire", "P1: one button, gamepad")
	InputPrompts.set_device(InputPrompts.Device.KEYBOARD_MOUSE)


func test_holding_interact_delivers_and_releasing_stops_at_once() -> void:
	_sim.ledger.produce(PLAYER, "wood", 8000)
	_teleport(_site(CAMPFIRE).global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(2)
	Input.action_press(&"interact")
	await wait_physics_frames(ceili(3.5 * Sim.balance.deliver_seconds_per_unit * PHYSICS_HZ))
	Input.action_release(&"interact")
	await wait_physics_frames(1)
	var delivered: int = _sim.construction.get_delivered(CAMPFIRE, "wood")
	assert_between(delivered, 3000, 4000, "units went in while held")
	await wait_physics_frames(PHYSICS_HZ)
	assert_eq(_sim.construction.get_delivered(CAMPFIRE, "wood"), delivered, "nothing more after release")


func test_standing_at_storage_moves_nothing_until_interact() -> void:
	_sim.ledger.produce(PLAYER, "stone", 4000)
	_teleport(_main.get_node("StorageDepot").global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(PHYSICS_HZ * 2)
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 4000, "walking past storage does not empty the backpack")
	assert_eq(_interaction.prompt_verb, "Storage")
	Input.action_press(&"interact")
	await wait_physics_frames(2)
	Input.action_release(&"interact")
	await wait_process_frames(2)
	assert_true((_main.get_node("GameMenus") as GameMenus).storage_panel.visible, "E opens the storage panel (QOL-C)")
	assert_eq(_sim.ledger.get_amount(PLAYER, "stone"), 4000, "opening it moves nothing")


func test_a_held_interaction_never_switches_target_without_a_new_press() -> void:
	_sim.ledger.produce(PLAYER, "wood", 8000)
	_sim.ledger.produce(PLAYER, "food", 4000)
	_teleport(_site(CAMPFIRE).global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(2)
	Input.action_press(&"interact")
	await wait_physics_frames(PHYSICS_HZ * 2)
	assert_eq(_sim.construction.get_state(CAMPFIRE), ConstructionLedger.COMPLETE, "delivered while held")
	assert_true(_interaction.awaiting_release, "the held delivery ended")
	# Still holding, walk to storage: the food (no plot needs it) must not be deposited by the same hold.
	_teleport(_main.get_node("StorageDepot").global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(PHYSICS_HZ)
	assert_eq(_sim.ledger.get_amount(PLAYER, "food"), 4000, "no silent switch to storage")
	assert_false((_main.get_node("GameMenus") as GameMenus).storage_panel.visible, "nor opens storage")
	Input.action_release(&"interact")
	await wait_physics_frames(2)
	Input.action_press(&"interact")
	await wait_physics_frames(2)
	await wait_process_frames(2)
	assert_true((_main.get_node("GameMenus") as GameMenus).storage_panel.visible, "a fresh press opens storage")


func test_a_plot_you_carry_nothing_for_says_what_it_needs() -> void:
	_teleport(_site(CAMPFIRE).global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(2)
	assert_eq(_interaction.focus_action, InteractionComponent.Action.NONE)
	assert_string_contains(_interaction.prompt, "Campfire needs wood")
	await wait_process_frames(2)
	var hud_prompt: RichTextLabel = _main.get_node("HUD").get_node("%PromptLabel")
	assert_eq(hud_prompt.get_parsed_text(), _interaction.prompt, "the HUD shows the note, without a key")


func test_inspecting_a_finished_building_shows_what_it_is() -> void:
	_sim.ledger.produce(STORAGE, "wood", 8000)
	_sim.construction.deliver(CAMPFIRE, STORAGE, "wood", 8000)
	_teleport(_site(CAMPFIRE).global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(2)
	assert_eq(_interaction.focus_action, InteractionComponent.Action.INSPECT)
	watch_signals(_interaction)
	Input.action_press(&"interact")
	await wait_physics_frames(2)
	assert_signal_emitted(_interaction, "inspected")
	assert_string_contains(Hud.inspect_text(_site(CAMPFIRE)), "CAMPFIRE")
	assert_string_contains(Hud.inspect_text(_site(CAMPFIRE)), "burns wood from storage")


func test_interact_is_bound_to_e_and_gamepad_a() -> void:
	var key: bool = false
	var pad: bool = false
	for event: InputEvent in InputMap.action_get_events(&"interact"):
		key = key or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_E)
		pad = pad or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A)
	assert_true(key, "E")
	assert_true(pad, "gamepad A")
	for action: StringName in [&"inventory", &"heat_overlay"]:
		assert_true(InputMap.has_action(action), action)


func _site(site_id: String) -> ConstructionSite:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.reset_physics_interpolation()
