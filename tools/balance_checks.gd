class_name BalanceChecks
extends RefCounted
## Balance sanity checks (spec 14: Phase 7, and from Phase 9 the survivor and worker milestones) and
## the Region 1 pacing table, measured with the headless runner. Shared by tools/balance_report.tscn (tuning) and tests/game/test_balance_checks.gd.

## Start through the first surge (13:00) plus the 3-minute recovery window, which also covers the
## geothermal milestone (10-15 min).
const RUN_SECONDS: float = 960.0
const ROUND_TRIPS: int = 3
## Spec 14: no early building needs more than ~2 minutes of identical manual gathering.
const MAX_GATHER_MINUTES: float = 2.0
## Spec 14: pre-geothermal heating costs 15-30% of early wood income.
const HEATING_SHARE_MIN: float = 0.15
const HEATING_SHARE_MAX: float = 0.30
## Spec 14: an unprepared player recovers to pre-surge production within 3 minutes.
const MAX_RECOVERY_SECONDS: float = 180.0
const EARLY_BUILDINGS: Array[String] = [
	"res://data/buildings/campfire.tres", "res://data/buildings/basic_shelter.tres",
	"res://data/buildings/storage_expansion.tres", "res://data/buildings/heat_relay.tres",
	"res://data/buildings/geothermal_station.tres",
]
## Humans are expected 1.3-1.5x slower than the scripted player (7B estimate, checked at the
## playtest gate); player-paced milestones are checked at the midpoint.
const HUMAN_SLOWDOWN: float = 1.4
## Milestones the player's speed decides (the others are scheduled or follow the first surge).
const PLAYER_PACED: Array[String] = ["first_resource_s", "first_construction_s", "warm_shelter_s", "first_cache_s",
	"first_survivor_s", "first_worker_s"]
## Spec 14 pacing targets, seconds [min, max].
const PACING: Dictionary = {
	"first_resource_s": [0.0, 10.0],
	"first_construction_s": [0.0, 60.0],
	"warm_shelter_s": [120.0, 180.0],
	"first_cache_s": [180.0, 300.0],
	"first_survivor_s": [240.0, 360.0],
	"first_worker_s": [360.0, 540.0],
	"surge_warning_s": [400.0, 440.0],
	"first_surge_s": [580.0, 620.0],
	"geothermal_s": [600.0, 900.0],
}


## Runs everything (about 90 s of real time) and returns the measurements and check results.
static func evaluate(parent: Node) -> Dictionary:
	var rates: Dictionary = {}
	for resource_id: String in ["wood", "stone"]:
		var probe: HeadlessRun = HeadlessRun.new()
		probe.setup(parent, HeadlessRun.Policy.PREPARES)
		rates[resource_id] = probe.measure_round_trips(resource_id, ROUND_TRIPS)
		probe.teardown()
	var prepared: HeadlessRun = _play(parent, HeadlessRun.Policy.PREPARES)
	var ignoring: HeadlessRun = _play(parent, HeadlessRun.Policy.IGNORES_WARNING)
	var result: Dictionary = {"rates": rates, "prepared": prepared.summary, "ignoring": ignoring.summary}
	result["gather_minutes"] = _gather_minutes(rates)
	result["heating_share"] = _heating_share(prepared.summary)
	result["pacing"] = _pacing(prepared.summary)
	return result


## Worst identical-gathering time over the early buildings, minutes, per "building/resource".
static func _gather_minutes(rates: Dictionary) -> Dictionary:
	var minutes: Dictionary = {}
	for path: String in EARLY_BUILDINGS:
		var def: BuildingDef = load(path)
		for resource_id: String in def.cost_milli:
			var rate: float = float(rates[resource_id]["units_per_minute"])
			minutes["%s/%s" % [def.id, resource_id]] = snappedf(def.cost_milli[resource_id] / float(ResourceLedger.MILLI_PER_UNIT) / rate, 0.01)
	return minutes


static func _heating_share(summary: Dictionary) -> float:
	var snapshot: Dictionary = summary["pre_geothermal"]
	var produced: int = snapshot["wood_produced"]
	return snappedf(float(snapshot["wood_heating"]) / produced, 0.001) if produced > 0 else 0.0


static func _pacing(summary: Dictionary) -> Dictionary:
	var completed: Dictionary = summary["completed_s"]
	var surge: Dictionary = summary["surge"]
	return {
		"first_resource_s": summary["first_resource_s"],
		"first_construction_s": completed.get("bld_campfire", -1.0),
		"warm_shelter_s": summary["warm_shelter_s"],
		"first_cache_s": summary["first_cache_s"],
		"first_survivor_s": summary["first_survivor_s"],
		"first_worker_s": summary["first_worker_s"],
		"surge_warning_s": surge.get("warned_s", -1.0),
		"first_surge_s": surge.get("started_s", -1.0),
		"geothermal_s": completed.get("bld_geothermal", -1.0),
	}


static func _play(parent: Node, policy: HeadlessRun.Policy) -> HeadlessRun:
	var run: HeadlessRun = HeadlessRun.new()
	run.setup(parent, policy)
	run.run(RUN_SECONDS)
	run.teardown()
	return run
