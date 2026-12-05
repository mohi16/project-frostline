class_name GatherNodeDef
extends Resource
## A kind of gatherable world object (tree, rock, forage bush). Amounts in milli-units (1 unit = 1000).

@export var id: String = ""
@export var resource_id: String = ""
## Amount taken per completed gather cycle.
@export var yield_per_cycle_milli: int = 1000
## Amount a full node holds.
@export var capacity_milli: int = 1000
## Regrowth while below capacity, milli-units per minute.
@export var regen_per_minute_milli: int = 0
## Seconds of standing in reach to complete one gather cycle (automatic nodes only).
@export var cycle_seconds: float = 2.0
@export_group("Harvesting")
## Tool kind needed to harvest ("axe", "pickaxe"); "" = gathered automatically by standing near it.
@export var harvest_tool: String = ""
## Damage the node takes before it is fully broken (felled tree, smashed rock).
@export var durability: float = 0.0
## Pieces (logs, fragments) the node's full amount breaks into.
@export var drop_count: int = 1
## true: one piece breaks off each time damage passes another 1/drop_count of durability (rocks).
## false: everything drops at once when durability runs out (trees fall).
@export var drops_progressively: bool = false
