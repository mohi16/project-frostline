class_name WeatherPresentation
extends Node
## Read-only weather atmosphere. Polls the effective state so save/load also restores its look.

const RESPONSE: float = 1.5

@export var world_environment: WorldEnvironment
@export var moon: DirectionalLight3D
@export var snow: Snowfall
@export var storm_veil: ColorRect

var _environment: Environment
var _veil: ShaderMaterial
var _weather: WeatherDef
var _edge_intensity: float = 0.0


func _ready() -> void:
	# Scene instances must not edit a shared resource or the definition used by the simulation.
	_environment = world_environment.environment.duplicate(true)
	world_environment.environment = _environment
	_veil = storm_veil.material.duplicate(true)
	storm_veil.material = _veil
	_weather = Sim.simulation.weather.state
	snow.set_weather(_weather, true)
	_apply(1.0)


func _process(delta: float) -> void:
	var current: WeatherDef = Sim.simulation.weather.state
	if current != _weather:
		_weather = current
		snow.set_weather(current)
	_apply(1.0 - exp(-RESPONSE * delta))


func _apply(weight: float) -> void:
	_environment.fog_density = lerpf(_environment.fog_density, _weather.fog_density, weight)
	_environment.fog_light_color = _environment.fog_light_color.lerp(_weather.fog_color, weight)
	_environment.ambient_light_energy = lerpf(_environment.ambient_light_energy, _weather.ambient_energy, weight)
	moon.light_energy = lerpf(moon.light_energy, _weather.moon_energy, weight)
	_edge_intensity = lerpf(_edge_intensity, _weather.storm_edge_intensity, weight)
	_veil.set_shader_parameter(&"intensity", _edge_intensity)
