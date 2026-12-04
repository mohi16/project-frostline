class_name ActionInput
extends RefCounted
## Input abstraction for held actions (keyboard and gamepad share one action each).


## True while the cancel-construction input is held (C / gamepad B).
static func is_cancel_held() -> bool:
	return Input.is_action_pressed(&"cancel_build")
