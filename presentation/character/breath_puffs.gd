class_name BreathPuffs
extends CPUParticles3D
## Character C: small white breath clouds at a figure's mouth while it is out in the cold, more of
## them in heavy snow and most in a blizzard or Cold Surge. Makes cold readable without HUD text.
## Read-only: drivers set `intensity` (0 = none, 1 = strongest), usually from intensity_for().

const PUFFS: int = 8
const LIFETIME: float = 1.3
const PUFF_SIZE: float = 0.08
const PUFF_COLOR: Color = Color(0.94, 0.97, 1.0, 0.45)
const RISE: Vector3 = Vector3(0.0, 0.18, 0.0)
const SPEED_MIN: float = 0.25
const SPEED_MAX: float = 0.45
const GROWTH: float = 2.6
## Puff scale at the lowest intensity (1 at the highest).
const SMALLEST: float = 0.55
## Weather state -> intensity outdoors (others: EXPOSED_BASE).
const WEATHER_INTENSITY: Dictionary[String, float] = {"heavy_snow": 0.75, "blizzard": 1.0, "cold_surge": 1.0}
const EXPOSED_BASE: float = 0.45
const SURGE_INTENSITY: float = 1.0

var intensity: float = 0.0:
	set(value):
		intensity = clampf(value, 0.0, 1.0)
		emitting = intensity > 0.0
		# Stronger cold: bigger, denser-looking clouds (changing the count would restart the emitter).
		scale_amount_min = lerpf(SMALLEST, 1.0, intensity)
		scale_amount_max = scale_amount_min


## Breath strength for a figure out in the cold (or not) under the current weather.
static func intensity_for(cold: bool) -> float:
	if not cold:
		return 0.0
	var sim: Simulation = Sim.simulation
	if sim.cold_surge.active:
		return SURGE_INTENSITY
	return WEATHER_INTENSITY.get(sim.weather.state.id, EXPOSED_BASE)


func _init() -> void:
	amount = PUFFS
	lifetime = LIFETIME
	local_coords = false
	emitting = false
	direction = Vector3(0.0, 0.25, 1.0)
	spread = 18.0
	gravity = RISE
	initial_velocity_min = SPEED_MIN
	initial_velocity_max = SPEED_MAX
	scale_amount_min = 1.0
	scale_amount_max = 1.0
	var growth: Curve = Curve.new()
	growth.add_point(Vector2(0.0, 1.0 / GROWTH))
	growth.add_point(Vector2(1.0, 1.0))
	scale_amount_curve = growth
	var fade: Gradient = Gradient.new()
	fade.set_color(0, PUFF_COLOR)
	fade.set_color(1, Color(PUFF_COLOR, 0.0))
	color_ramp = fade
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(PUFF_SIZE, PUFF_SIZE) * GROWTH
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# A soft round cloud, not a square.
	var cloud: Gradient = Gradient.new()
	cloud.set_color(0, Color.WHITE)
	cloud.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var round: GradientTexture2D = GradientTexture2D.new()
	round.gradient = cloud
	round.fill = GradientTexture2D.FILL_RADIAL
	round.fill_from = Vector2(0.5, 0.5)
	round.fill_to = Vector2(0.5, 0.0)
	round.width = 32
	round.height = 32
	material.albedo_texture = round
	quad.material = material
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
