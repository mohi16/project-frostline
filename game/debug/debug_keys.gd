class_name DebugKeys
extends Node
## Debug-build testing shortcuts (never active in release exports). F5-F8 are left to the editor.
## F1: +50 wood, stone and food into storage (up to its capacity). F2: finish every open plot.
## F4: fast-forward 5 game minutes (everything runs at FAST_SPEED, then back to 1x; F4 again stops).
## F9: the Cold Surge warning starts now (full countdown). F10: the Cold Surge starts now.

const FAST_SPEED: float = 16.0
const FAST_FORWARD_SECONDS: float = 300.0
const GRANT_MILLI: int = 50 * ResourceLedger.MILLI_PER_UNIT
const GRANT_RESOURCES: Array[String] = ["wood", "stone", "food", "planks", "iron"]
## Where F2's materials come from before they are delivered, so plots complete through the normal command.
const BUILDER: String = "dbg_builder"
const BUILDER_CAP_MILLI: int = 1000000 * ResourceLedger.MILLI_PER_UNIT

## Simulation tick at which the fast-forward stops; -1 when not fast-forwarding.
var _fast_until_tick: int = -1


func _ready() -> void:
	set_process(OS.is_debug_build())


func _process(_delta: float) -> void:
	var sim: Simulation = Sim.simulation
	var surge: ColdSurge = sim.cold_surge
	if Input.is_action_just_pressed(&"debug_surge_warning"):
		surge.schedule_next_in(Sim.balance.cold_surge_warning_seconds)
	elif Input.is_action_just_pressed(&"debug_surge_now"):
		surge.schedule_next_in(0.0)
	elif Input.is_action_just_pressed(&"debug_add_resources"):
		add_resources(sim)
	elif Input.is_action_just_pressed(&"debug_finish_plots"):
		finish_open_plots(sim)
	elif Input.is_action_just_pressed(&"debug_fast_forward"):
		if is_fast_forwarding():
			_stop_fast_forward()
		else:
			_fast_until_tick = sim.tick_count + roundi(FAST_FORWARD_SECONDS * Sim.balance.sim_tick_rate_hz)
			# Scales process and physics deltas alike, so the player and workers keep pace with the sim.
			Engine.time_scale = FAST_SPEED
	if is_fast_forwarding() and sim.tick_count >= _fast_until_tick:
		_stop_fast_forward()


func is_fast_forwarding() -> bool:
	return _fast_until_tick >= 0


static func add_resources(sim: Simulation) -> void:
	for resource_id: String in GRANT_RESOURCES:
		var room: int = mini(GRANT_MILLI, sim.ledger.get_free_capacity(Simulation.STORAGE, resource_id))
		if room > 0:
			sim.ledger.produce(Simulation.STORAGE, resource_id, room)


static func finish_open_plots(sim: Simulation) -> void:
	if not sim.ledger.has_inventory(BUILDER):
		sim.ledger.add_inventory(BUILDER, {} as Dictionary[String, int], BUILDER_CAP_MILLI)
	for site_id: String in sim.construction.get_active_sites():
		for resource_id: String in sim.construction.get_def(site_id).cost_milli:
			var remaining: int = sim.construction.get_remaining(site_id, resource_id)
			if remaining > 0:
				sim.ledger.produce(BUILDER, resource_id, remaining)
				sim.construction.deliver(site_id, BUILDER, resource_id, remaining)


func _stop_fast_forward() -> void:
	_fast_until_tick = -1
	Engine.time_scale = 1.0


func _exit_tree() -> void:
	if is_fast_forwarding():
		_stop_fast_forward()
