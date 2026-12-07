extends Node3D
## The player's axe, pickaxe or rod and the timing ring (gathering redesign). The tool is shown while a
## tree or rock is in reach and chops down on every swing. Around the target, a ring closes in over
## the swing time and lights up in the well-timed window; a hint above the target explains the input
## until the player has used it. Read-only: input and results come from HarvestComponent.
## Character B: the tool sits in the figure's RightHand attachment and swings with the arm's
## animation (PlayerAnimator locks the clip to the strike timing); this node no longer swings it.

const RING_COLOR: Color = Color(0.85, 0.9, 1.0, 0.35)
const RING_READY_COLOR: Color = Color(1.0, 0.85, 0.45, 0.9)
const RING_RADIUS: float = 1.0
const RING_HEIGHT: float = 0.08
## The closing ring starts this many times larger than the target ring.
const RING_START_SCALE: float = 1.8
## Hints until the player has swung this often / landed a well-timed hit.
const HOLD_HINT_SWINGS: int = 3
const HINT_HEIGHT: float = 3.2
## The glyph sits this far above the hint text, at about the text's height on screen.
const GLYPH_RISE: float = 0.55
const GLYPH_PIXEL_SIZE: float = 0.012

@export var harvest: HarvestComponent
@export var body: CharacterVisual

var _axe: Node3D
var _pickaxe: Node3D
var _rod: Node3D
var _stowed: Dictionary[String, Node3D] = {}
var _last_kind: String = "axe"
var _ring: MeshInstance3D
var _closing: MeshInstance3D
var _closing_material: StandardMaterial3D
var _hint: Label3D
## P1: the tool input's glyph for the device in use, above the hint while it names the input.
var _hint_glyph: Sprite3D
var _glyph_revision: int = -1
var _well_timed_seen: bool = false
## P5: which tools are workshop upgrades; the models are rebuilt when this changes.
var _reinforced_signature: String = ""


func _ready() -> void:
	_build_tools()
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
	_hint_glyph = Sprite3D.new()
	_hint_glyph.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint_glyph.no_depth_test = true
	_hint_glyph.top_level = true
	_hint_glyph.pixel_size = GLYPH_PIXEL_SIZE
	add_child(_hint_glyph)
	harvest.swung.connect(_on_swung)


func _process(_delta: float) -> void:
	if _reinforced_signature != _reinforced():
		_build_tools()
	var target: GatherNode = harvest.target
	var tool: ToolDef = harvest.tool
	var active: bool = target != null and tool != null
	_axe.visible = active and tool.kind == "axe"
	_pickaxe.visible = active and tool.kind == "pickaxe"
	_rod.visible = active and tool.kind == "rod"
	if active:
		_last_kind = tool.kind
	for kind: String in _stowed:
		_stowed[kind].visible = not active and kind == _last_kind
	_ring.visible = active
	_closing.visible = active and harvest.progress < 1.0
	_hint.visible = active and not _hint_text(tool).is_empty()
	_hint_glyph.visible = _hint.visible and harvest.swings < HOLD_HINT_SWINGS and _hint_glyph.texture != null
	if _glyph_revision != InputPrompts.revision:
		_glyph_revision = InputPrompts.revision
		_hint_glyph.texture = InputPrompts.texture(&"tool_action")
		_hint_glyph.modulate = InputPrompts.tint()
	if not active:
		return
	var base: Vector3 = Vector3(target.global_position.x, RING_HEIGHT, target.global_position.z)
	_ring.global_position = base
	_closing.global_position = base
	_closing.scale = Vector3.ONE * lerpf(RING_START_SCALE, 1.0, harvest.progress)
	_closing_material.albedo_color = RING_READY_COLOR if harvest.in_window else RING_COLOR
	_hint.text = _hint_text(tool)
	_hint.global_position = target.global_position + Vector3.UP * HINT_HEIGHT
	_hint_glyph.global_position = _hint.global_position + Vector3.UP * GLYPH_RISE


func _on_swung(_target: GatherNode, _tool: ToolDef, well_timed: bool, landed: bool) -> void:
	_well_timed_seen = _well_timed_seen or (well_timed and landed)


func _hint_text(tool: ToolDef) -> String:
	var verb: String = {"axe": "chop", "pickaxe": "mine", "rod": "fish"}.get(tool.kind, "use the tool")
	if harvest.swings < HOLD_HINT_SWINGS:
		return "Hold to %s" % verb
	if not _well_timed_seen:
		return "Tap as the ring closes for a strong hit"
	return ""


# The held and stowed models, reinforced where the player owns the upgrade.
func _build_tools() -> void:
	_reinforced_signature = _reinforced()
	for old: Node3D in [_axe, _pickaxe, _rod] + _stowed.values():
		if old != null:
			old.queue_free()
	var hand: BoneAttachment3D = body.attachment("RightHand")
	_axe = _hold(hand, "axe")
	_pickaxe = _hold(hand, "pickaxe")
	_rod = _hold(hand, "rod")
	# Character C: the last tool used hangs on the back while the hands are free.
	for kind: String in ["axe", "pickaxe", "rod"]:
		var stowed: Node3D = ToolModels.make(kind, _reinforced_signature.contains(kind))
		stowed.visible = kind == _last_kind
		body.stow(stowed)
		_stowed[kind] = stowed


func _reinforced() -> String:
	var kinds: PackedStringArray = []
	for kind: String in ["axe", "pickaxe"]:
		if Sim.simulation.equipment.tool_for(kind) != null:
			kinds.append(kind)
	return ",".join(kinds)


func _hold(hand: Node3D, kind: String) -> Node3D:
	var tool: Node3D = ToolModels.make(kind, _reinforced_signature.contains(kind))
	tool.visible = false
	hand.add_child(tool)
	return tool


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
