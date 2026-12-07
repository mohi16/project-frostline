class_name PlayerSurvival
extends RefCounted
## Player health and warmth (spec 9), death, the dropped-pack cache and the respawn point.
## The game reports the player's zone and position each frame; everything else happens per tick.

## Fired after death has been resolved: pack dropped, vitals restored. The game moves the player.
signal died(respawn_point: String)
## The dropped pack appeared, moved, or was emptied.
signal cache_changed()

## Thermal situation of the player, decided by the game from positions.
enum Zone { EXPOSED, HEATED, NEAR_SOURCE, SHELTER, SHELTER_HEATED }

const PLAYER: String = Simulation.PLAYER_INVENTORY
## Ledger inventory id of the one dropped pack.
const CACHE: String = "death_cache"
## Respawn point id of the starting campsite (spec 9: before the first shelter).
const CAMPSITE: String = "campsite"

var health: float
var warmth: float
var zone: Zone = Zone.EXPOSED
var insulation: float = 1.0
var clothing_id: String = ""
var respawn_point: String = CAMPSITE
var deaths: int = 0
var cache_position: Vector3 = Vector3.ZERO
## Exposure multiplier of the current weather. Set by Simulation every tick; never applied elsewhere.
var weather_multiplier: float = 1.0

## P3 region condition: deep-cold zones, id -> {"center": Vector2, "radius": float, "multiplier": float}.
## Level data registered by the world (game/world/cold_zone.gd); not saved.
var _cold_zones: Dictionary[String, Dictionary] = {}
## P5: exposure multiplier from equipment (the portable heater), set by Equipment every tick.
var equipment_exposure: float = 1.0
var _balance: Balance
var _ledger: ResourceLedger
var _tick_seconds: float
var _position: Vector3 = Vector3.ZERO


func _init(balance: Balance, ledger: ResourceLedger) -> void:
	_balance = balance
	_ledger = ledger
	_tick_seconds = 1.0 / balance.sim_tick_rate_hz
	health = balance.max_health
	warmth = balance.max_warmth
	if balance.starting_clothing != null:
		equip(balance.starting_clothing)


## Command from the game: where the player is and how exposed. Applied on the next tick.
func report(current_zone: Zone, position: Vector3) -> void:
	zone = current_zone
	_position = position


## Wears clothing. Insulation never goes below Balance.min_insulation.
func equip(clothing: ClothingDef) -> void:
	clothing_id = clothing.id
	insulation = maxf(clothing.insulation_multiplier, _balance.min_insulation)


## P3: an area where exposure drains warmth faster (multiplier > 1).
func register_cold_zone(zone_id: String, center: Vector2, radius: float, multiplier: float) -> void:
	_cold_zones[zone_id] = {"center": center, "radius": radius, "multiplier": maxf(multiplier, 1.0)}


## Exposure multiplier of the deepest cold zone at the player's position (1.0 outside them).
func local_cold() -> float:
	var deepest: float = 1.0
	var at: Vector2 = Vector2(_position.x, _position.z)
	for zone: Dictionary in _cold_zones.values():
		if at.distance_to(zone["center"]) <= zone["radius"]:
			deepest = maxf(deepest, zone["multiplier"])
	return deepest


## Command from the game: the player used a heated shelter (spec 9: most recently used heated shelter).
func set_respawn_point(point_id: String) -> void:
	respawn_point = point_id


## Warmth change per second in the current zone; negative while exposed.
func warmth_rate() -> float:
	match zone:
		Zone.EXPOSED:
			return -_balance.base_exposure * weather_multiplier * _balance.region_multiplier * local_cold() * insulation * equipment_exposure
		Zone.HEATED:
			return _balance.warmth_recovery_heated
		Zone.NEAR_SOURCE, Zone.SHELTER_HEATED:
			return _balance.warmth_recovery_near_source
	return 0.0


## Seconds until warmth reaches zero at the current rate, or INF if it is not falling.
func seconds_of_warmth_left() -> float:
	var rate: float = warmth_rate()
	return warmth / -rate if rate < 0.0 else INF


func has_cache() -> bool:
	return _ledger.has_inventory(CACHE)


## One fixed tick: warmth moves by zone; at zero warmth health drains; at zero health the player dies.
func tick() -> void:
	warmth = clampf(warmth + warmth_rate() * _tick_seconds, 0.0, _balance.max_warmth)
	if warmth <= 0.0:
		health -= _balance.health_loss_at_zero_warmth * _tick_seconds
	elif zone != Zone.EXPOSED:
		health = minf(health + _balance.health_recovery_per_second * _tick_seconds, _balance.max_health)
	if health <= 0.0:
		_die()


## Moves up to amount of a resource from the dropped pack to the player. Removes the pack once empty.
func collect_cache(resource_id: String, amount: int) -> TransactionResult:
	if not has_cache():
		return TransactionResult.rejection(amount, "no_cache")
	var result: TransactionResult = _ledger.transfer(CACHE, PLAYER, resource_id, amount)
	if _ledger.get_inventory_total(CACHE) == 0:
		_ledger.remove_inventory(CACHE)
		cache_changed.emit()
	return result


func to_save_data() -> Dictionary:
	return {
		"health": health,
		"warmth": warmth,
		"zone": zone,
		"clothing_id": clothing_id,
		"insulation": insulation,
		"respawn_point": respawn_point,
		"deaths": deaths,
		"cache_position": [cache_position.x, cache_position.y, cache_position.z],
	}


## SaveFormat.validate checks the data first (Phase 10). The cache contents live in the ledger's save data.
func load_save_data(data: Dictionary) -> void:
	health = float(data.get("health", _balance.max_health))
	warmth = float(data.get("warmth", _balance.max_warmth))
	zone = int(data.get("zone", Zone.EXPOSED)) as Zone
	clothing_id = str(data.get("clothing_id", clothing_id))
	insulation = float(data.get("insulation", insulation))
	respawn_point = str(data.get("respawn_point", CAMPSITE))
	deaths = int(data.get("deaths", 0))
	var pos: Array = data.get("cache_position", [0.0, 0.0, 0.0])
	cache_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))


func _die() -> void:
	deaths += 1
	var carried: Array[String] = _ledger.get_resources(PLAYER)
	# Dying empty-handed keeps the existing pack; only a new drop replaces it.
	if not carried.is_empty():
		_drop_pack(carried)
	health = _balance.max_health
	warmth = _balance.max_warmth
	died.emit(respawn_point)


# Everything carried drops where the player fell, minus the documented loss (spec 9).
func _drop_pack(carried: Array[String]) -> void:
	if has_cache():
		for resource_id: String in _ledger.get_resources(CACHE):
			_ledger.lose(CACHE, resource_id, _ledger.get_amount(CACHE, resource_id))
		_ledger.remove_inventory(CACHE)
	var caps: Dictionary[String, int] = {}
	for resource_id: String in carried:
		caps[resource_id] = _ledger.get_amount(PLAYER, resource_id)
	_ledger.add_inventory(CACHE, caps)
	cache_position = _position
	cache_changed.emit()
	for resource_id: String in carried:
		var amount: int = caps[resource_id]
		@warning_ignore("integer_division") # integer milli-units; the remainder stays in the pack
		var loss: int = amount * _balance.death_cache_loss_percent / 100
		if loss > 0:
			_ledger.lose(PLAYER, resource_id, loss)
		_ledger.transfer(PLAYER, CACHE, resource_id, amount - loss)
