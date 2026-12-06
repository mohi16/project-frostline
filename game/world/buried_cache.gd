class_name BuriedCache
extends Node3D
## A supply cache under the snow. Shows a snow mound until the frost line thaws it, then a crate
## with its contents until collected. Contents and the reveal live in the simulation. The label says
## it is loot to take and, close by, why nothing is being taken (FB-09).

const GROUP: StringName = &"buried_caches"
const REVEAL_POP_SECONDS: float = 0.45
const REVEAL_POP_START: Vector3 = Vector3(0.2, 0.2, 0.2)
## Within this distance the label also reports the player's backpack and why nothing moves.
const STATUS_DISTANCE: float = 4.0

@export var def: BuriedCacheDef
## Stable simulation id, set in the level.
@export var cache_id: String = ""

@onready var _mound: Node3D = %Mound
@onready var _crate: Node3D = %Crate
@onready var _label: Label3D = %Label


func _ready() -> void:
	add_to_group(GROUP)
	var discoveries: ThawDiscoveries = Sim.simulation.discoveries
	discoveries.register_cache(cache_id, def, Vector2(global_position.x, global_position.z))
	discoveries.revealed.connect(_on_revealed)


func _process(_delta: float) -> void:
	var discoveries: ThawDiscoveries = Sim.simulation.discoveries
	var revealed: bool = discoveries.is_revealed(cache_id)
	var resources: Array[String] = discoveries.get_cache_resources(cache_id)
	_mound.visible = not revealed
	_crate.visible = revealed and not resources.is_empty()
	_label.visible = _crate.visible and NearLabel.player_within(self, NearLabel.DEFAULT_DISTANCE)
	if _label.visible:
		var lines: PackedStringArray = [def.display_name.to_upper() + (" - search it" if def.on_surface else " - loot, walk up to take it")]
		for resource_id: String in resources:
			lines.append("%s %d" % [resource_id.capitalize(), floori(discoveries.get_cache_amount(cache_id, resource_id) / float(ResourceLedger.MILLI_PER_UNIT))])
		lines.append(status_line())
		_label.text = "\n".join(lines).strip_edges()


## Close by: the backpack's fill and why nothing is taken; "" farther away.
func status_line() -> String:
	var player: Node3D = get_tree().get_first_node_in_group(&"player")
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	if player == null or interaction == null:
		return ""
	if Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length() > STATUS_DISTANCE:
		return ""
	var ledger: ResourceLedger = Sim.simulation.ledger
	var carried: int = floori(ledger.get_inventory_total(Simulation.PLAYER_INVENTORY) / float(ResourceLedger.MILLI_PER_UNIT))
	var capacity: int = floori(ledger.get_total_capacity(Simulation.PLAYER_INVENTORY) / float(ResourceLedger.MILLI_PER_UNIT))
	if interaction.can_take_from_cache(cache_id):
		return "Backpack %d/%d" % [carried, capacity]
	if carried >= capacity:
		return "Backpack full (%d/%d) - unload at storage, then come back" % [carried, capacity]
	return "No room in storage for this - build or empty storage first"


func _on_revealed(discovery_id: String) -> void:
	if discovery_id != cache_id:
		return
	_crate.scale = REVEAL_POP_START
	create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(_crate, "scale", Vector3.ONE, REVEAL_POP_SECONDS).set_trans(Tween.TRANS_BACK)
