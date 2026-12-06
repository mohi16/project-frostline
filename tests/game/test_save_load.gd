extends GutTest
## Phase 10: save/load preserves all gameplay state (frost line, weather timers, workers, settlers,
## drops, the player) without duplicating anything; interrupted writes never cost the last valid
## save; invalid saves restore nothing; saving causes no noticeable hitch.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const STORAGE: String = Simulation.STORAGE
const PLAYER: String = Simulation.PLAYER_INVENTORY
const SLOT: String = "slot_3"
const SETTLER: String = "srv_far_north"
const WORKER: String = "srv_south"
## A save of the running game must take less than this (it runs inside a frame).
const SAVE_BUDGET_MS: float = 50.0

var _main: Node3D


func before_each() -> void:
	_remove_slot_files()
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	await wait_physics_frames(2)


func after_each() -> void:
	if is_instance_valid(_main):
		_main.free()
	Sim.pending_load = {}
	_remove_slot_files()


func test_a_game_in_progress_comes_back_exactly_and_without_duplicates() -> void:
	var sim: Simulation = Sim.simulation
	await _play_a_while(sim)
	var player: Node3D = _main.get_node("Player")
	player.global_position = Vector3(6.5, 0.0, -4.25)
	player.rotation.y = 1.2
	(_main.get_node("Tips") as Tips).seen["fuel"] = true
	var counts: Dictionary = _counts()
	assert_gt(counts["workers"], 0, "the fixture has a worker")
	assert_gt(counts["drops"], 0, "and logs on the ground")
	assert_eq(SaveGame.save(get_tree(), SLOT), "")
	var before: Variant = JSON.parse_string(JSON.stringify(sim.to_save_data()))
	var found: Dictionary = SaveGame.read_valid(SLOT)
	assert_eq(found["error"], "")
	# What SaveGame.load_slot does, without reloading the test runner's scene.
	_main.free()
	Sim.reset()
	Sim.pending_load = found["data"]
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	var after: Variant = JSON.parse_string(JSON.stringify(Sim.simulation.to_save_data()))
	assert_true(after == before, "every system's state is restored exactly")
	if after != before:
		_report_difference(before, after)
	await wait_process_frames(2)
	var restored: Node3D = _main.get_node("Player")
	assert_almost_eq(restored.global_position.x, 6.5, 0.01, "the player stands where they were")
	assert_almost_eq(restored.rotation.y, 1.2, 0.01)
	assert_true((_main.get_node("Tips") as Tips).seen.has("fuel"), "tips already shown stay shown")
	assert_eq(_counts(), counts, "no duplicated or missing workers, settlers, drops or pack pieces")
	assert_true(Sim.pending_load.is_empty())
	# The loaded game runs on: workers keep working, the frost line keeps its timers.
	await wait_physics_frames(30)
	assert_eq(_counts()["workers"], counts["workers"])


func test_an_interrupted_write_never_costs_the_last_save() -> void:
	assert_eq(SaveGame.save(get_tree(), SLOT), "")
	var first: Dictionary = SaveGame.read_valid(SLOT)
	assert_eq(first["source"], "save")
	# A crash while writing leaves a half-written .tmp beside the intact save.
	_write(SaveGame.path(SLOT) + SaveGame.TEMP, "{\"format\": \"frostline-save\", \"vers")
	assert_eq(SaveGame.read_valid(SLOT)["source"], "save", "the half-written file is ignored")
	assert_eq(SaveGame.save(get_tree(), SLOT), "", "and the next save replaces it")
	assert_true(FileAccess.file_exists(SaveGame.path(SLOT) + SaveGame.BACKUP), "the previous save is kept")
	# A crash between the two renames: the save is gone, the verified .tmp and the .bak remain.
	var complete: String = FileAccess.get_file_as_string(SaveGame.path(SLOT))
	DirAccess.remove_absolute(SaveGame.path(SLOT))
	_write(SaveGame.path(SLOT) + SaveGame.TEMP, complete)
	assert_eq(SaveGame.read_valid(SLOT)["source"], "interrupted write")
	# A damaged save falls back to the backup and says why.
	DirAccess.remove_absolute(SaveGame.path(SLOT) + SaveGame.TEMP)
	_write(SaveGame.path(SLOT), complete.left(complete.length() / 2))
	var fallback: Dictionary = SaveGame.read_valid(SLOT)
	assert_eq(fallback["source"], "backup")
	assert_string_contains(fallback["skipped"], "not valid JSON")


func test_invalid_saves_restore_nothing() -> void:
	var sim: Simulation = Sim.simulation
	var good: Dictionary = SaveFormat.envelope(sim.to_save_data(), SaveGame.game_data(get_tree()), 0)
	good = JSON.parse_string(JSON.stringify(good))
	assert_eq(SaveFormat.validate(good, sim, Sim.balance), "", "a real save passes")
	var cases: Dictionary = {
		"unknown site": func(data: Dictionary) -> void: data["sim"]["construction"]["states"]["bld_nowhere"] = "active",
		"negative amount": func(data: Dictionary) -> void: data["sim"]["ledger"]["stock"][STORAGE]["wood"] = -5,
		"text for a number": func(data: Dictionary) -> void: data["sim"]["survival"]["health"] = "full",
		"health above max": func(data: Dictionary) -> void: data["sim"]["survival"]["health"] = 1e9,
		"badly formed id": func(data: Dictionary) -> void: data["sim"]["construction"]["states"]["../../etc"] = "active",
		"missing section": func(data: Dictionary) -> void: (data["sim"] as Dictionary).erase("weather"),
		"unknown weather": func(data: Dictionary) -> void: data["sim"]["weather"]["state"] = "volcano",
		"duplicated settler": func(data: Dictionary) -> void: data["sim"]["population"]["members"] = [SETTLER, SETTLER],
		"orphan drop stock": func(data: Dictionary) -> void: data["sim"]["ledger"]["stock"]["drop_999"] = {},
		"player off the map": func(data: Dictionary) -> void: data["game"]["player"]["x"] = 1e7,
	}
	for name: String in cases:
		var broken: Dictionary = good.duplicate(true)
		(cases[name] as Callable).call(broken)
		assert_ne(SaveFormat.validate(broken, sim, Sim.balance), "", name + " is rejected")
	assert_ne(SaveFormat.parse("[1, 2]")["error"], "", "not an object")
	assert_ne(SaveFormat.parse("{\"format\": \"frostline-save\", \"version\": 99}")["error"], "", "a newer version")
	assert_ne(SaveFormat.parse("x".repeat(SaveFormat.MAX_BYTES + 1))["error"], "", "too large")
	assert_ne(SaveGame.write("../evil", "{}"), "", "only fixed slot names")
	# Loading a slot with nothing usable changes nothing.
	_write(SaveGame.path(SLOT), "not a save")
	var current: Simulation = Sim.simulation
	var result: Dictionary = SaveGame.load_slot(get_tree(), SLOT)
	assert_ne(result["error"], "")
	assert_true(Sim.pending_load.is_empty())
	assert_eq(Sim.simulation, current, "the running game is untouched")


func test_escape_opens_the_game_menu_with_save_and_load() -> void:
	var menus: GameMenus = _main.get_node("GameMenus")
	Input.action_press(&"ui_cancel")
	await wait_physics_frames(2)
	Input.action_release(&"ui_cancel")
	await wait_process_frames(2)
	assert_true(menus.system_panel.visible, "Esc with nothing open shows the game menu")
	var load_button: Button = menus.system_panel.find_child("Load_" + SLOT, true, false)
	assert_true(load_button.disabled, "an empty slot cannot be loaded")
	assert_eq(menus.save_to(SLOT), "")
	assert_false(load_button.disabled, "once saved it can")
	assert_string_contains(menus._system_message.text, "Saved")
	assert_eq(menus.system_panel.find_child("Save_" + SaveGame.AUTOSAVE, true, false), null, "the autosave slot is written by the game only")
	menus.close()
	assert_false(menus.is_open())


func test_saving_causes_no_noticeable_hitch() -> void:
	await _play_a_while(Sim.simulation)
	var started: int = Time.get_ticks_usec()
	assert_eq(SaveGame.save(get_tree(), SLOT), "")
	var took_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	gut.p("save took %.2f ms" % took_ms)
	assert_lt(took_ms, SAVE_BUDGET_MS)


# A settlement with a fire, shelter, a working lumberjack, a settler without a job, logs on the
# ground, a thawed frost line, weather and surge timers under way, a loaded backpack.
func _play_a_while(sim: Simulation) -> void:
	for resource_id: String in ["wood", "food", "stone"]:
		sim.ledger.add_capacity(STORAGE, resource_id, 1000000)
		sim.ledger.produce(STORAGE, resource_id, 200000)
	for site_id: String in ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_reserve_fire_north",
			"bld_reserve_fire_south", "bld_reserve_fire_west", "bld_relay_1", "bld_relay_2", "bld_relay_3", "bld_lumber_camp"]:
		_complete(sim, site_id)
	for i: int in 90 * Sim.balance.sim_tick_rate_hz:
		sim.tick()
	for survivor_id: String in [SETTLER, WORKER]:
		if sim.discoveries.is_revealed(survivor_id):
			sim.population.rescue(survivor_id)
	assert_gt(sim.population.get_population(), 0, "the fixture rescued someone")
	# The workforce gives the lumber camp its worker; the scheduler spawns it.
	for i: int in 5 * Sim.balance.sim_tick_rate_hz:
		sim.tick()
	sim.ledger.produce(PLAYER, "stone", 5000)
	await wait_physics_frames(5)


func _complete(sim: Simulation, site_id: String) -> void:
	var def: BuildingDef = sim.construction.get_def(site_id)
	if sim.construction.get_state(site_id).is_empty():
		sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var remaining: int = sim.construction.get_remaining(site_id, resource_id)
		sim.ledger.produce(STORAGE, resource_id, remaining)
		sim.construction.deliver(site_id, STORAGE, resource_id, remaining)


func _counts() -> Dictionary:
	return {
		"workers": (_main.get_node("TaskScheduler") as Node).get_children().filter(func(node: Node) -> bool: return node is Worker).size(),
		"settlers": _main.get_node("SettlerFigures").get_child_count(),
		"drops": get_tree().get_nodes_in_group(GroundDrops.GROUP).filter(func(node: Node) -> bool: return _main.is_ancestor_of(node)).size(),
		"pack": _main.get_node("Player/BackpackStack").get_child_count(),
		"sites": Sim.simulation.construction.get_completed_sites().size(),
	}


func _report_difference(before: Dictionary, after: Dictionary) -> void:
	for section: String in before:
		if before[section] != after.get(section):
			gut.p("differs: " + section)


func _write(file_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(SaveGame.DIR)
	var file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove_slot_files() -> void:
	for suffix: String in ["", SaveGame.TEMP, SaveGame.BACKUP]:
		if FileAccess.file_exists(SaveGame.path(SLOT) + suffix):
			DirAccess.remove_absolute(SaveGame.path(SLOT) + suffix)
