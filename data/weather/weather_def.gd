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
