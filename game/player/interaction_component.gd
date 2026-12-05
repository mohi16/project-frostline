class_name InteractionComponent
extends Node
## Automatic proximity actions (spec 7). Exactly one action runs at a time, chosen each physics
## frame by fixed priority, so overlapping reaches behave predictably:
##   1. CANCEL  - cancel input held at a site in reach that has materials delivered
##   2. DELIVER - an active site in reach needs a resource the player carries (after standing there
##                deliver_delay_seconds, so passing by delivers nothing)
##   2b. RESCUE - a survivor freed by the thaw is in reach and has a bed and food waiting (instant)
##   3. PICKUP  - the dropped pack (after death), else a revealed buried cache, is in reach and has
##                something the player may take
##   3b. COLLECT - logs and fragments on the ground within pickup range (walk over them)
##   4. STORAGE - at storage: top up the fuel reserve, deposit what construction does not need,
##                pick up what it does (never taking storage below the fuel reserve)
##   5. GATHER  (forage only; trees and rocks need the tool, see HarvestComponent) - a node in reach whose resource has somewhere to go (keeps the current node while valid)
## No-softlock rule: the player never picks up more of a resource than active sites still need
## plus free storage for it, so everything carried can always be delivered or deposited.
## Within one kind the nearest wins. Switching action or target restarts that action's timer.
## Sends commands to the simulation only; never changes amounts itself.

## A swing landed on target. The last swing of a cycle is the one that gathers.
signal hit(target: GatherNode)

enum Action { NONE, CANCEL, DELIVER, PICKUP, STORAGE, GATHER, COLLECT, RESCUE }

## Swings per gather cycle; feel only, the cycle length comes from data.
const SWINGS_PER_CYCLE: int = 2
## Holding to cancel prevents losing a half-built site to a stray key press.
const CANCEL_HOLD_SECONDS: float = 1.0
## Hints are refreshed every frame while relevant; this keeps them up between frames.
const HINT_SECONDS: float = 0.2
const BLOCKED_HINT_SECONDS: float = 2.5
const DEPOSIT_GROUP: StringName = &"deposit_points"
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE

var action: Action = Action.NONE
## GatherNode, ConstructionSite or storage point, depending on action; null for NONE.
var target: Node3D = null
## Seconds into the current gather cycle or cancel hold.
var progress: float = 0.0
## Resource of a node in reach that was skipped because it has nowhere to go, or "".
var blocked_resource: String = ""

var _unit_timer: float = 0.0
## Ground drop being collected (COLLECT), or "".
var _drop_target: String = ""
## The site the player has stood in reach of, and for how long: delivery waits for deliver_delay_seconds
## so walking past a plot does not drop materials into it (playtest 1).
var _dwell_site: ConstructionSite = null
var _dwell_seconds: float = 0.0
## Set after a cancel attempt until the input is released, so one hold is one attempt.
var _cancel_latched: bool = false
## Routine hints wait until a blocked-cancel message has been shown long enough to read.
var _blocked_hint_until_msec: int = 0

@onready var _body: Node3D = get_parent()
@onready var _harvest: HarvestComponent = get_parent().get_node_or_null("HarvestComponent")


func _physics_process(delta: float) -> void:
	if not ActionInput.is_cancel_held():
		_cancel_latched = false
	blocked_resource = ""
	var balance: Balance = Sim.balance
	var site: ConstructionSite = _nearest_site(balance.site_range)
	_dwell_seconds = _dwell_seconds + delta if site == _dwell_site else 0.0
	_dwell_site = site
	var choice: Array = _choose(site, balance)
	if choice[0] != action or choice[1] != target:
		action = choice[0]
		target = choice[1]
		progress = 0.0
		_unit_timer = INF # first unit moves the moment an action starts
	match action:
		Action.CANCEL:
			_step_cancel(delta)
		Action.DELIVER:
			_step_units(delta, balance.deliver_seconds_per_unit, _deliver_one)
		Action.PICKUP:
			_step_units(delta, balance.cache_seconds_per_unit, _pickup_one.bind(true) if target == null else _collect_found)
		Action.COLLECT:
			_step_units(delta, balance.drop_seconds_per_unit, _collect_drop)
		Action.RESCUE:
			Sim.simulation.population.rescue((target as SurvivorSpot).survivor_id)
		Action.STORAGE:
			_step_units(delta, balance.deposit_seconds_per_unit, _storage_one.bind(true))
		Action.GATHER:
			_step_gather(delta)
	_update_site_hint(site)


func _choose(site: ConstructionSite, balance: Balance) -> Array:
	var ledger: ResourceLedger = Sim.simulation.ledger
	if site != null and not _cancel_latched and ActionInput.is_cancel_held() and ledger.get_inventory_total(site.site_id) > 0:
		return [Action.CANCEL, site]
	if site != null and _site_need_carried(site) != "" and (action == Action.DELIVER or _dwell_seconds >= balance.deliver_delay_seconds):
		return [Action.DELIVER, site]
	var survivor: SurvivorSpot = _nearest_rescuable(balance.rescue_range)
	if survivor != null:
		return [Action.RESCUE, survivor]
	var survival: PlayerSurvival = Sim.simulation.survival
	if survival.has_cache() and _flat_distance(survival.cache_position) <= balance.cache_pickup_range and _pickup_one(false):
		return [Action.PICKUP, null]
	var found: BuriedCache = _nearest_open_cache(balance.cache_pickup_range)
	if found != null:
		return [Action.PICKUP, found]
	_drop_target = _nearest_drop(balance.drop_pickup_range)
	if not _drop_target.is_empty():
		return [Action.COLLECT, null]
	var depot: Node3D = _nearest_in_group(DEPOSIT_GROUP, balance.deposit_range)
	if depot != null and _storage_one(false):
		return [Action.STORAGE, depot]
	var node: GatherNode = null if _harvest != null and _harvest.using_tool else _find_gather_target(balance.gather_range, ledger)
	if node != null:
		return [Action.GATHER, node]
	return [Action.NONE, null]


func _step_units(delta: float, interval: float, step: Callable) -> void:
	_unit_timer = minf(_unit_timer + delta, interval) if _unit_timer != INF else interval
	while _unit_timer >= interval:
		_unit_timer -= interval
		if not step.call():
			_unit_timer = 0.0
			return


func _step_gather(delta: float) -> void:
	var node: GatherNode = target
	var swing: float = node.def.cycle_seconds / SWINGS_PER_CYCLE
	var swings_before: int = floori(progress / swing)
	progress += delta
	if floori(progress / swing) > swings_before:
		hit.emit(node)
	if progress >= node.def.cycle_seconds:
		progress = 0.0
		Sim.simulation.resource_nodes.gather(node.node_id, Sim.simulation.ledger, PLAYER, _room_for(node.def.resource_id))


func _step_cancel(delta: float) -> void:
	var site: ConstructionSite = target
	progress += delta
	if progress < CANCEL_HOLD_SECONDS:
		return
	_cancel_latched = true
	var result: TransactionResult = Sim.simulation.construction.cancel(site.site_id, [STORAGE, PLAYER] as Array[String])
	if result.reason == "no_room_for_refund":
		site.set_hint("No room to refund - free up storage or backpack", BLOCKED_HINT_SECONDS)
		_blocked_hint_until_msec = Time.get_ticks_msec() + int(BLOCKED_HINT_SECONDS * 1000.0)


func _deliver_one() -> bool:
	var site: ConstructionSite = target
	var resource_id: String = _site_need_carried(site)
	if resource_id.is_empty():
		return false
	var ledger: ResourceLedger = Sim.simulation.ledger
	var construction: ConstructionLedger = Sim.simulation.construction
	var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, mini(ledger.get_amount(PLAYER, resource_id), construction.get_remaining(site.site_id, resource_id)))
	return construction.deliver(site.site_id, PLAYER, resource_id, amount).ok


## One unit from the dropped pack, under the same no-softlock limit as gathering.
## With execute = false it only reports whether a step is possible.
func _pickup_one(execute: bool) -> bool:
	var ledger: ResourceLedger = Sim.simulation.ledger
	for resource_id: String in ledger.get_resources(PlayerSurvival.CACHE):
		var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, mini(ledger.get_amount(PlayerSurvival.CACHE, resource_id), _room_for(resource_id)))
		if amount > 0 and ledger.get_free_capacity(PLAYER, resource_id) > 0:
			return not execute or Sim.simulation.survival.collect_cache(resource_id, amount).ok
	return false


## One unit from the targeted revealed buried cache, under the no-softlock limit.
func _collect_found() -> bool:
	var cache: BuriedCache = target
	return _found_step(cache.cache_id, true)


func _found_step(cache_id: String, execute: bool) -> bool:
	var discoveries: ThawDiscoveries = Sim.simulation.discoveries
	# A cache still under the snow cannot be collected; choosing it anyway blocked gathering nearby.
	if not discoveries.is_revealed(cache_id):
		return false
	for resource_id: String in discoveries.get_cache_resources(cache_id):
		var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, mini(discoveries.get_cache_amount(cache_id, resource_id), _room_for(resource_id)))
		if amount > 0 and Sim.simulation.ledger.get_free_capacity(PLAYER, resource_id) > 0:
			return not execute or discoveries.collect(cache_id, resource_id, amount, Sim.simulation.ledger, PLAYER).ok
	return false


func _nearest_open_cache(reach: float) -> BuriedCache:
	var best: BuriedCache = null
	for node: Node in get_tree().get_nodes_in_group(BuriedCache.GROUP):
		var cache: BuriedCache = node
		if _flat_distance(cache.global_position) <= reach and _found_step(cache.cache_id, false) \
				and (best == null or _flat_distance(cache.global_position) < _flat_distance(best.global_position)):
			best = cache
	return best


## One storage step: deposit one unit beyond what active sites still need, else pick up one unit
## they need. With execute = false it only reports whether a step is possible.
func _storage_one(execute: bool) -> bool:
	var ledger: ResourceLedger = Sim.simulation.ledger
	var construction: ConstructionLedger = Sim.simulation.construction
	for resource_id: String in ledger.get_resources(PLAYER):
		# Heat before construction: fuel below the reserve gets topped up even with needed wood.
		# Whole units: the fires burn slivers every tick, and topping up each sliver played the deposit
		# sound without end while nothing visibly moved (playtest 1).
		var fuel_short: int = _fuel_reserve(resource_id) - ledger.get_amount(STORAGE, resource_id)
		var fuel_top_up: int = mini(ResourceLedger.MILLI_PER_UNIT, ledger.get_amount(PLAYER, resource_id)) if fuel_short > 0 else 0
		var excess: int = maxi(ledger.get_amount(PLAYER, resource_id) - construction.get_outstanding(resource_id), fuel_top_up)
		var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, excess)
		if excess > 0 and ledger.get_free_capacity(STORAGE, resource_id) > 0:
			return not execute or ledger.transfer(PLAYER, STORAGE, resource_id, amount).ok
	for resource_id: String in _needed_resources(construction):
		var missing: int = construction.get_outstanding(resource_id) - ledger.get_amount(PLAYER, resource_id)
		var spare: int = ledger.get_amount(STORAGE, resource_id) - _fuel_reserve(resource_id)
		var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, mini(missing, spare))
		if amount > 0 and ledger.get_free_capacity(PLAYER, resource_id) > 0:
			return not execute or ledger.transfer(STORAGE, PLAYER, resource_id, amount).ok
	return false


## Milli-units of a resource the storage step leaves in storage as fuel (0 if nothing burns it).
func _fuel_reserve(resource_id: String) -> int:
	return Sim.simulation.fuel_reserve_milli(resource_id)


## First resource (sorted) the site still needs and the player carries, or "".
func _site_need_carried(site: ConstructionSite) -> String:
	var construction: ConstructionLedger = Sim.simulation.construction
	if construction.get_state(site.site_id) != ConstructionLedger.ACTIVE:
		return ""
	for resource_id: String in _sorted_keys(site.def.cost_milli):
		if construction.get_remaining(site.site_id, resource_id) > 0 and Sim.simulation.ledger.get_amount(PLAYER, resource_id) > 0:
			return resource_id
	return ""


func _needed_resources(construction: ConstructionLedger) -> Array[String]:
	var ids: Array[String] = []
	for site_id: String in construction.get_active_sites():
		for resource_id: String in construction.get_def(site_id).cost_milli:
			if not ids.has(resource_id):
				ids.append(resource_id)
	ids.sort()
	return ids


func _update_site_hint(site: ConstructionSite) -> void:
	if site == null or Sim.simulation.ledger.get_inventory_total(site.site_id) == 0 			or Time.get_ticks_msec() < _blocked_hint_until_msec:
		return
	if action == Action.CANCEL:
		site.set_hint("Cancelling... %d%%" % roundi(100.0 * progress / CANCEL_HOLD_SECONDS), HINT_SECONDS)
	elif not _cancel_latched:
		site.set_hint("Hold C / (B) to cancel and refund", HINT_SECONDS)


func _nearest_site(reach: float) -> ConstructionSite:
	var best: ConstructionSite = null
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if site.get_state() == ConstructionLedger.ACTIVE and _flat_distance(site.global_position) <= reach \
				and (best == null or _flat_distance(site.global_position) < _flat_distance(best.global_position)):
			best = site
	return best


func _nearest_in_group(group: StringName, reach: float) -> Node3D:
	var best: Node3D = null
	for node: Node in get_tree().get_nodes_in_group(group):
		var point: Node3D = node
		if _flat_distance(point.global_position) <= reach and (best == null or _flat_distance(point.global_position) < _flat_distance(best.global_position)):
			best = point
	return best


func _find_gather_target(reach: float, ledger: ResourceLedger) -> GatherNode:
	# Keep the current node while valid so passing near another one never resets progress.
	if action == Action.GATHER and _can_gather(target, reach, ledger):
		return target
	var best: GatherNode = null
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		var candidate: GatherNode = node
		if _can_gather(candidate, reach, ledger) and (best == null or _flat_distance(candidate.global_position) < _flat_distance(best.global_position)):
			best = candidate
	return best


## One unit from the targeted log or fragment, under the no-softlock limit.
func _collect_drop() -> bool:
	var harvesting: Harvesting = Sim.simulation.harvesting
	var resource_id: String = harvesting.get_drop_resource(_drop_target)
	var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, mini(harvesting.get_drop_amount(_drop_target), _room_for(resource_id)))
	if amount <= 0 or Sim.simulation.ledger.get_free_capacity(PLAYER, resource_id) <= 0:
		return false
	return harvesting.collect(_drop_target, PLAYER, amount).ok


## Nearest log or fragment within reach the player may take, or "". A drop with nowhere to go
## (no-softlock limit) stays on the ground and is reported as blocked.
func _nearest_drop(reach: float) -> String:
	var harvesting: Harvesting = Sim.simulation.harvesting
	var ledger: ResourceLedger = Sim.simulation.ledger
	var best: String = ""
	var best_distance: float = INF
	for drop_id: String in harvesting.get_drops():
		var at: Vector2 = harvesting.get_drop_position(drop_id)
		var distance: float = _flat_distance(Vector3(at.x, 0.0, at.y))
		if distance > reach or distance >= best_distance:
			continue
		var resource_id: String = harvesting.get_drop_resource(drop_id)
		if ledger.get_free_capacity(PLAYER, resource_id) <= 0:
			continue
		if _room_for(resource_id) <= 0:
			blocked_resource = resource_id
			continue
		best = drop_id
		best_distance = distance
	return best


func _can_gather(node: GatherNode, reach: float, ledger: ResourceLedger) -> bool:
	var resource_id: String = node.def.resource_id
	if node.needs_tool():
		return false
	if _flat_distance(node.global_position) > reach or node.get_remaining() <= 0 or ledger.get_free_capacity(PLAYER, resource_id) <= 0:
		return false
	if _room_for(resource_id) <= 0:
		blocked_resource = resource_id
		return false
	return true


## Milli-units of a resource the player may still pick up: what active sites need beyond what is
## carried, plus free storage. Keeps every carried unit deliverable or depositable.
func _room_for(resource_id: String) -> int:
	var ledger: ResourceLedger = Sim.simulation.ledger
	var need: int = Sim.simulation.construction.get_outstanding(resource_id)
	return need - ledger.get_amount(PLAYER, resource_id) + ledger.get_free_capacity(STORAGE, resource_id)


func _flat_distance(point: Vector3) -> float:
	return Vector2(point.x - _body.global_position.x, point.z - _body.global_position.z).length()


static func _sorted_keys(source: Dictionary[String, int]) -> Array[String]:
	var keys: Array[String] = Array(source.keys(), TYPE_STRING, &"", null)
	keys.sort()
	return keys


## Nearest survivor in reach whom the settlement can take in now (blocked ones explain themselves).
func _nearest_rescuable(reach: float) -> SurvivorSpot:
	var best: SurvivorSpot = null
	for node: Node in get_tree().get_nodes_in_group(SurvivorSpot.GROUP):
		var spot: SurvivorSpot = node
		if _flat_distance(spot.global_position) <= reach and spot.can_rescue() 				and (best == null or _flat_distance(spot.global_position) < _flat_distance(best.global_position)):
			best = spot
	return best

