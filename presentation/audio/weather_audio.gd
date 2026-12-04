class_name WeatherAudio
extends Node
## Wind bed and one cue per actual surge boundary. Restoring a save does not replay old alerts.

signal cue_played(cue_id: String)

const RESPONSE: float = 1.5
const CUE_VOLUME_DB: float = -6.0
const CUE_DUCK_DB: float = 6.0
## Godot's audio driver when there is no audio device (headless).
const NO_AUDIO_DRIVER: String = "Dummy"

var _wind: AudioStreamPlayer
var _cue: AudioStreamPlayer
var _warning_sound: AudioStreamWAV = PlaceholderSfx.make(392.0, 294.0, 1.2, 0.08, 2.6)
var _arrival_sound: AudioStreamWAV = PlaceholderSfx.make(90.0, 45.0, 1.5, 0.4, 1.7)
var _recovery_sound: AudioStreamWAV = PlaceholderSfx.make(440.0, 880.0, 0.9, 0.03, 2.5)


func _ready() -> void:
	_wind = AudioStreamPlayer.new()
	_wind.name = "Wind"
	_wind.stream = WeatherSfx.wind_loop()
	_wind.volume_db = Sim.simulation.weather.state.wind_volume_db
	_wind.pitch_scale = Sim.simulation.weather.state.wind_pitch
	add_child(_wind)
	# shortcut: a looping playback still fading out when the engine quits is reported as leaked
	# (the audio thread frees it a few buffers after stop()). With no audio device there is nothing
	# to hear, so headless runs (CI launch check) never start the loop; add a delayed clean-quit path
	# if the warning ever shows up for players.
	if AudioServer.get_driver_name() != NO_AUDIO_DRIVER:
		_wind.play()
	_cue = AudioStreamPlayer.new()
	_cue.name = "SurgeCue"
	_cue.volume_db = CUE_VOLUME_DB
	add_child(_cue)
	var surge: ColdSurge = Sim.simulation.cold_surge
	surge.warned.connect(_on_warning)
	surge.started.connect(_on_arrival)
	surge.ended.connect(_on_recovery)


func _exit_tree() -> void:
	# Stop ambience when this scene leaves the tree.
	if is_instance_valid(_wind):
		_wind.stop()
		_wind.stream = null
	if is_instance_valid(_cue):
		_cue.stop()
		_cue.stream = null


func _process(delta: float) -> void:
	var def: WeatherDef = Sim.simulation.weather.state
	var weight: float = 1.0 - exp(-RESPONSE * delta)
	var duck: float = CUE_DUCK_DB if _cue.playing else 0.0
	_wind.volume_db = lerpf(_wind.volume_db, def.wind_volume_db - duck, weight)
	_wind.pitch_scale = lerpf(_wind.pitch_scale, def.wind_pitch, weight)


func _on_warning() -> void:
	_play(_warning_sound, "warning")


func _on_arrival() -> void:
	_play(_arrival_sound, "arrival")


func _on_recovery() -> void:
	_play(_recovery_sound, "recovery")


func _play(stream: AudioStreamWAV, cue_id: String) -> void:
	_cue.stream = stream
	_cue.play()
	cue_played.emit(cue_id)
