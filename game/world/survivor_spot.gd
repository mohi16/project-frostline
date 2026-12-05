class_name SurvivorSpot
extends Node3D
## A survivor frozen in the ice (Phase 8A). The ice block is visible from afar; when the frost line
## thaws the spot the ice breaks and the survivor waits for the player, who rescues them by walking
## up (InteractionComponent) once there is a free bed and stored food. The label says what is missing.
## Rescue, beds and food live in the simulation (Population).

const GROUP: StringName = &"survivor_spots"
const BREAK_SECONDS: float = 0.4
const ICE_COLOR: Color = Color(0.75, 0.9, 1.0)

## Stable simulation id, set in the level.
@export var survivor_id: String = ""

@onready var _ice: Node3D = %Ice
@onready var _figure: Node3D = %Figure
@onready var _label: Label3D = %Label


func _ready() -> void:
	add_to_group(GROUP)
	Sim.simulation.population.register_survivor(survivor_id, Vector2(global_position.x, global_position.z))
	Sim.simulation.discoveries.revealed.connect(_on_revealed)


## Freed by the thaw, not yet rescued, and the settlement can take them in.
func can_rescue() -> bool:
	return Sim.simulation.population.rescue_blocker(survivor_id).is_empty()


func _process(_delta: float) -> void:
	var population: Population = Sim.simulation.population
	var rescued: bool = population.is_rescued(survivor_id)
	var freed: bool = Sim.simulation.discoveries.is_revealed(survivor_id)
	visible = not rescued
	_ice.visible = not freed
	# The ice block shows from afar; what to do shows up close (playtest 1: too much text).
	_label.visible = not rescued and NearLabel.player_within(self, NearLabel.DEFAULT_DISTANCE + 2.0)
	if _label.visible:
		_label.text = "SURVIVOR\n" + _status_line(population, freed)


func _status_line(population: Population, freed: bool) -> String:
	if not freed:
		return "Frozen - thaw the ground here"
	match population.rescue_blocker(survivor_id):
		Population.NO_BED:
			return "Needs a free bed - build a shelter"
		Population.NO_FOOD:
			return "Needs %d food in storage" % ceili(population.rescue_food_needed() / float(ResourceLedger.MILLI_PER_UNIT))
	return "Walk up to rescue"


func _on_revealed(discovery_id: String) -> void:
	if discovery_id != survivor_id:
		return
	Burst.spawn(self, global_position + Vector3.UP * 0.9, ICE_COLOR, 24, 3.0, 0.12, 0.6, 80.0)
	_figure.scale = Vector3(1.0, 0.85, 1.0)
	create_tween().tween_property(_figure, "scale", Vector3.ONE, BREAK_SECONDS).set_trans(Tween.TRANS_BACK)
