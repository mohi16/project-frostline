extends Node
## Game feel (spec Phase 2): sounds, swings, camera punch and rumble in reaction to
## simulation events and gathering hits. Never changes game state.

const PLAYER: String = Simulation.PLAYER_INVENTORY
const VOICES: int = 8
const SWING_ANGLE: float = -0.35
const SWING_SECONDS: float = 0.16
const DEPOSIT_PUNCH: float = 0.012
const DEPOSIT_PITCH_STEP: float = 0.04
const DEPOSIT_PITCH_MAX: float = 1.6
## A pause longer than this restarts the rising deposit pitch.
const DEPOSIT_STREAK_SECONDS: float = 0.5
const RUMBLE_WEAK: float = 0.25
const RUMBLE_SECONDS: float = 0.06
const DEPOT_SQUASH: Vector3 = Vector3(1.06, 0.92, 1.06)
const DEPOT_SQUASH_SECONDS: float = 0.12
const DEPOSIT_GROUP: StringName = &"deposit_points"

@export var player: Node3D
@export var camera: FollowCamera

var _hit_sounds: Dictionary[String, AudioStreamWAV] = {
	"wood": PlaceholderSfx.make(150.0, 70.0, 0.13, 0.6, 6.0),
	"stone": PlaceholderSfx.make(900.0, 480.0, 0.08, 0.5, 9.0),
	"food": PlaceholderSfx.make(420.0, 300.0, 0.08, 0.35, 7.0),
}
var _pickup_sound: AudioStreamWAV = PlaceholderSfx.make(520.0, 1040.0, 0.09, 0.0, 4.0)
var _deposit_sound: AudioStreamWAV = PlaceholderSfx.make(660.0, 880.0, 0.07, 0.0, 5.0)
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _deposit_streak: int = 0
var _last_deposit_time: float = -INF

@onready var _gathering: GatheringComponent = player.get_node("GatheringComponent")
@onready var _body: Node3D = player.get_node("Body")


func _ready() -> void:
	for i: int in VOICES:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	var ledger: ResourceLedger = Sim.simulation.ledger
	ledger.produced.connect(_on_produced)
	ledger.transferred.connect(_on_transferred)
	_gathering.hit.connect(_on_hit)


func _on_hit(target: GatherNode) -> void:
	_play(_hit_sounds.get(target.def.resource_id, _pickup_sound), randf_range(0.9, 1.1))
	target.shake()
	var tween: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(_body, "rotation:x", SWING_ANGLE, SWING_SECONDS * 0.4)
	tween.tween_property(_body, "rotation:x", 0.0, SWING_SECONDS * 0.6)


func _on_produced(inventory_id: String, _resource_id: String, _amount: int) -> void:
	if inventory_id == PLAYER:
		_play(_pickup_sound, 1.0)


func _on_transferred(from_id: String, to_id: String, _resource_id: String, _amount: int) -> void:
	if from_id != PLAYER or to_id != Simulation.STORAGE:
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	_deposit_streak = _deposit_streak + 1 if now - _last_deposit_time < DEPOSIT_STREAK_SECONDS else 0
	_last_deposit_time = now
	_play(_deposit_sound, minf(1.0 + _deposit_streak * DEPOSIT_PITCH_STEP, DEPOSIT_PITCH_MAX))
	camera.punch(DEPOSIT_PUNCH)
	for device: int in Input.get_connected_joypads():
		Input.start_joy_vibration(device, RUMBLE_WEAK, 0.0, RUMBLE_SECONDS)
	_squash_depot()


func _squash_depot() -> void:
	var depots: Array[Node] = get_tree().get_nodes_in_group(DEPOSIT_GROUP)
	if depots.is_empty():
		return
	var visual: Node3D = depots[0].get_node("Visual")
	visual.scale = DEPOT_SQUASH
	create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(visual, "scale", Vector3.ONE, DEPOT_SQUASH_SECONDS).set_trans(Tween.TRANS_BACK)


func _play(stream: AudioStream, pitch: float) -> void:
	var voice: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	voice.stream = stream
	voice.pitch_scale = pitch
	voice.play()
