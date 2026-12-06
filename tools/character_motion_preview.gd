extends Node
## Opt-in rendered QA only (Character B and C): opens a window and saves frame strips of the player's
## animations (walk, run, chop, mine, shiver, death and respawn, a worker chopping) and stills of the
## backpack at 0/25/50/100 % and of breath in clear weather and a Cold Surge. Run only with user
## permission (AGENTS.md). Output: .godot/character_qa/b_*.png and c_*.png.

const OUTPUT_DIR: String = "res://.godot/character_qa"
const CAPTURE_SIZE: Vector2i = Vector2i(1280, 800)
const CLOSE_UP_SIZE: float = 5.0
const SPOT: Vector3 = Vector3(12, 0, 14)
const CROP: Vector2i = Vector2i(320, 400)
const STRIP_FRAMES: int = 6
const SETTLE_FRAMES: int = 30
## Facing toward the camera / away from it (the player's model looks along its -Z).
const TOWARD_CAMERA: float = -PI * 0.75 + 0.4
const AWAY_FROM_CAMERA: float = PI * 0.25 + 0.5
const PLAYER: String = Simulation.PLAYER_INVENTORY
const CLEAR_RADIUS: float = 7.0

@export var player: CharacterBody3D

var _camera: FollowCamera
var _body: CharacterVisual


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Character motion preview needs a real renderer.")
		get_tree().quit(1)
		return
	Sim.set_process(false)
	await get_tree().process_frame
	get_parent().get_node("Feedback").free()
	var window: Window = get_window()
	window.unresizable = true
	window.mode = Window.MODE_WINDOWED
	window.size = CAPTURE_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	_camera = get_parent().get_node("Camera")
	_camera._base_size = CLOSE_UP_SIZE
	_body = player.get_node("Body")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	_set_weather("clear", false)
	# Frames show the figures only.
	(get_parent().get_node("HUD") as CanvasLayer).visible = false
	await _moving_strip("b_01_walk", 1.0)
	await _moving_strip("b_02_run", 4.0)
	await _tool_strip("b_03_chop", "wood", 0.13)
	await _tool_strip("b_04_mine", "stone", 0.17)
	await _shiver_strip()
	await _worker_strip()
	await _backpack_fill()
	await _breath()
	await _death_strip()
	print("Character motion frames saved under .godot/character_qa/.")
	get_tree().quit()


func _place(at: Vector3, yaw: float) -> void:
	player.global_position = at
	player.rotation.y = yaw
	player.reset_physics_interpolation()
	_camera.target = player
	_camera.global_position = _camera._desired_position()


func _moving_strip(file_name: String, speed: float) -> void:
	_place(SPOT, TOWARD_CAMERA)
	var direction: Vector3 = -player.global_basis.z
	var frames: Array[Image] = []
	for i: int in SETTLE_FRAMES + STRIP_FRAMES * 6:
		player.global_position += direction * speed / 60.0
		_camera.global_position = _camera._desired_position()
		await get_tree().process_frame
		if i >= SETTLE_FRAMES and (i - SETTLE_FRAMES) % 6 == 0:
			frames.append(await _crop())
	_strip(file_name, frames)


func _tool_strip(file_name: String, resource_id: String, step_seconds: float) -> void:
	var node: GatherNode = _nearest(resource_id)
	# On the camera's side of the trunk, so it does not hide the figure.
	var toward_camera: Vector3 = Vector3(_camera.global_basis.z.x, 0.0, _camera.global_basis.z.z).normalized()
	_place(node.global_position + toward_camera.rotated(Vector3.UP, 0.6) * 1.4, TOWARD_CAMERA)
	player.look_at(Vector3(node.global_position.x, 0, node.global_position.z), Vector3.UP)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	Input.action_press(&"tool_action")
	var frames: Array[Image] = []
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	for i: int in STRIP_FRAMES:
		frames.append(await _crop())
		await get_tree().create_timer(step_seconds).timeout
	Input.action_release(&"tool_action")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	_strip(file_name, frames)


func _shiver_strip() -> void:
	_place(SPOT, TOWARD_CAMERA)
	var survival: PlayerSurvival = Sim.simulation.survival
	survival.report(PlayerSurvival.Zone.EXPOSED, player.global_position)
	survival.warmth = Sim.balance.warmth_critical - 1.0
	var frames: Array[Image] = []
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	for i: int in STRIP_FRAMES:
		frames.append(await _crop())
		await get_tree().create_timer(0.03).timeout
	_strip("b_05_shiver_and_breath", frames)
	survival.report(PlayerSurvival.Zone.NEAR_SOURCE, player.global_position)
	survival.warmth = Sim.balance.warmth_max if "warmth_max" in Sim.balance else 100.0


func _death_strip() -> void:
	_place(SPOT, TOWARD_CAMERA)
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	var death_spot: Vector3 = player.global_position
	player.process_mode = Node.PROCESS_MODE_INHERIT
	Sim.simulation.survival.died.emit("")
	_camera.target = null
	var frames: Array[Image] = []
	for i: int in STRIP_FRAMES:
		_camera.global_position = death_spot + _camera.global_basis.z * FollowCamera.DISTANCE
		await get_tree().process_frame
		frames.append(await _crop(death_spot))
		await get_tree().create_timer(0.15).timeout
	player.process_mode = Node.PROCESS_MODE_DISABLED
	_strip("b_06_death", frames)
	# The real player rises at the respawn point.
	_camera.target = player
	_camera.global_position = _camera._desired_position()
	var rise: Array[Image] = []
	for i: int in STRIP_FRAMES:
		await get_tree().process_frame
		rise.append(await _crop())
		await get_tree().create_timer(0.2).timeout
	_strip("b_07_respawn_rise", rise)


func _worker_strip() -> void:
	_place(SPOT + Vector3(0, 0, 6), TOWARD_CAMERA)
	var worker: CharacterVisual = CharacterVisual.new()
	worker.variant = CharacterVisual.Variant.WORKER
	worker.profession = "lumberjack"
	worker.height = 1.6
	add_child(worker)
	worker.global_position = player.global_position + Vector3(1.2, 0, -0.6)
	worker.rotation.y = TOWARD_CAMERA + PI
	worker.attachment("RightHand").add_child(ToolModels.make("axe"))
	worker.task = &"Chopping"
	worker.task_rate = 1.3
	var frames: Array[Image] = []
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	for i: int in STRIP_FRAMES:
		frames.append(await _crop(worker.global_position))
		await get_tree().create_timer(0.17).timeout
	_strip("b_08_worker_chop", frames)
	worker.queue_free()


func _backpack_fill() -> void:
	_place(SPOT, AWAY_FROM_CAMERA)
	# The pieces' tweens run with the player node.
	player.process_mode = Node.PROCESS_MODE_INHERIT
	var frames: Array[Image] = []
	for units: int in [0, 6, 12, 24]:
		var ledger: ResourceLedger = Sim.simulation.ledger
		for resource_id: String in ledger.get_resources(PLAYER):
			ledger.consume(PLAYER, resource_id, ledger.get_amount(PLAYER, resource_id))
		ledger.produce(PLAYER, "wood", units * 500)
		ledger.produce(PLAYER, "stone", units * 250)
		ledger.produce(PLAYER, "food", units * 250)
		for i: int in SETTLE_FRAMES:
			await get_tree().process_frame
		player.rotation.y = AWAY_FROM_CAMERA
		frames.append(await _crop())
	player.process_mode = Node.PROCESS_MODE_DISABLED
	_strip("c_01_backpack_0_25_50_100", frames)


func _breath() -> void:
	_place(SPOT, TOWARD_CAMERA)
	var survival: PlayerSurvival = Sim.simulation.survival
	var frames: Array[Image] = []
	for surge: bool in [false, true]:
		_set_weather("cold_surge" if surge else "clear", surge)
		survival.report(PlayerSurvival.Zone.EXPOSED, player.global_position)
		for i: int in SETTLE_FRAMES * 2:
			await get_tree().process_frame
		frames.append(await _crop())
		frames.append(await _crop())
	_strip("c_02_breath_clear_then_surge", frames)


func _crop(center: Vector3 = Vector3.INF) -> Image:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var at: Vector3 = (player.global_position if center == Vector3.INF else center) + Vector3.UP * 0.9
	var screen: Vector2 = _camera.unproject_position(at)
	var origin: Vector2i = Vector2i(clampi(int(screen.x) - CROP.x / 2, 0, image.get_width() - CROP.x),
		clampi(int(screen.y) - CROP.y / 2, 0, image.get_height() - CROP.y))
	return image.get_region(Rect2i(origin, CROP))


func _strip(file_name: String, frames: Array[Image]) -> void:
	var strip: Image = Image.create(CROP.x * frames.size(), CROP.y, false, frames[0].get_format())
	for i: int in frames.size():
		strip.blit_rect(frames[i], Rect2i(Vector2i.ZERO, CROP), Vector2i(CROP.x * i, 0))
	strip.save_png(OUTPUT_DIR.path_join(file_name + ".png"))


func _nearest(resource_id: String) -> GatherNode:
	var best: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if candidate.def.resource_id == resource_id and candidate.is_standing() and _clear(candidate.global_position) and (best == null
				or candidate.global_position.distance_to(SPOT) < best.global_position.distance_to(SPOT)):
			best = candidate
	return best


# No survivor block, cache or building within a few metres (they would hide the figure).
func _clear(at: Vector3) -> bool:
	for group: StringName in [SurvivorSpot.GROUP, BuriedCache.GROUP, ConstructionSite.GROUP]:
		for node: Node in get_tree().get_nodes_in_group(group):
			if (node as Node3D).global_position.distance_to(at) < CLEAR_RADIUS:
				return false
	return true


func _set_weather(state_id: String, surge: bool) -> void:
	var sim: Simulation = Sim.simulation
	var saved: Dictionary = sim.to_save_data()
	saved["weather"]["state"] = state_id
	saved["cold_surge"]["warning"] = false
	saved["cold_surge"]["active"] = surge
	saved["cold_surge"]["elapsed_ticks"] = 6000
	saved["cold_surge"]["next_start_tick"] = 6000
	saved["cold_surge"]["end_tick"] = 7800
	sim.load_save_data(saved)
	sim.heat.refresh()
