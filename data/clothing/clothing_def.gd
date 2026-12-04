class_name ClothingDef
extends Resource
## Worn clothing. Lower insulation multiplier = slower warmth loss (spec 9).

@export var id: String = ""
@export var display_name: String = ""
## Multiplies warmth loss while exposed. Bounded below by Balance.min_insulation.
@export var insulation_multiplier: float = 1.0
