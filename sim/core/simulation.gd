class_name Simulation
extends RefCounted
## Root of the deterministic simulation. Plain data, no scene/input/render access (spec 16.2).

signal ticked(tick_index: int)

## Number of fixed ticks processed since the game started.
var tick_count: int = 0


## Advances the simulation by exactly one fixed tick. Systems are added here in later phases.
func tick() -> void:
	tick_count += 1
	ticked.emit(tick_count)


func to_save_data() -> Dictionary:
	return {"tick_count": tick_count}


func load_save_data(data: Dictionary) -> void:
	# JSON returns numbers as floats; convert explicitly (spec 5.3).
	tick_count = int(data.get("tick_count", 0))
