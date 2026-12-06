class_name Population
extends RefCounted
## Settlers (spec 12, Phase 8A): survivors frozen in the ice are revealed by the thaw (ThawDiscoveries
## points) and join when the player rescues them, if there is a free bed and stored food for the grown
## settlement. Everyone eats food from storage each tick; the player counts once anyone has joined
## (spec: "once the settlement food system exists"). A shortage lowers settlement productivity
## gradually and it recovers the same way; nobody dies of a brief shortage.
##
## Workers (8B) read food_efficiency() and is_starving(); this system never changes their output.

signal rescued(survivor_id: String)

const FOOD: String = "food"
const STORAGE: String = Simulation.STORAGE
## Why a rescue cannot happen now (empty = it can).
const NOT_FOUND: String = "not_found"
const FROZEN: String = "frozen"
const ALREADY_RESCUED: String = "rescued"
const NO_BED: String = "no_bed"
const NO_FOOD: String = "no_food"

var _balance: Balance
var _ledger: ResourceLedger
var _construction: ConstructionLedger
var _discoveries: ThawDiscoveries
var _ticks_per_minute: int
## survivor id -> position (registered by the world)
var _survivors: Dictionary[String, Vector2] = {}
## Rescued survivors, in the order they joined.
var _members: Array[String] = []
## Food owed but not yet whole milli-units (per-tick accumulation, carried exactly).
var _food_remainder: int = 0
## Seconds of shortage accumulated, 0..food_shortage_ramp_seconds.
var _hunger: float = 0.0


func _init(balance: Balance, ledger: ResourceLedger, construction: ConstructionLedger, discoveries: ThawDiscoveries) -> void:
	_balance = balance
	_ledger = ledger
	_construction = construction
	_discoveries = discoveries
	_ticks_per_minute = balance.sim_tick_rate_hz * 60


## A survivor frozen at a ground point; the thaw reveals them.
func register_survivor(survivor_id: String, position: Vector2) -> void:
	_survivors[survivor_id] = position
	_discoveries.register_point(survivor_id, position)


## A survivor the world registered (save validation).
func has_survivor(survivor_id: String) -> bool:
	return _survivors.has(survivor_id)


func get_survivor_position(survivor_id: String) -> Vector2:
	return _survivors.get(survivor_id, Vector2.ZERO)


func is_rescued(survivor_id: String) -> bool:
	return _members.has(survivor_id)


## Rescued survivors in the order they joined.
func get_members() -> Array[String]:
	return _members.duplicate()


## "Settler 1", "Settler 2"... in join order (QOL-E: every worker has a name in the overview).
func settler_name(survivor_id: String) -> String:
	var index: int = _members.find(survivor_id)
	return "Settler %d" % (index + 1) if index >= 0 else "Survivor"


func get_population() -> int:
	return _members.size()


## Beds in finished buildings.
func housing_capacity() -> int:
	var beds: int = 0
	for site_id: String in _construction.get_completed_sites():
		beds += _construction.get_def(site_id).housing
	return beds


func free_beds() -> int:
	return housing_capacity() - _members.size()


## People eating from storage: settlers, plus the player once anyone has joined.
func eaters() -> int:
	return _members.size() + 1 if not _members.is_empty() else 0


func food_per_minute_milli() -> int:
	return eaters() * _balance.food_per_person_per_minute_milli


## Why survivor_id cannot be rescued right now, or "" if it can.
func rescue_blocker(survivor_id: String) -> String:
	if not _survivors.has(survivor_id):
		return NOT_FOUND
	if is_rescued(survivor_id):
		return ALREADY_RESCUED
	if not _discoveries.is_revealed(survivor_id):
		return FROZEN
	if free_beds() <= 0:
		return NO_BED
	if _ledger.get_amount(STORAGE, FOOD) < rescue_food_needed():
		return NO_FOOD
	return ""


## Stored food a rescue needs: rescue_food_minutes of eating for the settlement after it grows.
func rescue_food_needed() -> int:
	# Everyone already here, the newcomer, and the player.
	var eaters_after: int = _members.size() + 2
	return roundi(eaters_after * _balance.food_per_person_per_minute_milli * _balance.rescue_food_minutes)


## Adds the survivor to the settlement. Returns "" on success or the blocker.
func rescue(survivor_id: String) -> String:
	var blocker: String = rescue_blocker(survivor_id)
	if blocker.is_empty():
		_members.append(survivor_id)
		rescued.emit(survivor_id)
	return blocker


## Settlement productivity from food, 1.0 fed .. food_shortage_min_efficiency after a long shortage.
func food_efficiency() -> float:
	var depth: float = _hunger / _balance.food_shortage_ramp_seconds if _balance.food_shortage_ramp_seconds > 0.0 else 0.0
	return lerpf(1.0, _balance.food_shortage_min_efficiency, clampf(depth, 0.0, 1.0))


## The shortage has reached its floor: workers stop (8B) until food is back.
func is_starving() -> bool:
	return _hunger >= _balance.food_shortage_ramp_seconds


## Seconds of shortage accumulated (for the HUD and tests).
func get_hunger_seconds() -> float:
	return _hunger


## One fixed tick: everyone eats from storage. What storage cannot cover is a shortage, not a debt.
func tick() -> void:
	var tick_seconds: float = 1.0 / _balance.sim_tick_rate_hz
	if eaters() == 0:
		_food_remainder = 0
		_hunger = maxf(_hunger - tick_seconds, 0.0)
		return
	var owed: int = _food_remainder + food_per_minute_milli()
	@warning_ignore("integer_division") # intended: whole milli-units now, the rest carries over
	var due: int = owed / _ticks_per_minute
	_food_remainder = owed - due * _ticks_per_minute
	var eaten: int = mini(due, _ledger.get_amount(STORAGE, FOOD))
	if eaten > 0:
		_ledger.consume(STORAGE, FOOD, eaten)
	if eaten < due:
		_hunger = minf(_hunger + tick_seconds, _balance.food_shortage_ramp_seconds)
	else:
		_hunger = maxf(_hunger - tick_seconds, 0.0)


func to_save_data() -> Dictionary:
	return {"members": _members.duplicate(), "food_remainder": _food_remainder, "hunger": _hunger}


## Survivor positions come from the world. SaveFormat.validate checks the data first (Phase 10).
func load_save_data(data: Dictionary) -> void:
	_members.clear()
	for survivor_id: Variant in data.get("members", []):
		_members.append(str(survivor_id))
	_food_remainder = int(data.get("food_remainder", 0))
	_hunger = float(data.get("hunger", 0.0))
