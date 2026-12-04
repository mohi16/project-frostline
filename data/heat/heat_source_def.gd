class_name HeatSourceDef
extends Resource
## Warmth a heat source gives the player (spec 9). Fuel and heat capacity arrive with the heat network (Phase 5A).

@export var id: String = ""
## Within this horizontal distance (metres) the player is "near a heat source": fast recovery.
@export var near_radius: float = 3.0
## Within this distance the player is in a heated zone: slow recovery. 0 = no heated zone.
@export var heated_radius: float = 0.0
