class_name ToolDef
extends Resource
## A harvesting tool (gathering redesign). Data only; the simulation applies it.

@export var id: String = ""
@export var display_name: String = ""
## Matches GatherNodeDef.harvest_tool: "axe" chops trees, "pickaxe" mines rocks.
@export var kind: String = ""
## Durability removed from a node per swing.
@export var damage: float = 1.0
## Seconds from one swing to the next while the action is held.
@export var swing_seconds: float = 1.0
## A fresh press within this many seconds before the next swing is ready lands a well-timed swing.
@export var timing_window_seconds: float = 0.25
## Damage multiplier of a well-timed swing (never applied to held swings).
@export var timing_damage_multiplier: float = 1.5
## Multiplies the amount of every piece this tool breaks off (1.0 = what the node holds).
@export var yield_multiplier: float = 1.0
