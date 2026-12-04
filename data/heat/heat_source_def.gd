class_name HeatSourceDef
extends Resource
## A heat source (spec 9, 11). Warms the player nearby and, if it has capacity, feeds the heat network.

@export var id: String = ""
## Within this horizontal distance (metres) the player is "near a heat source": fast recovery.
@export var near_radius: float = 3.0
## Radius (metres) of the heated zone this source holds while lit: its part of the frost line. 0 = none.
@export var heated_radius: float = 0.0
## Heat units this source can supply at most. 0 = personal warm spot only, not part of the network.
@export var capacity: float = 0.0
## Resource burned as fuel, or "" for a source that needs none (geothermal).
@export var fuel_resource_id: String = ""
## Fuel burned per heat unit of actual output per minute, milli-units (1.5 wood = 1500).
@export var fuel_per_heat_per_minute_milli: int = 0
