class_name ObjectiveMarker
extends Node3D
## QOL-F (FB-15): where the current objective happens. A light column stands on it for a few seconds
## when a new goal starts and whenever the player asks (O / gamepad d-pad up); while it is off
## screen, a small arrow at the screen edge points to it with the distance. One target, nothing
## permanent in the world. Read-only.

const SHOW_SECONDS: float = 8.0
const COLUMN_HEIGHT: float = 14.0
const COLUMN_COLOR: Color = Color(1.0, 0.8, 0.4, 0.35)
const ARROW_COLOR: Color = Color(1.0, 0.85, 0.55, 0.8)
## Distance of the arrow from the screen edge, and its size, pixels.
const EDGE_MARGIN: float = 48.0
const ARROW_SIZE: float = 16.0
const ARROW_FONT_SIZE: int = 18

var target: Node3D = null
var _step: String = "-"
var _show_until_msec: int = 0
var _column: MeshInstance3D
var _arrow: Control
## Arrow placement this frame (screen position, direction); hidden when the target is on screen.
var _arrow_at: Vector2 = Vector2.ZERO
var _arrow_dir: Vector2 = Vector2.RIGHT
var _distance: float = 0.0


func _ready() -> void:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.25
	mesh.bottom_radius = 0.25
	mesh.height = COLUMN_HEIGHT
	mesh.radial_segments = 8
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = COLUMN_COLOR
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = material
	_column = MeshInstance3D.new()
	_column.mesh = mesh
	_column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_column.visible = false
	add_child(_column)
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_arrow = Control.new()
	_arrow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	_arrow.visible = false
	layer.add_child(_arrow)


func _process(_delta: float) -> void:
	var step: String = Objectives.current_step()
	var goal: Dictionary = Goals.current(get_tree()) if Goals.is_open_play() and step != "" else {}
	var key: String = goal.get("id", step)
	if key != _step:
		_step = key
		_show_until_msec = Time.get_ticks_msec() + int(SHOW_SECONDS * 1000.0)
	if Input.is_action_just_pressed(&"highlight_objective"):
		_show_until_msec = Time.get_ticks_msec() + int(SHOW_SECONDS * 1000.0)
	target = goal.get("target") if not goal.is_empty() else Objectives.target(get_tree(), step)
	_column.visible = target != null and is_highlighted()
	if _column.visible:
		_column.global_position = target.global_position + Vector3.UP * COLUMN_HEIGHT * 0.5
	_arrow.visible = _place_arrow()
	if _arrow.visible:
		_arrow.queue_redraw()


func is_highlighted() -> bool:
	return Time.get_ticks_msec() < _show_until_msec


## True while the target is off screen: the arrow sits on the screen edge toward it.
func is_arrow_shown() -> bool:
	return _arrow.visible


func _place_arrow() -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var player: Node3D = get_tree().get_first_node_in_group(&"player")
	if target == null or camera == null or player == null:
		return false
	var screen: Rect2 = get_viewport().get_visible_rect()
	var point: Vector3 = target.global_position
	if not camera.is_position_behind(point) and screen.grow(-EDGE_MARGIN).has_point(camera.unproject_position(point)):
		return false
	# Direction on screen from the player toward the target, also right when it is behind the camera.
	var from: Vector2 = camera.unproject_position(player.global_position)
	var flat: Vector3 = point - player.global_position
	var ahead: Vector2 = camera.unproject_position(player.global_position + Vector3(flat.x, 0.0, flat.z).normalized())
	_arrow_dir = (ahead - from).normalized() if not (ahead - from).is_zero_approx() else Vector2.UP
	var inner: Rect2 = screen.grow(-EDGE_MARGIN)
	var centre: Vector2 = inner.get_center()
	var scale_to_edge: float = minf(
		inner.size.x * 0.5 / maxf(absf(_arrow_dir.x), 0.001),
		inner.size.y * 0.5 / maxf(absf(_arrow_dir.y), 0.001))
	_arrow_at = centre + _arrow_dir * scale_to_edge
	_distance = Vector2(flat.x, flat.z).length()
	return true


func _draw_arrow() -> void:
	var side: Vector2 = _arrow_dir.orthogonal()
	_arrow.draw_colored_polygon(PackedVector2Array([
		_arrow_at + _arrow_dir * ARROW_SIZE,
		_arrow_at - _arrow_dir * ARROW_SIZE * 0.6 + side * ARROW_SIZE * 0.8,
		_arrow_at - _arrow_dir * ARROW_SIZE * 0.6 - side * ARROW_SIZE * 0.8,
	]), ARROW_COLOR)
	var font: Font = ThemeDB.fallback_font
	var text: String = "%d m" % roundi(_distance)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ARROW_FONT_SIZE).x
	_arrow.draw_string_outline(font, _arrow_at - _arrow_dir * ARROW_SIZE * 2.2 + Vector2(-width * 0.5, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, ARROW_FONT_SIZE, 4, Color(0.05, 0.08, 0.12))
	_arrow.draw_string(font, _arrow_at - _arrow_dir * ARROW_SIZE * 2.2 + Vector2(-width * 0.5, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, ARROW_FONT_SIZE, ARROW_COLOR)
