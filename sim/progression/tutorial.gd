class_name Tutorial
extends RefCounted
## First-session objectives (Phase 3). Derived from simulation state only, so there is nothing to save.

## In order. A step is done when its resource has ever been gathered or its building is complete.
const STEPS: Array[Dictionary] = [
	{"id": "gather_wood", "resource": "wood"},
	{"id": "build_campfire", "building": "campfire"},
	{"id": "build_shelter", "building": "basic_shelter"},
	{"id": "build_storage", "building": "storage_expansion"},
	{"id": "build_geothermal", "building": "geothermal_station"},
]


## Id of the first unfinished step, or "" when every step is done.
static func current_step(sim: Simulation) -> String:
	for step: Dictionary in STEPS:
		if not _is_done(sim, step):
			return step["id"]
	return ""


static func _is_done(sim: Simulation, step: Dictionary) -> bool:
	if step.has("resource"):
		return sim.ledger.total_produced.get(step["resource"], 0) > 0
	return sim.construction.is_building_complete(step["building"])
