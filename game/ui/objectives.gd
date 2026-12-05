class_name Objectives
extends RefCounted
## QOL-F (FB-15): the current objective as a plan the player can act on. Tutorial (sim) decides which
## step is current; this turns it into a title, sub-objectives with real quantities (delivered, in the
## backpack, spare in storage, still to gather), the next priority, and the place it happens. Reads
## state only.

const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
const DONE_COLOR: String = "#8fd18f"
const ICON_SIZE: int = 22
const TITLES: Dictionary[String, String] = {
	"gather_wood": "Chop a tree and pick up the logs",
	"build_campfire": "Build the campfire",
	"build_shelter": "Build the shelter - beds and a warm place to wake up",
	"build_relay": "Build a heat relay to push the frost line out",
	"rescue_survivor": "Rescue a survivor frozen in the ice",
	"build_lumber_camp": "Build the lumber camp - a settler will chop wood",
	"build_storage": "Expand your storage",
	"survive_surge": "Get ready for the Cold Surge",
	"build_geothermal": "Build the geothermal station on the hot spring",
	"build_fishing_station": "Build the fishing station by the frozen lake",
	"": "Settlement established! Look beyond the frost line for more survivors.",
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
		out.append(_line(false, "Hold left mouse / Space next to a tree, then walk over the pieces"))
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
		out.append(_line(false, "Walk up to the survivor and press E"))
	elif step == "survive_surge":
		var wood: int = sim.ledger.get_amount(STORAGE, "wood")
		var reserve: int = Sim.balance.surge_fuel_reserve_milli
		out.append(_line(wood >= reserve, "%s wood in storage for the fires %d/%d" % [Icons.bbcode("wood", ICON_SIZE), _units(wood), _units(reserve)]))
		out.append(_line(sim.heat.deficit <= 0.0, "Enough heat for every building (H shows it)"))
	return out


## Per material of a plot: delivered of total; if missing, what the backpack and storage cover and
## what is left to gather. Ends with the priority ("stone is what is missing, wood is covered").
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
	var to_gather: Dictionary[String, int] = {}
	var to_deliver: int = 0
	for resource_id: String in ids:
		var cost: int = site.def.cost_milli[resource_id]
		var delivered: int = sim.construction.get_delivered(site.site_id, resource_id)
		var need: int = cost - delivered
		var text: String = "%s %d/%d delivered" % [Icons.bbcode(resource_id, ICON_SIZE), _units(delivered), _units(cost)]
		if need > 0:
			var carried: int = mini(sim.ledger.get_amount(PLAYER, resource_id), need)
			var spare: int = mini(maxi(sim.ledger.get_amount(STORAGE, resource_id) - StorageCommands.reserved(resource_id), 0), need - carried)
			var gather: int = need - carried - spare
			text += " - carrying %d, storage %d" % [_units(carried), _units(spare)]
			if gather > 0:
				text += ", gather %d" % ceili(gather / 1000.0)
				to_gather[resource_id] = gather
			to_deliver += need
		out.append(_line(need <= 0, text))
	if not to_gather.is_empty():
		var names: PackedStringArray = []
		for resource_id: String in to_gather:
			names.append("%d %s" % [ceili(to_gather[resource_id] / 1000.0), resource_id])
		var covered: PackedStringArray = []
		for resource_id: String in ids:
			if not to_gather.has(resource_id) and sim.construction.get_delivered(site.site_id, resource_id) < site.def.cost_milli[resource_id]:
				covered.append(resource_id)
		out.append("[b]Next: gather %s[/b]%s" % [" and ".join(names), "" if covered.is_empty() else " (you have enough %s)" % " and ".join(covered)])
	elif to_deliver > 0:
		out.append("[b]Next: bring it to the plot[/b] (take the rest from storage, then hold E at the plot)")
	return out


## Why a plot is not open yet.
static func unlock_text(site: ConstructionSite) -> String:
	var sim: Simulation = Sim.simulation
	var parts: PackedStringArray = []
	if not site.requires_site.is_empty() and sim.construction.get_state(site.requires_site) != ConstructionLedger.COMPLETE:
		parts.append("build the " + sim.construction.get_def(site.requires_site).display_name)
	if sim.cold_surge.completed_count < site.requires_surges:
		parts.append("survive a Cold Surge")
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


static func _line(done: bool, text: String) -> String:
	return "[color=%s]done:[/color] %s" % [DONE_COLOR, text] if done else "-  " + text


static func _units(milli: int) -> int:
	return floori(milli / float(ResourceLedger.MILLI_PER_UNIT))
