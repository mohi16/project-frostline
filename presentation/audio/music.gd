class_name Music
extends Node
## Soundtrack (CC0, ASSETS.md): calm winter tracks in turn with quiet gaps between them. A Cold Surge
## warning fades to the blizzard piece, then the dark loop repeats until the surge ends. Reads surge
## state only; plays over the paused start menu too.

const CALM: Array[AudioStream] = [
	preload("res://assets/audio/music/through_the_snow.ogg"),
	preload("res://assets/audio/music/calm_track.ogg"),
	preload("res://assets/audio/music/remember_winter.ogg"),
	preload("res://assets/audio/music/icy_heights.ogg"),
]
const WARNING: AudioStream = preload("res://assets/audio/music/a_blizzard_for_two.ogg")
const SURGE: AudioStream = preload("res://assets/audio/music/insistent.ogg")
const VOLUME_DB: float = -12.0
const SILENT_DB: float = -60.0
const FADE_SECONDS: float = 2.5
const FIRST_GAP_SECONDS: float = 4.0
const GAP_MIN_SECONDS: float = 45.0
const GAP_MAX_SECONDS: float = 120.0

## The stream that is (or, without an audio device, would be) playing; null during a gap.
var track: AudioStream
var _player: AudioStreamPlayer
var _next_calm: int = 0
var _gap_left: float = FIRST_GAP_SECONDS
var _fade: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.name = "Player"
	_player.volume_db = VOLUME_DB
	add_child(_player)
	_player.finished.connect(_on_finished)
	var surge: ColdSurge = Sim.simulation.cold_surge
	surge.warned.connect(_switch.bind(WARNING))
	surge.started.connect(_on_surge_started)
	surge.ended.connect(_on_surge_ended)
	# A save restored during a surge resumes its music.
	if surge.active or surge.warning:
		_start(SURGE)


func _exit_tree() -> void:
	if is_instance_valid(_player):
		_player.stop()
		_player.stream = null


func _process(delta: float) -> void:
	if track != null:
		return
	_gap_left -= delta
	if _gap_left <= 0.0:
		_start(CALM[_next_calm])
		_next_calm = (_next_calm + 1) % CALM.size()


func in_surge() -> bool:
	return track == WARNING or track == SURGE


func _on_surge_started() -> void:
	if track != SURGE:
		_switch(SURGE)


func _on_surge_ended() -> void:
	_switch(null)
	_gap_left = GAP_MIN_SECONDS


func _on_finished() -> void:
	if in_surge():
		_start(SURGE)
		return
	track = null
	_gap_left = randf_range(GAP_MIN_SECONDS, GAP_MAX_SECONDS)


## Fades the current track out, then starts `next` (null: silence until the next gap ends).
func _switch(next: AudioStream) -> void:
	if _fade != null:
		_fade.kill()
	track = next
	_fade = create_tween()
	_fade.tween_property(_player, "volume_db", SILENT_DB, FADE_SECONDS)
	_fade.tween_callback(_start.bind(next))


func _start(stream: AudioStream) -> void:
	track = stream
	_player.stop()
	_player.stream = stream
	_player.volume_db = VOLUME_DB
	# Same leak race as WeatherAudio: with no audio device (headless CI) nothing is started.
	if stream != null and AudioServer.get_driver_name() != WeatherAudio.NO_AUDIO_DRIVER:
		_player.play()
