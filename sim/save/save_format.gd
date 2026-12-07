class_name SaveFormat
extends RefCounted
## Phase 10: the versioned save envelope and its validation (spec 5.3, 17). A save is untrusted input:
## it is parsed as JSON (never a Resource), size-limited before parsing, migrated to the current
## version, and checked completely (structure, types, value bounds, id format, every referenced id
## registered by the world, no duplicated entities) before anything is restored. A save that fails
## restores nothing.
##
## Envelope: {"format": "frostline-save", "version": int, "saved_at": unix seconds,
##            "sim": Simulation.to_save_data(), "game": {"player": {x, y, z, yaw}, "tips_seen": [...]}}

const FORMAT: String = "frostline-save"
const VERSION: int = 1
## Rejected before parsing (spec 17: e.g. 10 MB).
const MAX_BYTES: int = 10 * 1024 * 1024
## Upper bound for milli-unit amounts and tick counters; JSON numbers stay exact below 2^53.
const MAX_AMOUNT: int = 1000000000000
const MAX_TICKS: int = 1000000000000
## Ids: lower-case letters, digits, underscore (and ':' in flow keys).
const ID_CHARS: String = "abcdefghijklmnopqrstuvwxyz0123456789_"
const MAX_ID_LENGTH: int = 64
## The level is at most this far from the origin (metres).
const MAX_COORDINATE: float = 1000.0
const SIM_SECTIONS: Array[String] = ["ledger", "resource_nodes", "harvesting", "construction", "survival", "heat",
	"discoveries", "weather", "cold_surge", "population", "workforce", "flows"]
## Older versions -> function turning that version's data into the next one. None yet.
const MIGRATIONS: Dictionary[int, String] = {}


static func envelope(sim_data: Dictionary, game_data: Dictionary, saved_at: int) -> Dictionary:
	return {"format": FORMAT, "version": VERSION, "saved_at": saved_at, "sim": sim_data, "game": game_data}


## Text of a save file -> {"data": Dictionary, "error": String}. Size limit, JSON, version, migration.
static func parse(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return _failed("the file is larger than %d MB" % (MAX_BYTES / 1024 / 1024))
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _failed("not valid JSON (line %d)" % json.get_error_line())
	if typeof(json.data) != TYPE_DICTIONARY:
		return _failed("not a save")
	var data: Dictionary = json.data
	if data.get("format") != FORMAT:
		return _failed("not a Frostline save")
	var version: Variant = data.get("version")
	if not _is_int(version) or int(version) < 1:
		return _failed("missing version")
	if int(version) > VERSION:
		return _failed("made by a newer version of the game (save v%d, game v%d)" % [int(version), VERSION])
	return {"data": data, "error": ""}


## First problem in a parsed save, or "" when everything can be restored into `sim`, whose world is
## already registered (sites, nodes, survivors, caches, roads, weather states).
static func validate(data: Dictionary, sim: Simulation, balance: Balance) -> String:
	var check: Check = Check.new(sim, balance)
	check.integer(data.get("saved_at"), "saved_at", 0, MAX_TICKS)
	var sim_data: Dictionary = check.dict(data.get("sim"), "sim")
	var game_data: Dictionary = check.dict(data.get("game"), "game")
	if not check.error.is_empty():
		return check.error
	check.integer(sim_data.get("tick_count"), "sim.tick_count", 0, MAX_TICKS)
	for section: String in SIM_SECTIONS:
		check.dict(sim_data.get(section), "sim." + section)
	if not check.error.is_empty():
		return check.error
	check.harvesting(sim_data["harvesting"])
	check.ledger(sim_data["ledger"])
	check.resource_nodes(sim_data["resource_nodes"])
	check.construction(sim_data["construction"])
	check.survival(sim_data["survival"])
	check.heat(sim_data["heat"])
	check.discoveries(sim_data["discoveries"])
	# P3B (optional: saves from before P3B have none).
	if sim_data.has("processing"):
		check.processing(check.dict(sim_data.get("processing"), "sim.processing"))
	# P5 (optional: saves from before P5 have none).
	if sim_data.has("equipment"):
		check.equipment(check.dict(sim_data.get("equipment"), "sim.equipment"))
	check.weather(sim_data["weather"])
	check.cold_surge(sim_data["cold_surge"])
	check.population(sim_data["population"])
	check.workforce(sim_data["workforce"])
	check.flows(sim_data["flows"])
	check.game(game_data)
	return check.error


static func _failed(why: String) -> Dictionary:
	return {"data": {}, "error": why}


static func _is_int(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT) or (typeof(value) == TYPE_FLOAT and is_finite(value) and value == floorf(value))


## Collects the first problem with its path; every method returns a safe value on failure.
class Check:
	extends RefCounted

	var error: String = ""
	var _sim: Simulation
	var _balance: Balance
	var _resources: Array[String] = []
	## Drop ids the save's harvesting section declares (ledger inventories must match them).
	var _drops: Array[String] = []
	var _members: Array[String] = []

	func _init(sim: Simulation, balance: Balance) -> void:
		_sim = sim
		_balance = balance
		_resources.assign(balance.storage_capacity_milli.keys())

	func fail(path: String, why: String) -> void:
		if error.is_empty():
			error = "%s: %s" % [path, why]

	func dict(value: Variant, path: String) -> Dictionary:
		if typeof(value) != TYPE_DICTIONARY:
			fail(path, "expected an object")
			return {}
		return value

	func list(value: Variant, path: String) -> Array:
		if typeof(value) != TYPE_ARRAY:
			fail(path, "expected a list")
			return []
		return value

	func integer(value: Variant, path: String, low: int, high: int) -> int:
		if not SaveFormat._is_int(value) or int(value) < low or int(value) > high:
			fail(path, "expected a whole number in %d..%d" % [low, high])
			return low
		return int(value)

	func number(value: Variant, path: String, low: float, high: float) -> float:
		if (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT) or not is_finite(float(value)) \
				or float(value) < low or float(value) > high:
			fail(path, "expected a number in %s..%s" % [low, high])
			return low
		return float(value)

	func boolean(value: Variant, path: String) -> bool:
		if typeof(value) != TYPE_BOOL:
			fail(path, "expected true or false")
			return false
		return value

	func text(value: Variant, path: String) -> String:
		if typeof(value) != TYPE_STRING or (value as String).length() > MAX_ID_LENGTH * 4:
			fail(path, "expected text")
			return ""
		return value

	## An id of the right format that `known` accepts.
	func id(value: Variant, path: String, known: Callable, what: String) -> String:
		var candidate: String = text(value, path)
		if not error.is_empty():
			return ""
		if not is_id(candidate):
			fail(path, "badly formed id \"%s\"" % candidate.left(MAX_ID_LENGTH))
		elif not known.call(candidate):
			fail(path, "unknown %s \"%s\"" % [what, candidate])
		return candidate

	static func is_id(candidate: String) -> bool:
		if candidate.is_empty() or candidate.length() > MAX_ID_LENGTH:
			return false
		for character: String in candidate:
			if not ID_CHARS.contains(character):
				return false
		return true

	func is_resource(candidate: String) -> bool:
		return _resources.has(candidate)

	func amounts(value: Variant, path: String, low: int = 0) -> void:
		var entries: Dictionary = dict(value, path)
		for resource_id: Variant in entries:
			id(resource_id, path, is_resource, "resource")
			integer(entries[resource_id], "%s.%s" % [path, resource_id], low, MAX_AMOUNT)

	# --- sections -------------------------------------------------------------------------------

	func harvesting(data: Dictionary) -> void:
		var path: String = "sim.harvesting"
		integer(data.get("tick"), path + ".tick", 0, MAX_TICKS)
		var next_drop: int = integer(data.get("next_drop"), path + ".next_drop", 0, MAX_TICKS)
		var ready: Dictionary = dict(data.get("ready_tick"), path + ".ready_tick")
		for actor: Variant in ready:
			text(actor, path + ".ready_tick")
			integer(ready[actor], path + ".ready_tick", 0, MAX_TICKS)
		var drops: Dictionary = dict(data.get("drops"), path + ".drops")
		for drop_id: Variant in drops:
			var where: String = "%s.drops.%s" % [path, drop_id]
			var name: String = text(drop_id, where)
			if not name.begins_with(Harvesting.DROP_PREFIX) or not name.trim_prefix(Harvesting.DROP_PREFIX).is_valid_int() \
					or int(name.trim_prefix(Harvesting.DROP_PREFIX)) >= next_drop:
				fail(where, "badly formed drop id")
			_drops.append(name)
			var entry: Dictionary = dict(drops[drop_id], where)
			id(entry.get("resource"), where + ".resource", is_resource, "resource")
			number(entry.get("x"), where + ".x", -MAX_COORDINATE, MAX_COORDINATE)
			number(entry.get("y"), where + ".y", -MAX_COORDINATE, MAX_COORDINATE)
			text(entry.get("actor"), where + ".actor")
		var falls: Dictionary = dict(data.get("falls"), path + ".falls")
		for node_id: Variant in falls:
			id(node_id, path + ".falls", _sim.resource_nodes.has_id, "resource node")
			var direction: Array = list(falls[node_id], "%s.falls.%s" % [path, node_id])
			if direction.size() != 2:
				fail("%s.falls.%s" % [path, node_id], "expected two numbers")
			for component: Variant in direction:
				number(component, "%s.falls.%s" % [path, node_id], -1.5, 1.5)

	func ledger(data: Dictionary) -> void:
		var path: String = "sim.ledger"
		var stock: Dictionary = dict(data.get("stock"), path + ".stock")
		var caps: Dictionary = dict(data.get("caps"), path + ".caps")
		var total_caps: Dictionary = dict(data.get("total_caps"), path + ".total_caps")
		var reserved: Dictionary = dict(data.get("reserved"), path + ".reserved")
		for inventory: Variant in stock:
			id(inventory, path + ".stock", is_inventory, "inventory")
			amounts(stock[inventory], "%s.stock.%s" % [path, inventory])
			if not caps.has(inventory) or not total_caps.has(inventory) or not reserved.has(inventory):
				fail("%s.stock.%s" % [path, inventory], "inventory without capacity")
		for inventory: Variant in caps:
			if not stock.has(inventory):
				fail("%s.caps.%s" % [path, inventory], "capacity without inventory")
			amounts(caps[inventory], "%s.caps.%s" % [path, inventory], ResourceLedger.NO_LIMIT)
		for inventory: Variant in total_caps:
			integer(total_caps[inventory], "%s.total_caps.%s" % [path, inventory], ResourceLedger.NO_LIMIT, MAX_AMOUNT)
		for inventory: Variant in reserved:
			boolean(reserved[inventory], "%s.reserved.%s" % [path, inventory])
		for required: String in [Simulation.PLAYER_INVENTORY, Simulation.STORAGE]:
			if not stock.has(required):
				fail(path + ".stock", "missing the %s inventory" % required)
		for drop_id: String in _drops:
			if not stock.has(drop_id):
				fail(path + ".stock", "ground drop %s has no stock" % drop_id)
		for key: String in ["starting_stock", "total_produced", "total_consumed", "total_lost"]:
			amounts(data.get(key), "%s.%s" % [path, key])

	func is_inventory(candidate: String) -> bool:
		if candidate in [Simulation.PLAYER_INVENTORY, Simulation.STORAGE, PlayerSurvival.CACHE, Processing.INVENTORY, Equipment.INVENTORY]:
			return true
		if candidate.begins_with(Harvesting.DROP_PREFIX):
			return _drops.has(candidate)
		if candidate.begins_with(Workforce.INVENTORY_PREFIX):
			return _sim.population.has_survivor(candidate.trim_prefix(Workforce.INVENTORY_PREFIX))
		return _sim.construction.has_site(candidate)

	func resource_nodes(data: Dictionary) -> void:
		var nodes: Dictionary = dict(data.get("nodes"), "sim.resource_nodes.nodes")
		for node_id: Variant in nodes:
			var where: String = "sim.resource_nodes.nodes.%s" % node_id
			var name: String = id(node_id, where, _sim.resource_nodes.has_id, "resource node")
			if not error.is_empty():
				return
			var entry: Dictionary = dict(nodes[node_id], where)
			integer(entry.get("remaining"), where + ".remaining", 0, _sim.resource_nodes.get_def(name).capacity_milli)
			integer(entry.get("regen_remainder"), where + ".regen_remainder", -MAX_AMOUNT, MAX_AMOUNT)
			number(entry.get("damage"), where + ".damage", 0.0, float(MAX_AMOUNT))
			boolean(entry.get("broken"), where + ".broken")

	func construction(data: Dictionary) -> void:
		var states: Dictionary = dict(data.get("states"), "sim.construction.states")
		for site_id: Variant in states:
			id(site_id, "sim.construction.states", _sim.construction.has_site, "site")
			if not [ConstructionLedger.ACTIVE, ConstructionLedger.COMPLETE].has(states[site_id]):
				fail("sim.construction.states.%s" % site_id, "unknown state")

	func survival(data: Dictionary) -> void:
		var path: String = "sim.survival"
		number(data.get("health"), path + ".health", 0.0, _balance.max_health)
		number(data.get("warmth"), path + ".warmth", 0.0, _balance.max_warmth)
		integer(data.get("zone"), path + ".zone", 0, PlayerSurvival.Zone.size() - 1)
		text(data.get("clothing_id"), path + ".clothing_id")
		number(data.get("insulation"), path + ".insulation", 0.0, 1000.0)
		text(data.get("respawn_point"), path + ".respawn_point")
		integer(data.get("deaths"), path + ".deaths", 0, MAX_TICKS)
		var cache: Array = list(data.get("cache_position"), path + ".cache_position")
		if cache.size() != 3:
			fail(path + ".cache_position", "expected three numbers")
		for component: Variant in cache:
			number(component, path + ".cache_position", -MAX_COORDINATE, MAX_COORDINATE)

	func heat(data: Dictionary) -> void:
		var path: String = "sim.heat"
		var remainders: Dictionary = dict(data.get("fuel_remainder"), path + ".fuel_remainder")
		for site_id: Variant in remainders:
			id(site_id, path + ".fuel_remainder", _sim.construction.has_site, "site")
			integer(remainders[site_id], "%s.fuel_remainder.%s" % [path, site_id], -MAX_AMOUNT, MAX_AMOUNT)
		var thaw: Dictionary = dict(data.get("thaw"), path + ".thaw")
		for zone_id: Variant in thaw:
			var where: String = "%s.thaw.%s" % [path, zone_id]
			id(zone_id, where, _sim.construction.has_site, "site")
			var entry: Dictionary = dict(thaw[zone_id], where)
			number(entry.get("x"), where + ".x", -MAX_COORDINATE, MAX_COORDINATE)
			number(entry.get("y"), where + ".y", -MAX_COORDINATE, MAX_COORDINATE)
			number(entry.get("radius"), where + ".radius", 0.0, MAX_COORDINATE)
			number(entry.get("level"), where + ".level", 0.0, 1.0)

	func equipment(data: Dictionary) -> void:
		var owned: Variant = data.get("owned", [])
		if not owned is Array or (owned as Array).size() > Equipment.DEFS.size():
			fail("sim.equipment.owned", "not a list of equipment")
			return
		for equipment_id: Variant in owned:
			id(equipment_id, "sim.equipment.owned", Equipment.has_def, "equipment")
		integer(data.get("heater_remainder", 0), "sim.equipment.heater_remainder", 0, MAX_TICKS)

	func processing(data: Dictionary) -> void:
		var remainder: Dictionary = dict(data.get("remainder", {}), "sim.processing.remainder")
		for site_id: Variant in remainder:
			id(site_id, "sim.processing.remainder", _sim.construction.has_site, "site")
			integer(remainder[site_id], "sim.processing.remainder.%s" % site_id, 0, MAX_TICKS)

	func discoveries(data: Dictionary) -> void:
		var path: String = "sim.discoveries"
		var revealed: Dictionary = dict(data.get("revealed"), path + ".revealed")
		for discovery_id: Variant in revealed:
			id(discovery_id, path + ".revealed", _sim.discoveries.has_discovery, "discovery")
			boolean(revealed[discovery_id], "%s.revealed.%s" % [path, discovery_id])
		var remaining: Dictionary = dict(data.get("remaining"), path + ".remaining")
		for cache_id: Variant in remaining:
			id(cache_id, path + ".remaining", _sim.discoveries.has_cache, "cache")
			amounts(remaining[cache_id], "%s.remaining.%s" % [path, cache_id])
		# P3 (optional: saves from before P3 have none).
		if data.has("found"):
			var found: Variant = data.get("found")
			if not found is Array or (found as Array).size() > ThawDiscoveries.KNOWN_FINDS.size():
				fail(path + ".found", "not a list of finds")
			else:
				for find_id: Variant in found:
					id(find_id, path + ".found", func(candidate: String) -> bool: return ThawDiscoveries.KNOWN_FINDS.has(candidate), "find")

	func weather(data: Dictionary) -> void:
		var path: String = "sim.weather"
		id(data.get("state"), path + ".state", _sim.weather.has_state, "weather state")
		for key: String in ["elapsed_ticks", "state_ticks", "state_ticks_left"]:
			integer(data.get(key), "%s.%s" % [path, key], 0, MAX_TICKS)
		for key: String in ["rng_seed", "rng_state"]:
			if not text(data.get(key), "%s.%s" % [path, key]).is_valid_int():
				fail("%s.%s" % [path, key], "expected a whole number as text")
		var suspended: Dictionary = dict(data.get("suspended"), path + ".suspended")
		if not suspended.is_empty():
			id(suspended.get("state"), path + ".suspended.state", _sim.weather.has_state, "weather state")
			integer(suspended.get("ticks"), path + ".suspended.ticks", 0, MAX_TICKS)
			integer(suspended.get("left"), path + ".suspended.left", 0, MAX_TICKS)

	func cold_surge(data: Dictionary) -> void:
		var path: String = "sim.cold_surge"
		for key: String in ["elapsed_ticks", "next_start_tick", "end_tick", "completed_count", "chilled_ticks"]:
			integer(data.get(key), "%s.%s" % [path, key], 0, MAX_TICKS)
		for key: String in ["active", "warning", "warning_sent"]:
			boolean(data.get(key), "%s.%s" % [path, key])
		for key: String in ["affected_buildings", "affected_zones"]:
			for site_id: Variant in list(data.get(key), "%s.%s" % [path, key]):
				id(site_id, "%s.%s" % [path, key], _sim.construction.has_site, "site")

	func population(data: Dictionary) -> void:
		var path: String = "sim.population"
		for member: Variant in list(data.get("members"), path + ".members"):
			var name: String = id(member, path + ".members", _sim.population.has_survivor, "survivor")
			if _members.has(name):
				fail(path + ".members", "%s is listed twice" % name)
			_members.append(name)
		integer(data.get("food_remainder"), path + ".food_remainder", -MAX_AMOUNT, MAX_AMOUNT)
		number(data.get("hunger"), path + ".hunger", 0.0, float(MAX_TICKS))

	func workforce(data: Dictionary) -> void:
		var path: String = "sim.workforce"
		var assignments: Dictionary = dict(data.get("assignments"), path + ".assignments")
		for settler_id: Variant in assignments:
			id(settler_id, path + ".assignments", _members.has, "settler")
			id(assignments[settler_id], "%s.assignments.%s" % [path, settler_id], _sim.construction.has_site, "site")
		for key: String in ["sheltering", "kept_idle"]:
			for settler_id: Variant in list(data.get(key), "%s.%s" % [path, key]):
				id(settler_id, "%s.%s" % [path, key], _members.has, "settler")

	func flows(data: Dictionary) -> void:
		var path: String = "sim.flows"
		var window: int = _sim.flows.window()
		integer(data.get("index"), path + ".index", 0, window - 1)
		var rings: Dictionary = dict(data.get("rings"), path + ".rings")
		for key: Variant in rings:
			var name: String = text(key, path + ".rings")
			var parts: PackedStringArray = name.split(":")
			if parts.size() != 2 or not is_id(parts[0]) or not is_resource(parts[1]):
				fail(path + ".rings", "badly formed key \"%s\"" % name.left(MAX_ID_LENGTH))
			var ring: Array = list(rings[key], "%s.rings.%s" % [path, name])
			if ring.size() > window:
				fail("%s.rings.%s" % [path, name], "longer than the window")
			for amount: Variant in ring:
				integer(amount, "%s.rings.%s" % [path, name], -MAX_AMOUNT, MAX_AMOUNT)
				if not error.is_empty():
					return

	func game(data: Dictionary) -> void:
		var player: Dictionary = dict(data.get("player"), "game.player")
		for key: String in ["x", "y", "z"]:
			number(player.get(key), "game.player." + key, -MAX_COORDINATE, MAX_COORDINATE)
		number(player.get("yaw"), "game.player.yaw", -TAU * 2.0, TAU * 2.0)
		for topic: Variant in list(data.get("tips_seen"), "game.tips_seen"):
			id(topic, "game.tips_seen", func(_name: String) -> bool: return true, "tip")
