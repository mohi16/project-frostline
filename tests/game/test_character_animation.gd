extends GutTest
## Character B (docs/CHARACTER_BRIEF.md): gait by actual speed without foot sliding, tool loops held
## to the strike timing, gestures, shivering, death copy and respawn rise. Animation never changes
## game state (the harvest and death tests stay as they were).

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PHYSICS_HZ: int = 60
## Measured ground speeds may differ from the constants by this fraction.
const MEASURE_TOLERANCE: float = 0.12


func after_each() -> void:
	Input.action_release(&"tool_action")


func test_playback_rate_is_actual_speed_over_authored_ground_speed() -> void:
	assert_almost_eq(CharacterVisual.playback_scale(4.0, 3.06, 0.78), 4.0 / (3.06 * 0.78), 0.0001)
	assert_almost_eq(CharacterVisual.playback_scale(0.0, 0.8, 0.7), 0.0, 0.0001)
	assert_almost_eq(CharacterVisual.playback_scale(1.2, 0.8, 0.5), 3.0, 0.0001, "twice as small: twice the steps")


func test_authored_ground_speeds_match_the_clips() -> void:
	# The planted foot's backward travel per second, measured from the clips themselves.
	var body: CharacterVisual = CharacterVisual.new()
	add_child_autofree(body)
	assert_almost_eq(_ground_speed(body, CharacterVisual.WALK), CharacterVisual.WALK_GROUND_SPEED,
		CharacterVisual.WALK_GROUND_SPEED * MEASURE_TOLERANCE)
	assert_almost_eq(_ground_speed(body, CharacterVisual.RUN), CharacterVisual.RUN_GROUND_SPEED,
		CharacterVisual.RUN_GROUND_SPEED * MEASURE_TOLERANCE)


func test_strike_locked_loops_hit_at_phase_zero_and_one() -> void:
	for clip: StringName in CharacterVisual.STRIKES:
		var hit: float = CharacterVisual.STRIKES[clip].x
		assert_almost_eq(CharacterVisual.strike_time(clip, 0.0), hit, 0.001, "%s: the hit on the strike" % clip)
		var next: float = CharacterVisual.strike_time(clip, 1.0)
		var length: float = CharacterVisual.library().get_animation(clip).length
		var cycle: float = CharacterVisual.STRIKES[clip].y
		var offset: float = fposmod(next - hit, cycle)
		assert_almost_eq(minf(offset, cycle - offset), 0.0, 0.01, "%s: the next hit one cycle later" % clip)
		assert_lt(next, length + 0.001)


func test_a_moving_figure_runs_at_its_measured_speed() -> void:
	var carrier: Node3D = Node3D.new()
	add_child_autofree(carrier)
	var body: CharacterVisual = CharacterVisual.new()
	carrier.add_child(body)
	await wait_process_frames(2)
	# Moves 4 m/s of game time per process frame, however many frames a wait spans.
	var moved: Callable = func() -> void: carrier.global_position += Vector3(4.0 / PHYSICS_HZ, 0, 0)
	get_tree().process_frame.connect(moved)
	await wait_process_frames(60)
	get_tree().process_frame.disconnect(moved)
	assert_almost_eq(body.speed, 4.0, 0.6, "speed measured from the movement")
	assert_almost_eq(float(body.animation_tree.get(&"parameters/gait/blend_amount")), 1.0, 0.01, "running")
	var expected: float = CharacterVisual.playback_scale(body.speed, CharacterVisual.RUN_GROUND_SPEED, body.model.scale.x)
	assert_almost_eq(float(body.animation_tree.get(&"parameters/run_speed/scale")), clampf(expected, CharacterVisual.PLAYBACK_MIN, CharacterVisual.PLAYBACK_MAX), 0.01)
	for i: int in 30:
		await wait_process_frames(1)
	assert_lt(body.speed, CharacterVisual.IDLE_BELOW, "standing still: idle")


func test_the_player_chops_in_time_with_the_strikes_and_rises_after_death() -> void:
	Sim.reset()
	var main: Node3D = MAIN_SCENE.instantiate()
	add_child_autofree(main)
	add_child_autofree(AutoInteract.new())
	await wait_physics_frames(2)
	var player: CharacterBody3D = main.get_node("Player")
	var body: CharacterVisual = player.get_node("Body")
	var harvest: HarvestComponent = player.get_node("HarvestComponent")
	var tree: GatherNode = _nearest_tree()
	var away: Vector3 = -tree.global_position
	away.y = 0.0
	player.global_position = tree.global_position + away.normalized() * 1.5
	player.reset_physics_interpolation()
	Input.action_press(&"tool_action")
	var phases: Array[float] = []
	for i: int in PHYSICS_HZ * 2:
		await wait_physics_frames(1)
		await wait_process_frames(1)
		if body.task == &"Chopping":
			phases.append(body.task_phase)
	Input.action_release(&"tool_action")
	assert_false(phases.is_empty(), "the chopping loop plays while the axe is in use")
	assert_lt(phases.min(), 0.2, "it reaches the hit right after a strike")
	assert_lte(phases.max(), PlayerAnimator.READY_PHASE, "and waits wound up before the next")
	assert_almost_eq(body.face_point.x, tree.global_position.x, 0.001, "facing the tree")
	assert_true(body.attachment("RightHand").get_children().any(func(tool: Node) -> bool: return (tool as Node3D).visible), "the axe is in the hand")
	Sim.simulation.survival.health = 0.0
	Sim.simulation.survival.warmth = 0.0
	for i: int in PHYSICS_HZ:
		await wait_physics_frames(1)
		if not get_tree().get_nodes_in_group(PlayerAnimator.CORPSE_GROUP).is_empty():
			break
	await wait_process_frames(2)
	var corpses: Array[Node] = get_tree().get_nodes_in_group(PlayerAnimator.CORPSE_GROUP)
	assert_eq(corpses.size(), 1, "the fall plays on a copy at the death spot")
	assert_eq((corpses[0] as CharacterVisual).task, PlayerAnimator.DEATH)
	assert_true(body.is_playing_once(), "the player rises at the respawn point")


func _ground_speed(body: CharacterVisual, clip: StringName) -> float:
	var skeleton: Skeleton3D = body.skeleton
	var animation: Animation = CharacterVisual.library().get_animation(clip)
	var player: AnimationPlayer = AnimationPlayer.new()
	body.model.add_child(player)
	player.add_animation_library(&"", CharacterVisual.library())
	body.animation_tree.active = false
	body.frozen = true
	player.play(clip)
	var samples: int = 480
	var foot: int = skeleton.find_bone("foot.l")
	var heights: Array[float] = []
	var depths: Array[float] = []
	for i: int in samples + 1:
		player.seek(animation.length * i / samples, true)
		skeleton.force_update_all_bone_transforms()
		var at: Vector3 = skeleton.get_bone_global_pose(foot).origin
		heights.append(at.y)
		depths.append(at.z)
	var low: float = heights.min() + (heights.max() - heights.min()) * 0.15
	var best: float = 0.0
	var start: int = -1
	for i: int in samples + 1:
		if heights[i] <= low and start < 0:
			start = i
		elif (heights[i] > low or i == samples) and start >= 0:
			if i - start > 3:
				best = maxf(best, absf(depths[i - 1] - depths[start]) / ((i - 1 - start) * animation.length / samples))
			start = -1
	player.queue_free()
	return best


func _nearest_tree() -> GatherNode:
	var best: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if candidate.def.resource_id == "wood" and (best == null or candidate.global_position.length() < best.global_position.length()):
			best = candidate
	return best
