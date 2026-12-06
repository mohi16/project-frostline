extends GutTest
## P1 (FB-19): prompts show one binding per action for the device in use, from the InputMap; the
## device switches on real input only (no stick drift, no mouse jitter); HUD, objective and tips never
## show keyboard and gamepad glyphs together.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY

var _main: Node3D


func before_each() -> void:
	InputPrompts.set_device(InputPrompts.Device.KEYBOARD_MOUSE)
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	await wait_physics_frames(2)


func after_each() -> void:
	InputPrompts.set_device(InputPrompts.Device.KEYBOARD_MOUSE)
	InputMap.load_from_project_settings()


func test_device_follows_real_input_but_not_drift_or_jitter() -> void:
	var stick: InputEventJoypadMotion = InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 0.2
	assert_eq(InputPrompts.detect(stick), -1, "stick drift does not switch")
	stick.axis_value = 0.8
	assert_eq(InputPrompts.detect(stick), InputPrompts.Device.GAMEPAD)
	var jitter: InputEventMouseMotion = InputEventMouseMotion.new()
	jitter.relative = Vector2(1, 1)
	assert_eq(InputPrompts.detect(jitter), -1, "mouse jitter does not switch")
	var key: InputEventKey = InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_W
	assert_eq(InputPrompts.detect(key), InputPrompts.Device.KEYBOARD_MOUSE)
	var revision: int = InputPrompts.revision
	InputPrompts.set_device(InputPrompts.Device.GAMEPAD)
	assert_eq(InputPrompts.revision, revision + 1, "displays rebuild on a switch")


func test_one_binding_per_action_for_the_active_device() -> void:
	assert_eq(InputPrompts.plain(&"interact", "Inspect"), "E Inspect")
	assert_eq(InputPrompts.plain(&"interact", "Build", true), "Hold E Build")
	assert_eq(InputPrompts.plain(&"tool_action", "Chop"), "LMB Chop", "the first binding only, not Space too")
	assert_eq(InputPrompts.plain(&"inventory", "Backpack"), "Tab Backpack")
	assert_eq(InputPrompts.plain(&"heat_overlay", "Heat overlay"), "H Heat overlay")
	InputPrompts.set_device(InputPrompts.Device.GAMEPAD)
	assert_eq(InputPrompts.plain(&"interact", "Inspect"), "A Inspect")
	assert_eq(InputPrompts.plain(&"interact", "Build", true), "Hold A Build")
	assert_eq(InputPrompts.plain(&"tool_action", "Chop"), "RT Chop")
	assert_eq(InputPrompts.plain(&"inventory", "Backpack"), "Y Backpack")
	assert_eq(InputPrompts.line(&"heat_overlay", "Heat overlay"), "", "no pad binding: no prompt rather than a keyboard one")
	for action: StringName in [&"interact", &"tool_action", &"inventory", &"dismiss_tip", &"highlight_objective"]:
		assert_string_contains(InputPrompts.glyph(action), InputPrompts.PAD_DIR, "%s has a gamepad glyph" % action)


func test_custom_bindings_are_shown() -> void:
	InputMap.action_erase_events(&"interact")
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_F
	InputMap.action_add_event(&"interact", key)
	assert_eq(InputPrompts.plain(&"interact", "Inspect"), "F Inspect")
	assert_string_contains(InputPrompts.glyph(&"interact"), "keyboard_f.svg")


func test_hud_objective_and_tips_never_mix_devices() -> void:
	_sim().ledger.produce(PLAYER, "wood", 8000)
	var hud: CanvasLayer = _main.get_node("HUD")
	var player: Node3D = _main.get_node("Player")
	var campfire: Node3D = _main.get_node("CampfireSite")
	player.global_position = campfire.global_position + Vector3(1.0, 0, 0)
	(player as CharacterBody3D).reset_physics_interpolation()
	await wait_physics_frames(4)
	await wait_process_frames(2)
	for device: InputPrompts.Device in [InputPrompts.Device.KEYBOARD_MOUSE, InputPrompts.Device.GAMEPAD]:
		InputPrompts.set_device(device)
		await wait_process_frames(2)
		var shown: String = "\n".join([(hud.get_node("%PromptLabel") as RichTextLabel).text, (hud.get_node("%ObjectiveLabel") as RichTextLabel).text,
			(hud.get_node("%TipLabel") as RichTextLabel).text])
		var own: String = InputPrompts.KEYBOARD_DIR if device == InputPrompts.Device.KEYBOARD_MOUSE else InputPrompts.PAD_DIR
		var other: String = InputPrompts.PAD_DIR if device == InputPrompts.Device.KEYBOARD_MOUSE else InputPrompts.KEYBOARD_DIR
		assert_string_contains(shown, own, "glyphs of the device in use")
		assert_false(shown.contains(other), "never the other device's glyphs")
		assert_string_contains((hud.get_node("%PromptLabel") as RichTextLabel).get_parsed_text(), "Build Campfire")


func _sim() -> Simulation:
	return Sim.simulation
