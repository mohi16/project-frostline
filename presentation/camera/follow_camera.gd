extends Camera3D
## Orthographic isometric-style camera that smoothly follows a target. Read-only toward the game.

## Distance from the target along the camera's view axis, metres.
const DISTANCE: float = 30.0
## Higher = snappier follow. Exponential smoothing rate per second.
const FOLLOW_SHARPNESS: float = 8.0

@export var target: Node3D


func _ready() -> void:
	# Moved in _process from the interpolated target transform, so it must not be interpolated itself.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if target != null:
		global_position = _desired_position()


func _process(delta: float) -> void:
	if target == null:
		return
	var weight: float = 1.0 - exp(-FOLLOW_SHARPNESS * delta)
	global_position = global_position.lerp(_desired_position(), weight)


func _desired_position() -> Vector3:
	return target.get_global_transform_interpolated().origin + global_basis.z * DISTANCE
