class_name HeatNetwork
extends RefCounted
## Heat supply and demand (spec 11) and the frost line as data (spec 2.1). Recomputed every tick
## from completed buildings: which zones are heated, which buildings get heat, what each source
## outputs, and the fuel it burns from storage. Positions are plain data registered by the world.
##
## Zones: every lit source and every connected relay holds one circular zone. A relay connects when
## its centre lies inside an already connected zone (chains allowed; depth = hops from a source).
## Allocation when short: whole zones in order of (priority, depth, id); a zone needs its parent chain.
##
## Thaw (Phase 5B): each zone also has a thaw level 0..1 that rises while it is heated and falls while
## it is not (or no longer exists), at configurable rates. Its thawed ground is the circle of
## radius x level, so a cut zone shrinks gradually toward its centre and grows back when heat returns.
## Thawed ground, not the heated flag, is what the player and buildings feel.

## Fired when the set of zones, their heated state, lit sources or heated buildings changes.
signal changed()

## Priority of zones without heat consumers (empty relay or source areas): cut first.
const EMPTY_ZONE_PRIORITY: int = 1000
const EPSILON: float = 0.000001

## Heat units needed by connected buildings and relay upkeep, times weather.
var demand: float = 0.0
## Heat units all lit sources could supply.
var capacity: float = 0.0
## Heat units actually supplied (never above capacity).
var output: float = 0.0
## Unmet demand, heat units.
var deficit: float = 0.0
## Fuel burned per minute at the current output, per resource, milli-units.
var fuel_per_minute: Dictionary[String, int] = {}
## Weather multiplier on demand. Set by Simulation every tick; never applied elsewhere.
var demand_multiplier: float = 1.0

var _ledger: ResourceLedger
var _construction: ConstructionLedger
var _balance: Balance
var _ticks_per_minute: int
## site id -> {"def": BuildingDef, "position": Vector2}
var _sites: Dictionary[String, Dictionary] = {}
var _fuel_remainder: Dictionary[String, int] = {}
## zone id (= site id) -> {"center", "radius", "depth", "parent", "heated", "demand", "priority"}
var _zones: Dictionary[String, Dictionary] = {}
var _lit: Dictionary[String, bool] = {}
var _source_output: Dictionary[String, float] = {}
var _heated_buildings: Dictionary[String, bool] = {}
var _state_key: String = ""
## zone id -> {"center": Vector2, "radius": float, "level": float}; outlives its zone while refreezing.
var _thaw: Dictionary[String, Dictionary] = {}


func _init(balance: Balance, ledger: ResourceLedger, construction: ConstructionLedger) -> void:
	_balance = balance
	_ledger = ledger
	_construction = construction
	_ticks_per_minute = balance.sim_tick_rate_hz * 60


## Makes a building plot known to the network (only plots that supply, relay or need heat matter).
func register_site(site_id: String, def: BuildingDef, position: Vector2) -> void:
	if _is_source(def) or def.relay_radius > 0.0 or def.heat_demand > 0.0:
		_sites[site_id] = {"def": def, "position": position}


## True if a finished heat source burns this resource.
func is_fuel(resource_id: String) -> bool:
	for site_id: String in _sites:
		var def: BuildingDef = _def(site_id)
		if _is_source(def) and def.heat_source.fuel_resource_id == resource_id \
				and _construction.get_state(site_id) == ConstructionLedger.COMPLETE:
			return true
	return false


func is_source_lit(site_id: String) -> bool:
	return _lit.get(site_id, false)


func is_building_heated(site_id: String) -> bool:
	return _heated_buildings.get(site_id, false)


## True if the point lies inside the frost line (any heated zone).
func is_point_heated(point: Vector2) -> bool:
	for zone: Dictionary in _zones.values():
		if zone["heated"] and point.distance_to(zone["center"]) <= zone["radius"]:
			return true
	return false


## True if the point lies on thawed ground (inside some zone's radius x thaw level).
func is_point_thawed(point: Vector2) -> bool:
	for entry: Dictionary in _thaw.values():
		if entry["level"] > 0.0 and point.distance_to(entry["center"]) <= entry["radius"] * entry["level"]:
			return true
	return false


## A finished building works while its ground is thawed (spec 2.1: refrozen buildings pause).
func is_building_operating(site_id: String) -> bool:
	return _sites.has(site_id) and is_point_thawed(_position(site_id))


## Thawed circles for visuals: Array of {"center": Vector2, "radius": float (radius x level), "refreezing": bool}.
func get_thawed_circles() -> Array[Dictionary]:
	var circles: Array[Dictionary] = []
	for zone_id: String in _sorted(_thaw.keys()):
		var entry: Dictionary = _thaw[zone_id]
		if entry["level"] > 0.0:
			var heated: bool = _zones.has(zone_id) and _zones[zone_id]["heated"]
			circles.append({"center": entry["center"], "radius": entry["radius"] * entry["level"], "refreezing": not heated})
	return circles


## Zones losing their thaw because they get no heat (cut or source out), sorted.
func get_refreezing_zones() -> Array[String]:
	var ids: Array[String] = []
	for zone_id: String in _sorted(_thaw.keys()):
		if _thaw[zone_id]["level"] > 0.0 and not (_zones.has(zone_id) and _zones[zone_id]["heated"]):
			ids.append(zone_id)
	return ids


## Copy of the current zones, for visuals and the HUD.
func get_zones() -> Dictionary:
	return _zones.duplicate(true)


## Finished buildings that need heat and are not getting it (outside the frost line or cut), sorted.
func get_unheated_buildings() -> Array[String]:
	var ids: Array[String] = []
	for site_id: String in _heated_buildings:
		if not _heated_buildings[site_id]:
			ids.append(site_id)
	ids.sort()
	return ids


func get_source_output(site_id: String) -> float:
	return _source_output.get(site_id, 0.0)


## Minutes the stored fuel lasts at the current burn: 0 when a finished fire has run out of its fuel
## (it stops burning, so the burn rate alone would read as "lasts forever"), INF if nothing burns.
func fuel_minutes_left(inventory_id: String) -> float:
	for site_id: String in _sites:
		var def: BuildingDef = _def(site_id)
		if _is_source(def) and not def.heat_source.fuel_resource_id.is_empty() \
				and _construction.get_state(site_id) == ConstructionLedger.COMPLETE \
				and _ledger.get_amount(inventory_id, def.heat_source.fuel_resource_id) == 0:
			return 0.0
	var minutes: float = INF
	for resource_id: String in fuel_per_minute:
		if fuel_per_minute[resource_id] > 0:
			minutes = minf(minutes, float(_ledger.get_amount(inventory_id, resource_id)) / fuel_per_minute[resource_id])
	return minutes


## One fixed tick: recompute the network, burn fuel for the actual output, move thaw levels.
func tick() -> void:
	refresh()
	_burn_fuel()
	_advance_thaw()


## Recomputes zones, allocation and outputs without burning fuel.
func refresh() -> void:
	var sources: Array[String] = []
	var relays: Array[String] = []
	var consumers: Array[String] = []
	_lit.clear()
	for site_id: String in _sorted(_sites.keys()):
		if _construction.get_state(site_id) != ConstructionLedger.COMPLETE:
			continue
		var def: BuildingDef = _def(site_id)
		if _is_source(def):
			var fuel: String = def.heat_source.fuel_resource_id
			_lit[site_id] = fuel.is_empty() or _ledger.get_amount(Simulation.STORAGE, fuel) > 0
			if _lit[site_id]:
				sources.append(site_id)
		if def.relay_radius > 0.0:
			relays.append(site_id)
		if def.heat_demand > 0.0:
			consumers.append(site_id)
	_build_zones(sources, relays)
	var zone_of: Dictionary[String, String] = _assign_consumers(consumers)
	_allocate()
	_distribute_output(sources)
	_heated_buildings.clear()
	for site_id: String in consumers:
		_heated_buildings[site_id] = not zone_of[site_id].is_empty() and _zones[zone_of[site_id]]["heated"]
	_emit_if_changed()


func to_save_data() -> Dictionary:
	var thaw: Dictionary = {}
	for zone_id: String in _thaw:
		var entry: Dictionary = _thaw[zone_id]
		var center: Vector2 = entry["center"]
		thaw[zone_id] = {"x": center.x, "y": center.y, "radius": entry["radius"], "level": entry["level"]}
	return {"fuel_remainder": _fuel_remainder.duplicate(), "thaw": thaw}


## SaveFormat.validate checks the data first (Phase 10). Everything else is recomputed on the next tick.
func load_save_data(data: Dictionary) -> void:
	_fuel_remainder.clear()
	var remainders: Dictionary = data.get("fuel_remainder", {})
	for site_id: String in remainders:
		_fuel_remainder[site_id] = int(remainders[site_id])
	_thaw.clear()
	var thaw: Dictionary = data.get("thaw", {})
	for zone_id: String in thaw:
		var entry: Dictionary = thaw[zone_id]
		_thaw[zone_id] = {"center": Vector2(float(entry["x"]), float(entry["y"])), "radius": float(entry["radius"]), "level": clampf(float(entry["level"]), 0.0, 1.0)}


func _build_zones(sources: Array[String], relays: Array[String]) -> void:
	_zones.clear()
	for site_id: String in sources:
		_zones[site_id] = _zone(site_id, _def(site_id).heat_source.heated_radius, 0, "")
	# Breadth first, so every relay hangs off the shallowest zone that covers it.
	var depth: int = 0
	var added: bool = true
	while added:
		added = false
		for site_id: String in relays:
			if _zones.has(site_id):
				continue
			var parent: String = _covering_zone(_position(site_id), depth)
			if not parent.is_empty():
				_zones[site_id] = _zone(site_id, _def(site_id).relay_radius, depth + 1, parent)
				added = true
		depth += 1


func _assign_consumers(consumers: Array[String]) -> Dictionary[String, String]:
	var zone_of: Dictionary[String, String] = {}
	var weather: float = demand_multiplier
	for zone_id: String in _zones:
		var relay_radius: float = _def(zone_id).relay_radius
		_zones[zone_id]["demand"] = relay_radius * _balance.relay_upkeep_per_metre * weather
	for site_id: String in consumers:
		zone_of[site_id] = _covering_zone(_position(site_id), -1)
		if zone_of[site_id].is_empty():
			continue
		var zone: Dictionary = _zones[zone_of[site_id]]
		zone["demand"] = zone["demand"] + _def(site_id).heat_demand * weather
		zone["priority"] = mini(zone["priority"], _def(site_id).heat_priority)
	demand = 0.0
	for zone: Dictionary in _zones.values():
		demand += zone["demand"]
	return zone_of


func _allocate() -> void:
	capacity = 0.0
	for site_id: String in _zones:
		if _zones[site_id]["depth"] == 0:
			capacity += _def(site_id).heat_source.capacity
	var order: Array[String] = _sorted(_zones.keys())
	order.sort_custom(_zone_before)
	var remaining: float = capacity
	for zone_id: String in order:
		if _zones[zone_id]["heated"]:
			continue
		var chain: Array[String] = []
		var at: String = zone_id
		while not at.is_empty() and not _zones[at]["heated"]:
			chain.append(at)
			at = _zones[at]["parent"]
		var cost: float = 0.0
		for link: String in chain:
			cost += _zones[link]["demand"]
		if cost <= remaining + EPSILON:
			remaining -= cost
			for link: String in chain:
				_zones[link]["heated"] = true
	output = maxf(capacity - remaining, 0.0)
	deficit = maxf(demand - capacity, 0.0)


# Free heat first (geothermal), then fuel sources, each up to its capacity.
func _distribute_output(sources: Array[String]) -> void:
	var ordered: Array[String] = sources.duplicate()
	ordered.sort_custom(func(a: String, b: String) -> bool:
		var fuel_a: bool = not _def(a).heat_source.fuel_resource_id.is_empty()
		var fuel_b: bool = not _def(b).heat_source.fuel_resource_id.is_empty()
		return a < b if fuel_a == fuel_b else fuel_b)
	_source_output.clear()
	fuel_per_minute.clear()
	var left: float = output
	for site_id: String in ordered:
		var source: HeatSourceDef = _def(site_id).heat_source
		var take: float = minf(source.capacity, left)
		left -= take
		_source_output[site_id] = take
		if not source.fuel_resource_id.is_empty():
			fuel_per_minute[source.fuel_resource_id] = fuel_per_minute.get(source.fuel_resource_id, 0) + roundi(take * source.fuel_per_heat_per_minute_milli)


# Integer milli-units per tick with the remainder carried, so a minute burns exactly the per-minute rate.
func _burn_fuel() -> void:
	for site_id: String in _sorted(_source_output.keys()):
		var source: HeatSourceDef = _def(site_id).heat_source
		var take: float = _source_output[site_id]
		if source.fuel_resource_id.is_empty() or take <= 0.0:
			continue
		var accumulated: int = _fuel_remainder.get(site_id, 0) + roundi(take * source.fuel_per_heat_per_minute_milli)
		@warning_ignore("integer_division") # whole milli-units now, the rest carries over
		var burn: int = accumulated / _ticks_per_minute
		_fuel_remainder[site_id] = accumulated - burn * _ticks_per_minute
		if burn > 0:
			# shortcut: the last tick before empty may report a few milli-units unmet; the source goes out next tick.
			_ledger.consume(Simulation.STORAGE, source.fuel_resource_id, burn)


# Heated zones thaw toward 1, everything else refreezes toward 0; fully frozen leftovers are dropped.
func _advance_thaw() -> void:
	var thaw_step: float = 1.0 / (_balance.thaw_seconds * _balance.sim_tick_rate_hz)
	var freeze_step: float = 1.0 / (_balance.refreeze_seconds * _balance.sim_tick_rate_hz)
	for zone_id: String in _zones:
		var zone: Dictionary = _zones[zone_id]
		if not _thaw.has(zone_id):
			_thaw[zone_id] = {"center": zone["center"], "radius": zone["radius"], "level": 0.0}
		_thaw[zone_id]["center"] = zone["center"]
		_thaw[zone_id]["radius"] = zone["radius"]
	for zone_id: String in _sorted(_thaw.keys()):
		var entry: Dictionary = _thaw[zone_id]
		var heated: bool = _zones.has(zone_id) and _zones[zone_id]["heated"]
		entry["level"] = minf(entry["level"] + thaw_step, 1.0) if heated else maxf(entry["level"] - freeze_step, 0.0)
		if entry["level"] <= 0.0 and not _zones.has(zone_id):
			_thaw.erase(zone_id)


## Covering zone with the smallest (depth, id); max_depth -1 = any depth.
func _covering_zone(point: Vector2, max_depth: int) -> String:
	var best: String = ""
	for zone_id: String in _sorted(_zones.keys()):
		var zone: Dictionary = _zones[zone_id]
		if max_depth >= 0 and zone["depth"] != max_depth:
			continue
		if point.distance_to(zone["center"]) <= zone["radius"] and (best.is_empty() or zone["depth"] < _zones[best]["depth"]):
			best = zone_id
	return best


func _zone(site_id: String, radius: float, depth: int, parent: String) -> Dictionary:
	return {"center": _position(site_id), "radius": radius, "depth": depth, "parent": parent,
		"heated": false, "demand": 0.0, "priority": EMPTY_ZONE_PRIORITY}


func _zone_before(a: String, b: String) -> bool:
	var za: Dictionary = _zones[a]
	var zb: Dictionary = _zones[b]
	if za["priority"] != zb["priority"]:
		return za["priority"] < zb["priority"]
	if za["depth"] != zb["depth"]:
		return za["depth"] < zb["depth"]
	return a < b


func _emit_if_changed() -> void:
	var parts: PackedStringArray = []
	for zone_id: String in _sorted(_zones.keys()):
		parts.append("%s:%s" % [zone_id, _zones[zone_id]["heated"]])
	for site_id: String in _sorted(_heated_buildings.keys()):
		parts.append("%s=%s" % [site_id, _heated_buildings[site_id]])
	for site_id: String in _sorted(_lit.keys()):
		parts.append("%s*%s" % [site_id, _lit[site_id]])
	var key: String = "|".join(parts)
	if key != _state_key:
		_state_key = key
		changed.emit()


func _def(site_id: String) -> BuildingDef:
	return _sites[site_id]["def"]


func _position(site_id: String) -> Vector2:
	return _sites[site_id]["position"]


static func _is_source(def: BuildingDef) -> bool:
	return def.heat_source != null and def.heat_source.capacity > 0.0


static func _sorted(keys: Array) -> Array[String]:
	var ids: Array[String] = Array(keys, TYPE_STRING, &"", null)
	ids.sort()
	return ids
