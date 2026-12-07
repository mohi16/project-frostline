extends GutTest
## P4 (FB-20): no plot waits for a Cold Surge; after the tutorial several goals are open at once and
## every one points at real content; one is recommended by priority and stays recommended (not by
## distance); the player can track another one; the Cold Surge outranks everything while it is on.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const STORAGE: String = Simulation.STORAGE
const TUTORIAL: Array[String] = ["bld_campfire", "bld_shelter", "bld_relay_1", "bld_lumber_camp", "bld_storage_expansion"]

var _main: Node3D
var _sim: Simulation


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_sim = Sim.simulation
	await wait_physics_frames(2)


func test_no_plot_waits_for_a_cold_surge() -> void:
	for site_id: String in TUTORIAL + ["bld_relay_2", "bld_relay_3"]:
		_complete(site_id)
	await wait_physics_frames(2)
	assert_eq(_sim.cold_surge.completed_count, 0)
	for site_id: String in ["bld_outpost_north", "bld_outpost_south", "bld_fishing_station"]:
		assert_eq(_sim.construction.get_state(site_id), ConstructionLedger.ACTIVE, site_id + " opens from its relay, not the surge")
	assert_eq(_sim.construction.get_state("bld_geothermal"), "", "the geothermal station waits for the regulator")
	var site: ConstructionSite = _main.get_node("GeothermalSite")
	assert_string_contains(Objectives.unlock_text(site), "search the Research Station", "and says where it is")
	_sim.discoveries.search("salvage_research_lab")
	await wait_physics_frames(2)
	assert_eq(_sim.construction.get_state("bld_geothermal"), ConstructionLedger.ACTIVE, "found: it opens")


func test_open_play_offers_goals_on_several_paths_pointing_at_real_content() -> void:
	assert_false(Goals.is_open_play(), "the tutorial first")
	for site_id: String in TUTORIAL + ["bld_relay_2", "bld_relay_3"]:
		_complete(site_id)
	await wait_physics_frames(2)
	assert_true(Goals.is_open_play())
	var categories: Dictionary = {}
	for goal: Dictionary in Goals.available(get_tree()):
		categories[goal["category"]] = true
		assert_not_null(goal["target"], "%s points somewhere" % goal["id"])
		assert_true(is_instance_valid(goal["target"]) and (goal["target"] as Node).is_inside_tree(), "%s points at real content" % goal["id"])
	assert_true(categories.has(Goals.EXPLORATION), "exploration")
	assert_true(categories.has(Goals.ECONOMY), "economy")
	assert_true(categories.has(Goals.SETTLEMENT), "settlement")


func test_the_recommendation_stays_and_the_player_can_track_another() -> void:
	for site_id: String in TUTORIAL + ["bld_relay_2", "bld_relay_3"]:
		_complete(site_id)
	await wait_physics_frames(2)
	var first: Dictionary = Goals.recommended(get_tree())
	assert_false(first.is_empty())
	var player: CharacterBody3D = _main.get_node("Player")
	for at: Vector3 in [Vector3(-38, 0, -18), Vector3(33, 0, 26), Vector3(-9, 0, -28)]:
		player.global_position = at
		player.reset_physics_interpolation()
		await wait_physics_frames(2)
		assert_eq(Goals.recommended(get_tree())["id"], first["id"], "walking around does not change the recommendation")
	var other: Dictionary = {}
	for goal: Dictionary in Goals.available(get_tree()):
		if goal["id"] != first["id"]:
			other = goal
			break
	Goals.track(other["id"])
	assert_eq(Goals.current(get_tree())["id"], other["id"], "the tracked goal is shown")
	await wait_process_frames(2)
	var hud: String = (_main.get_node("HUD/%ObjectiveLabel") as RichTextLabel).get_parsed_text()
	assert_string_contains(hud, other["title"])
	assert_string_contains(hud, "more goals", "the HUD says there is more to do")
	Goals.track("")
	assert_eq(Goals.current(get_tree())["id"], first["id"], "untracked: back to the recommendation")


func test_the_cold_surge_outranks_everything_while_it_is_on() -> void:
	for site_id: String in TUTORIAL:
		_complete(site_id)
	await wait_physics_frames(2)
	_sim.cold_surge.schedule_next_in(Sim.balance.cold_surge_warning_seconds - 1.0)
	for i: int in 20:
		_sim.tick()
	assert_true(_sim.cold_surge.warning)
	assert_eq(Goals.recommended(get_tree())["id"], "surge")


func _complete(site_id: String) -> void:
	if _sim.construction.get_state(site_id).is_empty():
		_sim.construction.start_site(site_id)
	var def: BuildingDef = _sim.construction.get_def(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		_sim.ledger.produce(STORAGE, resource_id, remaining)
		_sim.construction.deliver(site_id, STORAGE, resource_id, remaining)
