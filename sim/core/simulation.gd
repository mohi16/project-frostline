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
var construction: ConstructionLedger = ConstructionLedger.new(ledger)
var survival: PlayerSurvival
var heat: HeatNetwork


func _init(balance: Balance) -> void:
	resource_nodes = ResourceNodes.new(balance.sim_tick_rate_hz)
	survival = PlayerSurvival.new(balance, ledger)
	heat = HeatNetwork.new(balance, ledger, construction)
	ledger.add_inventory(PLAYER_INVENTORY, {}, balance.backpack_capacity_milli)
	ledger.add_inventory(STORAGE, balance.storage_capacity_milli, ResourceLedger.NO_LIMIT, balance.starting_storage_milli)
	construction.site_completed.connect(_on_site_completed)


## Advances the simulation by exactly one fixed tick.
func tick() -> void:
	tick_count += 1
	resource_nodes.tick()
	heat.tick()
	survival.tick()
	ticked.emit(tick_count)


func to_save_data() -> Dictionary:
	return {
		"tick_count": tick_count,
		"ledger": ledger.to_save_data(),
		"resource_nodes": resource_nodes.to_save_data(),
		"construction": construction.to_save_data(),
		"survival": survival.to_save_data(),
		"heat": heat.to_save_data(),
	}


func load_save_data(data: Dictionary) -> void:
	# JSON returns numbers as floats; convert explicitly (spec 5.3).
	tick_count = int(data.get("tick_count", 0))
	ledger.load_save_data(data.get("ledger", {}))
	resource_nodes.load_save_data(data.get("resource_nodes", {}))
	construction.load_save_data(data.get("construction", {}))
	survival.load_save_data(data.get("survival", {}))
	heat.load_save_data(data.get("heat", {}))


func _on_site_completed(site_id: String) -> void:
	var bonus: Dictionary[String, int] = construction.get_def(site_id).storage_bonus_milli
	for resource_id: String in bonus:
		ledger.add_capacity(STORAGE, resource_id, bonus[resource_id])
