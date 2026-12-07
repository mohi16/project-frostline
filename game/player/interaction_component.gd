class_name InteractionComponent
extends Node
## The player's interactions (spec 7, reworked in QOL-B after playtest 1). Walking somewhere never
## spends or moves resources: deliveries, storage, caches, the dropped pack and rescues need the
## interact input (E / gamepad A) on the highlighted target. Picking up logs, fragments and fish on
## the ground and foraging stay automatic.
##
## Focus: of everything interactable in reach, one target is highlighted, chosen by priority, then by
## distance weighted with the player's facing:
##   RESCUE (a survivor who can join) > DELIVER (an open plot needing something carried) >
##   PICKUP (dropped pack, revealed supply cache) > STORAGE (something to deposit or take) >
##   plot info (an open plot needing nothing carried) > INSPECT (a finished building) > storage info.
## Holding interact runs the focus's action and locks it: the target never switches while held. When
## the locked action ends (plot finished, pack full, out of reach), nothing else starts until the
## input is released and pressed again. Releasing stops at once. CANCEL (hold C) is unchanged.
## No-softlock rule: the player never picks up more of a resource than active sites still need
## plus free storage for it, so everything carried can always be delivered or deposited.
## Sends commands to the simulation only; never changes amounts itself.

## A swing landed on target. The last swing of a cycle is the one that gathers.
signal hit(target: GatherNode)
## The player pressed interact on a finished building.
signal inspected(site: ConstructionSite)
## QOL-C: the player pressed interact at storage; the storage panel opens.
signal storage_requested(depot: Node3D)
## P5: interact at the finished workshop.
signal workshop_requested(site: ConstructionSite)

enum Action { NONE, CANCEL, DELIVER, PICKUP, STORAGE, GATHER, COLLECT, RESCUE, INSPECT }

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
## P1: the input action prompts name (its glyph comes from InputPrompts for the active device).
const INTERACT_ACTION: StringName = &"interact"
## Distance weight of facing: straight ahead counts as FACING_GAIN closer, behind as FACING_GAIN farther.
const FACING_GAIN: float = 0.25
## Upper bound on unit steps in one quick storage command (a full backpack each way and then some).
const QUICK_STORAGE_LIMIT: int = 200
## Focus priority tiers (lower wins).
enum Tier { RESCUE, DELIVER, PICKUP, STORAGE, PLOT_INFO, INSPECT, STORAGE_INFO }

var action: Action = Action.NONE
## GatherNode, ConstructionSite, SurvivorSpot, BuriedCache or storage point; null for NONE.
var target: Node3D = null
## Seconds into the current gather cycle or cancel hold.
var progress: float = 0.0
## Resource of a node in reach that was skipped because it has nowhere to go, or "".
var blocked_resource: String = ""
## The highlighted interactable (null for the dropped pack, which has no node, or for nothing).
var focus: Node3D = null
## Whether anything is highlighted, and where (the dropped pack has a position but no node).
var has_focus: bool = false
var focus_position: Vector3 = Vector3.ZERO
## What interact does on the focus (NONE: information only).
var focus_action: Action = Action.NONE
## Prompt for the focus in plain text ("Hold E Build Campfire"), or why nothing can be done.
var prompt: String = ""
## P1: what interact does on the focus ("Build Campfire"), "" when it does nothing (prompt says why).
var prompt_verb: String = ""
## Whether interact is held for it (deliver, take, quick storage) or pressed (rescue, inspect, panel).
var prompt_hold: bool = false
## A held interaction ended; nothing starts until the input is released.
var awaiting_release: bool = false
## QOL-C: interact at storage opens the storage panel. Scripted players (headless runner, tests) set
## false: holding interact there then runs the quick step (deposit what plots don't need, take what
## they do), as before.
var storage_opens_panel: bool = true
## P3: whether salvage sites can be the focus. Scripted players hold interact all the time; they set
## this false unless they mean to explore, so walking past a ruin does not search it.
var takes_salvage: bool = true

var _unit_timer: float = 0.0
## Ground drop being collected (COLLECT), or "".
var _drop_target: String = ""
## Set after a cancel attempt until the input is released, so one hold is one attempt.
var _cancel_latched: bool = false
## Routine hints wait until a blocked-cancel message has been shown long enough to read.
var _blocked_hint_until_msec: int = 0
## The held interaction's target and action (locked until released).
var _locked: bool = false
var _locked_target: Node3D = null
var _locked_action: Action = Action.NONE

@onready var _body: Node3D = get_parent()
@onready var _harvest: HarvestComponent = get_parent().get_node_or_null("HarvestComponent")


func _physics_process(delta: float) -> void:
	step(delta, ActionInput.is_interact_held(), ActionInput.is_interact_just_pressed(), ActionInput.is_cancel_held())


## One frame of interaction with the given input state. The game feeds it the real input; scripted
## players (headless runner, tests) call it with their own decisions, under the same rules.
func step(delta: float, interact_held: bool, interact_pressed: bool, cancel_held: bool) -> void:
	if not cancel_held:
		_cancel_latched = false
	if not interact_held:
		awaiting_release = false
		_locked = false
	blocked_resource = ""
	var balance: Balance = Sim.balance
	var site: ConstructionSite = _nearest_site(balance.site_range)
	if _locked and not _action_possible(_locked_action, _locked_target, balance):
		# The held action is done or out of reach: never switch silently to something else.
		_locked = false
		awaiting_release = true
	if _locked:
		_set_focus(_locked_target, _locked_action, balance)
	else:
		_select_focus(balance)
	var choice: Array = _choose(site, balance, interact_held, interact_pressed, cancel_held)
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
		Action.INSPECT:
			if (target as ConstructionSite).def.id == Equipment.WORKSHOP:
				workshop_requested.emit(target as ConstructionSite)
			else:
				inspected.emit(target as ConstructionSite)
		Action.GATHER:
			_step_gather(delta)
	_update_site_hint(site)


func _choose(site: ConstructionSite, balance: Balance, interact_held: bool, interact_pressed: bool, cancel_held: bool) -> Array:
	var ledger: ResourceLedger = Sim.simulation.ledger
	if site != null and not _cancel_latched and cancel_held and ledger.get_inventory_total(site.site_id) > 0:
		return [Action.CANCEL, site]
	if focus_action == Action.INSPECT:
		if interact_pressed:
			return [Action.INSPECT, focus]
	elif focus_action == Action.STORAGE and storage_opens_panel:
		if interact_pressed:
			storage_requested.emit(focus)
	elif focus_action != Action.NONE and interact_held and not awaiting_release:
		_locked = true
		_locked_target = focus
		_locked_action = focus_action
		return [focus_action, focus]
	_drop_target = _nearest_drop(balance.drop_pickup_range)
	if not _drop_target.is_empty():
		return [Action.COLLECT, null]
	var node: GatherNode = null if _harvest != null and _harvest.using_tool else _find_gather_target(balance.gather_range, ledger)
	if node != null:
		return [Action.GATHER, node]
	return [Action.NONE, null]


## Whether action on target can still run (in reach and something to do).
func _action_possible(kind: Action, node: Node3D, balance: Balance) -> bool:
	match kind:
		Action.DELIVER:
			var site: ConstructionSite = node
			return _flat_distance(site.global_position) <= balance.site_range and _site_need_carried(site) != ""
		Action.STORAGE:
			return _flat_distance(node.global_position) <= balance.deposit_range and _storage_one(false)
		Action.PICKUP:
			if node == null:
				var survival: PlayerSurvival = Sim.simulation.survival
				return survival.has_cache() and _flat_distance(survival.cache_position) <= balance.cache_pickup_range and _pickup_one(false)
			return _flat_distance(node.global_position) <= cache_reach(node as BuriedCache, balance) and _found_step((node as BuriedCache).cache_id, false)
		Action.RESCUE:
			return _flat_distance(node.global_position) <= balance.rescue_range and (node as SurvivorSpot).can_rescue()
	return false


## Picks the highlighted interactable: priority tier first, then facing-weighted distance.
func _select_focus(balance: Balance) -> void:
	var best: Array = [] # [tier, score, node, action, position]
	var consider: Callable = func(tier: int, node: Node3D, kind: Action, at: Vector3) -> void:
		var score: float = _facing_distance(at)
		if best.is_empty() or tier < best[0] or (tier == best[0] and score < best[1]):
			best.assign([tier, score, node, kind, at])
	for node: Node in get_tree().get_nodes_in_group(SurvivorSpot.GROUP):
		var spot: SurvivorSpot = node
		if _flat_distance(spot.global_position) <= balance.rescue_range and spot.can_rescue():
			consider.call(Tier.RESCUE, spot, Action.RESCUE, spot.global_position)
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if _flat_distance(site.global_position) > balance.site_range:
			continue
		match site.get_state():
			ConstructionLedger.ACTIVE:
				var carried: bool = _site_need_carried(site) != ""
				consider.call(Tier.DELIVER if carried else Tier.PLOT_INFO, site, Action.DELIVER if carried else Action.NONE, site.global_position)
			ConstructionLedger.COMPLETE:
				consider.call(Tier.INSPECT, site, Action.INSPECT, site.global_position)
	var survival: PlayerSurvival = Sim.simulation.survival
	if survival.has_cache() and _flat_distance(survival.cache_position) <= balance.cache_pickup_range:
		consider.call(Tier.PICKUP, null, Action.PICKUP if _pickup_one(false) else Action.NONE, survival.cache_position)
	for node: Node in get_tree().get_nodes_in_group(BuriedCache.GROUP):
		var cache: BuriedCache = node
		if cache.def.on_surface and not takes_salvage:
			continue
		if _flat_distance(cache.global_position) <= cache_reach(cache, balance) and Sim.simulation.discoveries.is_revealed(cache.cache_id) \
				and (not Sim.simulation.discoveries.get_cache_resources(cache.cache_id).is_empty() or Sim.simulation.discoveries.has_unfound(cache.cache_id)):
			consider.call(Tier.PICKUP, cache, Action.PICKUP if _found_step(cache.cache_id, false) else Action.NONE, cache.global_position)
	var depot: Node3D = _nearest_in_group(DEPOSIT_GROUP, balance.deposit_range)
	if depot != null:
		var useful: bool = storage_opens_panel or _storage_one(false)
		consider.call(Tier.STORAGE if useful else Tier.STORAGE_INFO, depot, Action.STORAGE if useful else Action.NONE, depot.global_position)
	if best.is_empty():
		has_focus = false
		focus = null
		focus_action = Action.NONE
		prompt = ""
		prompt_verb = ""
		return
	_set_focus(best[2], best[3], balance, best[4])


func _set_focus(node: Node3D, kind: Action, _balance: Balance, at: Vector3 = Vector3.INF) -> void:
	has_focus = true
	focus = node
	focus_action = kind
	focus_position = node.global_position if node != null else (Sim.simulation.survival.cache_position if at == Vector3.INF else at)
	var verb_note: Array = _prompt_for(node, kind)
	prompt_verb = verb_note[0]
	prompt_hold = verb_note[1]
	prompt = InputPrompts.plain(INTERACT_ACTION, prompt_verb, prompt_hold) if not prompt_verb.is_empty() else verb_note[2]


## [verb, hold, note]: what interact does on the focus, or (no verb) why nothing can be done there.
func _prompt_for(node: Node3D, kind: Action) -> Array:
	if node is SurvivorSpot:
		return ["Rescue", false, ""]
	if node is ConstructionSite:
		var site: ConstructionSite = node
		var name: String = site.def.display_name
		if kind == Action.DELIVER:
			return ["Build " + name, true, ""]
		if kind == Action.INSPECT:
			return ["Make equipment" if site.def.id == Equipment.WORKSHOP else "Inspect " + name, false, ""]
		return ["", false, "%s needs %s" % [name, " and ".join(_site_needs(site))]]
	if node is BuriedCache:
		var cache_def: BuriedCacheDef = (node as BuriedCache).def
		var verb: String = "Search " + cache_def.display_name if cache_def.on_surface else "Take supplies"
		return [verb, true, ""] if kind == Action.PICKUP else ["", false, cache_def.display_name + " - no room"]
	if node == null:
		return ["Take your pack", true, ""] if kind == Action.PICKUP else ["", false, "Your pack - backpack full"]
	if kind == Action.STORAGE and storage_opens_panel:
		return ["Storage", false, ""]
	return ["Use storage", true, ""] if kind == Action.STORAGE else ["", false, "Storage - nothing to move"]


## Resources an open plot still needs, sorted.
func _site_needs(site: ConstructionSite) -> PackedStringArray:
	var needs: PackedStringArray = []
	for resource_id: String in _sorted_keys(site.def.cost_milli):
		if Sim.simulation.construction.get_remaining(site.site_id, resource_id) > 0:
			needs.append(resource_id)
	return needs


## Distance weighted by facing: straight ahead counts closer, behind farther.
func _facing_distance(at: Vector3) -> float:
	var distance: float = _flat_distance(at)
	var to: Vector2 = Vector2(at.x - _body.global_position.x, at.z - _body.global_position.z)
	if to.length() < 0.001:
		return 0.0
	var forward3: Vector3 = -_body.global_basis.z
	var forward: Vector2 = Vector2(forward3.x, forward3.z)
	var facing: float = forward.normalized().dot(to.normalized()) if forward.length() > 0.001 else 0.0
	return distance * (1.0 - FACING_GAIN * facing)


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


## P3: salvage sites are searched from further away than a crate is taken.
static func cache_reach(cache: BuriedCache, balance: Balance) -> float:
	return balance.salvage_reach if cache.def.on_surface else balance.cache_pickup_range


## One unit from the targeted revealed buried cache, under the no-softlock limit.
func _collect_found() -> bool:
	var cache: BuriedCache = target
	return _found_step(cache.cache_id, true)


func _found_step(cache_id: String, execute: bool) -> bool:
	var discoveries: ThawDiscoveries = Sim.simulation.discoveries
	# A cache still under the snow cannot be collected; choosing it anyway blocked gathering nearby.
	if not discoveries.is_revealed(cache_id):
		return false
	# P3: what is found there (blueprints, items) is found by searching, even with no room for supplies.
	if discoveries.has_unfound(cache_id):
		return not execute or discoveries.search(cache_id)
	for resource_id: String in discoveries.get_cache_resources(cache_id):
		var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, mini(discoveries.get_cache_amount(cache_id, resource_id), _room_for(resource_id)))
		if amount > 0 and Sim.simulation.ledger.get_free_capacity(PLAYER, resource_id) > 0:
			return not execute or discoveries.collect(cache_id, resource_id, amount, Sim.simulation.ledger, PLAYER).ok
	return false


## QOL-C: the storage quick step as one command (storage panel button "Take what open plots need"):
## tops up the fuel reserve, deposits what open plots do not need, takes what they do. Returns the
## milli-units moved.
func quick_storage() -> int:
	var moved: int = 0
	var ledger: ResourceLedger = Sim.simulation.ledger
	var before: int = ledger.get_inventory_total(PLAYER)
	for i: int in QUICK_STORAGE_LIMIT:
		var carried: int = ledger.get_inventory_total(PLAYER)
		if not _storage_one(true):
			break
		moved += absi(ledger.get_inventory_total(PLAYER) - carried)
	return moved if moved > 0 else absi(ledger.get_inventory_total(PLAYER) - before)


## Whether the player could take anything from that revealed cache right now (room in the pack and
## somewhere to put it). For the cache's own label (FB-09).
func can_take_from_cache(cache_id: String) -> bool:
	return _found_step(cache_id, false)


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
		# Whole units (FB-07): the fires burn slivers every tick, and topping up each sliver moved a few
		# thousandths of a unit per tick with a deposit sound each, while nothing visibly changed.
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
		# Only a whole unit above the reserve (FB-07): a fresh one-unit fuel top-up minus what the fire
		# burned since was handed straight back, then topped up again, every tick.
		if amount > 0 and spare >= ResourceLedger.MILLI_PER_UNIT and ledger.get_free_capacity(PLAYER, resource_id) > 0:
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

