extends GutTest
## Phase 7A: the headless economy simulation (spec 15 step 1) is deterministic, keeps every
## transaction invariant each tick through the first Cold Surge, and the debug overlay shows the
## spec 15 lines. Phase 9A: every archetype (spec 15 step 2) keeps the invariants, nobody dies, and the
## summary carries the step 2 measurements and warnings. Runs print their summaries for the log.

const SHORT_SECONDS: float = 180.0
const FIRST_SURGE_END_SECONDS: float = 780.0


func test_same_policy_same_result() -> void:
	var first: HeadlessRun = _run(HeadlessRun.Policy.PREPARES, SHORT_SECONDS)
	var second: HeadlessRun = _run(HeadlessRun.Policy.PREPARES, SHORT_SECONDS)
	assert_eq(JSON.stringify(first.summary), JSON.stringify(second.summary))
	assert_eq(JSON.stringify(first.samples), JSON.stringify(second.samples))
	assert_eq(first.samples.size(), roundi(SHORT_SECONDS / HeadlessRun.SAMPLE_SECONDS))


func test_prepared_player_through_the_first_surge_keeps_every_invariant() -> void:
	var run: HeadlessRun = _run(HeadlessRun.Policy.PREPARES, FIRST_SURGE_END_SECONDS)
	_report(run)
	assert_eq(run.violations, [] as Array[String])
	assert_eq(run.summary["deaths"], 0)
	assert_between(run.summary["first_resource_s"], 0.0, 10.0, "first resource < 10 s")
	assert_between(run.summary["completed_s"].get("bld_campfire", INF), 0.0, 60.0, "first construction < 1 min")
	assert_true(run.summary["surge"].has("ended_s"), "the first surge came and went")


func test_player_ignoring_the_warning_keeps_every_invariant() -> void:
	var run: HeadlessRun = _run(HeadlessRun.Policy.IGNORES_WARNING, FIRST_SURGE_END_SECONDS)
	_report(run)
	assert_eq(run.violations, [] as Array[String])
	assert_eq(run.summary["deaths"], 0)


func test_every_archetype_keeps_every_invariant_and_reports_step_2_measurements() -> void:
	for policy: HeadlessRun.Policy in [HeadlessRun.Policy.CASUAL, HeadlessRun.Policy.IGNORES_HEATING, HeadlessRun.Policy.STOCKPILES,
			HeadlessRun.Policy.AUTOMATION_HEAVY, HeadlessRun.Policy.OVER_RECRUITS]:
		var run: HeadlessRun = _run(policy, FIRST_SURGE_END_SECONDS)
		_report(run)
		var name: String = run.summary["policy"]
		assert_eq(run.violations, [] as Array[String], name)
		assert_eq(run.summary["deaths"], 0, name + ": the stove keeps everyone alive (no death spirals)")
		for key: String in ["storage", "heat_shortage_share", "food_shortage_share", "worker_utilization", "warnings", "first_survivor_s"]:
			assert_true(run.summary.has(key), name + " reports " + key)
		for resource_id: String in HeadlessRun.RESOURCES:
			var stats: Dictionary = run.summary["storage"][resource_id]
			assert_between(float(stats["zero_share"]) + float(stats["full_share"]), 0.0, 1.0, name + " " + resource_id)
	assert_eq(HeadlessRun.policy_named("stockpiles"), HeadlessRun.Policy.STOCKPILES)
	assert_eq(HeadlessRun.policy_named("nonsense"), HeadlessRun.Policy.PREPARES)


func test_debug_overlay_shows_the_spec_lines() -> void:
	var sim: Simulation = Simulation.new(Sim.balance)
	sim.ledger.produce(Simulation.STORAGE, "wood", 4000)
	sim.tick()
	var text: String = DebugOverlay.text_for(sim, Sim.balance)
	for expected: String in ["Wood", "Stone", "Food", "prod", "build", "heat", "net", "Heat", "Fuel", "Surge", "Player"]:
		assert_string_contains(text, expected)
	assert_string_contains(text, "+4.0", "the stocked wood shows as production")


func _run(policy: HeadlessRun.Policy, seconds: float) -> HeadlessRun:
	var run: HeadlessRun = HeadlessRun.new()
	run.setup(self, policy)
	run.run(seconds)
	run.teardown()
	return run


func _report(run: HeadlessRun) -> void:
	var line: String = "HEADLESS %s: %s" % [run.summary["policy"], JSON.stringify(run.summary)]
	print(line)
	gut.p(line)
