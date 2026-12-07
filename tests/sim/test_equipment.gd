extends GutTest
## P5: equipment is made at the workshop from stored materials once its blueprint is found, and each
## upgrade changes play: stronger tools, a larger backpack, insulated clothing, a portable heater that
## burns backpack wood while exposed, a sled that carries a second load but slows a heavy one. No
## upgrade needs materials that only the upgrade itself makes obtainable. Saved and re-applied.

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")
const WORKSHOP: BuildingDef = preload("res://data/buildings/workshop.tres")
const STORAGE: String = Simulation.STORAGE
const PLAYER: String = Simulation.PLAYER_INVENTORY

var _sim: Simulation


func before_each() -> void:
	_sim = Simulation.new(BALANCE)
	for resource_id: String in ["wood", "stone", "food", "planks", "iron"]:
		_sim.ledger.produce(STORAGE, resource_id, _sim.ledger.get_free_capacity(STORAGE, resource_id))


func test_blueprint_then_workshop_then_materials() -> void:
	var equipment: Equipment = _sim.equipment
	assert_eq(equipment.blocker("reinforced_axe"), Equipment.REASON_BLUEPRINT)
	_find("blueprint_reinforced_axe")
	assert_eq(equipment.blocker("reinforced_axe"), Equipment.REASON_WORKSHOP)
	_build_workshop()
	assert_eq(equipment.blocker("reinforced_axe"), "")
	assert_eq(equipment.blocker("larger_backpack"), "", "the backpack needs no blueprint")
	_sim.ledger.consume(STORAGE, "iron", _sim.ledger.get_amount(STORAGE, "iron"))
	assert_eq(equipment.blocker("reinforced_axe"), Equipment.REASON_MATERIALS)


func test_making_spends_storage_and_changes_play() -> void:
	_build_workshop()
	for find_id: String in ThawDiscoveries.KNOWN_FINDS:
		_find(find_id)
	var planks: int = _sim.ledger.get_amount(STORAGE, "planks")
	assert_eq(_sim.equipment.make("reinforced_axe"), "")
	assert_eq(_sim.ledger.get_amount(STORAGE, "planks"), planks - 6000, "materials leave storage")
	assert_eq(_sim.equipment.tool_for("axe").id, "reinforced_axe")
	assert_gt(_sim.equipment.tool_for("axe").damage, 2.0, "fells in under half the strikes")
	assert_eq(_sim.equipment.make("reinforced_axe"), Equipment.REASON_OWNED, "made once")
	_sim.equipment.make("larger_backpack")
	assert_eq(_sim.ledger.get_total_capacity(PLAYER), 36000)
	_sim.equipment.make("transport_sled")
	assert_eq(_sim.ledger.get_total_capacity(PLAYER), 60000, "the sled carries a second load")
	_sim.equipment.make("insulated_clothing")
	assert_eq(_sim.survival.insulation, 0.5, "warmth lasts twice as long")


func test_the_portable_heater_burns_backpack_wood_while_exposed() -> void:
	_build_workshop()
	_find("blueprint_portable_heater")
	assert_eq(_sim.equipment.make("portable_heater"), "")
	_sim.survival.report(PlayerSurvival.Zone.EXPOSED, Vector3(0, 0, -30))
	var bare: float = _sim.survival.warmth_rate()
	_sim.ledger.produce(PLAYER, "wood", 2000)
	for i: int in 60 * BALANCE.sim_tick_rate_hz:
		_sim.tick()
		_sim.survival.report(PlayerSurvival.Zone.EXPOSED, Vector3(0, 0, -30))
	assert_true(_sim.equipment.heater_on)
	assert_lt(absf(_sim.survival.warmth_rate()), absf(bare) * 0.5, "far less warmth lost")
	assert_eq(_sim.ledger.get_amount(PLAYER, "wood"), 1000, "one wood a minute")


func test_the_sled_slows_only_a_heavy_load() -> void:
	_build_workshop()
	_find("blueprint_sled")
	_sim.equipment.make("transport_sled")
	assert_eq(_sim.equipment.movement_multiplier(), 1.0, "empty: full speed")
	_sim.ledger.produce(PLAYER, "wood", BALANCE.backpack_capacity_milli + 4000)
	assert_almost_eq(_sim.equipment.movement_multiplier(), 0.9, 0.0001)


func test_saved_equipment_is_applied_again() -> void:
	_build_workshop()
	_find("blueprint_winter_clothing")
	_sim.equipment.make("larger_backpack")
	_sim.equipment.make("insulated_clothing")
	var data: Dictionary = JSON.parse_string(JSON.stringify(_sim.to_save_data()))
	var restored: Simulation = Simulation.new(BALANCE)
	restored.construction.register_site("workshop", WORKSHOP)
	restored.load_save_data(data)
	assert_true(restored.equipment.owns("larger_backpack"))
	assert_eq(restored.ledger.get_total_capacity(PLAYER), 36000)
	assert_eq(restored.survival.insulation, 0.5)


func test_no_upgrade_needs_what_only_it_makes_reachable() -> void:
	# Planks come from the sawmill (no upgrade needed), iron from deposits the worn pickaxe mines.
	var starting_pickaxe: ToolDef = preload("res://data/tools/starting_pickaxe.tres")
	assert_eq(starting_pickaxe.kind, preload("res://data/gather_nodes/iron_vein.tres").harvest_tool, "iron needs only a pickaxe")
	for def: EquipmentDef in Equipment.DEFS:
		assert_true(def.blueprint.is_empty() or ThawDiscoveries.KNOWN_FINDS.has(def.blueprint), def.id + " blueprint is findable")
		for resource_id: String in def.cost_milli:
			assert_true(BALANCE.storage_capacity_milli.has(resource_id), "%s needs %s, a stored resource" % [def.id, resource_id])


func _find(find_id: String) -> void:
	_sim.discoveries._found[find_id] = true


func _build_workshop() -> void:
	_sim.construction.register_site("workshop", WORKSHOP)
	_sim.construction.start_site("workshop")
	for resource_id: String in WORKSHOP.cost_milli:
		var amount: int = WORKSHOP.cost_milli[resource_id]
		_sim.ledger.produce(PLAYER, resource_id, amount)
		_sim.construction.deliver("workshop", PLAYER, resource_id, amount)
