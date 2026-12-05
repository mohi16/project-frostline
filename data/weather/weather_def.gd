class_name WeatherDef
extends Resource
## A weather state (spec 10). The simulation reads only these values; presentation reads them too.

@export var id: String = ""
@export var display_name: String = ""
## Multiplies the player's warmth loss outdoors (spec 9 table). Applied once, by the simulation.
@export var exposure_multiplier: float = 1.0
## Multiplies settlement heat demand. Applied once, by the simulation.
@export var demand_multiplier: float = 1.0
## Relative chance to be picked next; 0 = never picked by the random sequence (the Cold Surge).
@export var weight: int = 1
## Earliest game time (seconds) this state may be picked, so the first minutes stay gentle.
@export var allowed_after_seconds: float = 0.0
## How long the state lasts once picked, seconds; whole ticks between these bounds, inclusive.
@export var min_seconds: float = 90.0
@export var max_seconds: float = 180.0
## Ids this state may change into; empty = any state. Keeps weather from jumping clear -> blizzard.
@export var next_states: PackedStringArray = PackedStringArray()

## Applied once by Simulation, together with the ground multiplier (spec 10).
@export var movement_multiplier: float = 1.0
## Multiplies outdoor worker productivity (spec 10: 0.25x inside the frost line during a Cold Surge).
## Applied only by Simulation._apply_weather.
@export var outdoor_productivity: float = 1.0

@export_group("Presentation")
## 0 = clear, 1 = ordinary snow, 2 = both particle layers at full strength.
@export_range(0.0, 2.0) var snow_intensity: float = 1.0
## Horizontal drift, metres per second. Rendering only; never moves the player.
@export var snow_wind: Vector3 = Vector3(0.15, 0.0, 0.1)
@export var fog_density: float = 0.016
@export var fog_color: Color = Color(0.2, 0.25, 0.36)
@export var ambient_energy: float = 0.4
@export var moon_energy: float = 0.7
@export_range(0.0, 0.4) var storm_edge_intensity: float = 0.0
@export var wind_volume_db: float = -34.0
@export var wind_pitch: float = 1.0
