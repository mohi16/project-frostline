class_name ProfessionDef
extends Resource
## A job settlers do at a building (Phase 8B): what they gather and with which tool kind.

@export var id: String = ""
@export var display_name: String = ""
## Resource the workers bring to storage.
@export var resource_id: String = ""
## Tool kind they harvest with ("axe", "pickaxe"); the starting tool of that kind is used.
@export var tool_kind: String = ""
