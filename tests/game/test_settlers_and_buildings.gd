extends GutTest
## QOL-E (FB-10, FB-13, FB-16): every settler has a job, workplace, activity and load or an idle
## reason; the player can assign settlers and take them off work; buildings look like what they are;
## workers visibly work.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: int = 60
const SETTLER: String = "srv_far_north"
const CAMP: String = "bld_lumber_camp"

var _main: Node3D
var _sim: Simulation
var _menus: GameMenus
var _scheduler: TaskScheduler


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	_sim = Sim.simulation
	_menus = _main.get_node("GameMenus")
	_scheduler = _main.get_node("TaskScheduler")
	(_main.get_node("Player") as Node3D).global_position = Vector3(-30, 0, 30)
	await wait_physics_frames(2)
	for resource_id: String in ["wood", "food"]:
		_sim.ledger.add_capacity(STORAGE, resource_id, 1000000)
		_sim.ledger.produce(STORAGE, resource_id, 100000)
	for site_id: String in ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_reserve_fire_north", "bld_reserve_fire_west", "bld_relay_1", "bld_relay_2"]:
		_complete(site_id)
	var limit: int = _sim.tick_count + 60 * Sim.balance.sim_tick_rate_hz
	while not _sim.discoveries.is_revealed(SETTLER) and _sim.tick_count < limit:
		_sim.tick()
	assert_eq(_sim.population.rescue(SETTLER), "")


func after_each() -> void:
	_menus.close()


func test_a_settler_taken_off_work_stays_idle_until_assigned_and_keeps_their_load() -> void:
	_complete(CAMP)
	_sim.tick()
	assert_eq(_sim.workforce.get_job(SETTLER), CAMP, "auto-assigned to the free slot")
	_sim.ledger.transfer(STORAGE, Workforce.inventory_for(SETTLER), "wood", 3000)
	var stored: int = _sim.ledger.get_amount(STORAGE, "wood")
	assert_eq(_sim.workforce.unassign(SETTLER), "")
	assert_eq(_sim.ledger.get_amount(STORAGE, "wood"), stored + 3000, "their load went to storage, not lost")
	for i: int in 10:
		_sim.tick()
	assert_eq(_sim.workforce.get_job(SETTLER), "", "not auto-assigned again")
	assert_true(_sim.workforce.is_kept_idle(SETTLER))
	var restored: Simulation = Simulation.new(Sim.balance)
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	assert_true(restored.workforce.is_kept_idle(SETTLER), "saved")
	assert_eq(_sim.workforce.assign(SETTLER, CAMP), "")
	assert_eq(_sim.workforce.get_job(SETTLER), CAMP)
	assert_false(_sim.workforce.is_kept_idle(SETTLER))


func test_taking_off_work_is_refused_when_the_load_does_not_fit_in_storage() -> void:
	_complete(CAMP)
	_sim.tick()
	_sim.ledger.transfer(STORAGE, Workforce.inventory_for(SETTLER), "wood", 3000)
	_sim.ledger.produce(STORAGE, "wood", _sim.ledger.get_free_capacity(STORAGE, "wood"))
	assert_eq(_sim.workforce.unassign(SETTLER), Workforce.NO_ROOM_FOR_LOAD)
	assert_eq(_sim.workforce.get_job(SETTLER), CAMP, "nothing changed")
	assert_eq(_sim.workforce.assign(SETTLER, "bld_shelter"), Workforce.NOT_A_WORKPLACE)


func test_the_overview_says_what_each_settler_does_and_assigns_them() -> void:
	await wait_physics_frames(2)
	assert_string_contains(GameMenus.settler_line(SETTLER, _scheduler), "no job", "idle reason")
	_complete(CAMP)
	_sim.tick()
	await wait_physics_frames(2)
	var line: String = GameMenus.settler_line(SETTLER, _scheduler)
	assert_string_contains(line, "Settler 1 - Lumberjack at Lumber Camp")
	_menus.open_inventory()
	await wait_process_frames(2)
	var take_off: Button = null
	for node: Node in _menus.inventory_panel.find_children("*", "Button", true, false):
		if (node as Button).text == "Take off work":
			take_off = node
	assert_not_null(take_off, "a button per settler")
	take_off.pressed.emit()
	await wait_process_frames(2)
	assert_eq(_sim.workforce.get_job(SETTLER), "")
	assert_null(_scheduler.get_worker(SETTLER), "the worker left the camp")
	assert_string_contains(GameMenus.settler_line(SETTLER, _scheduler), "off work")
	var work_at: Button = null
	for node: Node in _menus.inventory_panel.find_children("*", "Button", true, false):
		if (node as Button).text == "Work at Lumber Camp":
			work_at = node
	assert_not_null(work_at)
	work_at.pressed.emit()
	await wait_physics_frames(2)
	assert_eq(_sim.workforce.get_job(SETTLER), CAMP, "assigned by the player")
	assert_not_null(_scheduler.get_worker(SETTLER))


func test_idle_settler_stands_by_the_shelter_with_a_reason() -> void:
	var figures: Node3D = _main.get_node("SettlerFigures")
	# The far-north settler walks about 22 m home first.
	await wait_physics_frames(PHYSICS_HZ * 20)
	var figure: Node3D = figures.get_child(0)
	var where: Vector3 = figure.global_position
	await wait_physics_frames(PHYSICS_HZ * 8)
	assert_lt(figure.global_position.distance_to(where), 0.01, "no aimless wandering")
	var label: Label3D = figure.find_children("*", "Label3D", true, false)[0]
	assert_string_contains(label.text, "no job yet")


func test_workplaces_look_different_and_show_their_trade_when_finished() -> void:
	var looks: Dictionary[String, String] = {}
	for site_id: String in [CAMP, "bld_fishing_station", "bld_storage_expansion"]:
		var site: ConstructionSite = _site(site_id)
		var stages: Node3D = site.get_node("%Stages")
		var parts: Array[Node] = stages.get_child(stages.get_child_count() - 1).find_children("Identity*", "MeshInstance3D", true, false)
		assert_false(parts.is_empty(), site_id + " has identity parts")
		var signature: PackedStringArray = []
		for part: Node in parts:
			signature.append((part as MeshInstance3D).mesh.get_class())
		looks[site_id] = ",".join(signature)
	assert_ne(looks[CAMP], looks["bld_fishing_station"], "lumber camp and fishing station differ")
	assert_ne(looks[CAMP], looks["bld_storage_expansion"])
	var camp: ConstructionSite = _site(CAMP)
	var final_stage: Node3D = camp.get_node("%Stages").get_child(camp.get_node("%Stages").get_child_count() - 1)
	assert_false(final_stage.visible, "hidden while unbuilt")
	_complete(CAMP)
	await wait_process_frames(2)
	assert_true(final_stage.visible, "shown when finished")


func test_a_working_lumberjack_swings_the_axe() -> void:
	_complete(CAMP)
	_sim.tick()
	await wait_physics_frames(2)
	var worker: Worker = _scheduler.get_worker(SETTLER)
	var body: CharacterVisual = worker.get_node("Visual/Body")
	assert_true(body.attachment("RightHand").get_child_count() > 0, "the axe is in the hand (Character B)")
	var swung: bool = false
	for i: int in PHYSICS_HZ * 60:
		await wait_process_frames(1)
		if worker.task == Worker.Task.CHOP and body.task == &"Chopping" and body.task_rate > 0.0:
			swung = true
			break
	assert_true(swung, "the chopping loop plays while chopping")


func _site(site_id: String) -> ConstructionSite:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null


func _complete(site_id: String) -> void:
	var def: BuildingDef = _sim.construction.get_def(site_id)
	if _sim.construction.get_state(site_id).is_empty():
		_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = _sim.construction.get_remaining(site_id, resource_id)
		_sim.ledger.produce(STORAGE, resource_id, remaining)
		_sim.construction.deliver(site_id, STORAGE, resource_id, remaining)
