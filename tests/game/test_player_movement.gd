extends GutTest

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")

var _main: Node3D
var _player: CharacterBody3D
var _camera: Camera3D


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_player = _main.get_node("Player")
	_camera = _main.get_node("Camera")
	_camera.make_current()
	await wait_physics_frames(5)


func after_each() -> void:
	for action: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(action)
	Input.parse_input_event(_joy_motion(JOY_AXIS_LEFT_X, 0.0))
	Input.flush_buffered_events()


func test_keyboard_key_produces_movement_vector() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	assert_almost_eq(MovementInput.get_vector().x, 1.0, 0.01)
	var release: InputEventKey = key.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()


func test_gamepad_stick_produces_movement_vector() -> void:
	Input.parse_input_event(_joy_motion(JOY_AXIS_LEFT_X, 1.0))
	Input.flush_buffered_events()
	assert_almost_eq(MovementInput.get_vector().x, 1.0, 0.01)


func test_player_moves_toward_camera_right() -> void:
	var start: Vector3 = _player.global_position
	Input.action_press(&"move_right")
	await wait_physics_frames(30)
	var moved: Vector3 = _player.global_position - start
	var screen_right: Vector3 = Vector3(_camera.global_basis.x.x, 0.0, _camera.global_basis.x.z).normalized()
	assert_gt(moved.dot(screen_right), 1.0, "player should travel to the right of the screen")
	assert_almost_eq(_player.global_position.y, start.y, 0.05, "player stays on the ground")


func test_player_is_blocked_by_obstacle() -> void:
	var screen_right: Vector3 = Vector3(_camera.global_basis.x.x, 0.0, _camera.global_basis.x.z).normalized()
	var wall: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 0.5)
	shape.shape = box
	wall.add_child(shape)
	_main.add_child(wall)
	wall.global_position = _player.global_position + screen_right * 2.0 + Vector3.UP * 1.5
	wall.look_at(wall.global_position + screen_right, Vector3.UP)
	var start: Vector3 = _player.global_position
	Input.action_press(&"move_right")
	await wait_physics_frames(90)
	assert_lt((_player.global_position - start).dot(screen_right), 2.0, "player must not pass through the wall")


func test_camera_follows_player() -> void:
	Input.action_press(&"move_right")
	await wait_physics_frames(60)
	Input.action_release(&"move_right")
	await wait_process_frames(90)
	var offset: Vector3 = _camera.global_position - _player.global_position
	var lateral: Vector3 = offset - _camera.global_basis.z * offset.dot(_camera.global_basis.z)
	assert_lt(lateral.length(), 0.5, "player should be near the screen centre")


func _joy_motion(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = value
	return motion
