extends SceneTree
## Loads every project script and scene; exits 1 if any fails to parse/compile/load.
## Usage: godot --headless --path . -s res://tools/compile_check.gd

const SKIP_DIRS: Array[String] = ["res://addons", "res://.godot", "res://.claude"]
## Reloading the running script with CACHE_MODE_IGNORE corrupts it, so skip self.
const SELF_PATH: String = "res://tools/compile_check.gd"


func _initialize() -> void:
	var failed: Array[String] = []
	for path: String in _files("res://"):
		var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		# A script with parse errors still loads, but cannot be instantiated.
		if res == null or (res is Script and not (res as Script).can_instantiate()):
			failed.append(path)
	for path: String in failed:
		printerr("COMPILE CHECK FAILED: ", path)
	print("Compile check: %d failure(s)." % failed.size())
	quit(1 if failed.size() > 0 else 0)


func _files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(dir_path):
		if file.get_extension() in ["gd", "tscn", "tres"] and dir_path.path_join(file) != SELF_PATH:
			found.append(dir_path.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir_path):
		var sub_path: String = dir_path.path_join(sub)
		if sub_path not in SKIP_DIRS:
			found.append_array(_files(sub_path))
	return found
