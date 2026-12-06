class_name SaveGame
extends RefCounted
## Phase 10: save slots on disk and the load flow (spec 10, 17). Fixed slot names under user://saves/
## (never a path from file contents or user text). Writing is atomic: the new save goes to a .tmp
## file, is read back and compared, the old save becomes the .bak, then the .tmp takes its name, so
## an interrupted write never destroys the last valid save. Loading tries the save, then a complete
## .tmp left by an interrupted swap, then the .bak; each candidate is size-limited, parsed and fully
## validated (SaveFormat) against the current world before anything changes. A valid save replaces
## the simulation and reloads the level; SaveLoader applies it after the level has registered.

const DIR: String = "user://saves"
const SLOTS: Array[String] = ["slot_1", "slot_2", "slot_3", "autosave"]
const AUTOSAVE: String = "autosave"
const EXTENSION: String = ".json"
const TEMP: String = ".tmp"
const BACKUP: String = ".bak"


## Writes the running game into a slot. Returns "" or why it failed (the previous save is kept).
static func save(tree: SceneTree, slot: String) -> String:
	if not SLOTS.has(slot):
		return "unknown save slot"
	var data: Dictionary = SaveFormat.envelope(Sim.simulation.to_save_data(), game_data(tree), int(Time.get_unix_time_from_system()))
	return write(slot, JSON.stringify(data))


## What the game layer adds to the simulation's state: where the player stands, tips already shown.
static func game_data(tree: SceneTree) -> Dictionary:
	var player: Node3D = tree.get_first_node_in_group(&"player")
	var tips: Tips = tree.get_first_node_in_group(Tips.GROUP)
	var at: Vector3 = player.global_position if player != null else Vector3.ZERO
	var seen: Array[String] = []
	if tips != null:
		seen.assign(tips.seen.keys())
	seen.sort()
	return {"player": {"x": at.x, "y": at.y, "z": at.z, "yaw": player.rotation.y if player != null else 0.0}, "tips_seen": seen}


static func path(slot: String) -> String:
	return DIR.path_join(slot + EXTENSION)


static func exists(slot: String) -> bool:
	return SLOTS.has(slot) and (FileAccess.file_exists(path(slot)) or FileAccess.file_exists(path(slot) + BACKUP))


## Unix time the slot was last written, or 0.
static func saved_at(slot: String) -> int:
	return FileAccess.get_modified_time(path(slot)) if SLOTS.has(slot) and FileAccess.file_exists(path(slot)) else 0


## Atomic replacement of a slot's file with `text`. Returns "" or why it failed.
static func write(slot: String, text: String) -> String:
	if not SLOTS.has(slot):
		return "unknown save slot"
	DirAccess.make_dir_recursive_absolute(DIR)
	var final: String = path(slot)
	var temp: String = final + TEMP
	var backup: String = final + BACKUP
	var file: FileAccess = FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return "could not write the save (%s)" % error_string(FileAccess.get_open_error())
	file.store_string(text)
	file.flush()
	file.close()
	# Read back before anything is replaced: a short or failed write never costs the last save.
	if FileAccess.get_file_as_string(temp) != text:
		DirAccess.remove_absolute(temp)
		return "the written save could not be verified"
	if FileAccess.file_exists(final):
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(backup)
		var kept: Error = DirAccess.rename_absolute(final, backup)
		if kept != OK:
			return "could not keep the previous save (%s)" % error_string(kept)
	var moved: Error = DirAccess.rename_absolute(temp, final)
	if moved != OK:
		DirAccess.rename_absolute(backup, final)
		return "could not replace the save (%s)" % error_string(moved)
	return ""


## The newest valid save of a slot: {"data": envelope, "source": "save"/"interrupted write"/"backup",
## "error": why nothing was usable, "skipped": why newer files were not used}. Changes nothing.
static func read_valid(slot: String) -> Dictionary:
	if not SLOTS.has(slot):
		return {"data": {}, "error": "unknown save slot"}
	var problems: PackedStringArray = []
	for candidate: Array in [[path(slot), "save"], [path(slot) + TEMP, "interrupted write"], [path(slot) + BACKUP, "backup"]]:
		var file_path: String = candidate[0]
		if not FileAccess.file_exists(file_path):
			continue
		var file: FileAccess = FileAccess.open(file_path, FileAccess.READ)
		if file == null:
			problems.append("%s: cannot be opened" % candidate[1])
			continue
		if file.get_length() > SaveFormat.MAX_BYTES:
			problems.append("%s: larger than %d MB" % [candidate[1], SaveFormat.MAX_BYTES / 1024 / 1024])
			continue
		var parsed: Dictionary = SaveFormat.parse(file.get_as_text())
		var problem: String = parsed["error"]
		if problem.is_empty():
			problem = SaveFormat.validate(parsed["data"], Sim.simulation, Sim.balance)
		if problem.is_empty():
			return {"data": parsed["data"], "source": candidate[1], "error": "", "skipped": "; ".join(problems)}
		problems.append("%s: %s" % [candidate[1], problem])
	return {"data": {}, "source": "", "error": "no usable save" if problems.is_empty() else "; ".join(problems), "skipped": ""}


## Loads a slot into a fresh simulation and reloads the level. Returns "" (or a note when the backup
## was used) or why nothing was loaded; on failure the running game is untouched.
static func load_slot(tree: SceneTree, slot: String) -> Dictionary:
	var found: Dictionary = read_valid(slot)
	if not (found["error"] as String).is_empty():
		return found
	Sim.pending_load = found["data"]
	# Fresh simulation right before the level reloads, so the new level registers into it.
	Sim.reset.call_deferred()
	tree.reload_current_scene()
	return found
