extends Node
## Game feel: sounds, swings, camera punch, rumble and bursts in reaction to simulation events
## and interaction hits. Never changes game state.

const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const VOICES: int = 10
const SWING_ANGLE: float = -0.35
const SWING_SECONDS: float = 0.16
const DEPOSIT_PUNCH: float = 0.012
const DELIVER_PUNCH: float = 0.018
const COMPLETE_PUNCH: float = 0.06
const PITCH_STEP: float = 0.04
const PITCH_MAX: float = 1.6
## A pause longer than this restarts the rising pitch of a deposit/delivery streak.
const STREAK_SECONDS: float = 0.5
const RUMBLE_WEAK: float = 0.25
const RUMBLE_SECONDS: float = 0.06
const COMPLETE_RUMBLE_STRONG: float = 0.6
const COMPLETE_RUMBLE_SECONDS: float = 0.3
const DEPOT_SQUASH: Vector3 = Vector3(1.06, 0.92, 1.06)
const DEPOT_SQUASH_SECONDS: float = 0.12
const BURST_AMOUNT: int = 48
const BURST_LIFETIME: float = 0.9
const BURST_SPEED: float = 5.0
const BURST_HEIGHT: float = 1.0
const BURST_COLOR: Color = Color(1.0, 0.7, 0.3)
const DEPOSIT_GROUP: StringName = &"deposit_points"
## Heartbeat interval while health drains at zero warmth.
const HEARTBEAT_SECONDS: float = 0.9
const DEATH_RUMBLE_STRONG: float = 0.8
const DEATH_RUMBLE_SECONDS: float = 0.6

@export var player: Node3D
@export var camera: FollowCamera

var _hit_sounds: Dictionary[String, AudioStreamWAV] = {
	"wood": PlaceholderSfx.make(150.0, 70.0, 0.13, 0.6, 6.0),
	"stone": PlaceholderSfx.make(900.0, 480.0, 0.08, 0.5, 9.0),
	"food": PlaceholderSfx.make(420.0, 300.0, 0.08, 0.35, 7.0),
}
var _pickup_sound: AudioStreamWAV = PlaceholderSfx.make(520.0, 1040.0, 0.09, 0.0, 4.0)
var _deposit_sound: AudioStreamWAV = PlaceholderSfx.make(660.0, 880.0, 0.07, 0.0, 5.0)
var _deliver_sound: AudioStreamWAV = PlaceholderSfx.make(220.0, 160.0, 0.1, 0.35, 6.0)
var _complete_sound: AudioStreamWAV = PlaceholderSfx.make(523.0, 1047.0, 0.45, 0.0, 3.0)
var _cancel_sound: AudioStreamWAV = PlaceholderSfx.make(600.0, 200.0, 0.3, 0.1, 3.0)
var _open_sound: AudioStreamWAV = PlaceholderSfx.make(400.0, 600.0, 0.2, 0.0, 4.0)
var _death_sound: AudioStreamWAV = PlaceholderSfx.make(500.0, 90.0, 1.2, 0.3, 2.0)
var _heartbeat_sound: AudioStreamWAV = PlaceholderSfx.make(70.0, 50.0, 0.18, 0.1, 8.0)
var _cold_sound: AudioStreamWAV = PlaceholderSfx.make(1400.0, 1100.0, 0.25, 0.2, 5.0)
var _reveal_sound: AudioStreamWAV = PlaceholderSfx.make(660.0, 1320.0, 0.35, 0.05, 3.0)
var _next_heartbeat_msec: int = 0
var _was_cold: bool = false
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _streak: int = 0
var _last_streak_msec: int = -1000000

@onready var _interaction: InteractionComponent = player.get_node("InteractionComponent")
@onready var _body: Node3D = player.get_node("Body")


func _ready() -> void:
	for i: int in VOICES:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	var ledger: ResourceLedger = Sim.simulation.ledger
	ledger.produced.connect(_on_produced)
	ledger.transferred.connect(_on_transferred)
	var construction: ConstructionLedger = Sim.simulation.construction
	construction.site_completed.connect(_on_site_completed)
	construction.site_cancelled.connect(_on_site_cancelled)
	construction.site_started.connect(_on_site_started)
	_interaction.hit.connect(_on_hit)
	Sim.simulation.survival.died.connect(_on_died.unbind(1))
	Sim.simulation.discoveries.revealed.connect(_on_revealed)


func _process(_delta: float) -> void:
	var survival: PlayerSurvival = Sim.simulation.survival
	var cold: bool = survival.zone == PlayerSurvival.Zone.EXPOSED and survival.warmth <= Sim.balance.warmth_critical
	if cold and not _was_cold:
		_play(_cold_sound, 1.0)
	_was_cold = cold
	if survival.warmth <= 0.0 and Time.get_ticks_msec() >= _next_heartbeat_msec:
		_next_heartbeat_msec = Time.get_ticks_msec() + int(HEARTBEAT_SECONDS * 1000.0)
		_play(_heartbeat_sound, 1.0)
		_impact(0.0, RUMBLE_WEAK, 0.0, RUMBLE_SECONDS)


func _on_revealed(discovery_id: String) -> void:
	_play(_reveal_sound, 1.0)
	for node: Node in get_tree().get_nodes_in_group(BuriedCache.GROUP):
		var cache: BuriedCache = node
		if cache.cache_id == discovery_id:
			_burst(cache.global_position + Vector3.UP * BURST_HEIGHT)


func _on_died() -> void:
	_play(_death_sound, 1.0)
	_impact(0.0, 0.0, DEATH_RUMBLE_STRONG, DEATH_RUMBLE_SECONDS)


func _on_hit(target: GatherNode) -> void:
	_play(_hit_sounds.get(target.def.resource_id, _pickup_sound), randf_range(0.9, 1.1))
	target.shake()
	_swing()


func _on_produced(inventory_id: String, _resource_id: String, _amount: int) -> void:
	if inventory_id == PLAYER:
		_play(_pickup_sound, 1.0)


func _on_transferred(from_id: String, to_id: String, _resource_id: String, _amount: int) -> void:
	if (from_id == STORAGE or from_id == PlayerSurvival.CACHE) and to_id == PLAYER:
		_play(_pickup_sound, _streak_pitch())
	elif from_id == PLAYER and to_id == STORAGE:
		_play(_deposit_sound, _streak_pitch())
		_impact(DEPOSIT_PUNCH, RUMBLE_WEAK, 0.0, RUMBLE_SECONDS)
		_squash_depot()
	elif from_id == PLAYER:
		_play(_deliver_sound, _streak_pitch())
		_impact(DELIVER_PUNCH, RUMBLE_WEAK, 0.0, RUMBLE_SECONDS)
		_swing()


func _on_site_completed(site_id: String) -> void:
	_play(_complete_sound, 1.0)
	_impact(COMPLETE_PUNCH, RUMBLE_WEAK, COMPLETE_RUMBLE_STRONG, COMPLETE_RUMBLE_SECONDS)
	var site: Node3D = _site(site_id)
	if site != null:
		_burst(site.global_position + Vector3.UP * BURST_HEIGHT)


func _on_site_cancelled(_site_id: String) -> void:
	_play(_cancel_sound, 1.0)


func _on_site_started(_site_id: String) -> void:
	_play(_open_sound, 1.0)


func _impact(punch: float, weak: float, strong: float, seconds: float) -> void:
	if punch > 0.0:
		camera.punch(punch)
	for device: int in Input.get_connected_joypads():
		Input.start_joy_vibration(device, weak, strong, seconds)


func _swing() -> void:
	var tween: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(_body, "rotation:x", SWING_ANGLE, SWING_SECONDS * 0.4)
	tween.tween_property(_body, "rotation:x", 0.0, SWING_SECONDS * 0.6)


func _streak_pitch() -> float:
	var now: int = Time.get_ticks_msec()
	_streak = _streak + 1 if now - _last_streak_msec < STREAK_SECONDS * 1000.0 else 0
	_last_streak_msec = now
	return minf(1.0 + _streak * PITCH_STEP, PITCH_MAX)


func _burst(at: Vector3) -> void:
	var particles: CPUParticles3D = CPUParticles3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3.ONE * 0.12
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = BURST_COLOR
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	particles.mesh = mesh
	particles.amount = BURST_AMOUNT
	particles.lifetime = BURST_LIFETIME
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = Vector3.UP
	particles.spread = 60.0
	particles.initial_velocity_min = BURST_SPEED * 0.5
	particles.initial_velocity_max = BURST_SPEED
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.2
	add_child(particles)
	particles.global_position = at
	particles.emitting = true
	particles.finished.connect(particles.queue_free)


func _squash_depot() -> void:
	var depots: Array[Node] = get_tree().get_nodes_in_group(DEPOSIT_GROUP)
	if depots.is_empty():
		return
	var visual: Node3D = depots[0].get_node("Visual")
	visual.scale = DEPOT_SQUASH
	create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(visual, "scale", Vector3.ONE, DEPOT_SQUASH_SECONDS).set_trans(Tween.TRANS_BACK)


func _site(site_id: String) -> Node3D:
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == site_id:
			return node
	return null


func _play(stream: AudioStream, pitch: float) -> void:
	var voice: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	voice.stream = stream
	voice.pitch_scale = pitch
	voice.play()
