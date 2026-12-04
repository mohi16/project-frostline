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
## Seconds of standing in reach to complete one gather cycle.
@export var cycle_seconds: float = 2.0
