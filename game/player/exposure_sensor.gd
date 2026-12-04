class_name ExposureSensor
extends Node
## Decides the player's thermal zone and reports it, with the player's position, to the simulation
## every physics frame (spec 9). Near = within a lit source's near radius; heated = inside the frost
## line (heat network); a shelter is warm only if the network actually heats it.

const Zone = PlayerSurvival.Zone

## Last reported zone, for the HUD.
var zone: Zone = Zone.EXPOSED

@onready var _body: Node3D = get_parent()


func _physics_process(_delta: float) -> void:
	var position: Vector3 = _body.global_position
	var shelter: ConstructionSite = _shelter_around(position)
	if shelter != null:
		zone = Zone.SHELTER_HEATED if Sim.simulation.heat.is_building_heated(shelter.site_id) else Zone.SHELTER
	else:
		zone = _warmth_at(position)
	var survival: PlayerSurvival = Sim.simulation.survival
	survival.report(zone, position)
	if zone == Zone.SHELTER_HEATED and survival.respawn_point != shelter.site_id:
		survival.set_respawn_point(shelter.site_id)


## NEAR_SOURCE, HEATED or EXPOSED for a point.
func _warmth_at(point: Vector3) -> Zone:
	for node: Node in get_tree().get_nodes_in_group(HeatSource.GROUP):
		var source: HeatSource = node
		if source.is_active() and source.distance_to(point) <= source.def.near_radius:
			return Zone.NEAR_SOURCE
	return Zone.HEATED if Sim.simulation.heat.is_point_heated(Vector2(point.x, point.z)) else Zone.EXPOSED


func _shelter_around(point: Vector3) -> ConstructionSite:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if site.def.shelter_radius > 0.0 and site.get_state() == ConstructionLedger.COMPLETE \
				and Vector2(point.x - site.global_position.x, point.z - site.global_position.z).length() <= site.def.shelter_radius:
			return site
	return null
