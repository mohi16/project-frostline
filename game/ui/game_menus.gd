class_name GameMenus
extends CanvasLayer
## QOL-C (FB-04, FB-05, FB-12): the storage panel (interact at the storage depot) and the inventory
## panel (Tab / gamepad Y). QOL-E (FB-10, FB-16): the Tab panel also lists the settlers: job,
## workplace, what they are doing and carrying or why they are idle, with buttons to put them to work
## at a workplace with a free slot or take them off work (Workforce.assign / unassign). Buttons send StorageCommands, which go through the ledger; this node never
## changes an amount itself. While a panel is open the player stands still. Close with the same key,
## Esc / gamepad B, or the Close button. Keyboard, mouse and gamepad (focus navigation) all work.

const GROUP: StringName = &"game_menus"
const LAYER: int = 20
const RESOURCES: Array[String] = ["wood", "stone", "food"]
const SMALL_STEP: int = 1
const LARGE_STEP: int = 5
const FONT_SIZE: int = 22
const ICON_SIZE: int = 30
const PANEL_COLOR: Color = Color(0.06, 0.08, 0.12, 0.92)
const MESSAGE_COLOR: Color = Color(1.0, 0.7, 0.45)
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE

var storage_panel: PanelContainer
var inventory_panel: PanelContainer
## Per resource: {"storage": Label, "backpack": Label} in the storage panel, {"amount": Label} in the inventory.
var _storage_rows: Dictionary[String, Dictionary] = {}
var _inventory_rows: Dictionary[String, Label] = {}
var _include_reserve: CheckBox
var _storage_message: Label
var _inventory_message: Label
var _storage_capacity: Label
var _inventory_capacity: Label
var _storage_bar: ProgressBar
var _settlers_box: VBoxContainer
## settler id -> its status label in the overview
var _settler_labels: Dictionary[String, Label] = {}
## Members, jobs and workplaces the overview was built for; rebuilt when it changes.
var _settlers_signature: String = ""
## Frame a panel opened in: the key press that opened it must not close it in the same frame.
var _opened_frame: int = -1


func _ready() -> void:
	add_to_group(GROUP)
	layer = LAYER
	storage_panel = _build_storage_panel()
	inventory_panel = _build_inventory_panel()
	storage_panel.visible = false
	inventory_panel.visible = false
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	if interaction != null:
		interaction.storage_requested.connect(func(_depot: Node3D) -> void: open_storage())


func _process(_delta: float) -> void:
	var fresh: bool = Engine.get_process_frames() == _opened_frame
	if Input.is_action_just_pressed(&"heat_overlay"):
		ViewOptions.heat_overlay = not ViewOptions.heat_overlay
	if not fresh:
		if Input.is_action_just_pressed(&"inventory"):
			if inventory_panel.visible:
				close()
			else:
				open_inventory()
		elif is_open() and (Input.is_action_just_pressed(&"ui_cancel") or Input.is_action_just_pressed(&"interact")):
			close()
	if is_open():
		refresh()


func is_open() -> bool:
	return storage_panel.visible or inventory_panel.visible


func open_storage() -> void:
	inventory_panel.visible = false
	storage_panel.visible = true
	_storage_message.text = ""
	_opened(storage_panel)


func open_inventory() -> void:
	storage_panel.visible = false
	inventory_panel.visible = true
	_inventory_message.text = ""
	_opened(inventory_panel)


func close() -> void:
	storage_panel.visible = false
	inventory_panel.visible = false
	_set_player_frozen(false)


## Moves resources from the storage panel (also used by tests): direction "deposit" or "withdraw",
## amount in whole units (0 = everything possible). Shows why when nothing or less moved.
func transfer(resource_id: String, direction: String, units: int) -> TransactionResult:
	var amount: int = (units if units > 0 else 1000000) * ResourceLedger.MILLI_PER_UNIT
	var result: TransactionResult
	if direction == "deposit":
		result = StorageCommands.deposit(resource_id, amount)
	else:
		result = StorageCommands.withdraw(resource_id, amount, _include_reserve.button_pressed)
	_storage_message.text = _explain(result, resource_id, direction)
	refresh()
	return result


## "Take what open plots need" without clicking (tests).
func quick_take_for_tests() -> void:
	_take_needed()


func set_include_reserve(include: bool) -> void:
	_include_reserve.button_pressed = include


func refresh() -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	for resource_id: String in RESOURCES:
		var stored: int = ledger.get_amount(STORAGE, resource_id)
		var reserved: int = StorageCommands.reserved(resource_id)
		var row: Dictionary = _storage_rows[resource_id]
		(row["storage"] as Label).text = "%d/%d%s" % [_units(stored), _units(ledger.get_capacity(STORAGE, resource_id)),
			"  (%d kept for fires)" % _units(reserved) if reserved > 0 else ""]
		(row["backpack"] as Label).text = str(_units(ledger.get_amount(PLAYER, resource_id)))
		_inventory_rows[resource_id].text = str(_units(ledger.get_amount(PLAYER, resource_id)))
	_refresh_settlers()
	var carried: int = ledger.get_inventory_total(PLAYER)
	var capacity: int = ledger.get_total_capacity(PLAYER)
	var text: String = "Backpack %d/%d" % [_units(carried), _units(capacity)]
	_storage_capacity.text = text
	_inventory_capacity.text = text
	_storage_bar.max_value = capacity
	_storage_bar.value = carried


func _opened(panel: PanelContainer) -> void:
	_opened_frame = Engine.get_process_frames()
	_set_player_frozen(true)
	refresh()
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
	var rows: VBoxContainer = panel.get_child(0)
	rows.add_child(_label("SETTLEMENT STORAGE", FONT_SIZE + 6))
	rows.add_child(_label("Fires burn wood from here. Take what you need, put back what you don't.", FONT_SIZE - 4))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override(&"h_separation", 18)
	grid.add_theme_constant_override(&"v_separation", 8)
	for header: String in ["", "In storage", "Take", "Put", "Backpack"]:
		grid.add_child(_label(header, FONT_SIZE - 4))
	var first: bool = true
	for resource_id: String in RESOURCES:
		grid.add_child(_resource_name(resource_id))
		var stored: Label = _label("", FONT_SIZE)
		grid.add_child(stored)
		var take: HBoxContainer = HBoxContainer.new()
		var put: HBoxContainer = HBoxContainer.new()
		for units: int in [SMALL_STEP, LARGE_STEP, 0]:
			var take_button: Button = _button("Take %s" % _step_name(units), func() -> void: transfer(resource_id, "withdraw", units))
			if first:
				take_button.name = "FocusTake"
				first = false
			take.add_child(take_button)
			put.add_child(_button("Put %s" % _step_name(units), func() -> void: transfer(resource_id, "deposit", units)))
		grid.add_child(take)
		grid.add_child(put)
		var carried: Label = _label("", FONT_SIZE)
		grid.add_child(carried)
		_storage_rows[resource_id] = {"storage": stored, "backpack": carried}
	rows.add_child(grid)
	_include_reserve = CheckBox.new()
	_include_reserve.text = "Take fuel reserve too (the fires may go out)"
	_include_reserve.add_theme_font_size_override(&"font_size", FONT_SIZE - 4)
	rows.add_child(_include_reserve)
	_storage_capacity = _label("", FONT_SIZE)
	rows.add_child(_storage_capacity)
	_storage_bar = ProgressBar.new()
	_storage_bar.show_percentage = false
	_storage_bar.custom_minimum_size = Vector2(0, 14)
	rows.add_child(_storage_bar)
	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override(&"separation", 12)
	actions.add_child(_button("Put everything in storage", func() -> void:
		StorageCommands.deposit_all()
		_storage_message.text = ""
		refresh()))
	actions.add_child(_button("Take what open plots need", _take_needed))
	actions.add_child(_button("Close", close))
	rows.add_child(actions)
	_storage_message = _label("", FONT_SIZE - 2)
	_storage_message.add_theme_color_override(&"font_color", MESSAGE_COLOR)
	rows.add_child(_storage_message)
	return panel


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
		for units: int in [SMALL_STEP, 0]:
			var drop: Button = _button("Drop %s" % _step_name(units), func() -> void: _drop(resource_id, units))
			if first:
				drop.name = "FocusDrop"
				first = false
			buttons.add_child(drop)
		grid.add_child(buttons)
	rows.add_child(grid)
	rows.add_child(_label("Dropped resources stay on the ground; walk over them to pick them up again.\nTo store them, use the storage depot (E there).", FONT_SIZE - 4))
	rows.add_child(_label("SETTLERS", FONT_SIZE + 6))
	_settlers_box = VBoxContainer.new()
	_settlers_box.add_theme_constant_override(&"separation", 6)
	rows.add_child(_settlers_box)
	rows.add_child(_button("Close", close))
	_inventory_message = _label("", FONT_SIZE - 2)
	_inventory_message.add_theme_color_override(&"font_color", MESSAGE_COLOR)
	rows.add_child(_inventory_message)
	return panel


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
	_storage_message.text = "" if moved > 0 else "Nothing to take: open plots need nothing storage can spare, or the backpack is full."
	refresh()


func _drop(resource_id: String, units: int) -> void:
	var player: Node3D = get_tree().get_first_node_in_group(&"player")
	var amount: int = (units if units > 0 else 1000000) * ResourceLedger.MILLI_PER_UNIT
	var drop_id: String = StorageCommands.drop(resource_id, amount, player)
	_inventory_message.text = "" if not drop_id.is_empty() else "You carry no %s." % resource_id
	refresh()


func _panel(panel_name: String) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = panel_name
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override(&"panel", style)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 12)
	panel.add_child(rows)
	add_child(panel)
	return panel


func _resource_name(resource_id: String) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	var icon: TextureRect = TextureRect.new()
	icon.texture = Icons.texture(resource_id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	box.add_child(icon)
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
