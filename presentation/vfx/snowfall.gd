class_name Snowfall
extends CPUParticles3D
## Two fixed-size particle pools fade between weather states without restarting every frame.
## World-space flakes keep their positions as the emitter follows the player. Visual only.

const AREA_HALF: float = 20.0
const HEIGHT: float = 9.0
const FLAKE_SIZE: float = 0.07
const FLAKE_COLOR: Color = Color(1, 1, 1, 0.85)
const BASE_AMOUNT: int = 350
const STORM_AMOUNT: int = 650
const FALL_SPEED: float = 2.0
const STORM_FALL_SPEED: float = 3.2
const RESPONSE: float = 1.5
const HIDDEN_ALPHA: float = 0.001

@export var target: Node3D

var _storm: CPUParticles3D
var _intensity: float = 1.0
var _target_intensity: float = 1.0
var _wind: Vector3 = Vector3(0.15, 0.0, 0.1)
var _target_wind: Vector3 = Vector3(0.15, 0.0, 0.1)


func _ready() -> void:
	_configure(self, BASE_AMOUNT, Vector2.ONE * FLAKE_SIZE)
	_storm = CPUParticles3D.new()
	_storm.name = "StormLayer"
	_configure(_storm, STORM_AMOUNT, Vector2(FLAKE_SIZE * 0.6, FLAKE_SIZE * 1.5))
	add_child(_storm)
	_apply()


func _process(delta: float) -> void:
	if target != null:
		global_position = target.global_position + Vector3.UP * HEIGHT
	var weight: float = 1.0 - exp(-RESPONSE * delta)
	_intensity = lerpf(_intensity, _target_intensity, weight)
	_wind = _wind.lerp(_target_wind, weight)
	_apply()


## Reads definition values only; never alters weather or movement.
func set_weather(def: WeatherDef, immediate: bool = false) -> void:
	_target_intensity = def.snow_intensity
	_target_wind = def.snow_wind
	if immediate:
		_intensity = _target_intensity
		_wind = _target_wind
		_apply()


func _apply() -> void:
	_apply_layer(self, clampf(_intensity, 0.0, 1.0), FALL_SPEED)
	_apply_layer(_storm, clampf(_intensity - 1.0, 0.0, 1.0), STORM_FALL_SPEED)


func _apply_layer(layer: CPUParticles3D, alpha: float, fall_speed: float) -> void:
	# Material opacity fades live flakes too; particle color is sampled when each flake spawns.
	var flake: QuadMesh = layer.mesh as QuadMesh
	var material: StandardMaterial3D = flake.material
	material.albedo_color = Color(FLAKE_COLOR, alpha * FLAKE_COLOR.a)
	layer.emitting = alpha > HIDDEN_ALPHA
	layer.visible = layer.emitting
	var velocity: Vector3 = Vector3(_wind.x, -fall_speed, _wind.z)
	layer.direction = velocity.normalized()
	layer.initial_velocity_min = velocity.length() * 0.8
	layer.initial_velocity_max = velocity.length() * 1.2


func _configure(layer: CPUParticles3D, count: int, flake_size: Vector2) -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.albedo_color = FLAKE_COLOR
	var flake: QuadMesh = QuadMesh.new()
	flake.size = flake_size
	flake.material = material
	layer.mesh = flake
	layer.local_coords = false
	layer.amount = count
	layer.lifetime = 7.0
	layer.preprocess = 7.0
	layer.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	layer.emission_box_extents = Vector3(AREA_HALF, 0.5, AREA_HALF)
	layer.spread = 12.0
	layer.gravity = Vector3(0, -0.4, 0)
	layer.scale_amount_min = 0.6
	layer.scale_amount_max = 1.4
