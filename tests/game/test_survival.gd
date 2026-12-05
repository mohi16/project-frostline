extends GutTest
## Survival through the real scene: zones from heat sources and shelters, death, respawn, dropped pack.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const Zone = PlayerSurvival.Zone
const PLAYER: String = Simulation.PLAYER_INVENTORY
const PHYSICS_HZ: int = 60
const FAR_AWAY: Vector3 = Vector3(0, 0, -30)
## Enough physics frames for at least one 10 Hz simulation tick (heat network refresh).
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
	await wait_physics_frames(2)


func test_player_starts_warm_by_the_campsite_stove() -> void:
	assert_eq(_sim.survival.zone, Zone.NEAR_SOURCE)


func test_leaving_heat_costs_warmth() -> void:
	_teleport(FAR_AWAY)
	await wait_physics_frames(_frames(5.0))
	assert_eq(_sim.survival.zone, Zone.EXPOSED)
	assert_between(_sim.survival.warmth, 93.0, 97.0)


func test_campfire_heats_only_once_built() -> void:
	var campfire: Node3D = _site("bld_campfire")
	var spot: Vector3 = campfire.global_position + Vector3(0, 0, 6.0)
	_teleport(spot)
	_fuel()
	await wait_physics_frames(SIM_TICK_FRAMES)
	assert_eq(_sim.survival.zone, Zone.EXPOSED)
	_complete("bld_campfire")
	await _wait_for_thaw()
	assert_eq(_sim.survival.zone, Zone.HEATED)
	_teleport(campfire.global_position + Vector3(1.5, 0, 0))
	await wait_physics_frames(SIM_TICK_FRAMES)
	assert_eq(_sim.survival.zone, Zone.NEAR_SOURCE)


func test_campfire_without_fuel_gives_no_warmth() -> void:
	var campfire: Node3D = _site("bld_campfire")
	_complete("bld_campfire")
	_teleport(campfire.global_position + Vector3(1.5, 0, 0))
	await wait_physics_frames(SIM_TICK_FRAMES)
	assert_eq(_sim.survival.zone, Zone.EXPOSED, "an unfuelled campfire is out")
	assert_false((campfire.get_node("HeatSource/Lit") as Node3D).visible, "no flame")


func test_warm_shelter_recovers_and_becomes_respawn_point() -> void:
	_fuel()
	_complete("bld_campfire")
	_complete("bld_shelter")
	await _wait_for_thaw()
	_teleport(_site("bld_shelter").global_position)
	_sim.survival.warmth = 20.0
	await wait_physics_frames(_frames(2.0))
	assert_eq(_sim.survival.zone, Zone.SHELTER_HEATED)
	assert_gt(_sim.survival.warmth, 30.0)
	assert_eq(_sim.survival.respawn_point, "bld_shelter")


func test_death_drops_pack_at_death_site_and_respawns_at_campsite() -> void:
	_sim.ledger.produce(PLAYER, "wood", 8000)
	_teleport(FAR_AWAY)
	await _kill()
	assert_eq(_sim.survival.deaths, 1)
	assert_lt(_flat(_player.global_position - _main.get_node("CampsiteRespawn").global_position), 0.5, "respawned at camp")
	assert_eq(_sim.ledger.get_inventory_total(PLAYER), 0, "dying never carries resources home")
	assert_lt(_flat(_sim.survival.cache_position - FAR_AWAY), 0.5, "pack lies where the player fell")
	assert_eq(_sim.ledger.get_amount(PlayerSurvival.CACHE, "wood"), 6000)
	var marker: Node3D = _main.get_node("DeathCacheMarker")
	assert_true(marker.visible)
	assert_lt(_flat(marker.global_position - FAR_AWAY), 0.5)


func test_respawn_in_last_used_warm_shelter() -> void:
	_fuel()
	_complete("bld_campfire")
	_complete("bld_shelter")
	await _wait_for_thaw()
	_teleport(_site("bld_shelter").global_position)
	await wait_physics_frames(SIM_TICK_FRAMES)
	_teleport(FAR_AWAY)
	await _kill()
	assert_lt(_flat(_player.global_position - _site("bld_shelter").global_position), 1.5)


func test_walking_to_pack_collects_it() -> void:
	_sim.ledger.produce(PLAYER, "wood", 8000)
	_teleport(FAR_AWAY)
	await _kill()
	_teleport(_sim.survival.cache_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(_frames(6 * Sim.balance.cache_seconds_per_unit + 0.3))
	assert_eq(_sim.ledger.get_amount(PLAYER, "wood"), 6000)
	assert_false(_sim.survival.has_cache())
	assert_false(_main.get_node("DeathCacheMarker").visible)


func test_death_while_delivering_keeps_delivered_materials() -> void:
	_sim.ledger.produce(PLAYER, "wood", 12000)
	var campfire: Node3D = _site("bld_campfire")
	_teleport(campfire.global_position + Vector3(1.0, 0, 0))
	await wait_physics_frames(_frames(3.5 * Sim.balance.deliver_seconds_per_unit))
	var delivered: int = _sim.construction.get_delivered("bld_campfire", "wood")
	var carried: int = _sim.ledger.get_amount(PLAYER, "wood")
	await _kill()
	assert_eq(_sim.construction.get_delivered("bld_campfire", "wood"), delivered)
	assert_eq(_sim.ledger.get_amount(PlayerSurvival.CACHE, "wood") + _sim.ledger.total_lost.get("wood", 0), carried)


func test_start_area_is_always_recoverable() -> void:
	_teleport(FAR_AWAY)
	await _kill()
	await wait_physics_frames(3)
	assert_eq(_sim.survival.zone, Zone.NEAR_SOURCE, "respawn at the stove that never goes out")


## New zones thaw over Balance.thaw_seconds before their ground counts as heated.
func _wait_for_thaw() -> void:
	await wait_physics_frames(_frames(Sim.balance.thaw_seconds + 0.5))


func _fuel() -> void:
	_sim.ledger.produce(Simulation.STORAGE, "wood", 20000)


func _kill() -> void:
	await wait_physics_frames(2)
	_sim.survival.warmth = 0.0
	_sim.survival.health = 0.01
	await wait_physics_frames(_frames(0.3))


func _complete(site_id: String) -> void:
	var def: BuildingDef = _sim.construction.get_def(site_id)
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


func _teleport(pos: Vector3) -> void:
	_player.global_position = Vector3(pos.x, 0.0, pos.z)
	_player.reset_physics_interpolation()


func _flat(offset: Vector3) -> float:
	return Vector2(offset.x, offset.z).length()


func _frames(seconds: float) -> int:
	return ceili(seconds * PHYSICS_HZ)
