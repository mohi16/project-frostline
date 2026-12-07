class_name Simulation
extends RefCounted
## Root of the deterministic simulation. Plain data, no scene/input/render access (spec 16.2).

signal ticked(tick_index: int)

const PLAYER_INVENTORY: String = "player"
const STORAGE: String = "storage"

## Number of fixed ticks processed since the game started.
var tick_count: int = 0
var ledger: ResourceLedger = ResourceLedger.new()
var resource_nodes: ResourceNodes
## Tool harvesting of trees and rocks, and the logs and fragments on the ground.
var harvesting: Harvesting
var construction: ConstructionLedger = ConstructionLedger.new(ledger)
var survival: PlayerSurvival
var heat: HeatNetwork
var discoveries: ThawDiscoveries = ThawDiscoveries.new()
var weather: Weather
var cold_surge: ColdSurge
## Settlers, housing and food (Phase 8A).
var population: Population
## Settlers at work (Phase 8B).
var workforce: Workforce
## P3B: buildings that turn stored resources into others (the sawmill).
var processing: Processing
## P5: the player's equipment (workshop upgrades).
var equipment: Equipment
## Per-minute flows for the debug overlay and the headless simulation (spec 15).
var flows: FlowTracker

var _balance: Balance
var _weather_movement_multiplier: float = 1.0


func _init(balance: Balance) -> void:
	_balance = balance
	resource_nodes = ResourceNodes.new(balance.sim_tick_rate_hz)
	harvesting = Harvesting.new(ledger, resource_nodes, balance)
	survival = PlayerSurvival.new(balance, ledger)
	heat = HeatNetwork.new(balance, ledger, construction)
	weather = Weather.new(balance)
	cold_surge = ColdSurge.new(balance)
	population = Population.new(balance, ledger, construction, discoveries)
	workforce = Workforce.new(balance, ledger, construction, population, heat, cold_surge)
	_apply_weather()
	processing = Processing.new(balance, ledger, construction, workforce, fuel_reserve_milli)
	equipment = Equipment.new(balance, ledger, construction, discoveries, survival, fuel_reserve_milli)
	flows = FlowTracker.new(ledger, balance.sim_tick_rate_hz)
	ledger.add_inventory(PLAYER_INVENTORY, {}, balance.backpack_capacity_milli)
	ledger.add_inventory(STORAGE, balance.storage_capacity_milli, ResourceLedger.NO_LIMIT, balance.starting_storage_milli)
	construction.site_completed.connect(_on_site_completed)


## Advances the simulation by exactly one fixed tick.
func tick() -> void:
	tick_count += 1
	cold_surge.tick()
	weather.apply_cold_surge(cold_surge.active, cold_surge.seconds_left())
	weather.tick()
	_apply_weather()
	resource_nodes.tick()
	harvesting.tick()
	heat.tick()
	cold_surge.observe_heat(heat)
	discoveries.tick(heat)
	equipment.tick()
	survival.tick()
	population.tick()
	workforce.tick()
	processing.tick()
	flows.tick()
	ticked.emit(tick_count)


func to_save_data() -> Dictionary:
	return {
		"tick_count": tick_count,
		"ledger": ledger.to_save_data(),
		"resource_nodes": resource_nodes.to_save_data(),
		"harvesting": harvesting.to_save_data(),
		"construction": construction.to_save_data(),
		"survival": survival.to_save_data(),
		"heat": heat.to_save_data(),
		"discoveries": discoveries.to_save_data(),
		"weather": weather.to_save_data(),
		"cold_surge": cold_surge.to_save_data(),
		"population": population.to_save_data(),
		"workforce": workforce.to_save_data(),
		"flows": flows.to_save_data(),
		"processing": processing.to_save_data(),
		"equipment": equipment.to_save_data(),
	}


func load_save_data(data: Dictionary) -> void:
	# JSON returns numbers as floats; convert explicitly (spec 5.3).
	tick_count = int(data.get("tick_count", 0))
	ledger.load_save_data(data.get("ledger", {}))
	resource_nodes.load_save_data(data.get("resource_nodes", {}))
	harvesting.load_save_data(data.get("harvesting", {}))
	construction.load_save_data(data.get("construction", {}))
	survival.load_save_data(data.get("survival", {}))
	heat.load_save_data(data.get("heat", {}))
	discoveries.load_save_data(data.get("discoveries", {}))
	weather.load_save_data(data.get("weather", {}))
	cold_surge.load_save_data(data.get("cold_surge", {}))
	population.load_save_data(data.get("population", {}))
	workforce.load_save_data(data.get("workforce", {}))
	flows.load_save_data(data.get("flows", {}))
	processing.load_save_data(data.get("processing", {}))
	equipment.load_save_data(data.get("equipment", {}))
	_apply_weather()


## Speed multiplier for walking at a ground point (spec 2.1): revealed road on thawed ground,
## thawed ground, or deep snow, times the current weather's wind penalty (spec 10).
## Shared by the player now and workers and the headless sim later.
func movement_multiplier(point: Vector2) -> float:
	if not heat.is_point_thawed(point):
		return _balance.snow_speed_multiplier * _weather_movement_multiplier
	if discoveries.is_on_revealed_road(point, _balance.road_width):
		return _balance.path_speed_multiplier * _weather_movement_multiplier
	return _balance.thawed_speed_multiplier * _weather_movement_multiplier


## The player's speed multiplier at a ground point: the ground's, times equipment (P5: the sled
## slows a heavy load). Workers use movement_multiplier.
func player_movement_multiplier(point: Vector2) -> float:
	return movement_multiplier(point) * equipment.movement_multiplier()


## Wood kept for fuel instead of handed out for construction, in milli-units.
func fuel_reserve_milli(resource_id: String) -> int:
	if not heat.is_fuel(resource_id):
		return 0
	return _balance.surge_fuel_reserve_milli if cold_surge.warning or cold_surge.active else _balance.fuel_reserve_milli


# The one place weather reaches gameplay (spec 10): exposure, heat demand and movement.
func _apply_weather() -> void:
	survival.weather_multiplier = weather.exposure_multiplier()
	heat.demand_multiplier = weather.demand_multiplier()
	_weather_movement_multiplier = weather.state.movement_multiplier
	workforce.weather_multiplier = weather.state.outdoor_productivity


func _on_site_completed(site_id: String) -> void:
	var bonus: Dictionary[String, int] = construction.get_def(site_id).storage_bonus_milli
	for resource_id: String in bonus:
		ledger.add_capacity(STORAGE, resource_id, bonus[resource_id])
