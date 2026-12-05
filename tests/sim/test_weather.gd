extends GutTest
## Phase 6A: deterministic weather states, transitions, durations, save/load, and how weather reaches
## player exposure and heat demand (once, through Simulation).

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const CAMPFIRE: BuildingDef = preload("res://data/buildings/campfire.tres")
const SHELTER: BuildingDef = preload("res://data/buildings/basic_shelter.tres")
const WINTER_COAT: ClothingDef = preload("res://data/clothing/winter_coat.tres")
const Zone = PlayerSurvival.Zone
const HZ: int = 10
const LONG_RUN_TICKS: int = 4 * 3600 * HZ

var _sim: Simulation


func before_each() -> void:
	_sim = Simulation.new(BALANCE)


func test_new_game_starts_in_normal_snowfall() -> void:
	assert_eq(_sim.weather.state.id, "normal_snow")
	assert_eq(_sim.survival.weather_multiplier, 1.0)
	assert_eq(_sim.heat.demand_multiplier, 1.0)


func test_same_seed_same_sequence() -> void:
	var a: Weather = Weather.new(BALANCE)
	var b: Weather = Weather.new(BALANCE)
	for i: int in LONG_RUN_TICKS:
		a.tick()
		b.tick()
		if a.state.id != b.state.id or a.state_seconds_left() != b.state_seconds_left():
			fail_test("sequences diverged at tick %d" % i)
			return
	pass_test("4 hours of weather identical")


func test_different_seed_different_sequence() -> void:
	var other_balance: Balance = BALANCE.duplicate()
	other_balance.weather_seed = BALANCE.weather_seed + 1
	var a: Weather = Weather.new(BALANCE)
	var b: Weather = Weather.new(other_balance)
	var differs: bool = false
	for i: int in LONG_RUN_TICKS:
		a.tick()
		b.tick()
		differs = differs or a.state.id != b.state.id
	assert_true(differs)


func test_states_last_exactly_their_rolled_duration_within_bounds() -> void:
	var weather: Weather = Weather.new(BALANCE)
	var changes: Array[int] = []
	weather.weather_changed.connect(func(_id: String) -> void: changes.append(0))
	var entered_at: int = 0
	var expected: int = weather.state_duration_ticks()
	var current: String = weather.state.id
	var checked: int = 0
	for i: int in LONG_RUN_TICKS:
		weather.tick()
		if not changes.is_empty():
			changes.clear()
			var run: int = i + 1 - entered_at
			assert_eq(run, expected, "%s lasted exactly its rolled duration" % current)
			var def: WeatherDef = _def(current)
			assert_between(run, roundi(def.min_seconds * HZ), roundi(def.max_seconds * HZ), current)
			checked += 1
			entered_at = i + 1
			expected = weather.state_duration_ticks()
			current = weather.state.id
	assert_gt(checked, 50, "many state changes observed")


func test_transitions_follow_the_rules() -> void:
	var weather: Weather = Weather.new(BALANCE)
	var previous: String = weather.state.id
	var seen: Dictionary[String, bool] = {}
	for i: int in LONG_RUN_TICKS:
		weather.tick()
		var current: String = weather.state.id
		seen[current] = true
		if current != previous:
			var from: WeatherDef = _def(previous)
			assert_true(from.next_states.is_empty() or from.next_states.has(current), "%s -> %s allowed" % [previous, current])
			assert_gte(weather.elapsed_seconds(), _def(current).allowed_after_seconds, "%s not before its time" % current)
			previous = current
	assert_false(seen.has("cold_surge"), "the Cold Surge is never picked at random")
	for id: String in ["clear", "normal_snow", "heavy_snow", "blizzard"]:
		assert_true(seen.has(id), id + " occurs")


func test_no_heavy_weather_in_the_first_minutes() -> void:
	var weather: Weather = Weather.new(BALANCE)
	for i: int in 300 * HZ - 1:
		weather.tick()
		assert_true(weather.state.id == "normal_snow" or weather.state.id == "clear")


func test_save_and_load_continue_the_same_weather() -> void:
	for i: int in 1234 * HZ:
		_sim.tick()
	var restored: Simulation = Simulation.new(BALANCE)
	restored.load_save_data(JSON.parse_string(JSON.stringify(_sim.to_save_data())))
	assert_eq(restored.weather.state.id, _sim.weather.state.id)
	assert_eq(restored.survival.weather_multiplier, _sim.survival.weather_multiplier, "applied on load")
	for i: int in 3600 * HZ:
		_sim.weather.tick()
		restored.weather.tick()
		if restored.weather.state.id != _sim.weather.state.id or restored.weather.state_seconds_left() != _sim.weather.state_seconds_left():
			fail_test("diverged %d ticks after load" % i)
			return
	pass_test("an hour after load still identical")


func test_heat_demand_follows_weather_once() -> void:
	_sim.ledger.produce(Simulation.STORAGE, "wood", 10000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_build("home", SHELTER, Vector2(2, 0))
	for id: String in ["clear", "normal_snow", "heavy_snow", "blizzard", "cold_surge"]:
		_force(id)
		_sim.heat.refresh()
		assert_almost_eq(_sim.heat.demand, SHELTER.heat_demand * _def(id).demand_multiplier, 0.0001, id)


func test_warmth_loss_follows_weather_once() -> void:
	_sim.survival.report(Zone.EXPOSED, Vector3.ZERO)
	for id: String in ["clear", "normal_snow", "heavy_snow", "blizzard", "cold_surge"]:
		_force(id)
		assert_almost_eq(_sim.survival.warmth_rate(), -_def(id).exposure_multiplier, 0.0001, id)
	_sim.survival.equip(WINTER_COAT)
	_force("blizzard")
	assert_almost_eq(_sim.survival.warmth_rate(), -2.5 * 0.8, 0.0001, "coat and weather each counted once")


func test_blizzard_empties_warmth_in_forty_seconds() -> void:
	_force("blizzard")
	_sim.survival.report(Zone.EXPOSED, Vector3.ZERO)
	var ticks: int = 0
	while _sim.survival.warmth > 0.0 and ticks < 10000:
		_sim.survival.tick()
		ticks += 1
	assert_almost_eq(ticks / float(HZ), 40.0, 0.2, "spec 9: blizzard ~40 s")


func test_weather_slows_snow_thaw_and_roads_once_and_load_restores_it() -> void:
	_sim.ledger.produce(Simulation.STORAGE, "wood", 30000)
	_build("fire", CAMPFIRE, Vector2.ZERO)
	_sim.discoveries.register_road_segment("road", Vector2(-6, 0), Vector2(6, 0))
	for i: int in ceili((BALANCE.thaw_seconds + 0.2) * HZ):
		_sim.heat.tick()
		_sim.discoveries.tick(_sim.heat)
	for id: String in ["clear", "normal_snow", "heavy_snow", "blizzard", "cold_surge"]:
		_force(id)
		var wind: float = _def(id).movement_multiplier
		assert_almost_eq(_sim.movement_multiplier(Vector2(30, 0)), BALANCE.snow_speed_multiplier * wind, 0.0001, id + " snow")
		assert_almost_eq(_sim.movement_multiplier(Vector2(2, 3)), BALANCE.thawed_speed_multiplier * wind, 0.0001, id + " thaw")
		assert_almost_eq(_sim.movement_multiplier(Vector2(2, 0)), BALANCE.path_speed_multiplier * wind, 0.0001, id + " road")


func test_recovery_is_not_slowed_by_weather() -> void:
	_force("blizzard")
	_sim.survival.warmth = 0.0
	_sim.survival.report(Zone.NEAR_SOURCE, Vector3.ZERO)
	for i: int in 5 * HZ:
		_sim.survival.tick()
	assert_almost_eq(_sim.survival.warmth, 40.0, 0.01, "+8/s by a fire in any weather")


## Puts the weather into a state through a full save round trip (no test-only API) and applies it.
func _force(id: String) -> void:
	var data: Dictionary = _sim.to_save_data()
	data["weather"]["state"] = id
	_sim.load_save_data(data)


func _def(id: String) -> WeatherDef:
	for entry: Variant in BALANCE.weather_states:
		var def: WeatherDef = entry
		if def.id == id:
			return def
	return null


func _build(site_id: String, def: BuildingDef, position: Vector2) -> void:
	_sim.construction.register_site(site_id, def)
	_sim.heat.register_site(site_id, def, position)
	_sim.construction.start_site(site_id)
	for resource_id: String in def.cost_milli:
		# In backpack-sized loads: costs can exceed what the player carries at once.
		var remaining: int = def.cost_milli[resource_id]
		while remaining > 0:
			var load: int = mini(remaining, BALANCE.backpack_capacity_milli)
			_sim.ledger.produce(Simulation.PLAYER_INVENTORY, resource_id, load)
			_sim.construction.deliver(site_id, Simulation.PLAYER_INVENTORY, resource_id, load)
			remaining -= load
