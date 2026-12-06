extends GutTest
## Character C (docs/CHARACTER_BRIEF.md): carried loads as countable resource-shaped pieces, the tool
## on the back while the hands are free, breath clouds in the cold.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY


func test_load_pieces_are_countable_and_capped() -> void:
	assert_eq(LoadPieces.pieces(0), 0)
	assert_eq(LoadPieces.pieces(1), 1)
	assert_eq(LoadPieces.pieces(6), 2)
	assert_eq(LoadPieces.pieces(24), 8, "a full 24-unit pack: eight pieces")
	var top: Vector3 = LoadPieces.slot(LoadPieces.pieces(24) - 1)
	assert_lt(top.y, 0.5, "a full pack stays below the head")
	assert_lt(absf(top.x) + LoadPieces.CRATE_SIZE.x, 0.35, "and within the body's width")
	assert_ne(LoadPieces.mesh("wood"), LoadPieces.mesh("stone"), "wood and stone look different")


func test_breath_follows_the_cold_and_the_weather() -> void:
	Sim.reset()
	var weather: Weather = Sim.simulation.weather
	assert_eq(BreathPuffs.intensity_for(false), 0.0, "warm: no breath")
	weather.state = load("res://data/weather/clear.tres")
	assert_eq(BreathPuffs.intensity_for(true), BreathPuffs.EXPOSED_BASE)
	weather.state = load("res://data/weather/blizzard.tres")
	assert_eq(BreathPuffs.intensity_for(true), 1.0, "strongest in a blizzard")
	var puffs: BreathPuffs = BreathPuffs.new()
	add_child_autofree(puffs)
	puffs.intensity = 0.0
	assert_false(puffs.emitting)
	puffs.intensity = 1.0
	assert_true(puffs.emitting)


func test_the_player_hangs_the_tool_on_the_back_and_carries_pieces() -> void:
	Sim.reset()
	var main: Node3D = MAIN_SCENE.instantiate()
	add_child_autofree(main)
	await wait_physics_frames(2)
	var player: Node3D = main.get_node("Player")
	player.global_position = Vector3(0, 0, -30)
	player.reset_physics_interpolation()
	await wait_process_frames(3)
	var body: CharacterVisual = player.get_node("Body")
	var stowed: Array[Node] = body.attachment("Back").get_children().filter(func(node: Node) -> bool: return (node as Node3D).visible)
	assert_eq(stowed.size(), 1, "one tool on the back while the hands are free")
	assert_false(body.attachment("RightHand").get_children().any(func(node: Node) -> bool: return (node as Node3D).visible), "nothing in the hand")
	Sim.simulation.ledger.produce(PLAYER, "stone", 6000)
	await wait_process_frames(2)
	assert_eq(player.get_node("BackpackStack").get_child_count(), 2, "six stone: two pieces")
