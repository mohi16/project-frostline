class_name RespawnPoint
extends Marker3D
## Where the player reappears after death when PlayerSurvival.respawn_point names this point.

const GROUP: StringName = &"respawn_points"

@export var point_id: String = ""


func _ready() -> void:
	add_to_group(GROUP)
	# Inside a building plot the point is named after the site (e.g. a shelter).
	var site: ConstructionSite = get_parent() as ConstructionSite
	if point_id.is_empty() and site != null:
		point_id = site.site_id
