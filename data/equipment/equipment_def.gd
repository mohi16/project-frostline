class_name EquipmentDef
extends Resource
## P5: an upgrade made at the workshop. Data only: what it needs and what it changes. The player's
## owned equipment lives in the simulation (sim/progression/equipment.gd) and is saved there.

@export var id: String = ""
@export var display_name: String = ""
## One line: what it changes for the player.
@export var effect: String = ""
## Find (ThawDiscoveries.KNOWN_FINDS) needed before it can be made; "" = known from the start.
@export var blueprint: String = ""
## Materials taken from storage when it is made, milli-units.
@export var cost_milli: Dictionary[String, int] = {}
## Order in the workshop list.
@export var order: int = 0
@export_group("Effects")
## Replaces the tool of its kind (axe, pickaxe).
@export var tool: ToolDef
## Worn instead of the current clothing.
@export var clothing: ClothingDef
## Extra backpack capacity, milli-units.
@export var backpack_bonus_milli: int = 0
## Exposure multiplier while it has fuel (portable heater); 1 = no effect.
@export var exposure_multiplier: float = 1.0
## Fuel it burns from the backpack while working, milli-units per minute (resource: wood).
@export var fuel_per_minute_milli: int = 0
## Movement multiplier while carrying more than the base backpack (sled); 1 = no effect.
@export var loaded_movement_multiplier: float = 1.0
