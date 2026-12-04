extends Node3D
## Shows the dropped pack where the player died: a pile, a tall beacon visible from afar, and a
## label with what it holds. Read-only.

const GROUP: StringName = &"death_cache_marker"
const PILE_SIZE: Vector3 = Vector3(0.9, 0.45, 0.7)
const PILE_COLOR: Color = Color(0.45, 0.32, 0.2)
const BEACON_HEIGHT: float = 6.0
const BEACON_RADIUS: float = 0.08
const BEACON_COLOR: Color = Color(0.55, 0.85, 1.0, 0.7)
const LABEL_HEIGHT: float = 1.6
const LABEL_PIXEL_SIZE: float = 0.0085
const LABEL_FONT_SIZE: int = 40

var _label: Label3D


func _ready() -> void:
	add_to_group(GROUP)
	_add_mesh(_box_mesh(), Vector3.UP * PILE_SIZE.y * 0.5)
	_add_mesh(_beacon_mesh(), Vector3.UP * BEACON_HEIGHT * 0.5)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.pixel_size = LABEL_PIXEL_SIZE
	_label.font_size = LABEL_FONT_SIZE
	_label.outline_size = 12
	_label.position = Vector3.UP * LABEL_HEIGHT
	add_child(_label)
	var survival: PlayerSurvival = Sim.simulation.survival
	survival.cache_changed.connect(_refresh)
	Sim.simulation.ledger.changed.connect(_on_ledger_changed)
	_refresh()


func _on_ledger_changed(inventory_id: String, _resource_id: String, _amount: int) -> void:
	if inventory_id == PlayerSurvival.CACHE:
		_refresh()


func _refresh() -> void:
	var survival: PlayerSurvival = Sim.simulation.survival
	visible = survival.has_cache()
	if not visible:
		return
	global_position = survival.cache_position
	var ledger: ResourceLedger = Sim.simulation.ledger
	var lines: PackedStringArray = ["YOUR DROPPED PACK"]
	for resource_id: String in ledger.get_resources(PlayerSurvival.CACHE):
		lines.append("%s %d" % [resource_id.capitalize(), floori(ledger.get_amount(PlayerSurvival.CACHE, resource_id) / float(ResourceLedger.MILLI_PER_UNIT))])
	_label.text = "\n".join(lines)


func _add_mesh(mesh: Mesh, offset: Vector3) -> void:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = offset
	add_child(instance)


func _box_mesh() -> BoxMesh:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = PILE_COLOR
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = PILE_SIZE
	mesh.material = material
	return mesh


func _beacon_mesh() -> CylinderMesh:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = BEACON_COLOR
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = BEACON_RADIUS
	mesh.bottom_radius = BEACON_RADIUS
	mesh.height = BEACON_HEIGHT
	mesh.material = material
	return mesh
