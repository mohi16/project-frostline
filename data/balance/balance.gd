class_name Balance
extends Resource
## Global balance values. Read-only at runtime (spec 5.3, 16.2 rule 11). Amounts in milli-units.

## Fixed simulation tick rate in Hz.
@export var sim_tick_rate_hz: int = 10
## Player top speed on the ground, metres per second.
@export var player_move_speed: float = 5.0
## How quickly the player reaches top speed, metres per second squared.
@export var player_acceleration: float = 40.0
## How quickly the player stops when input is released, metres per second squared.
@export var player_deceleration: float = 50.0
## Backpack limit across all resources.
@export var backpack_capacity_milli: int = 12000
## Central storage limit per resource. Key order is the HUD display order.
@export var storage_capacity_milli: Dictionary[String, int] = {}
## Stock in central storage at the start of a new game.
@export var starting_storage_milli: Dictionary[String, int] = {}
## Horizontal distance (centre to centre, metres) within which the player gathers from a node.
@export var gather_range: float = 2.0
## Horizontal distance (metres) from a storage point within which the player deposits.
@export var deposit_range: float = 2.5
## Seconds between single-unit deposits while at storage.
@export var deposit_seconds_per_unit: float = 0.08
## Horizontal distance (metres) from a construction site's centre within which the player delivers.
@export var site_range: float = 2.5
## Seconds between single-unit deliveries to a construction site.
@export var deliver_seconds_per_unit: float = 0.1

@export_group("Harvesting")
## The player's tools at the start of a new game (one per kind).
@export var starting_tools: Array = []
## Horizontal distance (metres) within which the player picks up logs and fragments.
@export var drop_pickup_range: float = 1.3
## Distance (metres) from a node's centre at which its pieces land.
@export var drop_spread: float = 1.3
## Seconds between single-unit pickups from logs and fragments.
@export var drop_seconds_per_unit: float = 0.06

@export_group("Survival (spec 9)")
@export var max_health: float = 100.0
@export var max_warmth: float = 100.0
## Warmth lost per second while exposed, before multipliers.
@export var base_exposure: float = 1.0
@export var region_multiplier: float = 1.0
## Insulation multiplier can never go below this, whatever is worn.
@export var min_insulation: float = 0.4
@export var starting_clothing: ClothingDef
## Health lost per second while warmth is zero.
@export var health_loss_at_zero_warmth: float = 2.0
## Health regained per second while not exposed and warmth is above zero.
@export var health_recovery_per_second: float = 1.0
## Warmth regained per second near a heat source or in a heated shelter.
@export var warmth_recovery_near_source: float = 8.0
## Warmth regained per second in a heated zone away from the source.
@export var warmth_recovery_heated: float = 1.0
## Warmth at or below which the HUD warns the player.
@export var warmth_critical: float = 25.0
## Share of the carried resources lost when they drop at death, percent.
@export var death_cache_loss_percent: int = 25
## Horizontal distance (metres) within which the player collects a dropped pack.
@export var cache_pickup_range: float = 2.0
## P3: horizontal distance (metres) within which the player searches a salvage site (a ruin is bigger
## than a crate, so the search works from its front).
@export var salvage_reach: float = 3.2
## Seconds between single-unit pickups from a dropped pack.
@export var cache_seconds_per_unit: float = 0.08

@export_group("Heat (spec 11)")
## Relay upkeep in heat units per metre of heated radius (10 m relay = 0.5 heat).
@export var relay_upkeep_per_metre: float = 0.05
## Wood the storage step always leaves in storage as fuel, milli-units. Construction gets the rest.
@export var fuel_reserve_milli: int = 10000

@export_group("Weather (spec 10)")
## Every WeatherDef in the game, including the Cold Surge (weight 0). Untyped array keeps the .tres simple.
@export var weather_states: Array = []
@export var starting_weather: WeatherDef
## Seed of the weather sequence for a new game.
@export var weather_seed: int = 7
@export var cold_surge_weather: WeatherDef
@export var first_cold_surge_seconds: float = 600.0
@export var cold_surge_warning_seconds: float = 180.0
## shortcut: fixed recurrence until progression milestones exist in Phase 8.
@export var cold_surge_interval_seconds: float = 1200.0
@export var chilled_seconds: float = 120.0
@export var chilled_productivity_multiplier: float = 0.5
@export var surge_fuel_reserve_milli: int = 30000

@export_group("Frost line (spec 2.1)")
## Seconds for a newly heated zone to thaw from frozen to fully thawed.
@export var thaw_seconds: float = 8.0
## Seconds for an unheated zone to refreeze from fully thawed to frozen (spec: about 20 s).
@export var refreeze_seconds: float = 20.0
## Movement speed multipliers by ground (spec 2.1). Apply to the player now, workers later.
@export var snow_speed_multiplier: float = 0.8
@export var thawed_speed_multiplier: float = 1.0
@export var path_speed_multiplier: float = 1.15
## Width (metres) of an old road segment; inside it a revealed, thawed road counts as path.
@export var road_width: float = 2.5

@export_group("Population (spec 12)")
## Food each settler eats per minute (milli-units). The player eats too once anyone has joined.
@export var food_per_person_per_minute_milli: int = 2000
## A food shortage lowers settlement productivity gradually over this many seconds...
@export var food_shortage_ramp_seconds: float = 180.0
## ...down to this multiplier; it recovers at the same speed once food is back.
@export var food_shortage_min_efficiency: float = 0.5
## Rescuing needs stored food for this many minutes of the grown settlement (spec: recruiting is
## limited by food supply).
@export var rescue_food_minutes: float = 2.0
## Distance (metres) at which the player rescues a freed survivor.
@export var rescue_range: float = 2.0

@export_group("Workers (spec 12)")
## A worker's base productivity before modifiers (spec: workers start less productive than the
## player). Scales their swing speed; target 6-10 units per minute including transport.
@export var worker_base_productivity: float = 0.16
## Bounds of the combined modifiers (not the base) for a working worker (spec: 0.1x-2.0x).
@export var worker_productivity_min: float = 0.1
@export var worker_productivity_max: float = 2.0
## Walking speed relative to the player (before ground and weather).
@export var worker_speed_multiplier: float = 0.75
## What a worker carries per trip (milli-units).
@export var worker_carry_capacity_milli: int = 8000
## Seconds per unit a worker unloads at storage.
@export var worker_deposit_seconds_per_unit: float = 0.15

