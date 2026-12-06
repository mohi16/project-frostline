extends GutTest
## Start menu: shown once when the game is launched in a window, never in tests or tools; while open
## the level is paused; New game resumes it; Continue offers only a save that passes validation.
## No save files are written here (the save tests' folder is the real user folder).

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")

var _main: Node3D


func before_each() -> void:
	StartMenu.shown = false
	Sim.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	await wait_process_frames(2)


func after_each() -> void:
	get_tree().paused = false
	StartMenu.shown = false


func test_not_shown_in_tests_or_tools() -> void:
	assert_null(_main.get_node_or_null("StartMenu"), "the level's start menu removes itself outside a launched game")
	assert_false(get_tree().paused)
	var ticks: int = Sim.simulation.tick_count
	await wait_seconds(0.3)
	assert_gt(Sim.simulation.tick_count, ticks, "the simulation runs")


func test_open_pauses_the_level_and_new_game_resumes_it() -> void:
	var menu: StartMenu = _open_menu()
	assert_true(get_tree().paused, "the level waits behind the title")
	assert_true(StartMenu.shown, "once per launch: a reloaded level does not show it again")
	assert_eq(menu.process_mode, Node.PROCESS_MODE_ALWAYS, "the menu itself keeps working")
	assert_false((_main.get_node("HUD") as CanvasLayer).visible, "no HUD behind the title")
	assert_eq(menu.continue_button.disabled, StartMenu.newest_valid_save().is_empty(), "Continue only with a valid save")
	menu.new_game()
	assert_false(get_tree().paused, "New game starts the level")
	assert_true((_main.get_node("HUD") as CanvasLayer).visible, "the HUD is back")
	await wait_process_frames(2)
	assert_false(is_instance_valid(menu), "the menu is gone")
	var ticks: int = Sim.simulation.tick_count
	await wait_seconds(0.3)
	assert_gt(Sim.simulation.tick_count, ticks, "the simulation runs after New game")


func test_continue_without_a_save_does_nothing() -> void:
	var menu: StartMenu = _open_menu()
	menu.continue_slot = ""
	assert_eq(menu.continue_game(), "no save")
	assert_true(get_tree().paused, "still on the title")
	menu.new_game()


func _open_menu() -> StartMenu:
	var menu: StartMenu = StartMenu.new()
	menu.auto_open = false
	_main.add_child(menu)
	menu.open()
	return menu
