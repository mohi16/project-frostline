class_name Worker
extends Node3D
## A settler at work (Phase 8B): walks to a claimed node (tree, fishing hole) within its workplace's
## radius, works it with the same Harvesting commands as the player (at its productivity), walks over
## the pieces to collect them into its own inventory and carries them to storage. Production happens
## in the simulation when a piece breaks off; nothing here creates resources. A worker who cannot work
## (starving, workplace frozen) first carries its load to storage, then stands still; one caught on
## frozen ground by a Cold Surge goes to the nearest shelter (Phase 8C).

enum Task { IDLE, TO_TREE, CHOP, TO_DROP, COLLECT, TO_STORAGE, UNLOAD, SHELTER }

## Radius of a tree or rock trunk for path detours (scaled with the prop).
const TRUNK_RADIUS: float = 0.55
const ARRIVED: float = 0.05
const DEPOSIT_GROUP: StringName = &"deposit_points"
## How close to a shelter a sheltering worker waits.
const SHELTER_REACH: float = 1.5
## A worker who found nothing to work waits this long before looking again (Phase 9B: 50 idle workers
## rescanning every node each frame cost half a frame).
const RETRY_SECONDS: float = 1.0

var settler_id: String = ""
var site: ConstructionSite
var task: Task = Task.IDLE

var _scheduler: TaskScheduler
var _tree: GatherNode = null
var _drop: String = ""
var _path: Array[Vector2] = []
var _path_goal: Vector2 = Vector2.INF
var _unit_timer: float = 0.0
## The last unload found no room in storage.
var _storage_full: bool = false
var _retry_in: float = 0.0
## Its strikes left pieces on the ground that it has not picked up yet.
var _drops_waiting: bool = false


func setup(id: String, workplace: ConstructionSite, scheduler: TaskScheduler) -> void:
	settler_id = id
	site = workplace
	_scheduler = scheduler
	# Spread over the retry interval (deterministic per settler), so idle workers never all look at once.
	_retry_in = RETRY_SECONDS * (absi(hash(id)) % 100) / 100.0


func inventory() -> String:
	return Workforce.inventory_for(settler_id)


## One frame of work. Called by the TaskScheduler (or the headless runner) with the frame time.
func step(delta: float) -> void:
	var sim: Simulation = Sim.simulation
	var balance: Balance = Sim.balance
	sim.workforce.report_position(settler_id, Vector2(global_position.x, global_position.z))
	var speed: float = sim.workforce.productivity(settler_id)
	var resource_id: String = site.def.profession.resource_id
	var carried: int = sim.ledger.get_inventory_total(inventory())
	if speed <= 0.0:
		_release_tree()
		if carried > 0:
			# Stopped, but the load still goes home: it may be the fuel or food the settlement needs.
			_haul(delta, balance, sim, carried)
		elif sim.workforce.state(settler_id) == Workforce.SHELTERING:
			var shelter: Node3D = _nearest_shelter()
			if shelter != null:
				_move_to(Vector2(shelter.global_position.x, shelter.global_position.z), SHELTER_REACH, delta)
			task = Task.SHELTER
		else:
			task = Task.IDLE
		return
	var full: bool = sim.ledger.get_free_capacity(inventory(), resource_id) <= 0
	if task == Task.UNLOAD or task == Task.TO_STORAGE or full:
		_haul(delta, balance, sim, carried)
		return
	_drop = _nearest_drop(resource_id) if _drops_waiting else ""
	_drops_waiting = not _drop.is_empty()
	if not _drop.is_empty():
		var at: Vector2 = sim.harvesting.get_drop_position(_drop)
		if _move_to(at, balance.drop_pickup_range * 0.6, delta):
			task = Task.COLLECT
			_tick_units(delta, balance.drop_seconds_per_unit / speed, _collect_one)
		else:
			task = Task.TO_DROP
		return
	if _tree == null or not _tree.is_standing() or not _scheduler.workable(_tree):
		_release_tree()
		_retry_in -= delta
		if _retry_in <= 0.0:
			_tree = _scheduler.claim_tree(self, resource_id)
			_retry_in = RETRY_SECONDS if _tree == null else 0.0
	if _tree == null:
		if carried > 0:
			_haul(delta, balance, sim, carried)
		else:
			task = Task.IDLE
		return
	var tree_at: Vector2 = Vector2(_tree.global_position.x, _tree.global_position.z)
	if _move_to(tree_at, balance.gather_range - 0.6, delta):
		task = Task.CHOP
		var tool: ToolDef = HarvestComponent.tool_for(site.def.profession.tool_kind)
		var result: Dictionary = sim.harvesting.strike(settler_id, _tree.node_id, tool, false, speed)
		if not (result["drops"] as Array).is_empty():
			_drops_waiting = true
	else:
		task = Task.TO_TREE


## What the worker is doing, or why it is not working, for its status label.
func status_text() -> String:
	var job: ProfessionDef = site.def.profession
	if task == Task.UNLOAD:
		return "Waiting for storage space" if _storage_full else "Delivering %s to storage" % job.resource_id
	if task == Task.TO_STORAGE:
		return "Bringing %s to storage" % job.resource_id
	match Sim.simulation.workforce.state(settler_id):
		Workforce.STARVING:
			return "Hungry: no food in storage"
		Workforce.NO_HEAT:
			return "Too cold: workplace unheated"
		Workforce.SHELTERING:
			return "Sheltering from the Cold Surge" if task == Task.SHELTER else "Returning to shelter - Cold Surge"
	match task:
		Task.TO_TREE:
			return "Walking to a %s" % job.node_name
		Task.CHOP:
			return job.work_verb
		Task.TO_DROP, Task.COLLECT:
			return "Picking up %s" % job.piece_name
	return "No %ss in range" % job.node_name


## The tree this worker has claimed, or null.
func claimed_tree() -> GatherNode:
	return _tree


func _haul(delta: float, balance: Balance, sim: Simulation, carried: int) -> void:
	if carried <= 0:
		task = Task.IDLE
		return
	var depot: Node3D = _nearest_depot()
	if depot == null:
		return
	if _move_to(Vector2(depot.global_position.x, depot.global_position.z), balance.deposit_range - 0.6, delta):
		task = Task.UNLOAD
		_tick_units(delta, balance.worker_deposit_seconds_per_unit, _unload_one)
	else:
		task = Task.TO_STORAGE


func _collect_one() -> bool:
	var harvesting: Harvesting = Sim.simulation.harvesting
	if _drop.is_empty() or harvesting.get_drop_amount(_drop) <= 0:
		return false
	var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, harvesting.get_drop_amount(_drop))
	return harvesting.collect(_drop, inventory(), amount).ok


func _unload_one() -> bool:
	var ledger: ResourceLedger = Sim.simulation.ledger
	for resource_id: String in ledger.get_resources(inventory()):
		var amount: int = mini(ResourceLedger.MILLI_PER_UNIT, ledger.get_amount(inventory(), resource_id))
		# Whole units only: the fires free slivers of room every tick, and a nearly full storage
		# would otherwise take a sliver per tick (as FB-07 did for the player).
		if amount > 0 and ledger.get_free_capacity(Simulation.STORAGE, resource_id) >= amount \
				and ledger.transfer(inventory(), Simulation.STORAGE, resource_id, amount).ok:
			_storage_full = false
			if ledger.get_inventory_total(inventory()) == 0:
				task = Task.IDLE
			return true
	_storage_full = true # wait at the depot
	return false


func _tick_units(delta: float, interval: float, unit: Callable) -> void:
	_unit_timer += delta
	while _unit_timer >= interval:
		_unit_timer -= interval
		if not unit.call():
			_unit_timer = 0.0
			return


# Walks toward goal along a planned path; true once within stop_distance (horizontal).
func _move_to(goal: Vector2, stop_distance: float, delta: float) -> bool:
	var here: Vector2 = Vector2(global_position.x, global_position.z)
	if here.distance_to(goal) <= stop_distance:
		_path.clear()
		_path_goal = Vector2.INF
		return true
	if goal != _path_goal or _path.is_empty():
		_path = PathPlanner.plan(here, goal, _scheduler.obstacles(_tree))
		_path_goal = goal
		_unit_timer = 0.0
	var balance: Balance = Sim.balance
	var step_length: float = balance.player_move_speed * balance.worker_speed_multiplier \
		* Sim.simulation.movement_multiplier(here) * delta
	while step_length > 0.0 and not _path.is_empty():
		var waypoint: Vector2 = _path[0]
		var to_waypoint: Vector2 = waypoint - here
		# The last waypoint is the goal: stop at the reach, not on top of it.
		var room: float = to_waypoint.length() - (stop_distance * 0.9 if _path.size() == 1 else 0.0)
		if room <= ARRIVED:
			if _path.size() == 1:
				break
			_path.remove_at(0)
			continue
		var move: float = minf(step_length, room)
		here += to_waypoint.normalized() * move
		step_length -= move
		rotation.y = atan2(to_waypoint.x, to_waypoint.y)
	global_position = Vector3(here.x, global_position.y, here.y)
	return here.distance_to(goal) <= stop_distance


func _nearest_drop(resource_id: String) -> String:
	var harvesting: Harvesting = Sim.simulation.harvesting
	var here: Vector2 = Vector2(global_position.x, global_position.z)
	var camp: Vector2 = Vector2(site.global_position.x, site.global_position.z)
	var best: String = ""
	for drop_id: String in harvesting.get_drops():
		var at: Vector2 = harvesting.get_drop_position(drop_id)
		# Only logs this worker felled: the player's and the storm-felled ones are not its to take.
		if harvesting.get_drop_actor(drop_id) != settler_id or harvesting.get_drop_resource(drop_id) != resource_id 				or at.distance_to(camp) > site.def.work_radius:
			continue
		if best.is_empty() or here.distance_to(at) < here.distance_to(harvesting.get_drop_position(best)):
			best = drop_id
	return best


func _nearest_depot() -> Node3D:
	var best: Node3D = null
	for node: Node in get_tree().get_nodes_in_group(DEPOSIT_GROUP):
		var depot: Node3D = node
		if best == null or depot.global_position.distance_to(global_position) < best.global_position.distance_to(global_position):
			best = depot
	return best


func _nearest_shelter() -> Node3D:
	var best: Node3D = null
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var candidate: ConstructionSite = node
		if candidate.def.housing <= 0 or Sim.simulation.construction.get_state(candidate.site_id) != ConstructionLedger.COMPLETE:
			continue
		if best == null or candidate.global_position.distance_to(global_position) < best.global_position.distance_to(global_position):
			best = candidate
	return best


func _release_tree() -> void:
	if _tree != null:
		_scheduler.release_tree(self)
	_tree = null


func _exit_tree() -> void:
	if _scheduler != null:
		_scheduler.release_tree(self)
