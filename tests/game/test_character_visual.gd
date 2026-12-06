extends GutTest
## Character A (docs/CHARACTER_BRIEF.md): the shared survivor figure replaces the capsules; one
## merged surface per figure, attachment points, recolouring per look, colliders unchanged.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")


func test_every_variant_is_one_skinned_surface_with_attachments_and_an_idle() -> void:
	for variant: CharacterVisual.Variant in [CharacterVisual.Variant.PLAYER, CharacterVisual.Variant.WORKER, CharacterVisual.Variant.SURVIVOR]:
		var body: CharacterVisual = CharacterVisual.new()
		body.variant = variant
		add_child_autofree(body)
		assert_eq(body.figure.mesh.get_surface_count(), 1, "one surface, one material: one draw call (%d)" % variant)
		assert_not_null(body.figure.skin)
		for point: String in ["RightHand", "LeftHand", "Back", "Head"]:
			assert_not_null(body.attachment(point), point)
		assert_true(body.animation_player.is_playing(), "idles")
		var top: float = body.figure.mesh.get_aabb().end.y * body.get_node("Model").scale.y
		assert_almost_eq(top, body.height, 0.01, "stands at its height")


func test_looks_recolour_cloth_but_not_skin() -> void:
	var green: Color = Color.from_hsv(0.4, 0.7, 0.6)
	var skin: Color = Color.from_hsv(0.06, 0.4, 0.95)
	var player: Color = CharacterVisual.recolour(green, CharacterVisual.LOOKS["player"])
	assert_almost_eq(player.h, 0.068, 0.01, "the player's cloth turns burnt orange")
	assert_lt(CharacterVisual.recolour(green, CharacterVisual.LOOKS["survivor"]).s, 0.15, "survivors wear grey")
	assert_eq(CharacterVisual.recolour(skin, CharacterVisual.LOOKS["player"]), skin, "skin stays")
	var blue: Color = Color.from_hsv(0.58, 0.8, 0.8)
	assert_ne(CharacterVisual.recolour(blue, CharacterVisual.LOOKS["lumberjack"]).h,
		CharacterVisual.recolour(blue, CharacterVisual.LOOKS["fisher"]).h, "professions differ")


func test_the_scenes_use_the_figure_and_keep_their_colliders() -> void:
	Sim.reset()
	var main: Node3D = MAIN_SCENE.instantiate()
	add_child_autofree(main)
	await wait_physics_frames(2)
	var player: Node3D = main.get_node("Player")
	assert_true(player.get_node("Body") is CharacterVisual)
	var shape: CapsuleShape3D = (player.get_node("CollisionShape3D") as CollisionShape3D).shape
	assert_almost_eq(shape.radius, 0.4, 0.0001, "collider unchanged")
	assert_almost_eq(shape.height, 1.7, 0.0001, "collider unchanged")
	assert_eq(player.find_children("*", "CapsuleMesh", true, false).size(), 0)
	var spot: SurvivorSpot = get_tree().get_first_node_in_group(SurvivorSpot.GROUP)
	assert_true(spot.get_node("%Figure/Body") is CharacterVisual)
