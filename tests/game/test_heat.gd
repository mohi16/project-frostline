extends GutTest
## Heat network through the real scene: plot order, the frost line around the player, fuel reserve.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const Zone = PlayerSurvival.Zone
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: int = 60
const SIM_TICK_FRAMES: int = 8

var _main: Node3D
var _player: CharacterBody3D
var _sim: Simulation


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	add_child_autofree(AutoInteract.new())
	_player = _main.get_node("Player")
	_sim = Sim.simulation
	_sim.ledger.add_capacity(STORAGE, "wood", 1000000)
	_sim.ledger.add_capacity(STORAGE, "stone", 1000000)
	_teleport(Vector3(0, 0, -30))
	await wait_physics_frames(2)


func test_plot_order_relays_after_shelter_geothermal_after_the_regulator() -> void:
	_complete("bld_campfire")
	assert_eq(_sim.construction.get_state("bld_relay_1"), "")
	_complete("bld_shelter")
	assert_eq(_sim.construction.get_state("bld_relay_1"), ConstructionLedger.ACTIVE)
	assert_eq(_sim.construction.get_state("bld_relay_3"), ConstructionLedger.ACTIVE)
	assert_eq(_sim.construction.get_state("bld_relay_2"), "")
	_complete("bld_storage_expansion")
	await wait_physics_frames(2)
	assert_eq(_sim.construction.get_state("bld_geothermal"), "", "closed until the regulator is found (P4)")
	_sim.discoveries.search("salvage_research_lab")
	await wait_physics_frames(2)
	assert_eq(_sim.construction.get_state("bld_geothermal"), ConstructionLedger.ACTIVE)
	_complete("bld_relay_1")
	assert_eq(_sim.construction.get_state("bld_relay_2"), ConstructionLedger.ACTIVE)

func test_relays_extend_where_the_player_stays_warm() -> void:
	_sim.ledger.produce(STORAGE, "wood", 30000)
	for site_id: String in ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_geothermal", "bld_relay_1", "bld_relay_2"]:
		_complete(site_id)
	await wait_physics_frames(ceili((Sim.balance.thaw_seconds + 0.5) * PHYSICS_HZ))
	var far_north: Node3D = _site("bld_relay_2")
	_teleport(far_north.global_position + Vector3(6, 0, 0))
	await wait_physics_frames(SIM_TICK_FRAMES)
	assert_eq(_sim.survival.zone, Zone.HEATED)
	assert_eq(_sim.heat.fuel_per_minute.get("wood", 0), 0, "geothermal covers shelter + relays")


func test_storage_step_keeps_fuel_reserve_once_campfire_burns() -> void:
	_complete("bld_campfire")
	_sim.ledger.produce(STORAGE, "wood", 4000)
	_sim.ledger.produce(PLAYER, "wood", 12000)
	_place_at(_main.get_node("StorageDepot"))
	await wait_physics_frames(ceili(1.5 * PHYSICS_HZ))
	# The shelter (now open) needs 12 wood, but storage below the 10-wood reserve is topped up first.
	assert_eq(_sim.ledger.get_amount(STORAGE, "wood"), Sim.balance.fuel_reserve_milli)
	assert_eq(_sim.ledger.get_amount(PLAYER, "wood"), 12000 + 4000 - Sim.balance.fuel_reserve_milli, "nothing taken below the reserve")


func test_hud_reports_campfire_out_of_fuel() -> void:
	_complete("bld_campfire")
	_complete("bld_shelter")
	await wait_physics_frames(SIM_TICK_FRAMES)
	var label: RichTextLabel = _main.get_node("HUD").get_node("%HeatLabel")
	var text: String = label.get_parsed_text()
	assert_string_contains(label.text, Icons.path("heat"), "the heat line leads with the heat icon")
	assert_string_contains(text, "Fires out")
	assert_string_contains(text, "Unheated: Basic Shelter")
	# QOL-D: the always-on HUD shows the most urgent heat problem in one line.
	var alert_found: bool = false
	for node: Node in _main.get_node("HUD").find_children("*", "Label", true, false):
		alert_found = alert_found or ((node as Label).visible and (node as Label).text.begins_with("Fires out"))
	assert_true(alert_found, "alert in the permanent HUD")


func _complete(site_id: String) -> void:
	var def: BuildingDef = _sim.construction.get_def(site_id)
	# Fixtures build in any order; plot unlocking (game layer) is tested separately.
	if _sim.construction.get_state(site_id).is_empty():
		_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		var amount: int = _sim.construction.get_remaining(site_id, resource_id)
		while amount > 0:
			var chunk: int = mini(amount, Sim.balance.backpack_capacity_milli)
			_sim.ledger.produce(PLAYER, resource_id, chunk)
			_sim.construction.deliver(site_id, PLAYER, resource_id, chunk)
			amount -= chunk


func _site(site_id: String) -> Node3D:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null


func _place_at(target: Node3D) -> void:
	var away: Vector3 = -target.global_position
	away.y = 0.0
	_teleport(target.global_position + away.normalized() * 1.5)


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.reset_physics_interpolation()
