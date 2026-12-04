extends CPUParticles3D
## Gentle falling snow around the player. Particles live in world space, so walking moves the
## spawn area without dragging the flakes along. Visual only.

const AREA_HALF: float = 16.0
const HEIGHT: float = 9.0
const FLAKE_SIZE: float = 0.07
const FLAKE_COLOR: Color = Color(1, 1, 1, 0.85)

@export var target: Node3D


func _ready() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.albedo_color = FLAKE_COLOR
	var flake: QuadMesh = QuadMesh.new()
	flake.size = Vector2.ONE * FLAKE_SIZE
	flake.material = material
	mesh = flake
	local_coords = false
	amount = 350
	lifetime = 7.0
	preprocess = 7.0
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = Vector3(AREA_HALF, 0.5, AREA_HALF)
	direction = Vector3(0.15, -1.0, 0.1)
	spread = 12.0
	gravity = Vector3(0, -0.4, 0)
	initial_velocity_min = 0.8
	initial_velocity_max = 1.4
	scale_amount_min = 0.6
	scale_amount_max = 1.4


func _process(_delta: float) -> void:
	if target != null:
		global_position = target.global_position + Vector3.UP * HEIGHT
