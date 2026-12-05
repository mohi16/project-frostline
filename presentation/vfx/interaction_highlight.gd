extends Node3D
## QOL-B: a ring on the ground under the player's interaction focus, so it is always clear which
## object interact acts on. Warm when interact does something there, grey when it only informs.
## Read-only.

const RING_RADIUS: float = 1.1
const RING_WIDTH: float = 0.12
const ACTIVE_COLOR: Color = Color(1.0, 0.78, 0.35)
const INFO_COLOR: Color = Color(0.75, 0.8, 0.85)
const PULSE_SPEED: float = 5.0

var _ring: MeshInstance3D
var _material: StandardMaterial3D
var _time: float = 0.0


func _ready() -> void:
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = RING_RADIUS - RING_WIDTH
	torus.outer_radius = RING_RADIUS
	torus.rings = 24
	torus.ring_segments = 4
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.no_depth_test = true
	torus.material = _material
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	visible = false


func _process(delta: float) -> void:
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	visible = interaction != null and interaction.has_focus
	if not visible:
		return
	_time += delta
	global_position = interaction.focus_position + Vector3.UP * 0.06
	var color: Color = INFO_COLOR if interaction.focus_action == InteractionComponent.Action.NONE else ACTIVE_COLOR
	color.a = 0.65 + 0.3 * sin(_time * PULSE_SPEED)
	_material.albedo_color = color
