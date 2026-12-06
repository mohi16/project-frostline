class_name Weather
extends RefCounted
## Weather states over time (spec 10). Advances only on fixed ticks, so nothing happens while the
## game is not running. The sequence is seeded and saved, so a loaded game continues it exactly.
##
## Each state lasts a whole number of ticks rolled between its min and max seconds, then changes to
## one of its allowed next states (weighted, and only once the game is old enough for it). States
## with weight 0 (the Cold Surge) are never picked here.
##
## The simulation copies exposure_multiplier() and demand_multiplier() into survival and the heat
## network every tick; nothing else applies weather, so effects are never doubled.

signal weather_changed(state_id: String)

## The state in effect. Read-only outside this class.
var state: WeatherDef

var _hz: int
var _states: Dictionary[String, WeatherDef] = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _elapsed_ticks: int = 0
var _state_ticks: int = 0
var _state_ticks_left: int = 0
var _suspended: Dictionary = {}


func _init(balance: Balance) -> void:
	_hz = balance.sim_tick_rate_hz
	for entry: Variant in balance.weather_states:
		var def: WeatherDef = entry
		_states[def.id] = def
	_rng.seed = balance.weather_seed
	_enter(balance.starting_weather)


## A weather state defined in data (save validation).
func has_state(state_id: String) -> bool:
	return _states.has(state_id)


func exposure_multiplier() -> float:
	return state.exposure_multiplier


func demand_multiplier() -> float:
	return state.demand_multiplier


func elapsed_seconds() -> float:
	return float(_elapsed_ticks) / _hz


## Total length of the current state, ticks (as rolled when it began).
func state_duration_ticks() -> int:
	return _state_ticks


func state_seconds_left() -> float:
	return float(_state_ticks_left) / _hz


## One fixed tick: counts down the current state and moves on when it is over.
func tick() -> void:
	_elapsed_ticks += 1
	if not _suspended.is_empty():
		return
	_state_ticks_left -= 1
	if _state_ticks_left <= 0:
		_enter(_pick_next())


## Temporarily replaces regular weather; its timer and RNG resume after the surge.
## seconds_left is the event clock's countdown, so there is only one surge timer.
func apply_cold_surge(active: bool, seconds_left: float) -> void:
	if active:
		if _suspended.is_empty():
			_suspended = {"state": state.id, "ticks": _state_ticks, "left": _state_ticks_left}
			state = _states["cold_surge"]
			_state_ticks = roundi(state.min_seconds * _hz)
			weather_changed.emit(state.id)
		_state_ticks_left = roundi(seconds_left * _hz)
	elif not _suspended.is_empty():
		state = _states[_suspended["state"]]
		_state_ticks = int(_suspended["ticks"])
		_state_ticks_left = int(_suspended["left"])
		_suspended.clear()
		weather_changed.emit(state.id)


func to_save_data() -> Dictionary:
	return {
		"state": state.id,
		"elapsed_ticks": _elapsed_ticks,
		"state_ticks": _state_ticks,
		"state_ticks_left": _state_ticks_left,
		"suspended": _suspended.duplicate(true),
		# 64-bit values as strings: JSON numbers are exact only up to 2^53 (spec 5.3).
		"rng_seed": str(_rng.seed),
		"rng_state": str(_rng.state),
	}


## SaveFormat.validate checks the data first (Phase 10). An unknown state id keeps the current state.
func load_save_data(data: Dictionary) -> void:
	state = _states.get(str(data.get("state", state.id)), state)
	_elapsed_ticks = int(data.get("elapsed_ticks", _elapsed_ticks))
	_state_ticks = int(data.get("state_ticks", _state_ticks))
	_state_ticks_left = int(data.get("state_ticks_left", _state_ticks_left))
	_suspended.clear()
	var suspended: Dictionary = data.get("suspended", {})
	if not suspended.is_empty():
		# JSON returns floats: restore integer tick counters just like the active state.
		_suspended = {"state": str(suspended["state"]), "ticks": int(suspended["ticks"]), "left": int(suspended["left"])}
	_rng.seed = str(data.get("rng_seed", str(_rng.seed))).to_int()
	_rng.state = str(data.get("rng_state", str(_rng.state))).to_int()


func _pick_next() -> WeatherDef:
	var candidates: Array[WeatherDef] = []
	var total: int = 0
	for id: String in _sorted_ids():
		var candidate: WeatherDef = _states[id]
		var allowed: bool = state.next_states.is_empty() or state.next_states.has(id)
		if allowed and candidate != state and candidate.weight > 0 and elapsed_seconds() >= candidate.allowed_after_seconds:
			candidates.append(candidate)
			total += candidate.weight
	if total == 0:
		return state
	var roll: int = _rng.randi_range(1, total)
	for candidate: WeatherDef in candidates:
		roll -= candidate.weight
		if roll <= 0:
			return candidate
	return state


func _enter(next: WeatherDef) -> void:
	state = next
	_state_ticks = _rng.randi_range(roundi(next.min_seconds * _hz), roundi(next.max_seconds * _hz))
	_state_ticks_left = _state_ticks
	weather_changed.emit(next.id)


func _sorted_ids() -> Array[String]:
	var ids: Array[String] = Array(_states.keys(), TYPE_STRING, &"", null)
	ids.sort()
	return ids
