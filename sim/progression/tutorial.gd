class_name Tutorial
extends RefCounted
## First-session objectives (Phase 3, extended in 8D to the Region 1 flow). Derived from simulation
## state only, so there is nothing to save.

## In order. A step is done when its resource has ever been gathered, its building is complete, the
## settlement has reached that many people, or that many Cold Surges have passed.
const STEPS: Array[Dictionary] = [
	{"id": "gather_wood", "resource": "wood"},
	{"id": "build_campfire", "building": "campfire"},
	{"id": "build_shelter", "building": "basic_shelter"},
	{"id": "build_relay", "building": "heat_relay"},
	{"id": "rescue_survivor", "population": 1},
	{"id": "build_lumber_camp", "building": "lumber_camp"},
	{"id": "build_storage", "building": "storage_expansion"},
	{"id": "survive_surge", "surges": 1},
	{"id": "build_geothermal", "building": "geothermal_station"},
	{"id": "build_fishing_station", "building": "fishing_station"},
	{"id": "reclaim_pass", "building": "pass_waystation"},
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
	if step.has("population"):
		return sim.population.get_population() >= int(step["population"])
	if step.has("surges"):
		return sim.cold_surge.completed_count >= int(step["surges"])
	return sim.construction.is_building_complete(step["building"])
