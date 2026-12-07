extends GutTest
## Spec 14 balance sanity checks mandatory by Phase 7, measured once with the headless runner
## (tools/balance_checks.gd): an efficient manual player from a new game through the first Cold
## Surge and its recovery window. The fifth Phase 4 check (unheated warmth 90-120 s) lives in
## tests/sim/test_player_survival.gd.
## The scripted player is the fast end of real play: pacing asserts its times as upper bounds, and
## player-paced milestones scaled to human speed (BalanceChecks.HUMAN_SLOWDOWN) inside the spec
## windows. Real human pacing is checked at the Phase 7 playtest gate (docs/PLAYTEST.md).

var _result: Dictionary


func before_all() -> void:
	_result = BalanceChecks.evaluate(self)
	var line: String = "BALANCE " + JSON.stringify(_result)
	print(line)
	gut.p(line)


func test_no_early_building_needs_more_than_two_minutes_of_identical_gathering() -> void:
	var minutes: Dictionary = _result["gather_minutes"]
	for key: String in minutes:
		assert_lte(float(minutes[key]), BalanceChecks.MAX_GATHER_MINUTES, key)


func test_pre_geothermal_heating_costs_15_to_30_percent_of_wood_income() -> void:
	assert_between(float(_result["heating_share"]), BalanceChecks.HEATING_SHARE_MIN, BalanceChecks.HEATING_SHARE_MAX)


func test_prepared_player_survives_the_first_surge_with_no_paused_buildings() -> void:
	var prepared: Dictionary = _result["prepared"]
	assert_eq(prepared["surge"]["frozen_buildings"], [], "no building froze")
	assert_eq(prepared["deaths"], 0)
	assert_eq(prepared["invariant_violations"], 0)


func test_player_who_ignores_the_warning_recovers_within_three_minutes() -> void:
	var ignoring: Dictionary = _result["ignoring"]
	var surge: Dictionary = ignoring["surge"]
	assert_false(surge["frozen_buildings"].is_empty() and surge["lost_zones"].is_empty(),
		"ignoring the warning costs something (real preparation pressure)")
	assert_between(float(ignoring["surge_recovery_s"]), 0.0, BalanceChecks.MAX_RECOVERY_SECONDS,
		"back to what worked when the surge was announced")
	assert_eq(ignoring["deaths"], 0)
	assert_eq(ignoring["invariant_violations"], 0)


func test_pacing_of_an_efficient_player_fits_the_spec_windows() -> void:
	var pacing: Dictionary = _result["pacing"]
	for key: String in BalanceChecks.PACING:
		var window: Array = BalanceChecks.PACING[key]
		var value: float = float(pacing[key])
		assert_gte(value, 0.0, key + " reached")
		assert_lte(value, float(window[1]), key + " not later than the spec window")
	# Player-paced milestones at human speed fall inside the window on both sides.
	for key: String in BalanceChecks.PLAYER_PACED:
		var window: Array = BalanceChecks.PACING[key]
		var human: float = float(pacing[key]) * BalanceChecks.HUMAN_SLOWDOWN
		assert_between(human, float(window[0]), float(window[1]), key + " at human speed")
	# P4: no clock gate any more; the regulator search opens with the storage expansion, so the
	# station still follows the first surge for a player who prepares for it.
	for key: String in ["surge_warning_s", "first_surge_s", "geothermal_s"]:
		assert_gte(float(pacing[key]), float(BalanceChecks.PACING[key][0]), key + " not earlier than the spec window")
