class_name ProfessionDef
extends Resource
## A job settlers do at a building (Phase 8B): what they gather and with which tool kind.

@export var id: String = ""
@export var display_name: String = ""
## Resource the workers bring to storage.
@export var resource_id: String = ""
## Tool kind they harvest with ("axe", "pickaxe"); the starting tool of that kind is used.
@export var tool_kind: String = ""
@export_group("Status label")
## What the worker does at the node ("Chopping").
@export var work_verb: String = ""
## The node it works ("tree").
@export var node_name: String = ""
## What lies on the ground and is carried ("logs").
@export var piece_name: String = ""
