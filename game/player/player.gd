extends CharacterBody3D
## Player character: camera-relative movement on the ground plane.

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	Sim.simulation.survival.died.connect(_on_died)


func _physics_process(delta: float) -> void:
	var balance: Balance = Sim.balance
	var direction: Vector3 = _camera_relative(MovementInput.get_vector())
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var ground: float = Sim.simulation.player_movement_multiplier(Vector2(global_position.x, global_position.z))
	var target: Vector3 = direction * balance.player_move_speed * ground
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


# Death is resolved in the simulation (pack dropped, vitals restored); here the body moves.
func _on_died(point_id: String) -> void:
	var target: RespawnPoint = null
	for node: Node in get_tree().get_nodes_in_group(RespawnPoint.GROUP):
		var point: RespawnPoint = node
		if point.point_id == point_id or (target == null and point.point_id == PlayerSurvival.CAMPSITE):
			target = point
	if target == null:
		push_error("No respawn point for " + point_id)
		return
	global_position = target.global_position
	velocity = Vector3.ZERO
	reset_physics_interpolation()
