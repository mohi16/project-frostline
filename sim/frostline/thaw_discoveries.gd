class_name ThawDiscoveries
extends RefCounted
## Things buried under the snow (spec 2.1): supply caches, old road segments and survivors frozen
## in the ice (points: revealed only, their meaning lives elsewhere, e.g. Population). Each is revealed
## permanently the first time its point lies on thawed ground. Cache contents become resources only
## when collected (production), so they count like gathering in the conservation check.

signal revealed(discovery_id: String)
## A revealed cache was emptied by collecting.
signal cache_emptied(cache_id: String)
## P3: a blueprint or item was found in a cache or salvage site.
signal found(find_id: String)

## P3: everything that can be found (save validation); BuriedCacheDef.finds use these ids.
const KNOWN_FINDS: Array[String] = ["blueprint_reinforced_axe", "blueprint_improved_pickaxe", "blueprint_winter_clothing",
	"blueprint_portable_heater", "blueprint_sled", "geothermal_regulator"]

## cache id -> {"def": BuriedCacheDef, "position": Vector2}
var _caches: Dictionary[String, Dictionary] = {}
## road segment id -> {"from": Vector2, "to": Vector2}
var _roads: Dictionary[String, Dictionary] = {}
## point id -> position (survivors)
var _points: Dictionary[String, Vector2] = {}
var _revealed: Dictionary[String, bool] = {}
## cache id -> resource id -> milli-units still inside
var _remaining: Dictionary[String, Dictionary] = {}
## P3: find id -> true once found.
var _found: Dictionary[String, bool] = {}


func register_cache(cache_id: String, def: BuriedCacheDef, position: Vector2) -> void:
	_caches[cache_id] = {"def": def, "position": position}
	if not _remaining.has(cache_id):
		_remaining[cache_id] = def.contents_milli.duplicate()
	# Salvage on the surface needs no thaw (and makes no reveal toast).
	if def.on_surface:
		_revealed[cache_id] = true


func register_road_segment(segment_id: String, from: Vector2, to: Vector2) -> void:
	_roads[segment_id] = {"from": from, "to": to}


## A plain point revealed when its ground thaws (a survivor frozen in the ice).
func register_point(point_id: String, position: Vector2) -> void:
	_points[point_id] = position


## A registered cache, point or road segment (save validation).
func has_discovery(discovery_id: String) -> bool:
	return _caches.has(discovery_id) or _points.has(discovery_id) or _roads.has(discovery_id)


func has_cache(cache_id: String) -> bool:
	return _caches.has(cache_id)


func is_revealed(discovery_id: String) -> bool:
	return _revealed.get(discovery_id, false)


func get_cache_position(cache_id: String) -> Vector2:
	return _caches[cache_id]["position"]


## Milli-units of a resource still in a cache.
func get_cache_amount(cache_id: String, resource_id: String) -> int:
	return _remaining.get(cache_id, {}).get(resource_id, 0)


## Resource ids still in a cache, sorted.
func get_cache_resources(cache_id: String) -> Array[String]:
	var ids: Array[String] = []
	var contents: Dictionary = _remaining.get(cache_id, {})
	for resource_id: String in contents:
		if contents[resource_id] > 0:
			ids.append(resource_id)
	ids.sort()
	return ids


## Revealed caches that still hold something, sorted.
func get_open_caches() -> Array[String]:
	var ids: Array[String] = []
	for cache_id: String in _caches:
		if is_revealed(cache_id) and not get_cache_resources(cache_id).is_empty():
			ids.append(cache_id)
	ids.sort()
	return ids


## True if the point lies on a revealed road segment (within half the road width of its centre line).
func is_on_revealed_road(point: Vector2, width: float) -> bool:
	for segment_id: String in _roads:
		if is_revealed(segment_id):
			var segment: Dictionary = _roads[segment_id]
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(point, segment["from"], segment["to"])
			if point.distance_to(closest) <= width * 0.5:
				return true
	return false


## One tick: reveals every unrevealed discovery whose point is now on thawed ground.
func tick(heat: HeatNetwork) -> void:
	for cache_id: String in _sorted(_caches.keys()):
		if not is_revealed(cache_id) and heat.is_point_thawed(_caches[cache_id]["position"]):
			_reveal(cache_id)
	for point_id: String in _sorted(_points.keys()):
		if not is_revealed(point_id) and heat.is_point_thawed(_points[point_id]):
			_reveal(point_id)
	for segment_id: String in _sorted(_roads.keys()):
		var segment: Dictionary = _roads[segment_id]
		var middle: Vector2 = (segment["from"] + segment["to"]) * 0.5
		if not is_revealed(segment_id) and heat.is_point_thawed(middle):
			_reveal(segment_id)


## Takes up to amount of a resource from a revealed cache into an inventory (as production).
func collect(cache_id: String, resource_id: String, amount: int, ledger: ResourceLedger, inventory_id: String) -> TransactionResult:
	if not _caches.has(cache_id) or not is_revealed(cache_id):
		return TransactionResult.rejection(amount, "not_revealed")
	var take: int = mini(amount, get_cache_amount(cache_id, resource_id))
	if take <= 0:
		return TransactionResult.rejection(amount, "empty")
	var result: TransactionResult = ledger.produce(inventory_id, resource_id, take)
	if result.ok:
		_remaining[cache_id][resource_id] = get_cache_amount(cache_id, resource_id) - result.accepted
		search(cache_id)
		if get_cache_resources(cache_id).is_empty():
			cache_emptied.emit(cache_id)
	return result


## P3: searching a salvage site (or cache) finds its blueprints and items, whether or not any of its
## supplies fit anywhere. Returns true if something new was found.
func search(cache_id: String) -> bool:
	if not _caches.has(cache_id) or not is_revealed(cache_id):
		return false
	var new: bool = false
	for find_id: String in (_caches[cache_id]["def"] as BuriedCacheDef).finds:
		if not _found.has(find_id):
			_found[find_id] = true
			found.emit(find_id)
			new = true
	return new


## P3: whether the cache has finds not found yet.
func has_unfound(cache_id: String) -> bool:
	if not _caches.has(cache_id):
		return false
	for find_id: String in (_caches[cache_id]["def"] as BuriedCacheDef).finds:
		if not _found.has(find_id):
			return true
	return false


## P3: whether a blueprint or item has been found.
func has_found(find_id: String) -> bool:
	return _found.has(find_id)


func get_found() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(_found.keys())
	ids.sort()
	return ids


func is_salvage(cache_id: String) -> bool:
	return _caches.has(cache_id) and (_caches[cache_id]["def"] as BuriedCacheDef).on_surface


func get_cache_def(cache_id: String) -> BuriedCacheDef:
	return _caches[cache_id]["def"] if _caches.has(cache_id) else null


func to_save_data() -> Dictionary:
	return {"revealed": _revealed.duplicate(), "remaining": _remaining.duplicate(true), "found": get_found()}


## SaveFormat.validate checks the data first (Phase 10). Registration (positions, defs) comes from the world.
func load_save_data(data: Dictionary) -> void:
	_revealed.clear()
	var revealed_ids: Dictionary = data.get("revealed", {})
	for discovery_id: String in revealed_ids:
		_revealed[discovery_id] = bool(revealed_ids[discovery_id])
	for cache_id: String in _caches:
		if (_caches[cache_id]["def"] as BuriedCacheDef).on_surface:
			_revealed[cache_id] = true
	_found.clear()
	for find_id: Variant in data.get("found", []):
		_found[str(find_id)] = true
	var remaining: Dictionary = data.get("remaining", {})
	for cache_id: String in remaining:
		var contents: Dictionary = {}
		for resource_id: String in remaining[cache_id]:
			contents[resource_id] = int(remaining[cache_id][resource_id])
		_remaining[cache_id] = contents


func _reveal(discovery_id: String) -> void:
	_revealed[discovery_id] = true
	revealed.emit(discovery_id)


static func _sorted(keys: Array) -> Array[String]:
	var ids: Array[String] = Array(keys, TYPE_STRING, &"", null)
	ids.sort()
	return ids
