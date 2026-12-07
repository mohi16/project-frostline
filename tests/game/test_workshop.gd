extends GutTest
## P5: the workshop in the level. Its plot opens with the storage expansion; once built, interact
## there opens the workshop panel, whose Make button goes through Equipment.make; the made upgrade
## changes the player's tool, the objective offers equipment goals, and the figure shows it.

const MAIN_SCENE: PackedScene = preload("res://game/world/main.tscn")
const STORAGE: String = Simulation.STORAGE

var _main: Node3D


func before_each() -> void:
	Sim.reset()
	Goals.reset()
	_main = MAIN_SCENE.instantiate()
	add_child_autofree(_main)
	await wait_physics_frames(2)


func after_each() -> void:
	Goals.reset()


func test_workshop_opens_after_the_geothermal_station() -> void:
	var site: ConstructionSite = _main.get_node("WorkshopSite")
	assert_eq(site.requires_site, "bld_geothermal", "after the camp's heat, so it never competes with the station for stone")
	assert_ne(site.get_state(), ConstructionLedger.ACTIVE, "closed at the start")


func test_making_an_upgrade_from_the_panel() -> void:
	var sim: Simulation = Sim.simulation
	_build("bld_workshop")
	sim.discoveries._found["blueprint_reinforced_axe"] = true
	for resource_id: String in ["planks", "iron"]:
		sim.ledger.produce(STORAGE, resource_id, sim.ledger.get_free_capacity(STORAGE, resource_id))
	var menus: GameMenus = _main.get_node("GameMenus")
	var interaction: InteractionComponent = _main.get_node("Player/InteractionComponent")
	interaction.workshop_requested.emit(_main.get_node("WorkshopSite"))
	assert_eq(menus._open_panel, menus.workshop_panel, "interact at the workshop opens its panel")
	await wait_physics_frames(2)
	var make: Button = menus.workshop_panel.find_child("Make_reinforced_axe", true, false)
	assert_true(make.is_visible_in_tree(), "can be made")
	make.pressed.emit()
	assert_true(sim.equipment.owns("reinforced_axe"))
	assert_eq(HarvestComponent.tool_for("axe").id, "reinforced_axe", "the player now swings the reinforced axe")
	assert_false(make.is_visible_in_tree(), "made once")
	assert_eq(menus.make_equipment("reinforced_axe"), Equipment.REASON_OWNED)


func test_equipment_goals_and_figure() -> void:
	var sim: Simulation = Sim.simulation
	_build("bld_storage_expansion")
	_build("bld_workshop")
	var ids: Array = Goals.available(get_tree()).map(func(goal: Dictionary) -> String: return goal["id"])
	assert_true(ids.has("equip:larger_backpack"), "the backpack needs no blueprint: an equipment goal")
	assert_false(ids.has("equip:reinforced_axe"), "no goal before its blueprint is found")
	sim.ledger.produce(STORAGE, "food", sim.ledger.get_free_capacity(STORAGE, "food"))
	sim.ledger.produce(STORAGE, "wood", sim.ledger.get_free_capacity(STORAGE, "wood"))
	assert_eq(sim.equipment.make("larger_backpack"), "")
	await wait_physics_frames(2)
	var pack: Node3D = _main.get_node("Player/Backpack")
	assert_gt(pack.scale.y, 1.0, "the larger pack shows on the figure")


func _build(site_id: String) -> void:
	var sim: Simulation = Sim.simulation
	if sim.construction.get_state(site_id).is_empty():
		sim.construction.start_site(site_id)
	var def: BuildingDef = sim.construction.get_def(site_id)
	for resource_id: String in def.cost_milli:
		var amount: int = sim.construction.get_remaining(site_id, resource_id)
		sim.ledger.produce(Simulation.PLAYER_INVENTORY, resource_id, amount)
		sim.construction.deliver(site_id, Simulation.PLAYER_INVENTORY, resource_id, amount)
