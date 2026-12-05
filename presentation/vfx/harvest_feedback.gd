extends Node
## Game feel for harvesting (gathering redesign): impact sounds, chips or dust at the impact, a crack
## for every rock fragment, a creak and thud when a tree falls, a crunch when a rock smashes, and a
## restrained camera punch and rumble only on well-timed hits, falls and smashes. Reads signals only.

const VOICES: int = 6
const CHIP_HEIGHT: float = 1.0
const DUST_HEIGHT: float = 0.4
const WOOD_COLOR: Color = Color(0.72, 0.52, 0.3)
const STONE_COLOR: Color = Color(0.7, 0.72, 0.76)
const SPARK_COLOR: Color = Color(1.0, 0.85, 0.55)
const CHIPS: int = 10
const CHIPS_WELL_TIMED: int = 22
const SPARKS: int = 6
const CHIP_SPEED: float = 3.0
const CHIP_SIZE: float = 0.07
const CHIP_LIFETIME: float = 0.55
const BREAK_PARTICLES: int = 36
const BREAK_SPEED: float = 4.0
const WELL_TIMED_PUNCH: float = 0.004
const FALL_PUNCH: float = 0.02
const SMASH_PUNCH: float = 0.015
const RUMBLE_HIT: float = 0.12
const RUMBLE_HIT_SECONDS: float = 0.04
const RUMBLE_BREAK: float = 0.45
const RUMBLE_BREAK_SECONDS: float = 0.25
const PITCH_JITTER: float = 0.08

@export var harvest: HarvestComponent
@export var camera: FollowCamera

var _sounds: Dictionary[String, AudioStreamWAV] = {
	"axe": PlaceholderSfx.make(180.0, 90.0, 0.12, 0.65, 7.0),
	"axe_well_timed": PlaceholderSfx.make(300.0, 130.0, 0.15, 0.5, 6.0),
	"pickaxe": PlaceholderSfx.make(1100.0, 700.0, 0.07, 0.45, 10.0),
	"pickaxe_well_timed": PlaceholderSfx.make(1600.0, 950.0, 0.09, 0.4, 8.0),
	"rod": PlaceholderSfx.make(520.0, 260.0, 0.1, 0.8, 9.0),
	"rod_well_timed": PlaceholderSfx.make(700.0, 320.0, 0.12, 0.75, 8.0),
	"crack": PlaceholderSfx.make(700.0, 300.0, 0.18, 0.7, 6.0),
	"creak": PlaceholderSfx.make(150.0, 95.0, 0.55, 0.25, 2.5),
	"thud": PlaceholderSfx.make(75.0, 40.0, 0.35, 0.6, 5.0),
	"smash": PlaceholderSfx.make(420.0, 120.0, 0.35, 0.8, 4.0),
}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0


func _ready() -> void:
	for i: int in VOICES:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	harvest.swung.connect(_on_swung)
	var harvesting: Harvesting = Sim.simulation.harvesting
	harvesting.node_broken.connect(_on_broken)
	harvesting.drop_created.connect(_on_drop_created)


func _on_swung(target: GatherNode, tool: ToolDef, well_timed: bool, landed: bool) -> void:
	if target == null or not landed:
		return
	_play(tool.kind + ("_well_timed" if well_timed else ""))
	var wood: bool = tool.kind == "axe"
	var at: Vector3 = target.global_position + Vector3.UP * (CHIP_HEIGHT if wood else DUST_HEIGHT)
	Burst.spawn(self, at, WOOD_COLOR if wood else STONE_COLOR, CHIPS_WELL_TIMED if well_timed else CHIPS, CHIP_SPEED, CHIP_SIZE, CHIP_LIFETIME)
	if well_timed:
		Burst.spawn(self, at, SPARK_COLOR, SPARKS, CHIP_SPEED * 1.4, CHIP_SIZE * 0.6, CHIP_LIFETIME * 0.6)
		_impact(WELL_TIMED_PUNCH, RUMBLE_HIT, 0.0, RUMBLE_HIT_SECONDS)


func _on_broken(node_id: String) -> void:
	var node: GatherNode = _node(node_id)
	if node == null:
		return
	if node.def.drops_progressively:
		_play("smash")
		Burst.spawn(self, node.global_position + Vector3.UP * DUST_HEIGHT, STONE_COLOR, BREAK_PARTICLES, BREAK_SPEED, CHIP_SIZE * 1.4, CHIP_LIFETIME * 1.4, 80.0)
		_impact(SMASH_PUNCH, 0.0, RUMBLE_BREAK, RUMBLE_BREAK_SECONDS)
		return
	_play("creak")
	# The thud lands when the trunk hits the ground.
	get_tree().create_timer(GatherNode.FALL_SECONDS).timeout.connect(func() -> void:
		_play("thud")
		_impact(FALL_PUNCH, 0.0, RUMBLE_BREAK, RUMBLE_BREAK_SECONDS))


# A rock fragment breaking off before the rock is smashed is a crack.
func _on_drop_created(drop_id: String) -> void:
	var harvesting: Harvesting = Sim.simulation.harvesting
	if harvesting.get_drop_resource(drop_id) == "stone":
		_play("crack")


func _impact(punch: float, weak: float, strong: float, seconds: float) -> void:
	if punch > 0.0:
		camera.punch(punch)
	for device: int in Input.get_connected_joypads():
		Input.start_joy_vibration(device, weak, strong, seconds)


func _play(sound: String) -> void:
	var voice: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	voice.stream = _sounds[sound]
	voice.pitch_scale = randf_range(1.0 - PITCH_JITTER, 1.0 + PITCH_JITTER)
	voice.play()


func _node(node_id: String) -> GatherNode:
	for node: Node in get_tree().get_nodes_in_group(GatherNode.GROUP):
		if (node as GatherNode).node_id == node_id:
			return node
	return null
