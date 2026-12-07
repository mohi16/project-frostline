class_name EquipmentVisual
extends Node3D
## P5: the player's workshop upgrades on the figure. Larger backpack: a bigger pack. Insulated
## clothing: a thick scarf at the neck. Portable heater: a lantern at the hip that glows while it burns
## wood. Transport sled: a sled that trails behind and shows a tarp-covered load while the player carries
## more than the base pack. Upgraded tools are drawn by ToolVisual. Read-only; rebuilt in _process when
## the owned list changes (the simulation's `made` signal is not needed).

const SCARF_COLOR: Color = Color(0.62, 0.2, 0.16)
const LANTERN_COLOR: Color = Color(0.3, 0.3, 0.32)
const GLOW_COLOR: Color = Color(1.0, 0.62, 0.25)
const SLED_COLOR: Color = Color(0.5, 0.34, 0.2)
const TARP_COLOR: Color = Color(0.36, 0.42, 0.34)
const LARGER_PACK_SCALE: Vector3 = Vector3(1.2, 1.3, 1.25)
## Metres: the scarf ring at the neck, the lantern beside the hip.
const SCARF_RADIUS: float = 0.13
const LANTERN_OFFSET: Vector3 = Vector3(0.3, -0.35, 0.05)
const LANTERN_LIGHT_RANGE: float = 3.0
const LANTERN_LIGHT_ENERGY: float = 0.8
## The sled trails this far behind the player and follows at this rate (per second).
const SLED_DISTANCE: float = 1.5
const SLED_FOLLOW: float = 8.0

@export var body: CharacterVisual
@export var backpack: Node3D

var _owned_signature: String = "-"
var _scarf: Node3D
var _lantern: Node3D
var _glow: OmniLight3D
var _glow_material: StandardMaterial3D
var _sled: Node3D
var _tarp: Node3D


func _process(delta: float) -> void:
	var equipment: Equipment = Sim.simulation.equipment
	var signature: String = ",".join(equipment.get_owned())
	if signature != _owned_signature:
		_owned_signature = signature
		_rebuild(equipment)
	if _glow != null:
		_glow.visible = equipment.heater_on
		_glow_material.emission_energy_multiplier = 2.0 if equipment.heater_on else 0.0
	if _sled != null:
		_follow(delta)
		_tarp.visible = Sim.simulation.ledger.get_inventory_total(Simulation.PLAYER_INVENTORY) > Sim.balance.backpack_capacity_milli


func _rebuild(equipment: Equipment) -> void:
	if backpack != null:
		backpack.scale = LARGER_PACK_SCALE if equipment.owns("larger_backpack") else Vector3.ONE
	if equipment.owns("insulated_clothing") and _scarf == null:
		_scarf = _torus(SCARF_RADIUS, 0.06, SCARF_COLOR)
		_attach("Head", _scarf, Vector3.ZERO)
	if equipment.owns("portable_heater") and _lantern == null:
		_lantern = Node3D.new()
		_lantern.add_child(_box(Vector3(0.12, 0.16, 0.12), Vector3.ZERO, LANTERN_COLOR))
		var core: MeshInstance3D = _box(Vector3(0.08, 0.1, 0.08), Vector3.ZERO, GLOW_COLOR)
		_glow_material = core.mesh.surface_get_material(0)
		_glow_material.emission_enabled = true
		_glow_material.emission = GLOW_COLOR
		core.scale = Vector3.ONE * 1.1
		_lantern.add_child(core)
		_glow = OmniLight3D.new()
		_glow.light_color = GLOW_COLOR
		_glow.omni_range = LANTERN_LIGHT_RANGE
		_glow.light_energy = LANTERN_LIGHT_ENERGY
		_glow.shadow_enabled = false
		_lantern.add_child(_glow)
		_attach("Back", _lantern, LANTERN_OFFSET)
	if equipment.owns("transport_sled") and _sled == null:
		_sled = Node3D.new()
		_sled.name = "Sled"
		_sled.top_level = true
		for side: float in [-0.32, 0.32]:
			_sled.add_child(_box(Vector3(0.06, 0.06, 1.3), Vector3(side, 0.05, 0.0), SLED_COLOR))
		_sled.add_child(_box(Vector3(0.75, 0.06, 1.1), Vector3(0.0, 0.16, 0.0), SLED_COLOR))
		_tarp = _box(Vector3(0.65, 0.3, 0.9), Vector3(0.0, 0.34, 0.0), TARP_COLOR)
		_sled.add_child(_tarp)
		add_child(_sled)
		_sled.global_position = _sled_target()


func _follow(delta: float) -> void:
	var target: Vector3 = _sled_target()
	_sled.global_position = _sled.global_position.lerp(target, minf(1.0, SLED_FOLLOW * delta))
	var to_player: Vector3 = body.global_position - _sled.global_position
	to_player.y = 0.0
	if to_player.length() > 0.2:
		_sled.look_at(_sled.global_position + to_player, Vector3.UP)


# Behind the figure, on the ground.
func _sled_target() -> Vector3:
	# The figure's model faces its own +Z (CharacterVisual turns the model, not the body).
	var forward: Vector3 = body.model.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	var at: Vector3 = body.global_position - forward * SLED_DISTANCE
	return Vector3(at.x, body.global_position.y, at.z)


# Builds in metres and places the node at a bone's rest position (+ offset in metres, model facing +Z).
func _attach(point: String, node: Node3D, offset: Vector3) -> void:
	var bone: int = body.skeleton.find_bone(CharacterVisual.ATTACHMENTS.find_key(point))
	var units: float = body.global_basis.get_scale().x / body.skeleton.global_basis.get_scale().x
	var origin: Vector3 = body.skeleton.get_bone_global_rest(bone).origin + offset * units
	body.attach_in_rest_space(point, node, Transform3D(Basis.from_scale(Vector3.ONE * units), origin))


static func _box(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color)
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	return part


static func _torus(radius: float, thickness: float, color: Color) -> MeshInstance3D:
	var mesh: TorusMesh = TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	mesh.rings = 12
	mesh.ring_segments = 6
	mesh.material = _material(color)
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	return part


static func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
