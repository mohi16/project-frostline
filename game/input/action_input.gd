class_name ActionInput
extends RefCounted
## Input abstraction for held actions (keyboard and gamepad share one action each).


## True while the cancel-construction input is held (C / gamepad B).
static func is_cancel_held() -> bool:
	return Input.is_action_pressed(&"cancel_build")


## True while the tool input is held (left mouse, Space, gamepad right trigger): repeated swings.
static func is_tool_held() -> bool:
	return Input.is_action_pressed(&"tool_action")


## True on the frame the tool input goes down: a fresh press, which can land a well-timed swing.
static func is_tool_just_pressed() -> bool:
	return Input.is_action_just_pressed(&"tool_action")
