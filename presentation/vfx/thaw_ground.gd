extends MeshInstance3D
## Feeds the thawed circles of the heat network to the ground and KayKit shaders every frame. Read-only.

const MAX_ZONES: int = 24


func _process(_delta: float) -> void:
	var circles: Array[Dictionary] = Sim.simulation.heat.get_thawed_circles()
	var zones: PackedVector4Array = PackedVector4Array()
	zones.resize(MAX_ZONES)
	var count: int = mini(circles.size(), MAX_ZONES)
	for i: int in count:
		var center: Vector2 = circles[i]["center"]
		zones[i] = Vector4(center.x, center.y, circles[i]["radius"], 0.0)
	var material: ShaderMaterial = material_override
	material.set_shader_parameter(&"zones", zones)
	material.set_shader_parameter(&"zone_count", count)
	# 13B: the props' snow and the decoration on the relief melt with the same circles.
	KayKit.set_zones(zones, count)
