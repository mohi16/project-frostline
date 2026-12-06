class_name StartMenu
extends CanvasLayer
## Title screen over the paused level: New game, Continue (the newest save that passes validation),
## Quit. Shown once per launch, and only when main.tscn runs as the project's main scene in a window:
## tests, tools and headless runs never see it. While it is open the level is paused and autosave is
## off, so opening and closing the game without playing never overwrites the autosave.

const LAYER: int = 30
const THEME: Theme = preload("res://assets/ui/frostline_theme.tres")
const SCRIM_COLOR: Color = Color(0.02, 0.035, 0.06, 0.93)
const WIDTH: float = 460.0
const TITLE: String = "PROJECT FROSTLINE"
const TAGLINE: String = "Warmth is territory. Keep the fires burning."
const SLOT_NAMES: Dictionary[String, String] = {"slot_1": "Slot 1", "slot_2": "Slot 2", "slot_3": "Slot 3", "autosave": "Autosave"}

## Once per launch: loading a save reloads the level, which must not show the title again.
static var shown: bool = false

## Tests set this false and call open() themselves.
var auto_open: bool = true
var panel: PanelContainer
var new_game_button: Button
var continue_button: Button
var quit_button: Button
var message: Label
## The slot Continue loads ("" when there is none).
var continue_slot: String = ""


func _ready() -> void:
	if not auto_open:
		return
	if shown or not _is_launched_game():
		queue_free()
		return
	open()


## Builds the menu, pauses the level, turns autosave off. Public so tests can open it.
func open() -> void:
	shown = true
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	_set_autosave(false)
	_set_hud(false)
	_build()
	_refresh_continue()
	new_game_button.grab_focus.call_deferred()


func new_game() -> void:
	_set_autosave(true)
	_set_hud(true)
	get_tree().paused = false
	queue_free()


## Loads the newest valid save through the normal path (validated, level reloaded).
func continue_game() -> String:
	if continue_slot.is_empty():
		return "no save"
	# Unpause first: the reloaded level must not start paused.
	get_tree().paused = false
	var result: Dictionary = SaveGame.load_slot(get_tree(), continue_slot)
	var problem: String = result["error"]
	if not problem.is_empty():
		get_tree().paused = true
		message.text = "Could not continue: " + problem
	return problem


## Nothing was played, so nothing is saved.
func quit_game() -> void:
	get_tree().quit()


## The newest slot whose save passes validation against this level, or "".
static func newest_valid_save() -> String:
	var best: String = ""
	var best_time: int = -1
	for slot: String in SaveGame.SLOTS:
		if not SaveGame.exists(slot) or SaveGame.saved_at(slot) <= best_time:
			continue
		if (SaveGame.read_valid(slot)["error"] as String).is_empty():
			best = slot
			best_time = SaveGame.saved_at(slot)
	return best


func _is_launched_game() -> bool:
	var scene: Node = get_tree().current_scene
	return DisplayServer.get_name() != "headless" and scene != null and scene == get_parent() \
		and scene.scene_file_path == ResourceUID.ensure_path(ProjectSettings.get_setting("application/run/main_scene"))


func _set_autosave(on: bool) -> void:
	var autosave: Node = get_parent().get_node_or_null("Autosave")
	if autosave != null and DisplayServer.get_name() != "headless":
		autosave.set(&"enabled", on)


func _set_hud(on: bool) -> void:
	var hud: CanvasLayer = get_parent().get_node_or_null("HUD")
	if hud != null:
		hud.visible = on


func _refresh_continue() -> void:
	continue_slot = newest_valid_save()
	continue_button.disabled = continue_slot.is_empty()
	if continue_slot.is_empty():
		continue_button.tooltip_text = "No save yet"
		message.text = ""
	else:
		message.text = "Continue: %s, %s" % [SLOT_NAMES[continue_slot], GameMenus._local_time(SaveGame.saved_at(continue_slot))]


func _build() -> void:
	var scrim: ColorRect = ColorRect.new()
	scrim.name = "Scrim"
	scrim.color = SCRIM_COLOR
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)
	panel = PanelContainer.new()
	panel.name = "StartPanel"
	panel.theme = THEME
	panel.custom_minimum_size.x = WIDTH
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 14)
	panel.add_child(rows)
	add_child(panel)
	var title: Label = _label(TITLE, &"TitleLabel")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(title)
	var tagline: Label = _label(TAGLINE, &"CaptionLabel")
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(tagline)
	new_game_button = _button("NewGame", "New game", new_game, rows)
	new_game_button.theme_type_variation = &"PrimaryButton"
	continue_button = _button("Continue", "Continue", func() -> void: continue_game(), rows)
	quit_button = _button("Quit", "Quit", quit_game, rows)
	message = _label("", &"CaptionLabel")
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(message)


func _button(button_name: String, text: String, action: Callable, parent: Control) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.text = text
	button.custom_minimum_size.y = 48.0
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _label(text: String, variation: StringName) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	return label
