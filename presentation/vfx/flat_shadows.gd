extends Node
## Flat meshes (ground, plot rings, roads, foundations, floors) cast no visible shadow from the
## high moon but each one costs a draw call in the shadow pass. Switches their shadow casting off
## once the level is built (Phase 7E: 780 -> about 460 draw calls in the settlement view).
## Sits last in the main scene so every sibling, including the scattered props, is ready.

## A mesh lower than this (metres, world space) counts as flat.
const FLAT_HEIGHT: float = 0.35


func _ready() -> void:
	for node: Node in get_parent().find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		if (mesh.global_transform * mesh.get_aabb()).size.y < FLAT_HEIGHT:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
