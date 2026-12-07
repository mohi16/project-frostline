class_name Objectives
extends RefCounted
## QOL-F (FB-15): the current objective as a plan the player can act on. Tutorial (sim) decides which
## step is current; this turns it into a title with compact progress, the conditions still open, the
## one next action, and the place it happens. P1: the objective says what to do next; per-material
## counts live on the plot and the breakdown on the focused plot's card. Reads state only.

const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const DONE_COLOR: String = "#8fd18f"
const ICON_SIZE: int = 22
const TITLES: Dictionary[String, String] = {
	"gather_wood": "Chop a tree",
	"build_campfire": "Build the campfire",
	"build_shelter": "Build the shelter",
	"build_relay": "Build a heat relay",
	"rescue_survivor": "Rescue a survivor",
	"build_lumber_camp": "Build the lumber camp",
	"build_storage": "Expand your storage",
	"survive_surge": "Get ready for the Cold Surge",
	"build_geothermal": "Build the geothermal station",
	"build_fishing_station": "Build the fishing station",
	"reclaim_pass": "Reclaim the mountain pass",
	"": "Region 1 reclaimed - the pass is open. You have played all current content.",
}


static func current_step() -> String:
	return Tutorial.current_step(Sim.simulation)


static func title(step: String) -> String:
	return TITLES.get(step, "")


## Sub-objectives as rich-text lines, done ones in green; the last line is the next priority.
static func lines(tree: SceneTree, step: String) -> PackedStringArray:
	var sim: Simulation = Sim.simulation
	var out: PackedStringArray = []
	var definition: Dictionary = _step(step)
	if definition.has("building"):
		var site: ConstructionSite = site_for(tree, definition["building"])
		if site != null:
			out.append_array(site_lines(site))
	elif step == "gather_wood":
		out.append(_next(InputPrompts.line(&"tool_action", "at a tree to chop it", true, ICON_SIZE)))
	elif step == "rescue_survivor":
		var population: Population = sim.population
		var freed: bool = false
		for node: Node in tree.get_nodes_in_group(SurvivorSpot.GROUP):
			freed = freed or sim.discoveries.is_revealed((node as SurvivorSpot).survivor_id)
		out.append(_line(freed, "Thaw the ground around a survivor (spread heat toward the ice)"))
		out.append(_line(population.free_beds() > 0, "A free bed (beds %d, settlers %d)" % [population.housing_capacity(), population.get_population()]))
		var food: int = sim.ledger.get_amount(STORAGE, Population.FOOD)
		var needed: int = population.rescue_food_needed()
		out.append(_line(food >= needed, "%s food in storage %d/%d" % [Icons.bbcode("food", ICON_SIZE), _units(food), ceili(needed / 1000.0)]))
		if freed:
			out.append(_next(InputPrompts.line(&"interact", "at the survivor to rescue", false, ICON_SIZE)))
	elif step == "survive_surge":
		var wood: int = sim.ledger.get_amount(STORAGE, "wood")
		var reserve: int = Sim.balance.surge_fuel_reserve_milli
		out.append(_line(wood >= reserve, "%s wood in storage for the fires %d/%d" % [Icons.bbcode("wood", ICON_SIZE), _units(wood), _units(reserve)]))
		var overlay: String = InputPrompts.glyph(&"heat_overlay", ICON_SIZE)
		out.append(_line(sim.heat.deficit <= 0.0, "Enough heat for every building" + ("  " + overlay if not overlay.is_empty() else "")))
	return out


## Compact progress after the title: units delivered of the total for a building step, else "".
static func progress(tree: SceneTree, step: String) -> String:
	var definition: Dictionary = _step(step)
	if not definition.has("building"):
		return ""
	var site: ConstructionSite = site_for(tree, definition["building"])
	if site == null or site.get_state() != ConstructionLedger.ACTIVE:
		return ""
	var delivered: int = 0
	var total: int = 0
	for resource_id: String in site.def.cost_milli:
		delivered += Sim.simulation.construction.get_delivered(site.site_id, resource_id)
		total += site.def.cost_milli[resource_id]
	return "  %d/%d" % [_units(delivered), _units(total)]


## A plot's next action: what opens it, what is still to gather (backpack and spare storage count),
## or to bring what is at hand to the plot.
static func site_lines(site: ConstructionSite) -> PackedStringArray:
	var sim: Simulation = Sim.simulation
	var out: PackedStringArray = []
	var state: String = site.get_state()
	if state.is_empty():
		out.append(_line(false, "Opens after: " + unlock_text(site)))
		return out
	if state == ConstructionLedger.COMPLETE:
		return out
	var ids: Array[String] = Array(site.def.cost_milli.keys(), TYPE_STRING, &"", null)
	ids.sort()
	var to_gather: PackedStringArray = []
	var to_deliver: int = 0
	for resource_id: String in ids:
		var need: int = sim.construction.get_remaining(site.site_id, resource_id)
		if need <= 0:
			continue
		var carried: int = mini(sim.ledger.get_amount(PLAYER, resource_id), need)
		var spare: int = mini(maxi(sim.ledger.get_amount(STORAGE, resource_id) - StorageCommands.reserved(resource_id), 0), need - carried)
		var gather: int = need - carried - spare
		if gather > 0:
			to_gather.append("%d %s %s" % [ceili(gather / 1000.0), resource_id, Icons.bbcode(resource_id, ICON_SIZE)])
		to_deliver += need
	if not to_gather.is_empty():
		out.append(_next("Gather " + " and ".join(to_gather)))
	elif to_deliver > 0:
		var deliver: String = InputPrompts.line(&"interact", "at the plot", true, ICON_SIZE)
		out.append(_next(deliver if not deliver.is_empty() else "Bring it to the plot"))
	return out


## P4: the lines under an open-play goal: what to do next for it.
static func goal_lines(tree: SceneTree, goal: Dictionary) -> PackedStringArray:
	var goal_id: String = goal["id"]
	if goal_id.begins_with("build:"):
		return site_lines(goal["target"] as ConstructionSite)
	if goal_id.begins_with("explore:"):
		var search: String = InputPrompts.line(&"interact", "at it to search", true, ICON_SIZE)
		return [_next(search if not search.is_empty() else "Search it")]
	if goal_id.begins_with("rescue:"):
		return lines(tree, "rescue_survivor")
	if goal_id == "surge":
		return lines(tree, "survive_surge")
	if goal_id.begins_with("equip:"):
		var def: EquipmentDef = Equipment.get_def(goal_id.trim_prefix("equip:"))
		var missing: PackedStringArray = []
		for resource_id: String in def.cost_milli:
			var short: int = def.cost_milli[resource_id] - Sim.simulation.equipment.spare(resource_id)
			if short > 0:
				missing.append("%d %s %s" % [ceili(short / 1000.0), resource_id, Icons.bbcode(resource_id, ICON_SIZE)])
		if not missing.is_empty():
			return [_next("Store " + " and ".join(missing))]
		var make: String = InputPrompts.line(&"interact", "at the workshop", false, ICON_SIZE)
		return [_next(make if not make.is_empty() else "Make it at the workshop")]
	return []


## Why a plot is not open yet.
static func unlock_text(site: ConstructionSite) -> String:
	var sim: Simulation = Sim.simulation
	var parts: PackedStringArray = []
	if not site.requires_site.is_empty() and sim.construction.get_state(site.requires_site) != ConstructionLedger.COMPLETE:
		parts.append("build the " + sim.construction.get_def(site.requires_site).display_name)
	if sim.cold_surge.completed_count < site.requires_surges:
		parts.append("survive a Cold Surge")
	if not site.requires_find.is_empty() and not sim.discoveries.has_found(site.requires_find):
		for node: Node in site.get_tree().get_nodes_in_group(BuriedCache.GROUP):
			var cache: BuriedCache = node
			if cache.def.finds.has(site.requires_find):
				parts.append("search the " + cache.def.display_name)
	return ", ".join(parts)


## Where the current objective happens, or null (gathering happens anywhere).
static func target(tree: SceneTree, step: String) -> Node3D:
	var definition: Dictionary = _step(step)
	if definition.has("building"):
		return site_for(tree, definition["building"])
	if step == "rescue_survivor":
		var waiting: Array[Node] = []
		for node: Node in tree.get_nodes_in_group(SurvivorSpot.GROUP):
			if not Sim.simulation.population.is_rescued((node as SurvivorSpot).survivor_id):
				waiting.append(node)
		return _nearest(tree, waiting)
	if step == "survive_surge":
		return tree.get_first_node_in_group(InteractionComponent.DEPOSIT_GROUP)
	return null


## The plot of that building to work on: an open one nearest the player, else one not yet open.
static func site_for(tree: SceneTree, building_id: String) -> ConstructionSite:
	var open: Array[Node] = []
	var waiting: Array[Node] = []
	for node: Node in tree.get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if site.def.id != building_id:
			continue
		match site.get_state():
			ConstructionLedger.ACTIVE:
				open.append(site)
			"":
				waiting.append(site)
	return _nearest(tree, open if not open.is_empty() else waiting) as ConstructionSite


static func _nearest(tree: SceneTree, nodes: Array[Node]) -> Node3D:
	var player: Node3D = tree.get_first_node_in_group(&"player")
	var best: Node3D = null
	for node: Node in nodes:
		var candidate: Node3D = node
		if best == null or (player != null and player.global_position.distance_squared_to(candidate.global_position) < player.global_position.distance_squared_to(best.global_position)):
			best = candidate
	return best


static func _step(step: String) -> Dictionary:
	for definition: Dictionary in Tutorial.STEPS:
		if definition["id"] == step:
			return definition
	return {}


## The one next action, highlighted.
static func _next(text: String) -> String:
	return "[b]Next:[/b] " + text


static func _line(done: bool, text: String) -> String:
	return "[color=%s]done:[/color] %s" % [DONE_COLOR, text] if done else "-  " + text


static func _units(milli: int) -> int:
	return floori(milli / float(ResourceLedger.MILLI_PER_UNIT))
