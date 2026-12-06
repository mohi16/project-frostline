class_name ConstructionSite
extends Node3D
## A building plot. Materials and progress live in the simulation; this node shows them:
## stages appear as materials arrive; under the name, one row per material (icon, what is still
## missing) and, for buildings that need heat, how much they use (Phase 8D).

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
## P3: a find (blueprint or item, ThawDiscoveries.KNOWN_FINDS) that must have been found first: an
## area's plots open once the player has explored it (searched its salvage site).
@export var requires_find: String = ""

## Gap on the ground between the plot's ring and its label, metres.
const LABEL_GAP: float = 0.2
## Rows under the name, in the camera's plane (metres): first row's top, row step, icon and text x.
const ROWS_TOP: float = 0.45
const ROW_HEIGHT: float = 0.42
const ICON_X: float = -0.42
const TEXT_X: float = -0.18
## 64 px icons at this size are about 0.35 m.
const ICON_PIXEL_SIZE: float = 0.0055
const HEAT: String = "heat"
## QOL-D (FB-01, FB-02): a plot's name shows within NAME_DISTANCE, a frozen warning within
## FROZEN_DISTANCE, and its material rows only while it is the interaction focus or within ROWS_NEAR.
const NAME_DISTANCE: float = 14.0
const FROZEN_DISTANCE: float = 20.0
const ROWS_NEAR: float = 5.0

var _hint: String = ""
var _hint_until_msec: int = 0
var _bump_tween: Tween
## Camera-facing rows under the name: per material (and heat), plus a hint line.
var _needs: Node3D
var _need_labels: Dictionary[String, Label3D] = {}
var _hint_label: Label3D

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
	Sim.simulation.discoveries.found.connect(_try_open.unbind(1))
	construction.site_cancelled.connect(_on_site_event)
	construction.delivered.connect(_on_delivered)
	# Phase 10: a loaded save changes states after this plot drew itself.
	Sim.loaded.connect(func() -> void: _refresh(false))
	for stage: Node in _stages.get_children():
		(stage as Node3D).visible = false
	_place_label()
	_build_needs()
	_refresh(false)
	_try_open()


func _process(_delta: float) -> void:
	var state: String = get_state()
	var paused: bool = is_paused()
	_label.visible = (state == ConstructionLedger.ACTIVE and NearLabel.player_within(self, NAME_DISTANCE)) \
		or (paused and NearLabel.player_within(self, FROZEN_DISTANCE))
	_needs.visible = state == ConstructionLedger.ACTIVE and (_is_focus() or NearLabel.player_within(self, ROWS_NEAR))
	if _label.visible:
		_label.text = def.display_name.to_upper() if state == ConstructionLedger.ACTIVE else "%s\nFROZEN - needs heat" % def.display_name.to_upper()
	if _needs.visible:
		var camera: Camera3D = get_viewport().get_camera_3d()
		if camera != null:
			_needs.global_basis = camera.global_basis.orthonormalized()
		for need_id: String in _need_labels:
			_need_labels[need_id].text = need_text(need_id)
		_hint_label.text = _hint if Time.get_ticks_msec() < _hint_until_msec else ""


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
	if not requires_find.is_empty() and not sim.discoveries.has_found(requires_find):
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


func _is_focus() -> bool:
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	return interaction != null and interaction.focus == self


## Text of one row: a material's "5 more (3/8)" or "done (8/8)", or the heat the building uses.
func need_text(need_id: String) -> String:
	if need_id == HEAT:
		return "uses %s heat" % String.num(def.heat_demand, 1)
	var cost: int = _units(def.cost_milli[need_id])
	var have: int = _units(Sim.simulation.construction.get_delivered(site_id, need_id))
	return "%s (%d/%d)" % ["done" if have >= cost else "%d more" % (cost - have), have, cost]


func _build_needs() -> void:
	_needs = Node3D.new()
	_needs.name = "Needs"
	add_child(_needs)
	_needs.global_position = _label.global_position
	var ids: Array[String] = Array(def.cost_milli.keys(), TYPE_STRING, &"", null)
	ids.sort()
	if def.heat_demand > 0.0:
		ids.append(HEAT)
	for i: int in ids.size():
		var y: float = -(ROWS_TOP + ROW_HEIGHT * i)
		var icon: Sprite3D = Sprite3D.new()
		icon.texture = Icons.texture(ids[i])
		icon.pixel_size = ICON_PIXEL_SIZE
		icon.no_depth_test = true
		icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		icon.position = Vector3(ICON_X, y - ROW_HEIGHT * 0.4, 0.0)
		_needs.add_child(icon)
		_need_labels[ids[i]] = _row_label("Need_" + ids[i], y)
	_hint_label = _row_label("Hint", -(ROWS_TOP + ROW_HEIGHT * ids.size()))


func _row_label(label_name: String, y: float) -> Label3D:
	var text: Label3D = Label3D.new()
	text.name = label_name
	text.pixel_size = _label.pixel_size
	text.font_size = _label.font_size
	text.outline_size = _label.outline_size
	text.modulate = _label.modulate
	text.outline_modulate = _label.outline_modulate
	text.no_depth_test = true
	text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.position = Vector3(TEXT_X, y, 0.0)
	_needs.add_child(text)
	return text


func _tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)


static func _units(milli: int) -> int:
	return floori(milli / float(ResourceLedger.MILLI_PER_UNIT))
