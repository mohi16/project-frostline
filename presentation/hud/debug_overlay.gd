class_name DebugOverlay
extends CanvasLayer
## Developer overlay (spec 15): stock, per-minute flows, heat, fuel time, surge clock and the player's
## exposure, all read from the simulation. F3 toggles it in debug builds; release exports never show it.
## No maintenance column: nothing has material upkeep yet (relay upkeep is heat, shown in Heat).

const LAYER: int = 50
const REFRESH_SECONDS: float = 0.25
const FONT_SIZE: int = 15
const FONT_NAMES: PackedStringArray = ["Consolas", "Cascadia Mono", "DejaVu Sans Mono", "Courier New", "monospace"]
const BACKGROUND: Color = Color(0.02, 0.04, 0.08, 0.78)
const MARGIN: int = 12
const RESOURCES: Array[String] = ["wood", "stone", "food", "planks", "iron"]
const PLAYER: String = Simulation.PLAYER_INVENTORY

var _label: Label
var _until_refresh: float = 0.0


func _ready() -> void:
	layer = LAYER
	visible = false
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = BACKGROUND
	style.set_content_margin_all(MARGIN)
	panel.add_theme_stylebox_override(&"panel", style)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -MARGIN
	panel.offset_bottom = -MARGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	_label = Label.new()
	var font: SystemFont = SystemFont.new()
	font.font_names = FONT_NAMES
	_label.add_theme_font_override(&"font", font)
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	panel.add_child(_label)
	set_process(OS.is_debug_build())


func _process(delta: float) -> void:
	if Input.is_action_just_pressed(&"debug_overlay"):
		visible = not visible
		_until_refresh = 0.0
	if not visible:
		return
	_until_refresh -= delta
	if _until_refresh <= 0.0:
		_until_refresh = REFRESH_SECONDS
		_label.text = text_for(Sim.simulation, Sim.balance)


## The overlay text for a simulation; static so tests and tools can read the same numbers.
static func text_for(sim: Simulation, balance: Balance) -> String:
	var seconds: int = floori(float(sim.tick_count) / balance.sim_tick_rate_hz)
	@warning_ignore("integer_division") # minutes:seconds
	var speed: String = "  FAST x%d" % roundi(Engine.time_scale) if Engine.time_scale > 1.0 else ""
	var lines: PackedStringArray = ["DEBUG  %d:%02d  tick %d  weather seed %d%s   (F3 hides)" % [seconds / 60, seconds % 60, sim.tick_count, balance.weather_seed, speed]]
	lines.append("Keys   F1 +50 wood/stone/food  F2 finish open plots  F4 +5 min (again: stop)  F9 surge warning  F10 surge")
	lines.append("%-6s %9s %7s %7s %7s %7s %7s %7s  /min" % ["", "stored", "prod", "build", "heat", "eat", "loss", "net"])
	var flows: FlowTracker = sim.flows
	for resource_id: String in RESOURCES:
		lines.append("%-6s %9s %+7.1f %7.1f %7.1f %7.1f %7.1f %+7.1f" % [resource_id.capitalize(),
			"%d/%d" % [_units(sim.ledger.get_amount(Simulation.STORAGE, resource_id)), _units(sim.ledger.get_capacity(Simulation.STORAGE, resource_id))],
			_rate(flows.per_minute(FlowTracker.PRODUCTION, resource_id)),
			-_rate(flows.per_minute(FlowTracker.CONSTRUCTION, resource_id)),
			-_rate(flows.per_minute(FlowTracker.HEATING, resource_id)),
			-_rate(flows.per_minute(FlowTracker.EATING, resource_id)),
			-_rate(flows.per_minute(FlowTracker.LOSSES, resource_id)),
			_rate(flows.net_per_minute(resource_id))])
	var population: Population = sim.population
	lines.append("People %d settlers, %d/%d beds, %d eating, food efficiency %d%%%s" % [population.get_population(),
		population.get_population(), population.housing_capacity(), population.eaters(), roundi(population.food_efficiency() * 100.0),
		" STARVING" if population.is_starving() else ""])
	for settler_id: String in sim.workforce.get_workers():
		lines.append("Worker %s at %s: %s, productivity %.2f" % [settler_id, sim.workforce.get_job(settler_id), sim.workforce.state(settler_id), sim.workforce.productivity(settler_id)])
	var heat: HeatNetwork = sim.heat
	lines.append("Heat   %.2f used of %.2f, demand %.2f (x%s %s), short %.2f" % [heat.output, heat.capacity, heat.demand,
		String.num(sim.weather.state.demand_multiplier, 2), sim.weather.state.display_name, heat.deficit])
	var minutes: float = heat.fuel_minutes_left(Simulation.STORAGE)
	lines.append("Fuel   %.1f wood/min, lasts %s" % [_rate(heat.fuel_per_minute.get("wood", 0)), "-" if minutes == INF else "%.1f min" % minutes])
	var surge: ColdSurge = sim.cold_surge
	if surge.active:
		lines.append("Surge  ACTIVE, %.0f s left" % surge.seconds_left())
	elif surge.warning:
		lines.append("Surge  warning, arrives in %.0f s" % surge.seconds_until_start())
	else:
		lines.append("Surge  next in %.0f s, chilled %.0f s" % [surge.seconds_until_start(), surge.chilled_seconds_left()])
	var survival: PlayerSurvival = sim.survival
	lines.append("Player warmth %.0f (%+.2f/s), health %.0f, %s, carried %d/%d" % [survival.warmth, survival.warmth_rate(), survival.health,
		PlayerSurvival.Zone.keys()[survival.zone], _units(sim.ledger.get_inventory_total(PLAYER)), _units(sim.ledger.get_total_capacity(PLAYER))])
	return "\n".join(lines)


static func _units(milli: int) -> int:
	return floori(milli / float(ResourceLedger.MILLI_PER_UNIT))


static func _rate(milli_per_minute: int) -> float:
	return milli_per_minute / float(ResourceLedger.MILLI_PER_UNIT)
