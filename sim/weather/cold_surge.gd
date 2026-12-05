class_name ColdSurge
extends RefCounted
## Fixed-tick surge schedule and recovery record. No offline time and no resource destruction.

signal warned()
signal started()
signal ended()

var active: bool = false
var warning: bool = false
var completed_count: int = 0
## Building IDs whose ground froze during the current or most recent surge.
var affected_buildings: Array[String] = []
## Zones whose thawed ground began refreezing, even if they contain no buildings.
var affected_zones: Array[String] = []

var _balance: Balance
var _elapsed_ticks: int = 0
var _next_start_tick: int
var _end_tick: int = 0
var _chilled_ticks: int = 0
var _warning_sent: bool = false


func _init(balance: Balance) -> void:
	_balance = balance
	_next_start_tick = roundi(balance.first_cold_surge_seconds * balance.sim_tick_rate_hz)


## Advance the event clock by one tick, before weather and heat run.
func tick() -> void:
	_elapsed_ticks += 1
	_chilled_ticks = maxi(_chilled_ticks - 1, 0)
	if active and _elapsed_ticks >= _end_tick:
		active = false
		completed_count += 1
		if not affected_buildings.is_empty():
			_chilled_ticks = roundi(_balance.chilled_seconds * _balance.sim_tick_rate_hz)
		_next_start_tick += roundi(_balance.cold_surge_interval_seconds * _balance.sim_tick_rate_hz)
		_warning_sent = false
		ended.emit()
	if not active and _elapsed_ticks >= _next_start_tick:
		active = true
		warning = false
		affected_buildings.clear()
		affected_zones.clear()
		_end_tick = _elapsed_ticks + roundi(_balance.cold_surge_weather.min_seconds * _balance.sim_tick_rate_hz)
		started.emit()
	warning = not active and seconds_until_start() <= _balance.cold_surge_warning_seconds
	if warning and not _warning_sent:
		_warning_sent = true
		warned.emit()


## Moves the next surge so it starts the given seconds from now (0 = on the next tick); the warning
## follows on its own. Testing aid behind debug keys; rejected while a surge is running. Weather and
## everything else keep their own time.
func schedule_next_in(seconds: float) -> bool:
	if active or seconds < 0.0:
		return false
	_next_start_tick = _elapsed_ticks + maxi(roundi(seconds * _balance.sim_tick_rate_hz), 1)
	return true


## Record actual frozen buildings after this tick's gradual thaw/refreeze update.
func observe_heat(heat: HeatNetwork) -> void:
	if not active:
		return
	for zone_id: String in heat.get_refreezing_zones():
		if not affected_zones.has(zone_id):
			affected_zones.append(zone_id)
	affected_zones.sort()
	for site_id: String in heat.get_unheated_buildings():
		if not heat.is_building_operating(site_id) and not affected_buildings.has(site_id):
			affected_buildings.append(site_id)
	affected_buildings.sort()


## Seconds to the next arrival; zero during the surge.
func seconds_until_start() -> float:
	return maxf(float(_next_start_tick - _elapsed_ticks) / _balance.sim_tick_rate_hz, 0.0)


## Seconds until the active surge ends; zero otherwise.
func seconds_left() -> float:
	return maxf(float(_end_tick - _elapsed_ticks) / _balance.sim_tick_rate_hz, 0.0) if active else 0.0


func chilled_seconds_left() -> float:
	return float(_chilled_ticks) / _balance.sim_tick_rate_hz


## Worker productivity hook for Phase 8; never slows the player's gathering or movement.
func recovery_productivity_multiplier() -> float:
	return _balance.chilled_productivity_multiplier if _chilled_ticks > 0 else 1.0


func to_save_data() -> Dictionary:
	return {
		"elapsed_ticks": _elapsed_ticks, "next_start_tick": _next_start_tick,
		"end_tick": _end_tick, "active": active, "warning": warning,
		"warning_sent": _warning_sent, "completed_count": completed_count,
		"chilled_ticks": _chilled_ticks, "affected_buildings": affected_buildings.duplicate(),
		"affected_zones": affected_zones.duplicate(),
	}


## shortcut: Phase 10 validates saves before invoking subsystem loaders.
func load_save_data(data: Dictionary) -> void:
	_elapsed_ticks = int(data.get("elapsed_ticks", _elapsed_ticks))
	_next_start_tick = int(data.get("next_start_tick", _next_start_tick))
	_end_tick = int(data.get("end_tick", _end_tick))
	active = bool(data.get("active", false))
	warning = bool(data.get("warning", false))
	_warning_sent = bool(data.get("warning_sent", false))
	completed_count = int(data.get("completed_count", 0))
	_chilled_ticks = int(data.get("chilled_ticks", 0))
	affected_buildings.assign(data.get("affected_buildings", []))
	affected_zones.assign(data.get("affected_zones", []))
