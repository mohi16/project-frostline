class_name GameMenus
extends CanvasLayer
## QOL-C (FB-04, FB-05, FB-12): the storage panel (interact at the storage depot) and the inventory
## panel (Tab / gamepad Y). QOL-E (FB-10, FB-16): the Tab panel also lists the settlers: job,
## workplace, what they are doing and carrying or why they are idle, with buttons to put them to work
## at a workplace with a free slot or take them off work (Workforce.assign / unassign).
## QOL-H: the storage panel is two inventories side by side (settlement storage, backpack). Clicking
## a resource card moves the chosen amount (1, 5, All) to the other side; Shift-click moves all, and a
## card can be dragged onto the other column. The fuel reserve can be taken only after a refused
## attempt ("Take anyway"). Every move goes through StorageCommands and the ledger; this node never
## changes an amount, and its animations only show what the ledger already did. Styled by the
## reusable Frostline theme (assets/ui/frostline_theme.tres). While a panel is open the player stands
## still. Close with the same key, Esc / gamepad B, or the close button. Keyboard, mouse and gamepad
## (focus navigation) all work.
## Phase 10: Esc with no panel open shows the game menu: save to and load from the fixed slots
## (SaveGame), when each was saved, Resume and Quit (which autosaves first).

const GROUP: StringName = &"game_menus"
const LAYER: int = 20
const THEME: Theme = preload("res://assets/ui/frostline_theme.tres")
const RESOURCES: Array[String] = ["wood", "stone", "food", "planks", "iron"]
## Always shown; the others (P3B) once the settlement has had any.
const BASIC_RESOURCES: Array[String] = ["wood", "stone", "food"]
## The transfer amounts in whole units; 0 = all.
const AMOUNTS: Array[int] = [1, 5, 0]
const SMALL_STEP: int = 1
const FONT_SIZE: int = 22
const ICON_SIZE: int = 30
const MESSAGE_COLOR: Color = Color(1.0, 0.7, 0.45)
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const FUEL: String = "wood"
## Sides of the storage panel; a card moves its resource to the other side.
const STORAGE_SIDE: String = "storage"
const BACKPACK_SIDE: String = "backpack"
const STORAGE_WIDTH: float = 720.0
const CARD_HEIGHT: float = 72.0
const CARD_ICON: float = 44.0
const CARD_PADDING: Vector2 = Vector2(14.0, 8.0)
const ARROW_SIZE: float = 18.0
const DRAG_ICON: float = 52.0
const DISABLED_TINT: Color = Color(1.0, 1.0, 1.0, 0.38)
const ARROW_TINT: Color = Color(1.0, 1.0, 1.0, 0.7)
const PULSE_TINT: Color = Color(1.45, 1.2, 0.8)
const PULSE_SECONDS: float = 0.35
const OPEN_SECONDS: float = 0.14
const CLOSE_SECONDS: float = 0.1
const OPEN_SCALE: float = 0.96
## Dims the world and HUD behind an open panel so the panel reads on its own.
const SCRIM_COLOR: Color = Color(0.02, 0.035, 0.06, 0.55)
const PLOT_ICON_SIZE: int = 20
## P1: how to move cards, for the device in use (the mouse has Shift-click; the pad moves the chosen amount).
const HINT_MOUSE: String = "Click a resource to move it across  ·  Shift-click moves all"
const HINT_PAD: String = "%s moves the chosen amount across"
const SYSTEM_WIDTH: float = 560.0
const GOALS_WIDTH: float = 300.0
const WORKSHOP_WIDTH: float = 620.0
const SLOT_NAMES: Dictionary[String, String] = {"slot_1": "Slot 1", "slot_2": "Slot 2", "slot_3": "Slot 3", "autosave": "Autosave"}
const SAVE_NOTE: String = "The game also saves itself every 3 minutes and when you quit."
## More than any inventory holds: "all" in whole units.
const ALL_UNITS: int = 1000000

var storage_panel: PanelContainer
var system_panel: PanelContainer
## slot -> {"info": Label, "load": Button}
var _slot_rows: Dictionary[String, Dictionary] = {}
var _system_message: Label
var _scrim: ColorRect
var inventory_panel: PanelContainer
## Transfer amount for a click, whole units (0 = all).
var selected_units: int = SMALL_STEP
## "side/resource" -> {"button": Button, "amount": Label, "capacity": Label, "content": Control}
var _cards: Dictionary[String, Dictionary] = {}
var _inventory_rows: Dictionary[String, Label] = {}
## P3B: each inventory row's controls (name, amount, buttons), hidden until the resource is known.
var _inventory_row_controls: Dictionary[String, Array] = {}
var _storage_message: Label
var _reserve_button: Button
## The refused withdrawal "Take anyway" repeats: resource and milli-units.
var _reserve_resource: String = ""
var _reserve_amount: int = 0
var _inventory_message: Label
var _storage_capacity: Label
var _inventory_capacity: Label
var _storage_bar: ProgressBar
var _deposit_all_button: Button
var _plots_strip: PanelContainer
var _plots_label: RichTextLabel
var _fuel_label: Label
var _settlers_box: VBoxContainer
## settler id -> its status label in the overview
var _settler_labels: Dictionary[String, Label] = {}
## P4: the goals list (Tab panel) and what it last showed.
var _goals_box: VBoxContainer
var _goals_signature: String = ""
## P5: the workshop panel and its rows.
var workshop_panel: PanelContainer
var _workshop_rows: Dictionary[String, Dictionary] = {}
var _workshop_message: Label
## Members, jobs and workplaces the overview was built for; rebuilt when it changes.
var _settlers_signature: String = ""
## Frame a panel opened in: the key press that opened it must not close it in the same frame.
var _opened_frame: int = -1
## The panel shown (null when closed, also while the closing animation plays).
var _open_panel: PanelContainer = null
var _tween: Tween


func _ready() -> void:
	add_to_group(GROUP)
	layer = LAYER
	_scrim = ColorRect.new()
	_scrim.name = "Scrim"
	_scrim.color = SCRIM_COLOR
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.visible = false
	add_child(_scrim)
	storage_panel = _build_storage_panel()
	inventory_panel = _build_inventory_panel()
	system_panel = _build_system_panel()
	workshop_panel = _build_workshop_panel()
	workshop_panel.visible = false
	storage_panel.visible = false
	inventory_panel.visible = false
	system_panel.visible = false
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	if interaction != null:
		interaction.storage_requested.connect(func(_depot: Node3D) -> void: open_storage())
		interaction.workshop_requested.connect(func(_site: ConstructionSite) -> void: open_workshop())


func _process(_delta: float) -> void:
	var fresh: bool = Engine.get_process_frames() == _opened_frame
	if Input.is_action_just_pressed(&"heat_overlay"):
		ViewOptions.heat_overlay = not ViewOptions.heat_overlay
	if not fresh:
		if Input.is_action_just_pressed(&"inventory"):
			if _open_panel == inventory_panel:
				close()
			else:
				open_inventory()
		# Gamepad A is both interact and ui_accept: it presses the focused card, it does not close.
		elif is_open() and (Input.is_action_just_pressed(&"ui_cancel")
				or (Input.is_action_just_pressed(&"interact") and not Input.is_action_just_pressed(&"ui_accept"))):
			close()
		elif not is_open() and Input.is_action_just_pressed(&"ui_cancel"):
			open_system()
	if is_open():
		refresh()


func is_open() -> bool:
	return _open_panel != null


func open_storage() -> void:
	_show_message("")
	_reserve_button.visible = false
	_open(storage_panel)


func open_inventory() -> void:
	_inventory_message.text = ""
	_open(inventory_panel)


## P5: E at the finished workshop.
func open_workshop() -> void:
	_workshop_message.text = ""
	_open(workshop_panel)


## P5: make an upgrade (the simulation checks and spends); says why not when it cannot.
func make_equipment(equipment_id: String) -> String:
	var reason: String = Sim.simulation.equipment.make(equipment_id)
	_workshop_message.text = "Made: " + Equipment.get_def(equipment_id).display_name if reason.is_empty() else WorkshopUi.REASONS.get(reason, reason)
	refresh()
	return reason


func open_system() -> void:
	_system_message.text = ""
	_refresh_slots()
	_open(system_panel)


## Saves the running game into a slot from the game menu; returns "" or why not.
func save_to(slot: String) -> String:
	var problem: String = SaveGame.save(get_tree(), slot)
	_system_message.text = "Saved to %s." % SLOT_NAMES[slot] if problem.is_empty() else "Could not save: " + problem
	_refresh_slots()
	return problem


## Loads a slot (the level reloads); on failure the game goes on and the menu says why.
func load_from(slot: String) -> String:
	var result: Dictionary = SaveGame.load_slot(get_tree(), slot)
	var problem: String = result["error"]
	if problem.is_empty():
		close()
	else:
		_system_message.text = "Could not load %s: %s" % [SLOT_NAMES[slot], problem]
	return problem


func quit_game() -> void:
	var autosave: Node = get_tree().current_scene.get_node_or_null("Autosave") if get_tree().current_scene != null else null
	if autosave != null and autosave.get(&"enabled"):
		autosave.call(&"save_now")
	get_tree().quit()


func close() -> void:
	var panel: PanelContainer = _open_panel
	_open_panel = null
	_set_player_frozen(false)
	if panel == null:
		return
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(panel, ^"modulate:a", 0.0, CLOSE_SECONDS)
	_tween.tween_property(panel, ^"scale", Vector2.ONE * OPEN_SCALE, CLOSE_SECONDS)
	_tween.tween_property(_scrim, ^"modulate:a", 0.0, CLOSE_SECONDS)
	_tween.chain().tween_callback(func() -> void:
		panel.hide()
		_scrim.hide())


## Moves resources between storage and backpack (cards, drag and drop, tests): direction "deposit"
## or "withdraw", amount in whole units (0 = everything possible). The fuel reserve stays unless the
## player then presses "Take anyway". Shows why when nothing or less moved.
func transfer(resource_id: String, direction: String, units: int) -> TransactionResult:
	var amount: int = (units if units > 0 else ALL_UNITS) * ResourceLedger.MILLI_PER_UNIT
	var result: TransactionResult
	if direction == "deposit":
		result = StorageCommands.deposit(resource_id, amount)
	else:
		result = StorageCommands.withdraw(resource_id, amount, false)
	_after_transfer(result, resource_id, direction)
	if result.reason == StorageCommands.FUEL_RESERVE:
		_reserve_resource = resource_id
		_reserve_amount = amount
		_reserve_button.visible = true
	return result


## The override offered after a refusal: takes the refused amount including the fuel reserve.
func take_reserve_anyway() -> TransactionResult:
	var result: TransactionResult = StorageCommands.withdraw(_reserve_resource, _reserve_amount, true)
	_after_transfer(result, _reserve_resource, "withdraw")
	return result


func deposit_everything() -> int:
	var moved: int = StorageCommands.deposit_all()
	_show_message("" if moved > 0 else "Storage has no room for what you carry.")
	_reserve_button.visible = false
	for resource_id: String in RESOURCES:
		_pulse(STORAGE_SIDE, resource_id)
	refresh()
	return moved


## "Take for plots" without clicking (tests).
func quick_take_for_tests() -> void:
	_take_needed()


func storage_message() -> String:
	return _storage_message.text


## P3B: whether a resource is shown (the basic three always; planks and iron once there are any).
static func known(resource_id: String) -> bool:
	if BASIC_RESOURCES.has(resource_id):
		return true
	var ledger: ResourceLedger = Sim.simulation.ledger
	return ledger.total_produced.get(resource_id, 0) > 0 or ledger.get_resource_total(resource_id) > 0


static func hint() -> String:
	if InputPrompts.device == InputPrompts.Device.GAMEPAD:
		return HINT_PAD % InputPrompts.key_text(InputPrompts.event_for(&"ui_accept"))
	return HINT_MOUSE


func refresh() -> void:
	if _storage_message.text in [HINT_MOUSE, HINT_PAD % "A"] and _storage_message.text != hint():
		_storage_message.text = hint()
	var sim: Simulation = Sim.simulation
	var ledger: ResourceLedger = sim.ledger
	for resource_id: String in RESOURCES:
		var stored: int = ledger.get_amount(STORAGE, resource_id)
		var carried: int = ledger.get_amount(PLAYER, resource_id)
		var pack_room: bool = ledger.get_free_capacity(PLAYER, resource_id) > 0
		var store_room: bool = ledger.get_free_capacity(STORAGE, resource_id) > 0
		_set_card(STORAGE_SIDE, resource_id, _units(stored), "/ %d" % _units(ledger.get_capacity(STORAGE, resource_id)),
			"" if stored > 0 and pack_room else ("Backpack full" if stored > 0 else "None in storage"))
		_set_card(BACKPACK_SIDE, resource_id, _units(carried), "",
			"" if carried > 0 and store_room else ("Storage full" if carried > 0 else "Not carrying any"))
		_inventory_rows[resource_id].text = str(_units(carried))
		var shown: bool = known(resource_id)
		for side: String in [STORAGE_SIDE, BACKPACK_SIDE]:
			(_cards[_key(side, resource_id)]["button"] as Button).visible = shown
		for control: Variant in _inventory_row_controls.get(resource_id, []):
			(control as Control).visible = shown
	_refresh_settlers()
	_refresh_goals()
	if _open_panel == workshop_panel:
		WorkshopUi.refresh(_workshop_rows)
	var total: int = ledger.get_inventory_total(PLAYER)
	var capacity: int = ledger.get_total_capacity(PLAYER)
	_storage_capacity.text = "%d / %d" % [_units(total), _units(capacity)]
	_inventory_capacity.text = "Backpack %d/%d" % [_units(total), _units(capacity)]
	_storage_bar.max_value = capacity
	_storage_bar.value = total
	_deposit_all_button.disabled = total <= 0
	_refresh_fuel(sim)
	_refresh_plots(sim)


func _set_card(side: String, resource_id: String, amount: int, capacity: String, blocked: String) -> void:
	var card: Dictionary = _cards[_key(side, resource_id)]
	(card["amount"] as Label).text = str(amount)
	(card["capacity"] as Label).text = capacity
	var button: Button = card["button"]
	button.disabled = not blocked.is_empty()
	button.tooltip_text = blocked
	(card["content"] as Control).modulate = DISABLED_TINT if button.disabled else Color.WHITE


func _refresh_fuel(sim: Simulation) -> void:
	var wood: int = sim.ledger.get_amount(STORAGE, FUEL)
	var reserve: int = sim.fuel_reserve_milli(FUEL)
	var parts: PackedStringArray = ["%d %s" % [_units(wood), FUEL]]
	if not sim.heat.is_fuel(FUEL):
		parts.append("no fire burning yet")
	else:
		parts.append("%d kept for fires" % _units(reserve))
		var minutes: float = sim.heat.fuel_minutes_left(STORAGE)
		if minutes <= 0.0:
			parts.append("fires out")
		elif is_finite(minutes):
			parts.append("lasts %d min" % floori(minutes))
	_fuel_label.text = "  ·  ".join(parts)
	_fuel_label.theme_type_variation = &"WarningLabel" if sim.heat.is_fuel(FUEL) and wood < reserve else &"CaptionLabel"


# QOL-H: what open plots still need that storage can spare (above the fuel reserve), with one button
# to take it. Shown only when there is something to take.
func _refresh_plots(sim: Simulation) -> void:
	var parts: PackedStringArray = []
	for resource_id: String in RESOURCES:
		var missing: int = sim.construction.get_outstanding(resource_id) - sim.ledger.get_amount(PLAYER, resource_id)
		var spare: int = sim.ledger.get_amount(STORAGE, resource_id) - sim.fuel_reserve_milli(resource_id)
		var take: int = mini(missing, spare)
		if take >= ResourceLedger.MILLI_PER_UNIT:
			parts.append("%s %d" % [Icons.bbcode(resource_id, PLOT_ICON_SIZE), _units(take)])
	_plots_strip.visible = not parts.is_empty() and sim.ledger.get_inventory_total(PLAYER) < sim.ledger.get_total_capacity(PLAYER)
	var text: String = "Open plots need   " + "    ".join(parts)
	if _plots_label.text != text:
		_plots_label.text = text


func _after_transfer(result: TransactionResult, resource_id: String, direction: String) -> void:
	_show_message(_explain(result, resource_id, direction))
	_reserve_button.visible = false
	if result.accepted > 0:
		_pulse(BACKPACK_SIDE if direction == "withdraw" else STORAGE_SIDE, resource_id)
	refresh()


func _show_message(text: String) -> void:
	_storage_message.text = hint() if text.is_empty() else text
	_storage_message.theme_type_variation = &"CaptionLabel" if text.is_empty() else &"WarningLabel"


# Feedback only: the destination card glows briefly after the ledger moved something into it.
func _pulse(side: String, resource_id: String) -> void:
	var button: Button = _cards[_key(side, resource_id)]["button"]
	button.self_modulate = PULSE_TINT
	button.create_tween().tween_property(button, ^"self_modulate", Color.WHITE, PULSE_SECONDS)


func _on_card_pressed(side: String, resource_id: String) -> void:
	if _open_panel != storage_panel:
		return
	transfer(resource_id, _direction(side), 0 if Input.is_key_pressed(KEY_SHIFT) else selected_units)


func _drag_from(_at: Vector2, side: String, resource_id: String) -> Variant:
	var button: Button = _cards[_key(side, resource_id)]["button"]
	if button.disabled or _open_panel != storage_panel:
		return null
	var preview: TextureRect = TextureRect.new()
	preview.texture = Icons.texture(resource_id)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.size = Vector2(DRAG_ICON, DRAG_ICON)
	preview.position = -preview.size * 0.5
	var holder: Control = Control.new()
	holder.add_child(preview)
	button.set_drag_preview(holder)
	return {"frostline_resource": resource_id, "from": side}


func _can_drop(_at: Vector2, data: Variant, side: String) -> bool:
	return data is Dictionary and (data as Dictionary).has("frostline_resource") and (data as Dictionary)["from"] != side


func _drop_on(_at: Vector2, data: Variant, side: String) -> void:
	if not _can_drop(_at, data, side):
		return
	var payload: Dictionary = data
	transfer(payload["frostline_resource"], _direction(payload["from"]), 0 if Input.is_key_pressed(KEY_SHIFT) else selected_units)


static func _direction(from_side: String) -> String:
	return "withdraw" if from_side == STORAGE_SIDE else "deposit"


static func _key(side: String, resource_id: String) -> String:
	return side + "/" + resource_id


func _open(panel: PanelContainer) -> void:
	for other: PanelContainer in [storage_panel, inventory_panel, system_panel, workshop_panel]:
		other.visible = other == panel
	_open_panel = panel
	_opened_frame = Engine.get_process_frames()
	_set_player_frozen(true)
	refresh()
	if _tween != null:
		_tween.kill()
	panel.pivot_offset = panel.get_combined_minimum_size() * 0.5
	panel.modulate.a = 0.0
	panel.scale = Vector2.ONE * OPEN_SCALE
	if not _scrim.visible:
		_scrim.modulate.a = 0.0
	_scrim.visible = true
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(panel, ^"modulate:a", 1.0, OPEN_SECONDS)
	_tween.tween_property(_scrim, ^"modulate:a", 1.0, OPEN_SECONDS)
	_tween.tween_property(panel, ^"scale", Vector2.ONE, OPEN_SECONDS)
	_focus_first(panel)


func _focus_first(panel: PanelContainer) -> void:
	if panel == storage_panel:
		for side: String in [BACKPACK_SIDE, STORAGE_SIDE]:
			for resource_id: String in RESOURCES:
				var button: Button = _cards[_key(side, resource_id)]["button"]
				if not button.disabled:
					button.grab_focus()
					return
		_deposit_all_button.grab_focus()
		return
	var first: Control = panel.find_child("Focus*", true, false)
	if first != null:
		first.grab_focus()


func _set_player_frozen(frozen: bool) -> void:
	var player: Node = get_tree().get_first_node_in_group(&"player")
	if player != null:
		player.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT


func _explain(result: TransactionResult, resource_id: String, direction: String) -> String:
	if result.ok and result.reason.is_empty():
		return ""
	if result.reason == "destination_full":
		return "Backpack full." if direction == "withdraw" else "Storage has no room for more %s." % resource_id
	return StorageCommands.reason_text(result, resource_id)


func _build_storage_panel() -> PanelContainer:
	var panel: PanelContainer = _panel("StoragePanel")
	panel.custom_minimum_size.x = STORAGE_WIDTH
	var rows: VBoxContainer = panel.get_child(0)
	var header: HBoxContainer = _row(10)
	header.add_child(_icon("storage", 30.0))
	header.add_child(_styled("Storage", &"TitleLabel"))
	header.add_child(_spacer())
	var close_button: Button = Button.new()
	close_button.name = "CloseButton"
	close_button.theme_type_variation = &"IconButton"
	close_button.icon = Icons.texture("close")
	close_button.expand_icon = true
	close_button.custom_minimum_size = Vector2(36, 36)
	close_button.tooltip_text = "Close (Esc)"
	close_button.pressed.connect(close)
	header.add_child(close_button)
	rows.add_child(header)
	var columns: HBoxContainer = _row(16)
	# Backpack on the left, the settlement's storage on the right (playtest request).
	columns.add_child(_column(BACKPACK_SIDE, "backpack", "Backpack"))
	columns.add_child(_column(STORAGE_SIDE, "storage", "Settlement"))
	rows.add_child(columns)
	var capacity: HBoxContainer = _row(8)
	capacity.add_child(_styled("Backpack capacity", &"CaptionLabel"))
	capacity.add_child(_spacer())
	_storage_capacity = _styled("", &"HeaderLabel")
	capacity.add_child(_storage_capacity)
	rows.add_child(capacity)
	_storage_bar = ProgressBar.new()
	_storage_bar.show_percentage = false
	_storage_bar.custom_minimum_size = Vector2(0, 8)
	rows.add_child(_storage_bar)
	var amounts: HBoxContainer = _row(6)
	amounts.add_child(_styled("Transfer amount", &"CaptionLabel"))
	amounts.add_child(_spacer())
	var group: ButtonGroup = ButtonGroup.new()
	for units: int in AMOUNTS:
		var toggle: Button = Button.new()
		toggle.name = "Amount_%s" % _step_name(units)
		toggle.text = _step_name(units).capitalize()
		toggle.theme_type_variation = &"AmountToggle"
		toggle.toggle_mode = true
		toggle.button_group = group
		toggle.button_pressed = units == selected_units
		toggle.custom_minimum_size = Vector2(52, 0)
		toggle.pressed.connect(func() -> void: selected_units = units)
		amounts.add_child(toggle)
	rows.add_child(amounts)
	_deposit_all_button = Button.new()
	_deposit_all_button.name = "DepositAll"
	_deposit_all_button.text = "Deposit everything"
	_deposit_all_button.theme_type_variation = &"PrimaryButton"
	_deposit_all_button.pressed.connect(deposit_everything)
	rows.add_child(_deposit_all_button)
	_plots_strip = PanelContainer.new()
	_plots_strip.name = "PlotsStrip"
	_plots_strip.theme_type_variation = &"InsetPanel"
	var plots: HBoxContainer = _row(12)
	_plots_label = RichTextLabel.new()
	_plots_label.bbcode_enabled = true
	_plots_label.fit_content = true
	_plots_label.scroll_active = false
	_plots_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_plots_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plots_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plots.add_child(_plots_label)
	var take: Button = Button.new()
	take.name = "TakeForPlots"
	take.text = "Take for plots"
	take.pressed.connect(_take_needed)
	plots.add_child(take)
	_plots_strip.add_child(plots)
	rows.add_child(_plots_strip)
	rows.add_child(HSeparator.new())
	var fuel: HBoxContainer = _row(8)
	fuel.name = "Fuel"
	fuel.add_child(_icon("heat", 22.0))
	fuel.add_child(_styled("Heating fuel", &"HeaderLabel"))
	fuel.add_child(_spacer())
	_fuel_label = _styled("", &"CaptionLabel")
	fuel.add_child(_fuel_label)
	rows.add_child(fuel)
	var message: HBoxContainer = _row(12)
	message.alignment = BoxContainer.ALIGNMENT_CENTER
	_storage_message = _styled(hint(), &"CaptionLabel")
	_storage_message.name = "Message"
	_storage_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_storage_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_storage_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message.add_child(_storage_message)
	_reserve_button = Button.new()
	_reserve_button.name = "TakeReserve"
	_reserve_button.text = "Take anyway"
	_reserve_button.visible = false
	_reserve_button.pressed.connect(take_reserve_anyway)
	message.add_child(_reserve_button)
	rows.add_child(message)
	return panel


# One inventory: a header and a card per resource. Cards of the other column can be dropped here.
func _column(side: String, icon: String, title: String) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.name = side.capitalize() + "Column"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.set_drag_forwarding(Callable(), _can_drop.bind(side), _drop_on.bind(side))
	var head: HBoxContainer = _row(8)
	head.add_child(_icon(icon, 22.0))
	head.add_child(_styled(title, &"HeaderLabel"))
	column.add_child(head)
	for resource_id: String in RESOURCES:
		column.add_child(_card(side, resource_id))
	return column


# A resource card: icon, name, quantity (and capacity in storage), and an arrow toward the side the
# resource goes to. The whole card is the button.
func _card(side: String, resource_id: String) -> Button:
	var button: Button = Button.new()
	button.name = "Card_%s_%s" % [side, resource_id]
	button.theme_type_variation = &"ResourceCard"
	button.custom_minimum_size = Vector2(0, CARD_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_on_card_pressed.bind(side, resource_id))
	button.set_drag_forwarding(_drag_from.bind(side, resource_id), _can_drop.bind(side), _drop_on.bind(side))
	var content: HBoxContainer = _row(12)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = CARD_PADDING.x
	content.offset_right = -CARD_PADDING.x
	content.offset_top = CARD_PADDING.y
	content.offset_bottom = -CARD_PADDING.y
	var arrow: TextureRect = _icon("arrow", ARROW_SIZE)
	arrow.modulate = ARROW_TINT
	arrow.flip_h = side == STORAGE_SIDE
	if side == STORAGE_SIDE:
		content.add_child(arrow)
	content.add_child(_icon(resource_id, CARD_ICON))
	var text: VBoxContainer = VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override(&"separation", -4)
	text.add_child(_styled(resource_id.capitalize(), &"CaptionLabel"))
	var quantity: HBoxContainer = _row(6)
	var amount: Label = _styled("0", &"QuantityLabel")
	quantity.add_child(amount)
	var capacity: Label = _styled("", &"CaptionLabel")
	capacity.size_flags_vertical = Control.SIZE_SHRINK_END
	capacity.custom_minimum_size.y = 30.0
	quantity.add_child(capacity)
	text.add_child(quantity)
	content.add_child(text)
	if side == BACKPACK_SIDE:
		content.add_child(arrow)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for node: Node in content.find_children("*", "Control", true, false):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	_cards[_key(side, resource_id)] = {"button": button, "amount": amount, "capacity": capacity, "content": content}
	return button


func _build_workshop_panel() -> PanelContainer:
	var panel: PanelContainer = _panel("WorkshopPanel")
	panel.custom_minimum_size.x = WORKSHOP_WIDTH
	var rows: VBoxContainer = panel.get_child(0)
	rows.add_child(_styled("Workshop", &"TitleLabel"))
	_workshop_rows = WorkshopUi.build(rows, make_equipment)
	_workshop_message = _styled("", &"WarningLabel")
	rows.add_child(_workshop_message)
	var close_row: HBoxContainer = _row(12)
	var done: Button = Button.new()
	done.name = "FocusClose"
	done.text = "Close"
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done.pressed.connect(close)
	close_row.add_child(done)
	rows.add_child(close_row)
	return panel


func _build_system_panel() -> PanelContainer:
	var panel: PanelContainer = _panel("SystemPanel")
	panel.custom_minimum_size.x = SYSTEM_WIDTH
	var rows: VBoxContainer = panel.get_child(0)
	var header: HBoxContainer = _row(10)
	header.add_child(_styled("Game", &"TitleLabel"))
	header.add_child(_spacer())
	rows.add_child(header)
	var note: Label = _styled(SAVE_NOTE, &"CaptionLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(note)
	for slot: String in SaveGame.SLOTS:
		var row: HBoxContainer = _row(10)
		var name: Label = _styled(SLOT_NAMES[slot], &"HeaderLabel")
		name.custom_minimum_size.x = 100.0
		row.add_child(name)
		var info: Label = _styled("", &"CaptionLabel")
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		if slot != SaveGame.AUTOSAVE:
			var save: Button = Button.new()
			save.name = "Save_" + slot
			save.text = "Save"
			save.pressed.connect(save_to.bind(slot))
			row.add_child(save)
		var load_button: Button = Button.new()
		load_button.name = "Load_" + slot
		load_button.text = "Load"
		load_button.pressed.connect(load_from.bind(slot))
		row.add_child(load_button)
		rows.add_child(row)
		_slot_rows[slot] = {"info": info, "load": load_button}
	_system_message = _styled("", &"WarningLabel")
	_system_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_system_message.custom_minimum_size.x = SYSTEM_WIDTH - 60.0
	rows.add_child(_system_message)
	var actions: HBoxContainer = _row(12)
	var resume: Button = Button.new()
	resume.name = "FocusResume"
	resume.text = "Resume"
	resume.theme_type_variation = &"PrimaryButton"
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume.pressed.connect(close)
	actions.add_child(resume)
	var quit: Button = Button.new()
	quit.name = "Quit"
	quit.text = "Quit"
	quit.pressed.connect(quit_game)
	actions.add_child(quit)
	rows.add_child(actions)
	return panel


func _refresh_slots() -> void:
	for slot: String in _slot_rows:
		var at: int = SaveGame.saved_at(slot)
		(_slot_rows[slot]["info"] as Label).text = _local_time(at) if at > 0 else "Empty"
		(_slot_rows[slot]["load"] as Button).disabled = not SaveGame.exists(slot)


static func _local_time(unix: int) -> String:
	var bias_minutes: int = int(Time.get_time_zone_from_system().get("bias", 0))
	var when: Dictionary = Time.get_datetime_dict_from_unix_time(unix + bias_minutes * 60)
	return "%d-%02d-%02d %02d:%02d" % [when["year"], when["month"], when["day"], when["hour"], when["minute"]]


func _build_inventory_panel() -> PanelContainer:
	var panel: PanelContainer = _panel("InventoryPanel")
	var rows: VBoxContainer = panel.get_child(0)
	rows.add_child(_label("BACKPACK", FONT_SIZE + 6))
	_inventory_capacity = _label("", FONT_SIZE)
	rows.add_child(_inventory_capacity)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 18)
	var first: bool = true
	for resource_id: String in RESOURCES:
		grid.add_child(_resource_name(resource_id))
		var amount: Label = _label("", FONT_SIZE)
		grid.add_child(amount)
		_inventory_rows[resource_id] = amount
		var buttons: HBoxContainer = HBoxContainer.new()
		_inventory_row_controls[resource_id] = [grid.get_child(grid.get_child_count() - 2), amount, buttons]
		for units: int in [SMALL_STEP, 0]:
			var drop: Button = _button("Drop %s" % _step_name(units), func() -> void: _drop(resource_id, units))
			if first:
				drop.name = "FocusDrop"
				first = false
			buttons.add_child(drop)
		grid.add_child(buttons)
	rows.add_child(grid)
	rows.add_child(_label("Dropped resources stay on the ground; walk over them to pick them up again.\nTo store them, use the storage depot.", FONT_SIZE - 4))
	rows.add_child(_label("SETTLERS", FONT_SIZE + 6))
	_settlers_box = VBoxContainer.new()
	_settlers_box.add_theme_constant_override(&"separation", 6)
	rows.add_child(_settlers_box)
	# P4: backpack and settlers on the left, the open goals on the right.
	var columns: HBoxContainer = _row(28)
	var left: VBoxContainer = VBoxContainer.new()
	left.add_theme_constant_override(&"separation", 12)
	for child: Node in rows.get_children():
		rows.remove_child(child)
		left.add_child(child)
	columns.add_child(left)
	var right: VBoxContainer = VBoxContainer.new()
	right.add_theme_constant_override(&"separation", 8)
	right.custom_minimum_size.x = GOALS_WIDTH
	right.add_child(_label("GOALS", FONT_SIZE + 6))
	_goals_box = VBoxContainer.new()
	_goals_box.add_theme_constant_override(&"separation", 6)
	right.add_child(_goals_box)
	columns.add_child(right)
	rows.add_child(columns)
	rows.add_child(_button("Close", close))
	_inventory_message = _label("", FONT_SIZE - 2)
	_inventory_message.add_theme_color_override(&"font_color", MESSAGE_COLOR)
	rows.add_child(_inventory_message)
	return panel


## P4: the open goals; the tracked one is highlighted, pressing a goal tracks it (again: untrack).
func _refresh_goals() -> void:
	if not inventory_panel.visible:
		return
	var goals: Array[Dictionary] = []
	if Goals.is_open_play():
		goals = Goals.available(get_tree())
	var current: String = Goals.current(get_tree()).get("id", "") if Goals.is_open_play() else ""
	var parts: PackedStringArray = [current, Goals.tracked]
	for goal: Dictionary in goals:
		parts.append(goal["id"])
	var signature: String = ",".join(parts)
	if signature == _goals_signature:
		return
	_goals_signature = signature
	for child: Node in _goals_box.get_children():
		child.queue_free()
	if goals.is_empty():
		_goals_box.add_child(_styled("Follow the goal at the top left." if not Goals.is_open_play() else "Nothing open right now.", &"CaptionLabel"))
		return
	for goal: Dictionary in goals:
		var button: Button = Button.new()
		button.name = "Goal_" + String(goal["id"]).replace(":", "_")
		button.text = "%s  ·  %s" % [goal["title"], goal["category"]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.theme_type_variation = &"PrimaryButton" if goal["id"] == current else &""
		var goal_id: String = goal["id"]
		button.pressed.connect(func() -> void: Goals.track("" if Goals.tracked == goal_id else goal_id))
		_goals_box.add_child(button)


## QOL-E: what a settler does, for the overview (and tests).
static func settler_line(settler_id: String, scheduler: TaskScheduler) -> String:
	var sim: Simulation = Sim.simulation
	var name: String = sim.population.settler_name(settler_id)
	var site_id: String = sim.workforce.get_job(settler_id)
	if site_id.is_empty():
		if sim.workforce.is_kept_idle(settler_id):
			return "%s - off work" % name
		return "%s - no job: build a workplace or free a slot" % name
	var def: BuildingDef = sim.construction.get_def(site_id)
	var worker: Worker = scheduler.get_worker(settler_id) if scheduler != null else null
	var activity: String = worker.status_text() if worker != null else "on the way"
	var carried: int = _units(sim.ledger.get_inventory_total(Workforce.inventory_for(settler_id)))
	return "%s - %s at %s: %s%s" % [name, def.profession.display_name, def.display_name, activity,
		"  (carrying %d %s)" % [carried, def.profession.resource_id] if carried > 0 else ""]


func assign_settler(settler_id: String, site_id: String) -> String:
	var reason: String = Sim.simulation.workforce.assign(settler_id, site_id)
	_inventory_message.text = _assignment_text(reason)
	_settlers_signature = ""
	refresh()
	return reason


func unassign_settler(settler_id: String) -> String:
	var reason: String = Sim.simulation.workforce.unassign(settler_id)
	_inventory_message.text = _assignment_text(reason)
	_settlers_signature = ""
	refresh()
	return reason


static func _assignment_text(reason: String) -> String:
	match reason:
		"":
			return ""
		Workforce.NO_FREE_SLOT:
			return "That workplace is full."
		Workforce.NO_ROOM_FOR_LOAD:
			return "Their load does not fit in storage - make room first."
		Workforce.NOT_A_WORKPLACE:
			return "That building is not a finished workplace."
	return reason


# Rebuilds the settler rows when members, jobs or workplaces change; otherwise only their text.
func _refresh_settlers() -> void:
	var sim: Simulation = Sim.simulation
	var workplaces: Array[String] = []
	for site_id: String in sim.construction.get_completed_sites():
		if sim.construction.get_def(site_id).worker_slots > 0:
			workplaces.append(site_id)
	workplaces.sort()
	var signature: String = str(sim.population.get_members()) + str(workplaces)
	for settler_id: String in sim.population.get_members():
		signature += settler_id + sim.workforce.get_job(settler_id) + str(sim.workforce.is_kept_idle(settler_id))
	for site_id: String in workplaces:
		signature += str(sim.workforce.free_slots(site_id))
	var scheduler: TaskScheduler = get_tree().get_first_node_in_group(TaskScheduler.GROUP)
	if signature != _settlers_signature:
		_settlers_signature = signature
		for child: Node in _settlers_box.get_children():
			child.queue_free()
		_settler_labels.clear()
		if sim.population.get_members().is_empty():
			_settlers_box.add_child(_label("No settlers yet - thaw the ground around a survivor in the ice and rescue them.", FONT_SIZE - 4))
		for settler_id: String in sim.population.get_members():
			var line: Label = _label("", FONT_SIZE - 2)
			_settlers_box.add_child(line)
			_settler_labels[settler_id] = line
			var buttons: HBoxContainer = HBoxContainer.new()
			for site_id: String in workplaces:
				if sim.workforce.get_job(settler_id) == site_id:
					continue
				var work: Button = _button("Work at %s" % sim.construction.get_def(site_id).display_name, func() -> void: assign_settler(settler_id, site_id))
				work.disabled = sim.workforce.free_slots(site_id) <= 0
				buttons.add_child(work)
			if not sim.workforce.get_job(settler_id).is_empty():
				buttons.add_child(_button("Take off work", func() -> void: unassign_settler(settler_id)))
			_settlers_box.add_child(buttons)
	for settler_id: String in _settler_labels:
		_settler_labels[settler_id].text = settler_line(settler_id, scheduler)


func _take_needed() -> void:
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	var moved: int = interaction.quick_storage() if interaction != null else 0
	_show_message("" if moved > 0 else "Nothing to take: open plots need nothing storage can spare, or the backpack is full.")
	_reserve_button.visible = false
	if moved > 0:
		for resource_id: String in RESOURCES:
			_pulse(BACKPACK_SIDE, resource_id)
	refresh()


func _drop(resource_id: String, units: int) -> void:
	var player: Node3D = get_tree().get_first_node_in_group(&"player")
	var amount: int = (units if units > 0 else ALL_UNITS) * ResourceLedger.MILLI_PER_UNIT
	var drop_id: String = StorageCommands.drop(resource_id, amount, player)
	_inventory_message.text = "" if not drop_id.is_empty() else "You carry no %s." % resource_id
	refresh()


func _panel(panel_name: String) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = panel_name
	panel.theme = THEME
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 12)
	panel.add_child(rows)
	add_child(panel)
	return panel


func _row(separation: int) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", separation)
	return row


func _spacer() -> Control:
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spacer


func _icon(id: String, size: float) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.texture = Icons.texture(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(size, size)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return icon


func _styled(text: String, variation: StringName) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _resource_name(resource_id: String) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.add_child(_icon(resource_id, ICON_SIZE))
	box.add_child(_label(resource_id.capitalize(), FONT_SIZE))
	return box


func _label(text: String, size: int) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	return label


func _button(text: String, pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.add_theme_font_size_override(&"font_size", FONT_SIZE - 4)
	button.pressed.connect(pressed)
	return button


static func _step_name(units: int) -> String:
	return "all" if units == 0 else str(units)


static func _units(milli: int) -> int:
	return floori(milli / float(ResourceLedger.MILLI_PER_UNIT))
