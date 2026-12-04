extends MeshInstance3D
## Uses the shared faceted pine crown mesh.


func _ready() -> void:
	mesh = PineMesh.get_mesh()
