class_name ColdZone
extends Node3D
## P3 region condition: an area where exposure drains warmth faster (the simulation applies it).
## Level data: registered with the player's survival; the effect shows in the warmth line of the HUD.

@export var zone_id: String = ""
@export var radius: float = 9.0
## Exposure multiplier inside (3 = warmth lasts a third as long).
@export var multiplier: float = 3.0


func _ready() -> void:
	Sim.simulation.survival.register_cold_zone(zone_id, Vector2(global_position.x, global_position.z), radius, multiplier)
