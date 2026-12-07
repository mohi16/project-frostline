class_name Goals
extends RefCounted
## P4 (FB-20): after the tutorial, several goals are open at once: economy, exploration, equipment,
## settlement and the region's conclusion. Every goal points at real content (an open plot, a salvage
## site not yet searched, a freed survivor, an upgrade that can be made). One is recommended by a
## fixed priority (never by distance) and stays recommended until it is done or no longer possible;
## the player can track another one instead. Reads state only.

const SURGE: String = "Cold Surge"
const ECONOMY: String = "Economy"
const EXPLORATION: String = "Exploration"
const EQUIPMENT: String = "Equipment"
const SETTLEMENT: String = "Settlement"
const REGION: String = "Region"
## Recommendation order by category (earlier wins); ties by goal id.
const PRIORITY: Array[String] = [SURGE, SETTLEMENT, ECONOMY, EXPLORATION, EQUIPMENT, REGION]
## Plots that grow the economy; other plots are settlement (beds, heat, territory) or the region goal.
const ECONOMY_BUILDINGS: Array[String] = ["lumber_camp", "fishing_station", "logging_outpost", "storage_expansion", "workshop", "geothermal_station"]
const REGION_BUILDINGS: Array[String] = ["pass_waystation"]
## The tutorial ends with this building; until then the objective is the tutorial's one goal.
const TUTORIAL_END: String = "storage_expansion"

## The goal the player chose to track ("" = follow the recommendation). Not saved.
static var tracked: String = ""
## The current recommendation, kept until it is done or no longer available.
static var _recommended: String = ""


## Whether the tutorial chain is over and the open goals are offered.
static func is_open_play() -> bool:
	return Sim.simulation.construction.is_building_complete(TUTORIAL_END)


## Every goal open now: {"id", "title", "category", "target": Node3D}.
static func available(tree: SceneTree) -> Array[Dictionary]:
	var sim: Simulation = Sim.simulation
	var goals: Array[Dictionary] = []
	if sim.cold_surge.warning or sim.cold_surge.active:
		goals.append({"id": "surge", "title": "Hold out through the Cold Surge" if sim.cold_surge.active else "Get ready for the Cold Surge",
			"category": SURGE, "target": tree.get_first_node_in_group(InteractionComponent.DEPOSIT_GROUP)})
	for node: Node in tree.get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if site.get_state() != ConstructionLedger.ACTIVE:
			continue
		var category: String = REGION if REGION_BUILDINGS.has(site.def.id) else (ECONOMY if ECONOMY_BUILDINGS.has(site.def.id) else SETTLEMENT)
		goals.append({"id": "build:" + site.site_id, "title": "Build the " + site.def.display_name, "category": category, "target": site})
	for node: Node in tree.get_nodes_in_group(BuriedCache.GROUP):
		var cache: BuriedCache = node
		if cache.def.on_surface and (sim.discoveries.has_unfound(cache.cache_id) or not sim.discoveries.get_cache_resources(cache.cache_id).is_empty()):
			goals.append({"id": "explore:" + cache.cache_id, "title": "Search the " + cache.def.display_name, "category": EXPLORATION, "target": cache})
	for node: Node in tree.get_nodes_in_group(SurvivorSpot.GROUP):
		var spot: SurvivorSpot = node
		if sim.discoveries.is_revealed(spot.survivor_id) and not sim.population.is_rescued(spot.survivor_id):
			goals.append({"id": "rescue:" + spot.survivor_id, "title": "Rescue a survivor", "category": SETTLEMENT, "target": spot})
	var workshop: Node3D = _site_of(tree, Equipment.WORKSHOP)
	for def: EquipmentDef in Equipment.DEFS:
		var blocker: String = sim.equipment.blocker(def.id)
		if blocker.is_empty() or blocker == Equipment.REASON_MATERIALS:
			goals.append({"id": "equip:" + def.id, "title": "Make the " + def.display_name, "category": EQUIPMENT, "target": workshop})
	return goals


static func get_goal(tree: SceneTree, goal_id: String) -> Dictionary:
	for goal: Dictionary in available(tree):
		if goal["id"] == goal_id:
			return goal
	return {}


## The goal the HUD shows: the tracked one while it is open, else the recommendation.
static func current(tree: SceneTree) -> Dictionary:
	if not tracked.is_empty():
		var chosen: Dictionary = get_goal(tree, tracked)
		if not chosen.is_empty():
			return chosen
		tracked = ""
	return recommended(tree)


## The recommended goal: kept while still open, else the first by category priority and id.
static func recommended(tree: SceneTree) -> Dictionary:
	var goals: Array[Dictionary] = available(tree)
	for goal: Dictionary in goals:
		if goal["id"] == _recommended and (goal["category"] == SURGE or not goals.any(func(other: Dictionary) -> bool: return other["category"] == SURGE)):
			return goal
	goals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = PRIORITY.find(a["category"])
		var pb: int = PRIORITY.find(b["category"])
		return a["id"] < b["id"] if pa == pb else pa < pb)
	_recommended = goals[0]["id"] if not goals.is_empty() else ""
	return goals[0] if not goals.is_empty() else {}


## Player command: track a goal ("" = back to the recommendation).
static func track(goal_id: String) -> void:
	tracked = goal_id


static func reset() -> void:
	tracked = ""
	_recommended = ""


static func _site_of(tree: SceneTree, building_id: String) -> Node3D:
	for node: Node in tree.get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).def.id == building_id:
			return node
	return null
