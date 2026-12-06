extends Node
## Phase 10: saves the running game into the autosave slot every AUTOSAVE_SECONDS of play and when
## the window closes. Off in headless runs (tests, the headless simulation) unless switched on.

const AUTOSAVE_SECONDS: float = 180.0

var enabled: bool = DisplayServer.get_name() != "headless"
var last_error: String = ""
## Milliseconds the last save took (hitch check).
var last_duration_ms: float = 0.0

var _elapsed: float = 0.0


func _process(delta: float) -> void:
	if not enabled:
		return
	_elapsed += delta
	if _elapsed >= AUTOSAVE_SECONDS:
		_elapsed = 0.0
		save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and enabled:
		save_now()


func save_now() -> String:
	var started: int = Time.get_ticks_usec()
	last_error = SaveGame.save(get_tree(), SaveGame.AUTOSAVE)
	last_duration_ms = (Time.get_ticks_usec() - started) / 1000.0
	if not last_error.is_empty():
		push_warning("Autosave failed: " + last_error)
	return last_error
