extends Node
## Command line for the headless economy simulation (spec 15 step 1). Opens no window.
##   godot --headless --path . res://tools/headless_sim.tscn -- [--policy=prepares|ignores_warning|casual|ignores_heating|stockpiles|automation_heavy|over_recruits]
##        [--seconds=780] [--out=res://.godot/sim_reports] [--loot=1]
## A scene rather than a -s script, so the Sim autoload exists when the runner compiles.
## Writes <policy>.json (summary + samples) and <policy>.csv, prints the summary, exits 1 if any
## invariant broke.

const DEFAULT_SECONDS: float = 780.0
const DEFAULT_OUT: String = "res://.godot/sim_reports"


func _ready() -> void:
	var options: Dictionary = {"policy": "prepares", "seconds": str(DEFAULT_SECONDS), "out": DEFAULT_OUT}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			options[arg.substr(2, arg.find("=") - 2)] = arg.substr(arg.find("=") + 1)
	var policy: HeadlessRun.Policy = HeadlessRun.policy_named(options["policy"])
	var run: HeadlessRun = HeadlessRun.new()
	run.loot_caches = options.get("loot", "0") == "1"
	run.setup(self, policy)
	run.run(float(options["seconds"]))
	var name: String = HeadlessRun.policy_name(policy)
	var out_dir: String = ProjectSettings.globalize_path(options["out"])
	DirAccess.make_dir_recursive_absolute(out_dir)
	var json: FileAccess = FileAccess.open(out_dir.path_join(name + ".json"), FileAccess.WRITE)
	json.store_string(JSON.stringify({"summary": run.summary, "samples": run.samples, "violations": run.violations}, "  "))
	json.close()
	_write_csv(out_dir.path_join(name + ".csv"), run.samples)
	print("HEADLESS SIM ", name, ": ", JSON.stringify(run.summary))
	for violation: String in run.violations:
		printerr("INVARIANT: ", violation)
	var failed: bool = not run.violations.is_empty()
	run.teardown()
	get_tree().quit(1 if failed else 0)


func _write_csv(path: String, rows: Array[Dictionary]) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if rows.is_empty():
		file.close()
		return
	var columns: Array = rows[0].keys()
	file.store_line(",".join(PackedStringArray(columns)))
	for row: Dictionary in rows:
		var cells: PackedStringArray = []
		for column: Variant in columns:
			cells.append(str(row[column]))
		file.store_line(",".join(cells))
	file.close()
