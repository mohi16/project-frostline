extends GutTest
## Soundtrack: calm tracks after a short opening gap, surge music from the warning until the end.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")

var _music: Music


func before_each() -> void:
	Sim.reset()
	var main: Node3D = MAIN_SCENE.instantiate()
	add_child_autofree(main)
	_music = main.get_node("Music")
	await wait_physics_frames(2)
	Sim.set_process(false)


func after_each() -> void:
	Sim.set_process(true)


func test_first_calm_track_starts_after_the_opening_gap() -> void:
	assert_null(_music.track, "quiet at first")
	await wait_seconds(Music.FIRST_GAP_SECONDS + 0.5)
	assert_has(Music.CALM, _music.track)
	assert_false(_music.in_surge())


func test_surge_music_runs_from_warning_until_the_surge_ends() -> void:
	var surge: ColdSurge = Sim.simulation.cold_surge
	surge.warned.emit()
	assert_eq(_music.track, Music.WARNING)
	surge.started.emit()
	assert_eq(_music.track, Music.SURGE)
	surge.ended.emit()
	assert_false(_music.in_surge())
	await wait_seconds(Music.FADE_SECONDS + 0.5)
	assert_null(_music.track, "a gap of silence after the surge")
