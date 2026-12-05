class_name ConstructionSite
extends Node3D
## A building plot. Materials and progress live in the simulation; this node shows them:
## stages appear as materials arrive, and the label lists what is still missing.

const GROUP: StringName = &"construction_sites"
const STAGE_POP_SECONDS: float = 0.3
const STAGE_POP_START: Vector3 = Vector3(0.2, 0.2, 0.2)
const DELIVERY_BUMP: Vector3 = Vector3(1.06, 0.92, 1.06)
const DELIVERY_BUMP_SECONDS: float = 0.14
const REVEAL_SECONDS: float = 0.4

@export var def: BuildingDef
## Stable simulation id; also the id of the site's reserved ledger inventory.
@export var site_id: String = ""
## Site that must be complete before this one opens; empty = open from the start.
@export var requires_site: String = ""
## Cold Surges that must have passed before this one opens (e.g. 1 = after the first surge).
@export var requires_surges: int = 0

## Gap on the ground between the plot's ring and its label, metres.
const LABEL_GAP: float = 0.2

var _hint: String = ""
var _hint_until_msec: int = 0
var _bump_tween: Tween

@onready var _stages: Node3D = %Stages
@onready var _plot: Node3D = %Plot
@onready var _label: Label3D = %Label


func _ready() -> void:
	add_to_group(GROUP)
	var construction: ConstructionLedger = Sim.simulation.construction
	construction.register_site(site_id, def)
	Sim.simulation.heat.register_site(site_id, def, Vector2(global_position.x, global_position.z))
	construction.site_started.connect(_on_site_event)
	construction.site_completed.connect(_on_site_event)
	construction.site_completed.connect(_on_site_completed)
	Sim.simulation.cold_surge.ended.connect(_try_open)
	construction.site_cancelled.connect(_on_site_event)
	construction.delivered.connect(_on_delivered)
	for stage: Node in _stages.get_children():
		(stage as Node3D).visible = false
	_place_label()
	_refresh(false)
	_try_open()


func _process(_delta: float) -> void:
	var state: String = get_state()
	_label.visible = state == ConstructionLedger.ACTIVE or is_paused()
	if _label.visible:
		_label.text = _label_text() if state == ConstructionLedger.ACTIVE else "%s\nFROZEN - needs heat" % def.display_name.to_upper()


# The label hangs from the front edge of the plot's ring as the camera sees it: right under the
# plot on screen, so it never covers the building and never looks attached to what stands behind.
func _place_label() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var ring: CylinderMesh = (_plot as MeshInstance3D).mesh as CylinderMesh
	if camera == null or ring == null:
		return
	var toward_viewer: Vector3 = -camera.global_basis.y
	toward_viewer.y = 0.0
	if toward_viewer.is_zero_approx():
		return
	_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label.global_position = global_position + toward_viewer.normalized() * (ring.top_radius * _plot.global_basis.get_scale().x + LABEL_GAP)


## A finished building that needs heat stands on refrozen ground and does not work (spec 2.1).
func is_paused() -> bool:
	return def.heat_demand > 0.0 and get_state() == ConstructionLedger.COMPLETE \
		and not Sim.simulation.heat.is_building_operating(site_id)


func get_state() -> String:
	return Sim.simulation.construction.get_state(site_id)


## Shows a short line under the materials (interaction hints), for the given seconds.
func set_hint(text: String, seconds: float) -> void:
	_hint = text
	_hint_until_msec = Time.get_ticks_msec() + int(seconds * 1000.0)


func _on_site_event(changed_id: String) -> void:
	if changed_id == site_id:
		_refresh(true)


# Only completion unlocks: starting or cancelling the required site must not.
func _on_site_completed(completed_id: String) -> void:
	if completed_id == requires_site:
		_try_open()


## Opens the plot once its required site is complete and enough Cold Surges have passed.
func _try_open() -> void:
	var sim: Simulation = Sim.simulation
	if not get_state().is_empty() or sim.cold_surge.completed_count < requires_surges:
		return
	if requires_site.is_empty() or sim.construction.get_state(requires_site) == ConstructionLedger.COMPLETE:
		sim.construction.start_site(site_id)


func _on_delivered(changed_id: String, _resource_id: String, _amount: int) -> void:
	if changed_id != site_id:
		return
	_refresh(true)
	if _bump_tween != null:
		_bump_tween.kill()
	_stages.scale = DELIVERY_BUMP
	_bump_tween = _tween()
	_bump_tween.tween_property(_stages, "scale", Vector3.ONE, DELIVERY_BUMP_SECONDS).set_trans(Tween.TRANS_BACK)


func _refresh(animate: bool) -> void:
	var state: String = get_state()
	var was_visible: bool = visible
	visible = not state.is_empty()
	if visible and not was_visible and animate:
		scale = STAGE_POP_START
		_tween().tween_property(self, "scale", Vector3.ONE, REVEAL_SECONDS).set_trans(Tween.TRANS_BACK)
	_plot.visible = state == ConstructionLedger.ACTIVE
	_show_stages(_stage_count_for(state), animate)


## Stages scale with delivered materials; the last stage appears only on completion.
func _stage_count_for(state: String) -> int:
	var total: int = _stages.get_child_count()
	if state == ConstructionLedger.COMPLETE:
		return total
	if state.is_empty():
		return 0
	return mini(floori(Sim.simulation.construction.get_progress(site_id) * total), total - 1)


func _show_stages(count: int, animate: bool) -> void:
	for i: int in _stages.get_child_count():
		var stage: Node3D = _stages.get_child(i)
		var should_show: bool = i < count
		if should_show and not stage.visible and animate:
			stage.scale = STAGE_POP_START
			_tween().tween_property(stage, "scale", Vector3.ONE, STAGE_POP_SECONDS).set_trans(Tween.TRANS_BACK)
		stage.visible = should_show


func _label_text() -> String:
	var construction: ConstructionLedger = Sim.simulation.construction
	var lines: PackedStringArray = [def.display_name.to_upper()]
	for resource_id: String in def.cost_milli:
		var cost: int = _units(def.cost_milli[resource_id])
		var have: int = _units(construction.get_delivered(site_id, resource_id))
		lines.append("%s: %s (%d/%d)" % [resource_id.capitalize(), "done" if have >= cost else "%d more" % (cost - have), have, cost])
	if Time.get_ticks_msec() < _hint_until_msec:
		lines.append(_hint)
	return "\n".join(lines)


func _tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)


static func _units(milli: int) -> int:
	return floori(milli / float(ResourceLedger.MILLI_PER_UNIT))
