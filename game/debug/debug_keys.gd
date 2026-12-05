extends Node
## Debug-build testing shortcuts (never active in release exports).
## F9: the Cold Surge warning starts now (full countdown). F10: the Cold Surge starts now.


func _ready() -> void:
	set_process(OS.is_debug_build())


func _process(_delta: float) -> void:
	var surge: ColdSurge = Sim.simulation.cold_surge
	if Input.is_action_just_pressed(&"debug_surge_warning"):
		surge.schedule_next_in(Sim.balance.cold_surge_warning_seconds)
	elif Input.is_action_just_pressed(&"debug_surge_now"):
		surge.schedule_next_in(0.0)
