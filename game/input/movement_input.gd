class_name MovementInput
extends RefCounted
## Input abstraction: keyboard, gamepad and (later) a virtual joystick all reduce to one vector.


## Returns the movement intent in screen space: x = right, y = down (toward the camera). Length 0..1.
static func get_vector() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
