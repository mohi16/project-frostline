extends Node
## Phase 13B: frames of the real level's terrain from several places (camp, the frost line up close,
## the pass, both camera-side walls, the areas), clear weather, 1280x800, with draw calls and
## primitives per frame. Builds the campfire and shelter by command so the camp is thawed.
## Opens a window (AGENTS.md rule):
##   godot --path . --audio-driver Dummy res://tools/terrain_preview.tscn
## Frames go to .godot/terrain_qa/ (ignored).

const OUTPUT_DIR: String = "res://.godot/terrain_qa"
const SETTLE_FRAMES: int = 60
const SIZE: Vector2i = Vector2i(1280, 800)
const ArtCompare: Script = preload("res://tools/art_compare.gd")
## View name -> [player position, camera view size (0 = the game's)].
const VIEWS: Dictionary[String, Array] = {
	"camp": [Vector3(0, 0, 2.5), 0.0],
	"frost_edge_close": [Vector3(8.5, 0, 3.5), 6.0],
	"open_snow": [Vector3(-20, 0, 5), 0.0],
	"pass_west": [Vector3(-40, 0, -14), 0.0],
	"wall_east_camera_side": [Vector3(43, 0, 8), 0.0],
	"wall_south_camera_side": [Vector3(-6, 0, 43), 0.0],
	"northern_forest": [Vector3(-4, 0, -30), 0.0],
	"frozen_lake": [Vector3(-11, 0, 14.5), 0.0],
	"logging_outpost": [Vector3(32, 0, -14), 0.0],
	"research_station": [Vector3(33, 0, 28), 0.0],
	"corner_far": [Vector3(-42, 0, -42), 0.0],
}

@export var player: CharacterBody3D


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Terrain preview needs a real renderer.")
		get_tree().quit(1)
		return
	await get_tree().process_frame
	for node_name: String in HeadlessRun.SOUND_NODES:
		get_parent().get_node(node_name).free()
	(get_parent().get_node("HUD") as CanvasLayer).visible = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var camp_builder: Node = ArtCompare.new()
	camp_builder._build_camp()
	camp_builder.free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var window: Window = get_window()
	window.borderless = true
	window.mode = Window.MODE_WINDOWED
	window.size = SIZE
	window.position = Vector2i.ZERO
	var camera: FollowCamera = get_parent().get_node("Camera")
	var game_size: float = camera.size
	var terrain: Node3D = get_parent().get_node("Terrain")
	var flat_ground: Node3D = get_parent().get_node("Ground/Mesh")
	var stats: Dictionary = {}
	for view: String in VIEWS:
		player.global_position = VIEWS[view][0]
		player.rotation.y = PI / 4.0 + 0.45 + PI
		player.reset_physics_interpolation()
		camera.size = game_size if float(VIEWS[view][1]) <= 0.0 else float(VIEWS[view][1])
		camera.set(&"_base_size", camera.size)
		camera.global_position = camera._desired_position()
		for i: int in SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		image.save_png(OUTPUT_DIR.path_join(view + ".png"))
		var full: Vector2i = _frame_cost()
		# The same view without the terrain (the flat ground plane back): what terrain and decoration cost.
		terrain.visible = false
		flat_ground.visible = true
		for i: int in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var bare: Vector2i = _frame_cost()
		terrain.visible = true
		flat_ground.visible = false
		stats[view] = {"draw_calls": full.x, "primitives": full.y, "terrain_draw_calls": full.x - bare.x, "terrain_primitives": full.y - bare.y}
	print("TERRAIN ", JSON.stringify(stats))
	get_tree().quit()


func _frame_cost() -> Vector2i:
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
