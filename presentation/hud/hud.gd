extends CanvasLayer
## Minimal HUD: storage, backpack fill and a clear message when something is full. Read-only.

const PLAYER: String = Simulation.PLAYER_INVENTORY
const NORMAL_COLOR: Color = Color(0.95, 0.97, 1.0)
const FULL_COLOR: Color = Color(1.0, 0.62, 0.2)
const BLOCKED_COLOR: Color = Color(1.0, 0.35, 0.3)
## Pulse speed of the status message, radians per second.
const PULSE_SPEED: float = 6.0
const PULSE_MIN_ALPHA: float = 0.55
const OBJECTIVES: Dictionary[String, String] = {
	"gather_wood": "Goal: walk up to a tree to gather wood",
	"build_campfire": "Goal: bring wood to the campfire plot",
	"build_shelter": "Goal: build the shelter",
	"build_storage": "Goal: expand your storage",
	"": "Campsite established!",
}

@onready var _storage_label: Label = %StorageLabel
@onready var _backpack_label: Label = %BackpackLabel
@onready var _backpack_bar: ProgressBar = %BackpackBar
@onready var _status_label: Label = %StatusLabel
@onready var _objective_label: Label = %ObjectiveLabel
@onready var _blocked_label: Label = %BlockedLabel


func _ready() -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	ledger.changed.connect(_on_ledger_changed)
	ledger.capacity_changed.connect(_refresh.unbind(1))
	Sim.simulation.construction.site_completed.connect(_refresh.unbind(1))
	_refresh()


func _process(_delta: float) -> void:
	_refresh_blocked()
	var wave: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * PULSE_SPEED)
	_status_label.modulate.a = lerpf(PULSE_MIN_ALPHA, 1.0, wave)


func _on_ledger_changed(_inventory_id: String, _resource_id: String, _amount: int) -> void:
	_refresh()


func _refresh() -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	var parts: PackedStringArray = []
	for resource_id: String in Sim.balance.storage_capacity_milli:
		parts.append("%s %s/%s" % [resource_id.capitalize(), _units(ledger.get_amount(Simulation.STORAGE, resource_id)), _units(ledger.get_capacity(Simulation.STORAGE, resource_id))])
	_storage_label.text = "   ".join(parts)
	var carried: int = ledger.get_inventory_total(PLAYER)
	var capacity: int = ledger.get_total_capacity(PLAYER)
	var full: bool = carried >= capacity
	_backpack_label.text = "Backpack %s/%s" % [_units(carried), _units(capacity)]
	_backpack_bar.max_value = capacity
	_backpack_bar.value = carried
	_backpack_bar.modulate = FULL_COLOR if full else NORMAL_COLOR
	var blocked: Array[String] = []
	var construction: ConstructionLedger = Sim.simulation.construction
	for resource_id: String in ledger.get_resources(PLAYER):
		var excess: bool = ledger.get_amount(PLAYER, resource_id) > construction.get_outstanding(resource_id)
		if excess and ledger.get_free_capacity(Simulation.STORAGE, resource_id) == 0:
			blocked.append(resource_id.capitalize())
	if not blocked.is_empty():
		_status_label.text = "Storage full: %s" % ", ".join(blocked)
		_status_label.self_modulate = BLOCKED_COLOR
	elif full:
		_status_label.text = "Backpack full - unload at storage or a building plot"
		_status_label.self_modulate = FULL_COLOR
	else:
		_status_label.text = ""
	_objective_label.text = OBJECTIVES.get(Tutorial.current_step(Sim.simulation), "")


# Polled: the player's interaction state is not a simulation event.
func _refresh_blocked() -> void:
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	var resource_id: String = interaction.blocked_resource if interaction != null else ""
	_blocked_label.text = "" if resource_id.is_empty() else "%s storage is full - nowhere to put more" % resource_id.capitalize()


# Whole units for display; partial units are never shown as progress the player cannot use.
func _units(milli: int) -> String:
	return str(floori(milli / float(ResourceLedger.MILLI_PER_UNIT)))
