class_name Simulation
extends RefCounted
## Root of the deterministic simulation. Plain data, no scene/input/render access (spec 16.2).

signal ticked(tick_index: int)

const PLAYER_INVENTORY: String = "player"
const STORAGE: String = "storage"

## Number of fixed ticks processed since the game started.
var tick_count: int = 0
var ledger: ResourceLedger = ResourceLedger.new()
var resource_nodes: ResourceNodes


func _init(balance: Balance) -> void:
	resource_nodes = ResourceNodes.new(balance.sim_tick_rate_hz)
	ledger.add_inventory(PLAYER_INVENTORY, {}, balance.backpack_capacity_milli)
	ledger.add_inventory(STORAGE, balance.storage_capacity_milli, ResourceLedger.NO_LIMIT, balance.starting_storage_milli)


## Advances the simulation by exactly one fixed tick.
func tick() -> void:
	tick_count += 1
	resource_nodes.tick()
	ticked.emit(tick_count)


func to_save_data() -> Dictionary:
	return {
		"tick_count": tick_count,
		"ledger": ledger.to_save_data(),
		"resource_nodes": resource_nodes.to_save_data(),
	}


func load_save_data(data: Dictionary) -> void:
	# JSON returns numbers as floats; convert explicitly (spec 5.3).
	tick_count = int(data.get("tick_count", 0))
	ledger.load_save_data(data.get("ledger", {}))
	resource_nodes.load_save_data(data.get("resource_nodes", {}))
