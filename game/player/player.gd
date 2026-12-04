extends CharacterBody3D
## Player character: camera-relative movement on the ground plane.

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _physics_process(delta: float) -> void:
	var balance: Balance = Sim.balance
	var direction: Vector3 = _camera_relative(MovementInput.get_vector())
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var target: Vector3 = direction * balance.player_move_speed
	var rate: float = balance.player_acceleration if direction != Vector3.ZERO else balance.player_deceleration
	horizontal = horizontal.move_toward(target, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()
	if direction != Vector3.ZERO:
		look_at(global_position + direction, Vector3.UP)


func _camera_relative(input: Vector2) -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or input == Vector2.ZERO:
		return Vector3(input.x, 0.0, input.y)
	var right: Vector3 = Vector3(camera.global_basis.x.x, 0.0, camera.global_basis.x.z).normalized()
	var back: Vector3 = Vector3(camera.global_basis.z.x, 0.0, camera.global_basis.z.z).normalized()
	return right * input.x + back * input.y
