class_name ExposureSensor
extends Node
## Decides the player's thermal zone from nearby heat sources and shelters and reports it,
## with the player's position, to the simulation every physics frame (spec 9).

const Zone = PlayerSurvival.Zone

## Last reported zone, for the HUD.
var zone: Zone = Zone.EXPOSED

@onready var _body: Node3D = get_parent()


func _physics_process(_delta: float) -> void:
	var position: Vector3 = _body.global_position
	var shelter: ConstructionSite = _shelter_around(position)
	if shelter != null:
		zone = Zone.SHELTER_HEATED if _warmth_at(shelter.global_position) != Zone.EXPOSED else Zone.SHELTER
	else:
		zone = _warmth_at(position)
	var survival: PlayerSurvival = Sim.simulation.survival
	survival.report(zone, position)
	if zone == Zone.SHELTER_HEATED and survival.respawn_point != shelter.site_id:
		survival.set_respawn_point(shelter.site_id)


## NEAR_SOURCE, HEATED or EXPOSED for a point, from active heat sources.
func _warmth_at(point: Vector3) -> Zone:
	var best: Zone = Zone.EXPOSED
	for node: Node in get_tree().get_nodes_in_group(HeatSource.GROUP):
		var source: HeatSource = node
		if not source.is_active():
			continue
		var distance: float = source.distance_to(point)
		if distance <= source.def.near_radius:
			return Zone.NEAR_SOURCE
		if distance <= source.def.heated_radius:
			best = Zone.HEATED
	return best


func _shelter_around(point: Vector3) -> ConstructionSite:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if site.def.shelter_radius > 0.0 and site.get_state() == ConstructionLedger.COMPLETE \
				and Vector2(point.x - site.global_position.x, point.z - site.global_position.z).length() <= site.def.shelter_radius:
			return site
	return null
