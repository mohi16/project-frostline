class_name NearLabel
extends Label3D
## QOL-D (FB-01, FB-02): world text shows only near the player. A label using this script shows
## within show_distance; other labels call player_within.

## Distance (metres, on the ground) within which world labels show their details.
const DEFAULT_DISTANCE: float = 8.0

@export var show_distance: float = DEFAULT_DISTANCE


func _process(_delta: float) -> void:
	visible = player_within(self, show_distance)


## True when the player stands within distance of node on the ground (false without a player).
static func player_within(node: Node3D, distance: float) -> bool:
	var player: Node3D = node.get_tree().get_first_node_in_group(&"player")
	if player == null:
		return false
	return Vector2(player.global_position.x - node.global_position.x, player.global_position.z - node.global_position.z).length() <= distance
