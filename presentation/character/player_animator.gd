class_name PlayerAnimator
extends Node
## Character B: drives the player's figure from read-only state. Walking, running and idling come
## from the figure's own measured speed (CharacterVisual); this adds:
## - tool loops (chop, mine, fish) while the tool is in use, held to the HarvestComponent's strike
##   cycle so the hit in the clip lands on the real strike, facing the target;
## - a deliver / deposit gesture and a pick-up gesture when the ledger moves resources out of or into
##   the backpack (upper body only while walking);
## - shivering when exposed and at or below Balance.warmth_critical (as the HUD and Feedback), and
##   breath clouds whenever exposed (stronger in heavy snow, blizzards and Cold Surges);
## - death: a presentation-only copy of the figure falls at the death spot and sinks away, while the
##   real player, already moved to the respawn point by the game, rises (respawn stays instant).
## Signal handlers only set flags; the work happens in _process (never inside the simulation tick).

const TOOL_CLIPS: Dictionary[String, StringName] = {"axe": &"Chopping", "pickaxe": &"Pickaxing", "rod": &"Fishing_Idle"}
const GIVE: StringName = &"Interact"
const TAKE: StringName = &"PickUp"
const DEATH: StringName = &"Death_A"
const RESPAWN: StringName = &"Spawn_Ground"
## Before the next swing is due (or waiting for input) the axe stays wound up, short of the hit.
const READY_PHASE: float = 0.9
const CORPSE_GROUP: StringName = &"character_corpses"
const CORPSE_SECONDS: float = 4.0
const SINK_SECONDS: float = 1.5
const SINK_DEPTH: float = 1.2
const PLAYER: String = Simulation.PLAYER_INVENTORY

@export var body: CharacterVisual
@export var harvest: HarvestComponent

var _gave: bool = false
var _took: bool = false
var _died: bool = false
## The figure's transform last frame: where a death happened (the body is moved within the tick).
var _last_transform: Transform3D = Transform3D.IDENTITY


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sim: Simulation = Sim.simulation
	sim.ledger.transferred.connect(_on_transferred)
	sim.ledger.produced.connect(_on_produced)
	sim.survival.died.connect(_on_died)
	_last_transform = body.global_transform


func _process(_delta: float) -> void:
	var survival: PlayerSurvival = Sim.simulation.survival
	body.shiver = survival.zone == PlayerSurvival.Zone.EXPOSED and survival.warmth <= Sim.balance.warmth_critical
	body.breath.intensity = BreathPuffs.intensity_for(survival.zone == PlayerSurvival.Zone.EXPOSED)
	var player: Node = get_parent()
	var working: bool = player.can_process() and harvest.using_tool and harvest.target != null and harvest.tool != null
	body.task = TOOL_CLIPS.get(harvest.tool.kind, &"") if working else &""
	body.task_phase = minf(harvest.progress, READY_PHASE) if working and CharacterVisual.STRIKES.has(body.task) else -1.0
	body.face_point = harvest.target.global_position if working else Vector3.INF
	var moving: bool = body.speed > CharacterVisual.WALK_FULL
	if _died:
		_leave_corpse()
		body.play_once(RESPAWN)
	elif _gave and not body.is_playing_once():
		body.play_once(GIVE, moving)
	elif _took and not body.is_playing_once() and not working:
		body.play_once(TAKE, moving)
	_died = false
	_gave = false
	_took = false
	_last_transform = body.global_transform


func _on_transferred(from_id: String, to_id: String, _resource_id: String, _amount: int) -> void:
	if from_id == PLAYER and to_id != PLAYER:
		_gave = true
	elif to_id == PLAYER:
		_took = true


func _on_produced(inventory_id: String, _resource_id: String, _amount: int) -> void:
	_took = _took or inventory_id == PLAYER


func _on_died(_respawn_point: String) -> void:
	_died = true


# The fall plays on a copy at the death spot; it sinks into the snow and goes away.
func _leave_corpse() -> void:
	var corpse: CharacterVisual = CharacterVisual.new()
	corpse.variant = body.variant
	corpse.height = body.height
	corpse.faces_minus_z = body.faces_minus_z
	corpse.add_to_group(CORPSE_GROUP)
	get_parent().get_parent().add_child(corpse)
	corpse.global_transform = _last_transform
	corpse.task = DEATH
	var tween: Tween = corpse.create_tween()
	tween.tween_interval(CORPSE_SECONDS)
	tween.tween_property(corpse, ^"position:y", corpse.position.y - SINK_DEPTH, SINK_SECONDS)
	tween.tween_callback(corpse.queue_free)
