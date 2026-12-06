extends GutTest
## P3 Region 1 expansion: new areas add nodes, plots, survivors and salvage without changing any older
## id; salvage is searchable from the start and grants its finds once; a save from before P3 still
## validates and loads; the research outpost's deep cold drains warmth faster; relay chains thaw the
## new survivors; old pines hold more wood but take longer with the worn axe.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
## Ids the level had before P3: 3 + 2 + 2 start props, 60 + 25 + 15 scattered, 2 fishing holes.
const PRE_P3_NODE_IDS: int = 109
const P3_SITES: Array[String] = ["bld_relay_forest_1", "bld_relay_forest_2", "bld_relay_east", "bld_logging_outpost", "bld_relay_lake",
	"bld_relay_southeast_1", "bld_relay_southeast_2", "bld_relay_west_1", "bld_relay_west_2", "bld_relay_west_3", "bld_bunkhouse"]
const P3_SURVIVORS: Array[String] = ["srv_hunter", "srv_logger", "srv_ice_fisher", "srv_researcher", "srv_pass_1", "srv_pass_2"]
const P3_SALVAGE: Array[String] = ["salvage_hunters_hut", "salvage_log_pile", "salvage_sled_wreck", "salvage_research_lab", "salvage_pass_shelter"]

var _main: Node3D
var _sim: Simulation


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_sim = Sim.simulation
	await wait_physics_frames(2)


func test_older_ids_are_unchanged_and_new_nodes_come_after() -> void:
	var tree_000: GatherNode = _node("tree_000")
	assert_not_null(tree_000)
	assert_almost_eq(tree_000.global_position, Vector3(5, 0, -8), Vector3.ONE * 0.01, "the first start tree keeps its id and place")
	assert_eq(_node("rock_003").global_position, Vector3(-8, 0, 1), "start rocks follow the start trees")
	var old_pines: int = 0
	var granite: int = 0
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var gather: GatherNode = node
		var number: int = int(gather.node_id.get_slice("_", gather.node_id.get_slice_count("_") - 1))
		if gather.def.id in ["old_pine", "granite"]:
			assert_gte(number, PRE_P3_NODE_IDS, "%s comes after every older id" % gather.node_id)
			old_pines += 1 if gather.def.id == "old_pine" else 0
			granite += 1 if gather.def.id == "granite" else 0
	assert_eq(old_pines, 10)
	assert_eq(granite, 6)
	for site_id: String in P3_SITES:
		assert_true(_sim.construction.has_site(site_id), site_id)
	for survivor_id: String in P3_SURVIVORS:
		assert_true(_sim.population.has_survivor(survivor_id), survivor_id)


func test_salvage_is_searchable_from_the_start_and_grants_its_finds_once() -> void:
	for cache_id: String in P3_SALVAGE:
		assert_true(_sim.discoveries.is_revealed(cache_id), "%s needs no thaw" % cache_id)
	assert_false(_sim.discoveries.has_found("blueprint_winter_clothing"))
	var found: Array[String] = []
	_sim.discoveries.found.connect(func(find_id: String) -> void: found.append(find_id))
	assert_true(_sim.discoveries.collect("salvage_hunters_hut", "wood", 1000, _sim.ledger, PLAYER).ok)
	assert_true(_sim.discoveries.has_found("blueprint_winter_clothing"), "the first search finds the blueprint")
	_sim.discoveries.collect("salvage_hunters_hut", "wood", 1000, _sim.ledger, PLAYER)
	assert_eq(found, ["blueprint_winter_clothing"] as Array[String], "found once")
	# The interaction names it.
	var player: CharacterBody3D = _main.get_node("Player")
	player.global_position = _main.get_node("SalvageHuntersHut").global_position + Vector3(1.0, 0, 0)
	player.reset_physics_interpolation()
	await wait_physics_frames(3)
	var interaction: InteractionComponent = player.get_node("InteractionComponent")
	assert_eq(interaction.prompt_verb, "Search Hunter's Hut")


# Playtest: standing at the hut (not on the crate) and holding interact did nothing. The search works
# from the structure's front, and finds come even when nothing of the supplies fits anywhere.
func test_searching_from_the_hut_finds_the_blueprint_even_with_full_storage() -> void:
	for resource_id: String in ["wood", "food"]:
		_sim.ledger.produce(STORAGE, resource_id, _sim.ledger.get_free_capacity(STORAGE, resource_id))
	var player: CharacterBody3D = _main.get_node("Player")
	var hut: Vector3 = _main.get_node("Landmarks/HuntersHut").global_position
	var crate: Vector3 = _main.get_node("SalvageHuntersHut").global_position
	assert_gt(Vector2(hut.x - crate.x, hut.z - crate.z).length(), Sim.balance.cache_pickup_range, "the hut stands beyond a crate's reach")
	player.global_position = hut + (crate - hut).normalized() * 0.6
	player.reset_physics_interpolation()
	await wait_physics_frames(3)
	var interaction: InteractionComponent = player.get_node("InteractionComponent")
	assert_eq(interaction.prompt_verb, "Search Hunter's Hut", "the hut is in reach")
	Input.action_press(&"interact")
	await wait_physics_frames(10)
	Input.action_release(&"interact")
	assert_true(_sim.discoveries.has_found("blueprint_winter_clothing"), "searched: the blueprint is found with storage full")


func test_a_save_from_before_p3_still_loads() -> void:
	var data: Dictionary = _sim.to_save_data()
	# What a pre-P3 save holds: none of the new nodes, plots, survivors, salvage or finds.
	var nodes: Dictionary = data["resource_nodes"]["nodes"]
	for node_id: String in nodes.keys():
		if int(node_id.get_slice("_", node_id.get_slice_count("_") - 1)) >= PRE_P3_NODE_IDS:
			nodes.erase(node_id)
	for site_id: String in P3_SITES:
		(data["construction"]["states"] as Dictionary).erase(site_id)
	for cache_id: String in P3_SALVAGE:
		(data["discoveries"]["revealed"] as Dictionary).erase(cache_id)
		(data["discoveries"]["remaining"] as Dictionary).erase(cache_id)
	data["discoveries"].erase("found")
	var envelope: Dictionary = JSON.parse_string(JSON.stringify(SaveFormat.envelope(data, SaveGame.game_data(get_tree()), 1)))
	assert_eq(SaveFormat.validate(envelope, _sim, Sim.balance), "", "an older save passes validation")
	_sim.load_save_data(envelope["sim"])
	assert_true(_sim.discoveries.is_revealed("salvage_hunters_hut"), "salvage stays searchable after loading an older save")
	assert_gt(_sim.discoveries.get_cache_amount("salvage_hunters_hut", "food"), 0, "with its contents")


func test_deep_cold_drains_warmth_faster() -> void:
	var survival: PlayerSurvival = _sim.survival
	survival.report(PlayerSurvival.Zone.EXPOSED, Vector3(0, 0, -30))
	var open_cold: float = survival.warmth_rate()
	survival.report(PlayerSurvival.Zone.EXPOSED, _main.get_node("DeepColdResearch").global_position)
	assert_almost_eq(survival.warmth_rate(), open_cold * 3.0, 0.0001, "three times faster at the research outpost")
	assert_eq(survival.local_cold(), 3.0)


func test_relay_chain_thaws_the_northern_survivor() -> void:
	_sim.ledger.produce(STORAGE, "wood", 20000)
	# Shelter + three relays need 2.5 heat: one campfire (2) is not enough, a reserve fire adds the rest.
	for site_id: String in ["bld_campfire", "bld_reserve_fire_north", "bld_shelter", "bld_relay_1", "bld_relay_forest_1", "bld_relay_forest_2"]:
		_complete(site_id)
	for i: int in roundi((Sim.balance.thaw_seconds + 1.0) * Sim.balance.sim_tick_rate_hz):
		_sim.tick()
	assert_true(_sim.discoveries.is_revealed("srv_hunter"), "two relays past relay 1 reach the hunter once there is heat for them")


func test_old_pines_hold_more_but_take_longer() -> void:
	var pine: GatherNodeDef = load("res://data/gather_nodes/old_pine.tres")
	var tree: GatherNodeDef = load("res://data/gather_nodes/tree.tres")
	assert_gt(pine.capacity_milli, tree.capacity_milli * 2, "more than twice the wood")
	assert_gte(pine.durability, tree.durability * 3.0, "and at least three times the strikes with the same axe")


func _node(node_id: String) -> GatherNode:
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		if (node as GatherNode).node_id == node_id:
			return node
	return null


func _complete(site_id: String) -> void:
	if _sim.construction.get_state(site_id).is_empty():
		_sim.construction.start_site(site_id)
	var def: BuildingDef = _sim.construction.get_def(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		_sim.ledger.produce(STORAGE, resource_id, remaining)
		_sim.construction.deliver(site_id, STORAGE, resource_id, remaining)
