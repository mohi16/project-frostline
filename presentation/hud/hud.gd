class_name Hud
extends CanvasLayer
## The HUD (QOL-D: compact). Always: a top bar (storage, heat used of capacity, settlers, backpack),
## weather, the objective and alerts only while they apply; warmth and health at the bottom left; one
## bottom-centre column for toasts, warnings, inspected-building info, the highlighted plot's
## materials and the interaction prompt (a container, so nothing overlaps). Details (fuel, demand,
## shortages, population, net flows) are in the panel shown with the heating overlay (H).
## Read-only.

const PLAYER: String = Simulation.PLAYER_INVENTORY
const NORMAL_COLOR: Color = Color(0.95, 0.97, 1.0)
const FULL_COLOR: Color = Color(1.0, 0.62, 0.2)
const BLOCKED_COLOR: Color = Color(1.0, 0.35, 0.3)
## Pulse speed of the status message, radians per second.
const PULSE_SPEED: float = 6.0
const PULSE_MIN_ALPHA: float = 0.55
## A safety warning must remain legible against storm fog even at the pulse's dimmest point.
const WARNING_MIN_ALPHA: float = 0.85
## Fuel warning below this many minutes of stored fuel.
const LOW_FUEL_MINUTES: float = 2.0
## Frost creeps in from this warmth down; full strength at zero.
const VIGNETTE_START_WARMTH: float = 50.0
const VIGNETTE_MAX: float = 0.85
const COLD_COLOR: Color = Color(0.65, 0.85, 1.0)
const DANGER_COLOR: Color = Color(1.0, 0.35, 0.3)
const DEATH_FADE_SECONDS: float = 1.5
const DEATH_MESSAGE_SECONDS: float = 6.0
const TOAST_SECONDS: float = 4.0
## P3B: the region ends with this plot; its message stays longer.
const REGION_COMPLETE_SITE: String = "bld_pass_waystation"
const REGION_COMPLETE_SECONDS: float = 14.0
## QOL-B: how long an inspected building's information stays up.
const INSPECT_SECONDS: float = 6.0
const ZONE_TEXT: Dictionary[int, String] = {
	PlayerSurvival.Zone.NEAR_SOURCE: "By the fire - warming up fast",
	PlayerSurvival.Zone.HEATED: "Heated area - warming slowly",
	PlayerSurvival.Zone.SHELTER: "Sheltered - not losing warmth",
	PlayerSurvival.Zone.SHELTER_HEATED: "Warm shelter - warming up fast",
}
## QOL-F: sub-objective lines, smaller than the goal.
const OBJECTIVE_LINE_SIZE: int = 20
const ICON_SIZE: int = 24
## P3: what each find is called on screen.
const FIND_NAMES: Dictionary[String, String] = {"blueprint_reinforced_axe": "blueprint - Reinforced Axe",
	"blueprint_improved_pickaxe": "blueprint - Improved Pickaxe", "blueprint_winter_clothing": "blueprint - Winter Clothing",
	"blueprint_portable_heater": "blueprint - Portable Heater", "blueprint_sled": "blueprint - Transport Sled",
	"geothermal_regulator": "a geothermal regulator - the hot spring can be tapped"}

@onready var _storage_label: RichTextLabel = %StorageLabel
@onready var _status_label: Label = %StatusLabel
@onready var _objective_label: RichTextLabel = %ObjectiveLabel
@onready var _blocked_label: Label = %BlockedLabel
@onready var _pack_label: Label = %PackLabel
@onready var _zone_label: Label = %ZoneLabel
@onready var _warmth_bar: ProgressBar = %WarmthBar
@onready var _health_bar: ProgressBar = %HealthBar
@onready var _warning_label: Label = %WarningLabel
@onready var _death_message: Label = %DeathMessage
@onready var _death_fade: ColorRect = %DeathFade
@onready var _vignette: ShaderMaterial = (%FrostVignette as ColorRect).material
@onready var _heat_label: RichTextLabel = %HeatLabel
@onready var _heat_panel: PanelContainer = %Heat
@onready var _bottom: VBoxContainer = %BottomCenter
@onready var _toast_label: Label = %ToastLabel
@onready var _surge_label: Label = %SurgeLabel
@onready var _weather_label: Label = %WeatherLabel
@onready var _tip_panel: PanelContainer = %Tip
@onready var _tip_label: RichTextLabel = %TipLabel
@onready var _prompt_panel: PanelContainer = %PromptPanel
@onready var _prompt_label: RichTextLabel = %PromptLabel
@onready var _carry_label: RichTextLabel = %CarryLabel

var _death_message_until_msec: int = 0
var _toast_until_msec: int = 0
## QOL-B: the interaction prompt (what E does on the highlighted target) and inspected-building info.
var _inspect_label: Label
## The last tool the player used (shown bottom right while the hands are free).
var _last_tool: ToolDef = null
## QOL-C: the highlighted plot's materials: delivered, still needed, carried, in storage.
var _plot_label: RichTextLabel
## QOL-D: the most urgent heat problem, one line in the always-on HUD (details in the H panel).
var _heat_alert: Label
var _inspect_until_msec: int = 0
var _inspected: ConstructionSite = null
## Ledger events can come many times a tick (eating, every worker transfer): refresh once a frame.
var _dirty: bool = true


func _ready() -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	ledger.changed.connect(_on_ledger_changed)
	ledger.capacity_changed.connect(_mark_dirty.unbind(1))
	Sim.simulation.construction.site_completed.connect(_mark_dirty.unbind(1))
	Sim.simulation.construction.site_completed.connect(_on_site_completed)
	Sim.simulation.survival.died.connect(_on_died.unbind(1))
	Sim.simulation.discoveries.revealed.connect(_on_revealed)
	Sim.simulation.discoveries.found.connect(_on_found)
	_inspect_label = _column_label(22)
	_plot_label = RichTextLabel.new()
	_plot_label.bbcode_enabled = true
	_plot_label.fit_content = true
	_plot_label.scroll_active = false
	_plot_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_plot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plot_label.add_theme_font_size_override(&"normal_font_size", 22)
	_plot_label.add_theme_constant_override(&"outline_size", 6)
	_plot_label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.08, 0.12))
	_bottom.add_child(_plot_label)
	# The prompt stays the last line of the column.
	_bottom.move_child(_inspect_label, _prompt_panel.get_index())
	_bottom.move_child(_plot_label, _prompt_panel.get_index())
	_heat_alert = Label.new()
	_heat_alert.label_settings = _status_label.label_settings
	_heat_alert.self_modulate = DANGER_COLOR
	_heat_alert.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.get_parent().add_child(_heat_alert)
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	if interaction != null:
		interaction.inspected.connect(_on_inspected)
	_warmth_bar.max_value = Sim.balance.max_warmth
	_health_bar.max_value = Sim.balance.max_health
	_refresh()


func _process(_delta: float) -> void:
	if _dirty:
		_dirty = false
		_refresh()
	_refresh_storage()
	_refresh_blocked()
	_refresh_survival()
	_refresh_heat()
	_refresh_surge()
	_refresh_weather()
	# Polled: it follows the player (nearest plot), reveals, heat and the surge, not only the ledger.
	var objective: String = objective_text(get_tree())
	if _objective_label.text != objective:
		_objective_label.text = objective
	var tips: Tips = get_tree().get_first_node_in_group(Tips.GROUP)
	var tip: String = tips.text() if tips != null else ""
	if _tip_label.text != tip:
		_tip_label.text = tip
	_tip_panel.visible = not tip.is_empty()
	var wave: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * PULSE_SPEED)
	_status_label.modulate.a = lerpf(PULSE_MIN_ALPHA, 1.0, wave)
	_warning_label.modulate.a = lerpf(WARNING_MIN_ALPHA, 1.0, wave)
	_death_message.visible = Time.get_ticks_msec() < _death_message_until_msec
	_toast_label.visible = Time.get_ticks_msec() < _toast_until_msec
	_refresh_prompt()
	# Empty lines would leave gaps in the columns.
	for label: Label in [_blocked_label, _status_label, _pack_label, _heat_alert, _warning_label]:
		label.visible = not label.text.is_empty()
	_prompt_panel.visible = not _prompt_label.text.is_empty()
	_refresh_carry()
	_plot_label.visible = not _plot_label.text.is_empty()
	_heat_panel.visible = ViewOptions.heat_overlay and not _heat_label.text.is_empty()
	# Always just below the top column, however tall its alerts make it (no overlap).
	var top: Control = $Margin
	_heat_panel.offset_top = top.get_rect().end.y + 8.0


# Polled every frame: survival values change every tick.
func _refresh_survival() -> void:
	var survival: PlayerSurvival = Sim.simulation.survival
	_warmth_bar.value = survival.warmth
	_health_bar.value = survival.health
	var exposed: bool = survival.zone == PlayerSurvival.Zone.EXPOSED
	if exposed:
		var where: String = "Deep cold" if survival.local_cold() > 1.0 else "Exposed"
		_zone_label.text = "%s - about %d s of warmth left" % [where, ceili(survival.seconds_of_warmth_left())] if survival.warmth > 0.0 else where + " - no warmth left"
	else:
		_zone_label.text = ZONE_TEXT.get(survival.zone, "")
	_zone_label.self_modulate = COLD_COLOR if exposed else NORMAL_COLOR
	if survival.warmth <= 0.0:
		_warning_label.text = "FREEZING - you are losing health! Get to a fire"
		_warning_label.self_modulate = DANGER_COLOR
	elif exposed and survival.warmth <= Sim.balance.warmth_critical:
		_warning_label.text = "Getting cold - head back to a fire"
		_warning_label.self_modulate = COLD_COLOR
	else:
		_warning_label.text = ""
	_vignette.set_shader_parameter(&"intensity", clampf((VIGNETTE_START_WARMTH - survival.warmth) / VIGNETTE_START_WARMTH, 0.0, 1.0) * VIGNETTE_MAX)
	var player: Node3D = get_tree().get_first_node_in_group(&"player")
	if survival.has_cache() and player != null:
		var offset: Vector3 = survival.cache_position - player.global_position
		_pack_label.text = "Your pack: %d m (follow the light)" % roundi(Vector2(offset.x, offset.z).length())
	else:
		_pack_label.text = ""


# Polled: heat output and fuel change every tick. The H panel gets everything; the HUD only the
# most urgent problem.
func _refresh_heat() -> void:
	var heat: HeatNetwork = Sim.simulation.heat
	var construction: ConstructionLedger = Sim.simulation.construction
	if heat.get_zones().is_empty() and not construction.is_building_complete("campfire"):
		var settlement: String = _settlement_details()
		if _heat_label.text != settlement:
			_heat_label.text = settlement
		_heat_alert.text = ""
		return
	var lines: PackedStringArray = ["[b]HEAT[/b]   %s %.1f used of %.1f   (demand %.1f)" % [Icons.bbcode("heat", ICON_SIZE), heat.output, heat.capacity, heat.demand]]
	var wood_per_minute: float = heat.fuel_per_minute.get("wood", 0) / float(ResourceLedger.MILLI_PER_UNIT)
	var minutes: float = heat.fuel_minutes_left(Simulation.STORAGE)
	lines.append("Fuel: %s from storage %.1f/min%s" % [Icons.bbcode("wood", ICON_SIZE), wood_per_minute, "" if minutes == INF else " - fires out" if minutes <= 0.0 else " - lasts %d min" % floori(minutes)])
	var alerts: PackedStringArray = []
	if construction.is_building_complete("campfire") and Sim.simulation.ledger.get_amount(Simulation.STORAGE, "wood") == 0:
		alerts.append("Fires out - bring wood to storage to fuel them")
	elif minutes < LOW_FUEL_MINUTES:
		alerts.append("Fuel running low - bring wood to storage")
	if heat.deficit > 0.0:
		alerts.append("Short by %.1f heat - build another fire" % heat.deficit)
	if not heat.get_refreezing_zones().is_empty():
		alerts.append("Ground refreezing - add heat or fuel")
	var frozen: PackedStringArray = []
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if site.is_paused():
			frozen.append(site.def.display_name)
	if not frozen.is_empty():
		alerts.append("Frozen, not working: " + ", ".join(frozen))
	var unheated: PackedStringArray = []
	for site_id: String in heat.get_unheated_buildings():
		unheated.append(construction.get_def(site_id).display_name)
	if not unheated.is_empty():
		alerts.append("Unheated: " + ", ".join(unheated))
	for alert: String in alerts:
		lines.append("[color=#ff8a7a]%s[/color]" % alert)
	lines.append("")
	lines.append(_settlement_details())
	var text: String = "\n".join(lines)
	if _heat_label.text != text:
		_heat_label.text = text
	_heat_alert.text = "" if alerts.is_empty() else alerts[0] + ("   (H: details)" if not ViewOptions.heat_overlay else "")


# The H panel's settlement lines: people and net flows per minute.
func _settlement_details() -> String:
	var lines: PackedStringArray = ["[b]SETTLEMENT[/b]"]
	var population: Population = Sim.simulation.population
	lines.append("Settlers %d, beds %d, %d working, eating %s food/min" % [population.get_population(), population.housing_capacity(),
		_working(), _units(population.food_per_minute_milli())])
	var flows: PackedStringArray = []
	for resource_id: String in Sim.balance.storage_capacity_milli:
		flows.append("%s %+.1f/min" % [Icons.bbcode(resource_id, ICON_SIZE), Sim.simulation.flows.net_per_minute(resource_id) / float(ResourceLedger.MILLI_PER_UNIT)])
	lines.append("Net   " + "    ".join(flows))
	return "\n".join(lines)


func _refresh_weather() -> void:
	var weather: WeatherDef = Sim.simulation.weather.state
	_weather_label.text = "%s%s" % [weather.display_name, " - wind slows walking" if weather.movement_multiplier < 1.0 else ""]
	_weather_label.self_modulate = COLD_COLOR if weather.storm_edge_intensity > 0.0 else NORMAL_COLOR


func _refresh_surge() -> void:
	var surge: ColdSurge = Sim.simulation.cold_surge
	_surge_label.self_modulate = NORMAL_COLOR
	if surge.active:
		_surge_label.text = "COLD SURGE - %s left - stay near heat" % _clock_text(surge.seconds_left())
		_surge_label.self_modulate = DANGER_COLOR
	elif surge.warning:
		var fuel: int = floori(Sim.balance.surge_fuel_reserve_milli / float(ResourceLedger.MILLI_PER_UNIT))
		_surge_label.text = "COLD SURGE in %s - store %d wood" % [_clock_text(surge.seconds_until_start()), fuel]
		_surge_label.self_modulate = FULL_COLOR
	elif surge.completed_count > 0:
		if surge.affected_buildings.is_empty():
			_surge_label.text = "Cold Surge survived - the frost line held" if surge.affected_zones.is_empty() \
				else "Surge over: %d zones lost ground" % surge.affected_zones.size()
		else:
			_surge_label.text = "Surge over: %d buildings froze - add heat" % surge.affected_buildings.size()
			if surge.chilled_seconds_left() > 0.0:
				_surge_label.text += "\nSettlement chilled - %s to recover" % _clock_text(surge.chilled_seconds_left())
	else:
		_surge_label.text = ""
	_surge_label.visible = not _surge_label.text.is_empty()


func _clock_text(seconds: float) -> String:
	var whole: int = ceili(seconds)
	@warning_ignore("integer_division") # display whole minutes and remaining seconds
	var minutes: int = whole / 60
	return "%d:%02d" % [minutes, whole % 60]


# A centred, wrapping label in the bottom-centre column (QOL-D: the column stacks, nothing overlaps).
func _column_label(font_size: int) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var settings: LabelSettings = LabelSettings.new()
	settings.font_size = font_size
	settings.outline_size = 6
	settings.outline_color = Color(0.05, 0.08, 0.12)
	label.label_settings = settings
	_bottom.add_child(label)
	return label


# Polled: the focus changes as the player moves.
func _refresh_prompt() -> void:
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	var prompt: String = ""
	if interaction != null and interaction.has_focus:
		# P1: one glyph for the device in use; a note (why nothing can be done) has no key.
		prompt = InputPrompts.line(InteractionComponent.INTERACT_ACTION, interaction.prompt_verb, interaction.prompt_hold) \
			if not interaction.prompt_verb.is_empty() else interaction.prompt
	if _prompt_label.text != prompt:
		_prompt_label.text = prompt
	_prompt_label.self_modulate = NORMAL_COLOR if interaction != null and not interaction.prompt_verb.is_empty() else Color(0.78, 0.84, 0.9)
	var plot: ConstructionSite = interaction.focus as ConstructionSite if interaction != null and interaction.has_focus else null
	var plot_text: String = plot_details(plot) if plot != null and plot.get_state() == ConstructionLedger.ACTIVE else ""
	if _plot_label.text != plot_text:
		_plot_label.text = plot_text
	_inspect_label.visible = _inspected != null and Time.get_ticks_msec() < _inspect_until_msec
	if _inspect_label.visible:
		_inspect_label.text = inspect_text(_inspected)


## The focused plot's card (P1: its one home): per missing material, how much is still needed and where
## it can come from (backpack, storage above the fuel reserve). Delivered-of-total stays on the plot.
static func plot_details(site: ConstructionSite) -> String:
	var sim: Simulation = Sim.simulation
	var lines: PackedStringArray = []
	var ids: Array[String] = Array(site.def.cost_milli.keys(), TYPE_STRING, &"", null)
	ids.sort()
	for resource_id: String in ids:
		var cost: int = site.def.cost_milli[resource_id]
		var delivered: int = sim.construction.get_delivered(site.site_id, resource_id)
		var need: int = cost - delivered
		var carried: int = sim.ledger.get_amount(Simulation.PLAYER_INVENTORY, resource_id)
		var spare: int = maxi(sim.ledger.get_amount(Simulation.STORAGE, resource_id) - StorageCommands.reserved(resource_id), 0)
		if need > 0:
			lines.append("[center]%s need %d  -  carrying %d, storage %d[/center]" % [Icons.bbcode(resource_id, ICON_SIZE),
				ceili(need / 1000.0), floori(carried / 1000.0), floori(spare / 1000.0)])
	return "\n".join(lines)


## QOL-F (FB-15): the goal, its sub-objectives with quantities and the next priority.
static func objective_text(tree: SceneTree) -> String:
	var step: String = Objectives.current_step()
	if Goals.is_open_play() and step != "":
		var goal: Dictionary = Goals.current(tree)
		if goal.is_empty():
			return Objectives.title("")
		var head: String = "[b]%s[/b]" % goal["title"]
		var shown: String = InputPrompts.glyph(&"highlight_objective", 26)
		if not shown.is_empty():
			head += "  " + shown
		for line: String in Objectives.goal_lines(tree, goal):
			head += "\n[font_size=%d]%s[/font_size]" % [OBJECTIVE_LINE_SIZE, line]
		var more: int = Goals.available(tree).size() - 1
		if more > 0:
			var list: String = InputPrompts.glyph(&"inventory", 20)
			head += "\n[font_size=18][color=#c8d2dc]%d more goals%s[/color][/font_size]" % [more, "  " + list if not list.is_empty() else ""]
		return head
	if step.is_empty():
		return Objectives.title(step)
	var text: String = "[b]%s[/b]%s" % [Objectives.title(step), Objectives.progress(tree, step)]
	var show: String = InputPrompts.glyph(&"highlight_objective", 26)
	if not show.is_empty():
		text += "  " + show
	for line: String in Objectives.lines(tree, step):
		text += "\n[font_size=%d]%s[/font_size]" % [OBJECTIVE_LINE_SIZE, line]
	return text


## What an inspected building is and how it is doing.
static func inspect_text(site: ConstructionSite) -> String:
	var sim: Simulation = Sim.simulation
	var lines: PackedStringArray = [site.def.display_name.to_upper() + ("  -  " + site.def.purpose if not site.def.purpose.is_empty() else "")]
	var state: String = "Working"
	if site.is_paused():
		state = "FROZEN - needs heat to work"
	elif site.def.heat_demand > 0.0 and not sim.heat.is_building_heated(site.site_id):
		state = "Unheated - add heat or fuel"
	if site.def.heat_demand > 0.0:
		state += "   (uses %s heat)" % String.num(site.def.heat_demand, 1)
	if site.def.housing > 0:
		state += "   beds %d" % site.def.housing
	if site.def.worker_slots > 0:
		var workers: Array[String] = sim.workforce.get_workers_at(site.site_id)
		state += "   workers %d/%d" % [workers.size(), site.def.worker_slots]
	lines.append(state)
	return "\n".join(lines)


func _on_inspected(site: ConstructionSite) -> void:
	_inspected = site
	_inspect_until_msec = Time.get_ticks_msec() + int(INSPECT_SECONDS * 1000.0)


func _on_revealed(discovery_id: String) -> void:
	# Road segments come in runs; one toast per reveal is enough to read.
	_toast_label.text = "The thaw uncovered an old road - faster walking" if discovery_id.begins_with("road") else "The thaw uncovered a supply cache!"
	_toast_until_msec = Time.get_ticks_msec() + int(TOAST_SECONDS * 1000.0)


## P3B: the region's conclusion, said once and plainly.
func _on_site_completed(site_id: String) -> void:
	if site_id == REGION_COMPLETE_SITE:
		_toast_label.text = "REGION 1 RECLAIMED\nThe way through the pass is open. That is all the content there is for now - more regions are coming."
		_toast_until_msec = Time.get_ticks_msec() + int(REGION_COMPLETE_SECONDS * 1000.0)


## P3: a blueprint or an item found in a salvage site.
func _on_found(find_id: String) -> void:
	_toast_label.text = "Found: " + FIND_NAMES.get(find_id, find_id.capitalize())
	_toast_until_msec = Time.get_ticks_msec() + int(TOAST_SECONDS * 1000.0)


func _on_died() -> void:
	_death_fade.color.a = 1.0
	create_tween().tween_property(_death_fade, "color:a", 0.0, DEATH_FADE_SECONDS)
	var text: String = "You collapsed from the cold and woke up at your last safe place."
	if Sim.simulation.survival.has_cache():
		text += "\nYour pack lies where you fell - a quarter of it was lost."
	_death_message.text = text
	_death_message_until_msec = Time.get_ticks_msec() + int(DEATH_MESSAGE_SECONDS * 1000.0)


func _on_ledger_changed(_inventory_id: String, _resource_id: String, _amount: int) -> void:
	_dirty = true


func _mark_dirty() -> void:
	_dirty = true


func _refresh() -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	var population: Population = Sim.simulation.population
	var full: bool = ledger.get_inventory_total(PLAYER) >= ledger.get_total_capacity(PLAYER)
	var blocked: Array[String] = []
	var construction: ConstructionLedger = Sim.simulation.construction
	for resource_id: String in ledger.get_resources(PLAYER):
		var excess: bool = ledger.get_amount(PLAYER, resource_id) > construction.get_outstanding(resource_id)
		if excess and ledger.get_free_capacity(Simulation.STORAGE, resource_id) == 0:
			blocked.append(resource_id.capitalize())
	if population.get_hunger_seconds() > 0.0 and ledger.get_amount(Simulation.STORAGE, Population.FOOD) == 0:
		_status_label.text = "Out of food - settlers slow down (%d%%)" % roundi(population.food_efficiency() * 100.0)
		_status_label.self_modulate = BLOCKED_COLOR
	elif not blocked.is_empty():
		_status_label.text = "Storage full: %s" % ", ".join(blocked)
		_status_label.self_modulate = BLOCKED_COLOR
	elif full:
		_status_label.text = "Backpack full"
		_status_label.self_modulate = FULL_COLOR
	else:
		_status_label.text = ""


# Polled. P1 top bar: what storage holds and the heat in use of capacity, one line (wraps when
# narrow). The backpack has its own corner (bottom right); settlers are in the Tab panel.
func _refresh_storage() -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	var parts: PackedStringArray = []
	for resource_id: String in Sim.balance.storage_capacity_milli:
		if not GameMenus.known(resource_id):
			continue
		parts.append("%s %s/%s" % [Icons.bbcode(resource_id, ICON_SIZE), _units(ledger.get_amount(Simulation.STORAGE, resource_id)),
			_units(ledger.get_capacity(Simulation.STORAGE, resource_id))])
	var text: String = "   ".join(parts)
	var heat: HeatNetwork = Sim.simulation.heat
	if heat.capacity > 0.0 or heat.demand > 0.0:
		var short: bool = heat.deficit > 0.0
		text += "      %s %s%s/%s%s" % [Icons.bbcode("heat", ICON_SIZE), "[color=#ff8a7a]" if short else "", String.num(heat.output, 1), String.num(heat.capacity, 1), "[/color]" if short else ""]
	if _storage_label.text != text:
		_storage_label.text = text


# Polled. P1 bottom right: the backpack load and the tool in hand (or the last one used).
func _refresh_carry() -> void:
	var player: Node = get_tree().get_first_node_in_group(&"player")
	var harvest: HarvestComponent = player.get_node_or_null("HarvestComponent") if player != null else null
	if harvest != null and harvest.tool != null:
		_last_tool = harvest.tool
	var ledger: ResourceLedger = Sim.simulation.ledger
	var carried: int = ledger.get_inventory_total(PLAYER)
	var capacity: int = ledger.get_total_capacity(PLAYER)
	var full: bool = carried >= capacity
	var text: String = "[right]%sBackpack %s%s/%s%s[/right]" % ["%s   " % _last_tool.display_name if _last_tool != null else "",
		"[color=#ffb060]" if full else "", _units(carried), _units(capacity), "[/color]" if full else ""]
	if _carry_label.text != text:
		_carry_label.text = text


# Polled: the player's interaction state is not a simulation event.
func _refresh_blocked() -> void:
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	var resource_id: String = interaction.blocked_resource if interaction != null else ""
	_blocked_label.text = "" if resource_id.is_empty() else "%s storage is full - nowhere to put more" % resource_id.capitalize()


# Whole units for display; partial units are never shown as progress the player cannot use.
func _units(milli: int) -> String:
	return str(floori(milli / float(ResourceLedger.MILLI_PER_UNIT)))


func _working() -> int:
	var workforce: Workforce = Sim.simulation.workforce
	var count: int = 0
	for settler_id: String in workforce.get_workers():
		if workforce.state(settler_id) == Workforce.WORKING:
			count += 1
	return count

