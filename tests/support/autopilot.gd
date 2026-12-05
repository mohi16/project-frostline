extends RefCounted
## Test-only driver: steers the player through the real movement actions (same path as a
## keyboard or stick), and holds the tool input to chop and mine and gets around obstacles with a short sidestep when stuck.

const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_forward", &"move_back"]
const STUCK_SECONDS: float = 1.0
const STUCK_DISTANCE: float = 0.3
const SIDESTEP_SECONDS: float = 0.6

var _player: Node3D
var _camera: Camera3D
var _check_pos: Vector3
var _check_time: float = 0.0
var _sidestep_time: float = 0.0
var _sidestep_sign: float = 1.0


func _init(player: Node3D, camera: Camera3D) -> void:
	_player = player
	_camera = camera
	_check_pos = player.global_position


## Steers toward a point until within stop_distance (horizontal). Returns true once arrived.
func go_to(point: Vector3, stop_distance: float, delta: float) -> bool:
	var to_target: Vector3 = point - _player.global_position
	to_target.y = 0.0
	if to_target.length() <= stop_distance:
		release()
		_check_time = 0.0
		_check_pos = _player.global_position
		return true
	var direction: Vector3 = to_target.normalized()
	if _sidestep_time > 0.0:
		_sidestep_time -= delta
		direction = direction.cross(Vector3.UP) * _sidestep_sign
	else:
		_check_time += delta
		if _check_time >= STUCK_SECONDS:
			if _player.global_position.distance_to(_check_pos) < STUCK_DISTANCE:
				_sidestep_time = SIDESTEP_SECONDS
				_sidestep_sign = -_sidestep_sign
			_check_time = 0.0
			_check_pos = _player.global_position
	_press(direction)
	return false


func release() -> void:
	for action: StringName in ACTIONS:
		Input.action_release(action)


## Holds or releases the tool input (a relaxed player: holding, never timing taps).
func hold_tool(held: bool) -> void:
	if held:
		# Pressing again would count as a fresh press (a timing tap); a relaxed player just holds.
		if not Input.is_action_pressed(&"tool_action"):
			Input.action_press(&"tool_action")
	else:
		Input.action_release(&"tool_action")


func _press(direction: Vector3) -> void:
	var right: Vector3 = Vector3(_camera.global_basis.x.x, 0.0, _camera.global_basis.x.z).normalized()
	var back: Vector3 = Vector3(_camera.global_basis.z.x, 0.0, _camera.global_basis.z.z).normalized()
	var x: float = direction.dot(right)
	var y: float = direction.dot(back)
	_set_strength(&"move_right", x)
	_set_strength(&"move_left", -x)
	_set_strength(&"move_back", y)
	_set_strength(&"move_forward", -y)


func _set_strength(action: StringName, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)
