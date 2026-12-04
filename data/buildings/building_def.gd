class_name BuildingDef
extends Resource
## A buildable structure. Amounts in milli-units (1 unit = 1000).

@export var id: String = ""
@export var display_name: String = ""
## Materials to deliver, per resource. Delivery order is free; completion needs all of it.
@export var cost_milli: Dictionary[String, int] = {}
## Extra central storage capacity per resource once complete.
@export var storage_bonus_milli: Dictionary[String, int] = {}
## Heat the finished building gives off, or null.
@export var heat_source: HeatSourceDef
## Radius (metres) of the sheltered interior once complete; 0 = not a shelter.
@export var shelter_radius: float = 0.0
