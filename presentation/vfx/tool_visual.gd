extends Node3D
## The player's axe, pickaxe or rod and the timing ring (gathering redesign). The tool is shown while a
## tree or rock is in reach and chops down on every swing. Around the target, a ring closes in over
## the swing time and lights up in the well-timed window; a hint above the target explains the input
## until the player has used it. Read-only: input and results come from HarvestComponent.

const HANDLE_COLOR: Color = Color(0.45, 0.3, 0.18)
const HEAD_COLOR: Color = Color(0.75, 0.78, 0.82)
const RING_COLOR: Color = Color(0.85, 0.9, 1.0, 0.35)
const RING_READY_COLOR: Color = Color(1.0, 0.85, 0.45, 0.9)
const RING_RADIUS: float = 1.0
const RING_HEIGHT: float = 0.08
## The closing ring starts this many times larger than the target ring.
const RING_START_SCALE: float = 1.8
## The tool rests raised back and chops forward and down (radians around its pivot).
const RAISED: float = -1.1
const STRUCK: float = 0.9
const CHOP_SECONDS: float = 0.09
const PIVOT: Vector3 = Vector3(0.35, 1.2, -0.1)
## Hints until the player has swung this often / landed a well-timed hit.
const HOLD_HINT_SWINGS: int = 3
const HINT_HEIGHT: float = 3.2

@export var harvest: HarvestComponent

var _pivot: Node3D
var _axe: Node3D
var _pickaxe: Node3D
var _rod: Node3D
var _ring: MeshInstance3D
var _closing: MeshInstance3D
var _closing_material: StandardMaterial3D
var _hint: Label3D
var _well_timed_seen: bool = false


func _ready() -> void:
	_pivot = Node3D.new()
	_pivot.position = PIVOT
	add_child(_pivot)
	_axe = _make_tool(Vector3(0.32, 0.22, 0.05))
	_pickaxe = _make_tool(Vector3(0.62, 0.07, 0.07))
	_rod = _make_tool(Vector3(0.9, 0.03, 0.03))
	_ring = _make_ring(RING_COLOR)
	_closing = _make_ring(RING_COLOR)
	_closing_material = _closing.mesh.surface_get_material(0)
	_hint = Label3D.new()
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.font_size = 40
	_hint.outline_size = 10
	_hint.no_depth_test = true
	_hint.top_level = true
	add_child(_hint)
	harvest.swung.connect(_on_swung)


func _process(_delta: float) -> void:
	var target: GatherNode = harvest.target
	var tool: ToolDef = harvest.tool
	var active: bool = target != null and tool != null
	_axe.visible = active and tool.kind == "axe"
	_pickaxe.visible = active and tool.kind == "pickaxe"
	_rod.visible = active and tool.kind == "rod"
	_ring.visible = active
	_closing.visible = active and harvest.progress < 1.0
	_hint.visible = active and not _hint_text(tool).is_empty()
	if not active:
		return
	var base: Vector3 = Vector3(target.global_position.x, RING_HEIGHT, target.global_position.z)
	_ring.global_position = base
	_closing.global_position = base
	_closing.scale = Vector3.ONE * lerpf(RING_START_SCALE, 1.0, harvest.progress)
	_closing_material.albedo_color = RING_READY_COLOR if harvest.in_window else RING_COLOR
	_hint.text = _hint_text(tool)
	_hint.global_position = target.global_position + Vector3.UP * HINT_HEIGHT
	# Face the target with the tool.
	var to_target: Vector3 = target.global_position - global_position
	_pivot.rotation.y = atan2(-to_target.x, -to_target.z) - global_rotation.y


func _on_swung(_target: GatherNode, _tool: ToolDef, well_timed: bool, landed: bool) -> void:
	_well_timed_seen = _well_timed_seen or (well_timed and landed)
	var tween: Tween = create_tween()
	tween.tween_property(_pivot, "rotation:x", STRUCK, CHOP_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_pivot, "rotation:x", RAISED, harvest.tool.swing_seconds * 0.5).set_trans(Tween.TRANS_SINE)


func _hint_text(tool: ToolDef) -> String:
	var verb: String = {"axe": "chop", "pickaxe": "mine", "rod": "fish"}.get(tool.kind, "use the tool")
	if harvest.swings < HOLD_HINT_SWINGS:
		return "Hold LMB / Space / RT to %s" % verb
	if not _well_timed_seen:
		return "Tap as the ring closes for a strong hit"
	return ""


func _make_tool(head_size: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	_pivot.add_child(root)
	_pivot.rotation.x = RAISED
	var handle: MeshInstance3D = MeshInstance3D.new()
	var handle_mesh: BoxMesh = BoxMesh.new()
	handle_mesh.size = Vector3(0.05, 0.05, 0.75)
	handle_mesh.material = _material(HANDLE_COLOR)
	handle.mesh = handle_mesh
	handle.position = Vector3(0.0, 0.0, -0.375)
	root.add_child(handle)
	var head: MeshInstance3D = MeshInstance3D.new()
	var head_mesh: BoxMesh = BoxMesh.new()
	head_mesh.size = head_size
	head_mesh.material = _material(HEAD_COLOR)
	head.mesh = head_mesh
	head.position = Vector3(0.0, 0.0, -0.72)
	root.add_child(head)
	root.visible = false
	return root


func _make_ring(color: Color) -> MeshInstance3D:
	var ring: MeshInstance3D = MeshInstance3D.new()
	var mesh: TorusMesh = TorusMesh.new()
	mesh.inner_radius = RING_RADIUS - 0.06
	mesh.outer_radius = RING_RADIUS
	mesh.rings = 24
	mesh.ring_segments = 3
	var material: StandardMaterial3D = _material(color)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	ring.mesh = mesh
	ring.top_level = true
	ring.visible = false
	add_child(ring)
	return ring


static func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
