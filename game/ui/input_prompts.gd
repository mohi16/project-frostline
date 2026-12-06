class_name InputPrompts
extends Node
## P1 (FB-19): one input prompt per action, for the device the player is using. The node (in
## main.tscn) watches input and switches the device; everything else asks the static functions.
## Bindings come from the InputMap, so changed bindings show as they are. Only the first binding
## of the active device is shown, never several devices at once. Glyphs: Kenney Input Prompts
## (CC0, ASSETS.md); a key without a glyph shows as text.

enum Device { KEYBOARD_MOUSE, GAMEPAD, TOUCH }

## Stick or trigger travel that counts as using the gamepad (drift stays below it).
const STICK_THRESHOLD: float = 0.5
## Mouse movement per event that counts as using the mouse (pixels; ignores jitter).
const MOUSE_MOVE_THRESHOLD: float = 4.0
const KEYBOARD_DIR: String = "res://assets/input/keyboard_mouse/"
const PAD_DIR: String = "res://assets/input/xbox/"
const GLYPH_SIZE: int = 28
## Keyboard and mouse glyphs are white; tinted so they read on snow and on dark panels alike.
const KEY_TINT: Color = Color("f0b866")
const PAD_BUTTONS: Dictionary[int, Array] = {
	JOY_BUTTON_A: ["xbox_button_color_a", "A"], JOY_BUTTON_B: ["xbox_button_color_b", "B"],
	JOY_BUTTON_X: ["xbox_button_color_x", "X"], JOY_BUTTON_Y: ["xbox_button_color_y", "Y"],
	JOY_BUTTON_BACK: ["xbox_button_view", "View"], JOY_BUTTON_START: ["xbox_button_menu", "Menu"],
	JOY_BUTTON_LEFT_STICK: ["xbox_ls", "LS"], JOY_BUTTON_RIGHT_STICK: ["xbox_rs", "RS"],
	JOY_BUTTON_LEFT_SHOULDER: ["xbox_lb", "LB"], JOY_BUTTON_RIGHT_SHOULDER: ["xbox_rb", "RB"],
	JOY_BUTTON_DPAD_UP: ["xbox_dpad_up", "Up"], JOY_BUTTON_DPAD_DOWN: ["xbox_dpad_down", "Down"],
	JOY_BUTTON_DPAD_LEFT: ["xbox_dpad_left", "Left"], JOY_BUTTON_DPAD_RIGHT: ["xbox_dpad_right", "Right"],
}
const PAD_AXES: Dictionary[int, Array] = {
	JOY_AXIS_TRIGGER_LEFT: ["xbox_lt", "LT"], JOY_AXIS_TRIGGER_RIGHT: ["xbox_rt", "RT"],
	JOY_AXIS_LEFT_X: ["xbox_stick_l", "LS"], JOY_AXIS_LEFT_Y: ["xbox_stick_l", "LS"],
	JOY_AXIS_RIGHT_X: ["xbox_stick_r", "RS"], JOY_AXIS_RIGHT_Y: ["xbox_stick_r", "RS"],
}
const MOUSE_BUTTONS: Dictionary[int, Array] = {
	MOUSE_BUTTON_LEFT: ["mouse_left", "LMB"], MOUSE_BUTTON_RIGHT: ["mouse_right", "RMB"],
	MOUSE_BUTTON_MIDDLE: ["mouse_scroll", "MMB"],
}
## Godot key names that differ from the glyph file names.
const KEY_FILES: Dictionary[String, String] = {
	"left": "arrow_left", "right": "arrow_right", "up": "arrow_up", "down": "arrow_down",
	"pageup": "page_up", "pagedown": "page_down", "capslock": "capslock", "kp enter": "numpad_enter",
	"slash": "slash_forward", "backslash": "slash_back", "bracketleft": "bracket_open",
	"bracketright": "bracket_close", "quoteleft": "tilde", "apostrophe": "apostrophe",
}

## The device prompts are shown for.
static var device: Device = Device.KEYBOARD_MOUSE
## Bumped on every device change; texts built from prompts rebuild when it moves.
static var revision: int = 0


func _input(event: InputEvent) -> void:
	var detected: int = detect(event)
	if detected >= 0:
		set_device(detected as Device)


## The device an event belongs to, or -1 when it should not switch (drift, jitter, releases).
static func detect(event: InputEvent) -> int:
	if event is InputEventKey:
		return Device.KEYBOARD_MOUSE if (event as InputEventKey).pressed else -1
	if event is InputEventMouseButton:
		return Device.KEYBOARD_MOUSE if (event as InputEventMouseButton).pressed else -1
	if event is InputEventMouseMotion:
		return Device.KEYBOARD_MOUSE if (event as InputEventMouseMotion).relative.length() >= MOUSE_MOVE_THRESHOLD else -1
	if event is InputEventJoypadButton:
		return Device.GAMEPAD if (event as InputEventJoypadButton).pressed else -1
	if event is InputEventJoypadMotion:
		return Device.GAMEPAD if absf((event as InputEventJoypadMotion).axis_value) >= STICK_THRESHOLD else -1
	if event is InputEventScreenTouch:
		return Device.TOUCH
	return -1


static func set_device(new_device: Device) -> void:
	if new_device != device:
		device = new_device
		revision += 1


## The first binding of an action for the device, or null (the action has none there).
static func event_for(action: StringName, for_device: Device = device) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	for event: InputEvent in InputMap.action_get_events(action):
		match for_device:
			Device.KEYBOARD_MOUSE:
				if event is InputEventKey or event is InputEventMouseButton:
					return event
			Device.GAMEPAD:
				if event is InputEventJoypadButton or event is InputEventJoypadMotion:
					return event
	return null


## Short text for a binding: "E", "Tab", "LMB", "RT", "A".
static func key_text(event: InputEvent) -> String:
	if event is InputEventKey:
		return OS.get_keycode_string(_keycode(event as InputEventKey))
	if event is InputEventMouseButton:
		return MOUSE_BUTTONS.get((event as InputEventMouseButton).button_index, ["", "Mouse"])[1]
	if event is InputEventJoypadButton:
		return PAD_BUTTONS.get((event as InputEventJoypadButton).button_index, ["", "Button"])[1]
	if event is InputEventJoypadMotion:
		return PAD_AXES.get((event as InputEventJoypadMotion).axis, ["", "Stick"])[1]
	return ""


## The glyph file for a binding, or "" when there is none (shown as text then).
static func glyph_path(event: InputEvent) -> String:
	var path: String = ""
	if event is InputEventKey:
		var name: String = OS.get_keycode_string(_keycode(event as InputEventKey)).to_lower()
		path = KEYBOARD_DIR + "keyboard_%s.svg" % KEY_FILES.get(name, name.replace(" ", "_"))
	elif event is InputEventMouseButton:
		path = KEYBOARD_DIR + "%s.svg" % MOUSE_BUTTONS.get((event as InputEventMouseButton).button_index, [""])[0]
	elif event is InputEventJoypadButton:
		path = PAD_DIR + "%s.svg" % PAD_BUTTONS.get((event as InputEventJoypadButton).button_index, [""])[0]
	elif event is InputEventJoypadMotion:
		path = PAD_DIR + "%s.svg" % PAD_AXES.get((event as InputEventJoypadMotion).axis, [""])[0]
	return path if not path.is_empty() and ResourceLoader.exists(path) else ""


## Glyph texture of an action for the active device (world labels), or null.
static func texture(action: StringName) -> Texture2D:
	var path: String = glyph_path(event_for(action))
	return load(path) if not path.is_empty() else null


## Tint for an action's glyph: keyboard and mouse amber, gamepad buttons in their own colours.
static func tint() -> Color:
	return KEY_TINT if device == Device.KEYBOARD_MOUSE else Color.WHITE


## The action's glyph as rich text (image, or the key in brackets without one); "" if unbound.
static func glyph(action: StringName, size: int = GLYPH_SIZE) -> String:
	var event: InputEvent = event_for(action)
	if event == null:
		return ""
	var path: String = glyph_path(event)
	if path.is_empty():
		return "[b][%s][/b]" % key_text(event)
	return "[img width=%d height=%d color=#%s]%s[/img]" % [size, size, tint().to_html(false), path]


## "E Inspect" / "Hold E Build" with the glyph; "" when the action has no binding on this device.
static func line(action: StringName, verb: String, hold: bool = false, size: int = GLYPH_SIZE) -> String:
	var mark: String = glyph(action, size)
	if mark.is_empty():
		return ""
	return "%s%s %s" % ["Hold " if hold else "", mark, verb]


## Plain-text version of line() (logs, tests, Label3D without images).
static func plain(action: StringName, verb: String, hold: bool = false) -> String:
	var event: InputEvent = event_for(action)
	if event == null:
		return ""
	return "%s%s %s" % ["Hold " if hold else "", key_text(event), verb]


# The key the player presses, honouring the keyboard layout when the binding is physical.
static func _keycode(event: InputEventKey) -> Key:
	if event.keycode != KEY_NONE:
		return event.keycode
	if DisplayServer.get_name() != "headless":
		var mapped: Key = DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode)
		if mapped != KEY_NONE:
			return mapped
	return event.physical_keycode
