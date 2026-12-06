extends GutTest
## Phase 8A in the Region 1 level: survivors frozen in the ice, freed by the frost line, rescued by
## walking up when a bed and food are ready, then walking home to the shelter.

const SETTLER_FIGURES := preload("res://presentation/vfx/settler_figures.gd")
const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const FAR_NORTH: String = "srv_far_north"
## Campfire, then the relay chain whose last link thaws the far-north survivor.
const THAW_CHAIN: Array[String] = ["bld_campfire", "bld_relay_1", "bld_relay_2"]

var _main: Node3D
var _sim: Simulation
var _player: CharacterBody3D


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	add_child_autofree(AutoInteract.new())
	_sim = Sim.simulation
	_player = _main.get_node("Player")
	_sim.ledger.produce(STORAGE, "wood", 30000)
	await wait_physics_frames(2)


func test_survivor_stays_frozen_until_the_frost_line_reaches_them() -> void:
	var spot: SurvivorSpot = _spot(FAR_NORTH)
	assert_eq(_sim.population.rescue_blocker(FAR_NORTH), Population.FROZEN)
	_teleport(spot.global_position + Vector3(1, 0, 0))
	await wait_physics_frames(10)
	assert_false(_sim.population.is_rescued(FAR_NORTH), "the ice holds until the ground thaws")
	assert_true(spot.get_node("%Ice").visible)
	assert_string_contains((spot.get_node("%Label") as Label3D).text, "thaw")


func test_freed_survivor_is_rescued_by_walking_up_and_walks_home() -> void:
	_complete("bld_shelter")
	await _thaw_far_north()
	var spot: SurvivorSpot = _spot(FAR_NORTH)
	assert_false(spot.get_node("%Ice").visible, "the ice broke")
	_teleport(spot.global_position + Vector3(1, 0, 0))
	await wait_physics_frames(5)
	assert_true(_sim.population.is_rescued(FAR_NORTH))
	assert_eq(_sim.population.get_population(), 1)
	await wait_process_frames(2)
	assert_false(spot.visible, "the spot is empty once rescued")
	var figures: Node3D = _main.get_node("SettlerFigures")
	assert_eq(figures.get_child_count(), 1, "the settler appears")
	var settler: Node3D = figures.get_child(0)
	var shelter: Node3D = _main.get_node("ShelterSite")
	var start: float = settler.global_position.distance_to(shelter.global_position)
	# Character B: they cheer where they were found first, then walk.
	await wait_physics_frames(120 + ceili(SETTLER_FIGURES.RESCUE_SECONDS * 60))
	assert_lt(settler.global_position.distance_to(shelter.global_position), start - 2.0, "walks home to the shelter")


func test_without_a_bed_the_survivor_waits_and_says_why() -> void:
	await _thaw_far_north()
	var spot: SurvivorSpot = _spot(FAR_NORTH)
	_teleport(spot.global_position + Vector3(1, 0, 0))
	await wait_physics_frames(5)
	assert_false(_sim.population.is_rescued(FAR_NORTH))
	assert_string_contains((spot.get_node("%Label") as Label3D).text, "free bed")
	assert_ne((_player.get_node("InteractionComponent") as InteractionComponent).action, InteractionComponent.Action.RESCUE)


func test_without_food_the_survivor_waits_and_says_how_much() -> void:
	_complete("bld_shelter")
	await _thaw_far_north()
	_sim.ledger.consume(STORAGE, "food", _sim.ledger.get_amount(STORAGE, "food"))
	var spot: SurvivorSpot = _spot(FAR_NORTH)
	_teleport(spot.global_position + Vector3(1, 0, 0))
	await wait_physics_frames(5)
	assert_false(_sim.population.is_rescued(FAR_NORTH))
	assert_string_contains((spot.get_node("%Label") as Label3D).text, "food in storage")


func test_level_has_nine_survivors_and_the_shelter_beds_two() -> void:
	var ids: Array[String] = []
	for node: Node in get_tree().get_nodes_in_group(SurvivorSpot.GROUP):
		ids.append((node as SurvivorSpot).survivor_id)
	ids.sort()
	# Three by the camp, six in the P3 areas.
	assert_eq(ids, ["srv_far_north", "srv_hunter", "srv_ice_fisher", "srv_logger", "srv_pass_1", "srv_pass_2", "srv_researcher",
		"srv_south", "srv_spring"] as Array[String])
	_complete("bld_shelter")
	assert_eq(_sim.population.housing_capacity(), 2)


func _thaw_far_north() -> void:
	for site_id: String in THAW_CHAIN:
		_complete(site_id)
	var limit: int = _sim.tick_count + 60 * Sim.balance.sim_tick_rate_hz
	while not _sim.discoveries.is_revealed(FAR_NORTH) and _sim.tick_count < limit:
		_sim.tick()
	assert_true(_sim.discoveries.is_revealed(FAR_NORTH), "the relay chain thaws the survivor's ground")
	await wait_process_frames(2)


func _spot(survivor_id: String) -> SurvivorSpot:
	for node: Node in get_tree().get_nodes_in_group(SurvivorSpot.GROUP):
		if (node as SurvivorSpot).survivor_id == survivor_id:
			return node
	return null


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.reset_physics_interpolation()


func _complete(site_id: String) -> void:
	var def: BuildingDef = _sim.construction.get_def(site_id)
	if _sim.construction.get_state(site_id).is_empty():
		_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		while remaining > 0:
			var amount: int = mini(remaining, Sim.balance.backpack_capacity_milli)
			_sim.ledger.produce(PLAYER, resource_id, amount)
			_sim.construction.deliver(site_id, PLAYER, resource_id, amount)
			remaining -= amount
