class_name FollowCamera
extends Camera3D
## Orthographic isometric-style camera that smoothly follows a target. Read-only toward the game.

## Distance from the target along the camera's view axis, metres.
const DISTANCE: float = 30.0
## Higher = snappier follow. Exponential smoothing rate per second.
const FOLLOW_SHARPNESS: float = 8.0
## Largest zoom-in from stacked punches, as a fraction of the view size.
const PUNCH_MAX: float = 0.06
## Higher = punches settle faster. Exponential rate per second.
const PUNCH_RECOVERY: float = 10.0

@export var target: Node3D

var _base_size: float
var _punch: float = 0.0


func _ready() -> void:
	_base_size = size
	# Moved in _process from the interpolated target transform, so it must not be interpolated itself.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if target != null:
		global_position = _desired_position()


func _process(delta: float) -> void:
	_punch *= exp(-PUNCH_RECOVERY * delta)
	size = _base_size * (1.0 - _punch)
	if target == null:
		return
	var weight: float = 1.0 - exp(-FOLLOW_SHARPNESS * delta)
	global_position = global_position.lerp(_desired_position(), weight)


## Brief zoom-in for impact feedback; amount is a fraction of the view size.
func punch(amount: float) -> void:
	_punch = minf(_punch + amount, PUNCH_MAX)


func _desired_position() -> Vector3:
	return target.get_global_transform_interpolated().origin + global_basis.z * DISTANCE
