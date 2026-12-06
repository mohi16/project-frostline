class_name Tips
extends Node
## QOL-F (FB-08, FB-15): short contextual tutorials. Each topic shows once, when it first matters,
## one at a time; it closes when the player does what it explains (interactive) or with X / gamepad X
## (dismissible). The fuel topic shows the live fuel endurance while the player stores wood.
## Reads state and player actions; never changes an amount.

const GROUP: StringName = &"tips"
const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
## Earlier topics win when several apply.
const TOPICS: Array[String] = ["surge", "fuel", "rescue", "cache", "gather", "deliver", "open_storage",
	"deposit", "withdraw", "heat", "workers"]
const TITLES: Dictionary[String, String] = {
	"gather": "GATHERING",
	"deliver": "BUILDING",
	"open_storage": "STORAGE",
	"deposit": "PUTTING THINGS IN",
	"withdraw": "TAKING THINGS OUT",
	"fuel": "FUEL",
	"heat": "HEAT",
	"cache": "SUPPLY CACHE",
	"rescue": "SURVIVOR",
	"workers": "SETTLERS AT WORK",
	"surge": "COLD SURGE COMING",
}

## topic -> true once it was shown and closed.
## shortcut: not saved (there is no game save yet); Phase 10 saves it with the rest.
var seen: Dictionary[String, bool] = {}
## The topic on screen, "" for none.
var current: String = ""
## Player actions the topics wait for.
var _did: Dictionary[String, bool] = {}
## Cache contents left when the cache topic opened (it closes once something was taken).
var _cache_left_at_start: int = 0


func _ready() -> void:
	add_to_group(GROUP)
	var sim: Simulation = Sim.simulation
	sim.ledger.transferred.connect(_on_transferred)
	sim.ledger.produced.connect(func(inventory_id: String, _resource: String, _amount: int) -> void:
		if inventory_id == PLAYER:
			_did["gather"] = true)
	sim.construction.delivered.connect(func(_site: String, _resource: String, _amount: int) -> void: _did["deliver"] = true)


func _process(_delta: float) -> void:
	var menus: GameMenus = get_tree().get_first_node_in_group(GameMenus.GROUP)
	if menus != null and menus.storage_panel.visible:
		_did["open_storage"] = true
	if menus != null and menus.inventory_panel.visible:
		_did["workers"] = true
	if not current.is_empty() and (Input.is_action_just_pressed(&"dismiss_tip") or _is_done(current)):
		close()
		return
	if not current.is_empty() and not _applies(current):
		current = "" # e.g. the storage panel closed: it comes back next time it matters
	# A more important topic (fuel, surge...) takes over; the one it replaces comes back later.
	for topic: String in TOPICS:
		if topic == current:
			return
		if not seen.has(topic) and _applies(topic) and not _is_done(topic):
			current = topic
			if topic == "cache":
				_cache_left_at_start = _cache_left()
			return


func close() -> void:
	if not current.is_empty():
		seen[current] = true
	current = ""


## The topic's card: title, text, how to close it.
func text() -> String:
	if current.is_empty():
		return ""
	var footer: PackedStringArray = []
	var act: String = action(current)
	if not act.is_empty():
		footer.append(act)
	var dismiss: String = InputPrompts.line(&"dismiss_tip", "Got it", false, 22)
	if not dismiss.is_empty():
		footer.append("[color=#c8d2dc][font_size=18]%s[/font_size][/color]" % dismiss)
	return "[b]%s[/b]\n%s\n%s" % [TITLES[current], body(current), "     ".join(footer)]


## P1: the one input the tip is about, for the device in use ("" when it is not an input).
func action(topic: String) -> String:
	match topic:
		"gather":
			return InputPrompts.line(&"tool_action", "Chop", true, 24)
		"deliver":
			return InputPrompts.line(&"interact", "Build", true, 24)
		"open_storage":
			return InputPrompts.line(&"interact", "Storage", false, 24)
		"heat":
			return InputPrompts.line(&"heat_overlay", "Heat overlay", false, 24)
		"cache":
			return InputPrompts.line(&"interact", "Take supplies", true, 24)
		"rescue":
			return InputPrompts.line(&"interact", "Rescue", false, 24)
		"workers":
			return InputPrompts.line(&"inventory", "Settlers", false, 24)
	return ""


func body(topic: String) -> String:
	var sim: Simulation = Sim.simulation
	match topic:
		"gather":
			return "Chop trees for wood, then walk over the pieces."
		"deliver":
			return "A plot glows when you carry what it needs."
		"open_storage":
			return "The depot with the barrels is your storage."
		"deposit":
			return "Fires and settlers only use what is in storage."
		"withdraw":
			return "Take what the open plots need from here."
		"fuel":
			var minutes: float = sim.heat.fuel_minutes_left(STORAGE)
			return "Fires burn wood from STORAGE, not from your backpack.\nNow: %d wood stored - %s" % [
				floori(sim.ledger.get_amount(STORAGE, "wood") / 1000.0), "fires are out" if minutes <= 0.0 else "lasts %s min" % ("many" if minutes == INF else str(floori(minutes)))]
		"heat":
			return "Buildings only work on thawed ground inside your fires' reach."
		"cache":
			return "The thaw uncovered a supply cache."
		"rescue":
			return "A survivor is free of the ice. They need a free bed and food in storage."
		"workers":
			return "Settlers take free jobs at workplaces on their own."
		"surge":
			return "Heat demand doubles while it lasts. Store at least %d wood (now %d) and stay near heat." % [
				floori(Sim.balance.surge_fuel_reserve_milli / 1000.0), floori(sim.ledger.get_amount(STORAGE, "wood") / 1000.0)]
	return ""


func _applies(topic: String) -> bool:
	var sim: Simulation = Sim.simulation
	match topic:
		"gather":
			return true
		"deliver":
			return _carries_what_a_plot_needs()
		"open_storage":
			return sim.construction.is_building_complete("campfire") and sim.ledger.get_inventory_total(PLAYER) > 0
		"deposit":
			return _storage_open()
		"withdraw":
			return _storage_open() and seen.has("deposit") and _storage_has_what_a_plot_needs()
		"fuel":
			return sim.construction.is_building_complete("campfire")
		"heat":
			return sim.construction.is_building_complete("basic_shelter")
		"cache":
			return _cache_left() > 0
		"rescue":
			for node: Node in get_tree().get_nodes_in_group(SurvivorSpot.GROUP):
				var survivor_id: String = (node as SurvivorSpot).survivor_id
				if sim.discoveries.is_revealed(survivor_id) and not sim.population.is_rescued(survivor_id):
					return true
			return false
		"workers":
			return sim.population.get_population() > 0 and not sim.workforce.get_workers().is_empty()
		"surge":
			return sim.cold_surge.warning
	return false


func _is_done(topic: String) -> bool:
	var sim: Simulation = Sim.simulation
	match topic:
		"deliver":
			return _did.has("deliver")
		"gather", "open_storage", "workers", "deposit", "withdraw":
			return _did.has(topic)
		"fuel":
			# Shown even when storage already has wood: it closes after the player stores wood themselves.
			return _did.has("fuel") and sim.ledger.get_amount(STORAGE, "wood") >= Sim.balance.fuel_reserve_milli
		"heat":
			return ViewOptions.heat_overlay
		"cache":
			return _cache_left() < _cache_left_at_start
		"rescue":
			return sim.population.get_population() > 0 and not _applies("rescue")
		"surge":
			return not sim.cold_surge.warning
	return false


func _on_transferred(from_id: String, to_id: String, resource_id: String, _amount: int) -> void:
	if from_id == PLAYER and to_id == STORAGE:
		_did["deposit"] = true
		if resource_id == "wood" and current == "fuel":
			_did["fuel"] = true
	elif from_id == STORAGE and to_id == PLAYER:
		_did["withdraw"] = true
	elif to_id == PLAYER:
		_did["gather"] = true # picked up pieces from the ground (or a cache)


func _storage_open() -> bool:
	var menus: GameMenus = get_tree().get_first_node_in_group(GameMenus.GROUP)
	return menus != null and menus.storage_panel.visible


func _carries_what_a_plot_needs() -> bool:
	var ledger: ResourceLedger = Sim.simulation.ledger
	for resource_id: String in ledger.get_resources(PLAYER):
		if ledger.get_amount(PLAYER, resource_id) > 0 and Sim.simulation.construction.get_outstanding(resource_id) > 0:
			return true
	return false


func _storage_has_what_a_plot_needs() -> bool:
	for resource_id: String in ["wood", "stone", "food"]:
		var spare: int = Sim.simulation.ledger.get_amount(STORAGE, resource_id) - StorageCommands.reserved(resource_id)
		if spare >= ResourceLedger.MILLI_PER_UNIT and Sim.simulation.construction.get_outstanding(resource_id) > 0:
			return true
	return false


func _cache_left() -> int:
	var discoveries: ThawDiscoveries = Sim.simulation.discoveries
	var total: int = 0
	for node: Node in get_tree().get_nodes_in_group(BuriedCache.GROUP):
		var cache_id: String = (node as BuriedCache).cache_id
		# Thawed supply caches only: salvage sites (P3) are there from the start.
		if discoveries.is_revealed(cache_id) and not discoveries.is_salvage(cache_id):
			for resource_id: String in discoveries.get_cache_resources(cache_id):
				total += discoveries.get_cache_amount(cache_id, resource_id)
	return total
