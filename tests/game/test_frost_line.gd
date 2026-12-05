extends GutTest
## Frost line through the real scene: thawed ground shortens trips, the old road is faster still,
## buried caches appear and can be collected, refrozen buildings say so.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const Autopilot: GDScript = preload("res://tests/support/autopilot.gd")
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const PHYSICS_HZ: float = 60.0
const WALK_LIMIT_FRAMES: int = 1800

var _main: Node3D
var _player: CharacterBody3D
var _sim: Simulation
var _pilot: RefCounted


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	add_child_autofree(AutoInteract.new())
	_player = _main.get_node("Player")
	_sim = Sim.simulation
	_pilot = Autopilot.new(_player, _main.get_node("Camera"))
	_sim.ledger.add_capacity(STORAGE, "wood", 1000000)
	_sim.ledger.add_capacity(STORAGE, "stone", 1000000)
	await wait_physics_frames(2)


func after_each() -> void:
	_pilot.call(&"release")


func test_thawed_ground_and_old_road_shorten_the_same_walk() -> void:
	# The same 11.2 m walk beside the old road (snow, then thawed) and along it, in game seconds.
	var start: Vector3 = Vector3(8, 0, -5)
	var end: Vector3 = Vector3(18, 0, -10)
	var on_road_start: Vector3 = Vector3(9, 0, 0)
	var on_road_end: Vector3 = Vector3(19, 0, -5)
	var snow: float = await _walk_seconds(start, end)
	_sim.ledger.produce(STORAGE, "wood", 30000)
	for site_id: String in ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_geothermal", "bld_relay_1", "bld_relay_2"]:
		_complete(site_id)
	await wait_physics_frames(ceili((Sim.balance.thaw_seconds + 1.0) * PHYSICS_HZ))
	var thawed: float = await _walk_seconds(start, end)
	var road: float = await _walk_seconds(on_road_start, on_road_end)
	var report: String = "11.2 m walk: snow %.2fs, thawed %.2fs, old road %.2fs" % [snow, thawed, road]
	print("FROST LINE WALK: ", report)
	gut.p(report)
	assert_lt(thawed, snow * 0.85, "thawed ground at least 15% faster than deep snow")
	assert_lt(road, thawed, "the old road is faster again")


func test_thaw_reveals_a_cache_that_the_player_collects() -> void:
	_sim.ledger.produce(STORAGE, "wood", 30000)
	for site_id: String in ["bld_campfire", "bld_shelter", "bld_storage_expansion", "bld_geothermal"]:
		_complete(site_id)
	var cache: BuriedCache = _main.get_node("CacheGeothermal")
	assert_false(_sim.discoveries.is_revealed(cache.cache_id))
	await wait_physics_frames(ceili((Sim.balance.thaw_seconds + 1.0) * PHYSICS_HZ))
	assert_true(_sim.discoveries.is_revealed(cache.cache_id))
	assert_true(cache.get_node("%Crate").visible)
	_teleport(cache.global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(ceili(13 * Sim.balance.cache_seconds_per_unit * PHYSICS_HZ) + 30)
	assert_eq(_sim.ledger.get_inventory_total(PLAYER), mini(13000, Sim.balance.backpack_capacity_milli), "13 units found, as many as the backpack takes")
	assert_eq(_sim.discoveries.get_open_caches().has(cache.cache_id), 13000 > Sim.balance.backpack_capacity_milli, "leftovers stay only if the pack was too small")


func test_refrozen_shelter_shows_frozen() -> void:
	_sim.ledger.produce(STORAGE, "wood", 2000)
	_complete("bld_campfire")
	_complete("bld_shelter")
	await wait_physics_frames(ceili((Sim.balance.thaw_seconds + 0.5) * PHYSICS_HZ))
	var shelter: ConstructionSite = _site("bld_shelter")
	assert_false(shelter.is_paused())
	_sim.ledger.consume(STORAGE, "wood", _sim.ledger.get_amount(STORAGE, "wood"))
	await wait_physics_frames(ceili((Sim.balance.refreeze_seconds + 0.5) * PHYSICS_HZ))
	assert_true(shelter.is_paused())
	await wait_process_frames(2)
	assert_string_contains((shelter.get_node("%Label") as Label3D).text, "FROZEN")


func _walk_seconds(from: Vector3, to: Vector3) -> float:
	_teleport(from)
	await wait_physics_frames(3)
	var start_frame: int = Engine.get_physics_frames()
	var frames: int = 0
	while not _pilot.call(&"go_to", to, 0.3, 1.0 / PHYSICS_HZ) and frames < WALK_LIMIT_FRAMES:
		await wait_physics_frames(1)
		frames += 1
	return (Engine.get_physics_frames() - start_frame) / PHYSICS_HZ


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


func _site(site_id: String) -> ConstructionSite:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
