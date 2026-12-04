extends GutTest
## Read-only weather presentation, state restoration, alert boundaries, and real movement.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const CLEAR: WeatherDef = preload("res://data/weather/clear.tres")
const SURGE: WeatherDef = preload("res://data/weather/cold_surge.tres")
const SETTLE_FRAMES: int = 480

var _main: Node3D
var _sim: Simulation
var _snow: Snowfall
var _audio: WeatherAudio
var _environment: Environment
var _source_environment: Environment
var _source_veil: ShaderMaterial
var _veil: ShaderMaterial


func before_each() -> void:
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	_source_environment = (_main.get_node("WorldEnvironment") as WorldEnvironment).environment
	_source_veil = (_main.get_node("HUD").get_node("%StormVeil") as ColorRect).material
	add_child_autofree(_main)
	_sim = Sim.simulation
	_snow = _main.get_node("Snowfall")
	_audio = _main.get_node("WeatherAudio")
	_environment = (_main.get_node("WorldEnvironment") as WorldEnvironment).environment
	_veil = (_main.get_node("HUD").get_node("%StormVeil") as ColorRect).material
	await wait_physics_frames(2)
	# Keep the sim and game commands still while observing presentation across real process frames.
	Sim.set_process(false)
	_main.get_node("Player").process_mode = Node.PROCESS_MODE_DISABLED


func after_each() -> void:
	Sim.set_process(true)
	Input.action_release(&"move_right")


func test_weather_transitions_smoothly_and_clear_skies_remove_both_snow_layers() -> void:
	_force_weather("cold_surge")
	await wait_process_frames(2)
	assert_gt(_environment.fog_density, _source_environment.fog_density)
	assert_lt(_environment.fog_density, SURGE.fog_density, "no instant whiteout")
	await wait_process_frames(SETTLE_FRAMES)
	var storm: CPUParticles3D = _snow.get_node("StormLayer")
	assert_true(_snow.emitting)
	assert_true(storm.emitting)
	assert_almost_eq(_environment.fog_density, SURGE.fog_density, 0.0001)
	assert_almost_eq(float(_veil.get_shader_parameter(&"intensity")), SURGE.storm_edge_intensity, 0.001)
	assert_lte(_snow.amount + storm.amount, 1000, "fixed particle budget")
	assert_false(_snow.local_coords)
	assert_false(storm.local_coords)
	_force_weather("clear")
	await wait_process_frames(SETTLE_FRAMES)
	assert_false(_snow.emitting)
	assert_false(storm.emitting)
	assert_almost_eq(_environment.fog_density, CLEAR.fog_density, 0.0001)
	assert_almost_eq(float(_veil.get_shader_parameter(&"intensity")), 0.0, 0.001)
	assert_almost_eq((_audio.get_node("Wind") as AudioStreamPlayer).volume_db, CLEAR.wind_volume_db, 0.01)


func test_presenting_weather_never_changes_simulation_or_shared_definition_resources() -> void:
	_force_weather("cold_surge")
	var saved: Dictionary = _sim.to_save_data()
	await wait_process_frames(SETTLE_FRAMES)
	assert_eq(_sim.to_save_data(), saved, "presentation does not issue gameplay commands")
	assert_ne(_environment, _source_environment)
	assert_ne(_veil, _source_veil)
	assert_almost_eq(_source_environment.fog_density, 0.016, 0.000001)
	assert_eq(float(_source_veil.get_shader_parameter(&"intensity")), 0.0)
	assert_eq(SURGE.fog_density, 0.038)


func test_loading_weather_restores_atmosphere_and_hud_without_replaying_alerts() -> void:
	watch_signals(_audio)
	_force_weather("blizzard")
	await wait_process_frames(SETTLE_FRAMES)
	var label: Label = _main.get_node("HUD").get_node("%WeatherLabel")
	assert_string_contains(label.text, "Blizzard")
	assert_string_contains(label.text, "wind slows walking")
	assert_almost_eq(_environment.fog_density, _sim.weather.state.fog_density, 0.0001)
	assert_signal_not_emitted(_audio, "cue_played")
	var overlay: ColorRect = _main.get_node("HUD").get_node("%StormVeil")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_alerts_play_once_at_warning_arrival_and_recovery() -> void:
	watch_signals(_audio)
	_until(420.0)
	assert_signal_emit_count(_audio, "cue_played", 1)
	assert_signal_emitted_with_parameters(_audio, "cue_played", ["warning"])
	_until(599.9)
	assert_signal_emit_count(_audio, "cue_played", 1, "countdown does not repeat the warning sound")
	_until(600.0)
	assert_signal_emit_count(_audio, "cue_played", 2)
	assert_signal_emitted_with_parameters(_audio, "cue_played", ["arrival"])
	_until(780.0)
	assert_signal_emit_count(_audio, "cue_played", 3)
	assert_signal_emitted_with_parameters(_audio, "cue_played", ["recovery"])
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(_sim.to_save_data()))
	_sim.load_save_data(snapshot)
	await wait_process_frames(2)
	assert_signal_emit_count(_audio, "cue_played", 3, "loading does not synthesize event boundaries")


func test_wind_loop_is_cached_bounded_pcm_with_a_continuous_loop_seam() -> void:
	var stream: AudioStreamWAV = WeatherSfx.wind_loop()
	assert_same(stream, WeatherSfx.wind_loop())
	assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_gt(stream.loop_begin, 0)
	var pcm: PackedByteArray = stream.data
	assert_lte(stream.loop_end * 2, pcm.size())
	var seam: int = absi(pcm.decode_s16((stream.loop_end - 1) * 2) - pcm.decode_s16(stream.loop_begin * 2))
	assert_lt(seam, 5000, "crossfade avoids a hard noise discontinuity")
	var peak: int = 0
	for i: int in stream.loop_end:
		peak = maxi(peak, absi(pcm.decode_s16(i * 2)))
	assert_between(peak, 1, 32766, "non-silent, unclipped PCM")


func test_player_walks_slower_in_the_same_snow_during_a_surge() -> void:
	var normal_distance: float = await _walk("normal_snow")
	var surge_distance: float = await _walk("cold_surge")
	assert_lt(surge_distance, normal_distance * 0.90)
	assert_gt(surge_distance, normal_distance * 0.80, "weather is applied once, not squared")


func _walk(state_id: String) -> float:
	_force_weather(state_id)
	var player: CharacterBody3D = _main.get_node("Player")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.global_position = Vector3(0, 0, -30)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	Input.action_press(&"move_right")
	await wait_physics_frames(90)
	Input.action_release(&"move_right")
	var distance: float = Vector2(player.global_position.x, player.global_position.z + 30.0).length()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	return distance


func _force_weather(state_id: String) -> void:
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_sim.to_save_data()))
	saved["weather"]["state"] = state_id
	_sim.load_save_data(saved)


func _until(seconds: float) -> void:
	while _sim.tick_count < roundi(seconds * Sim.balance.sim_tick_rate_hz):
		_sim.tick()
