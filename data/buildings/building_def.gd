class_name BuildingDef
extends Resource
## A buildable structure. Amounts in milli-units (1 unit = 1000).

@export var id: String = ""
@export var display_name: String = ""
## One short line on the plot saying what the building is for (playtest 1).
@export var purpose: String = ""
## Materials to deliver, per resource. Delivery order is free; completion needs all of it.
@export var cost_milli: Dictionary[String, int] = {}
## Extra central storage capacity per resource once complete.
@export var storage_bonus_milli: Dictionary[String, int] = {}
## Heat the finished building gives off, or null.
@export var heat_source: HeatSourceDef
## Radius (metres) of the sheltered interior once complete; 0 = not a shelter.
@export var shelter_radius: float = 0.0
## Heat units the finished building needs while inside the frost line (spec 13); 0 = none.
@export var heat_demand: float = 0.0
## Who gets heat first when supply is short (spec 11): 0 residential, 1 food, 2 other production.
@export var heat_priority: int = 2
## Workers the finished building employs (Phase 8B), their job and how far from the building they
## look for work (metres).
@export var worker_slots: int = 0
@export var profession: ProfessionDef
@export var work_radius: float = 0.0
## Settlers the finished building houses (spec 13: basic shelter 2); 0 = none.
@export var housing: int = 0
## Heated radius (metres) of a heat relay; 0 = not a relay. Upkeep scales with it (Balance).
@export var relay_radius: float = 0.0
@export_group("Processing")
## P3B: stored resource the building turns into process_output while its workers work ("" = none).
@export var process_input: String = ""
@export var process_output: String = ""
## Input milli-units used per output milli-unit.
@export var process_input_per_output: int = 1
## Output per minute for each working worker at normal productivity (weather, food and surge recovery
## scale it), milli-units.
@export var process_per_worker_minute_milli: int = 0
