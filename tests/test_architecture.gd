extends GutTest
## Spec 16.2 rule 1: nothing in sim/ may touch scenes, input, rendering, physics or upper layers.

const SIM_DIR: String = "res://sim"
# shortcut: text patterns catch direct use only, not indirect use through a helper class; upgrade if a leak slips past review.
const FORBIDDEN: Array[String] = [
	"extends Node",
	"get_tree(",
	"Input.",
	"InputMap",
	"RenderingServer",
	"PhysicsServer",
	"DisplayServer",
	".tscn",
	"res://game/",
	"res://presentation/",
]


func test_sim_layer_has_no_forbidden_dependencies() -> void:
	var problems: Array[String] = []
	for path: String in _gd_files(SIM_DIR):
		for hit: String in find_violations(FileAccess.get_file_as_string(path)):
			problems.append("%s: %s" % [path, hit])
	assert_eq(problems, [] as Array[String], "\n".join(problems))


func test_check_detects_violation() -> void:
	assert_eq(find_violations("extends Node3D\nfunc f() -> void:\n\tget_tree()\n").size(), 2)
	assert_eq(find_violations("extends RefCounted\n## no Input here\n").size(), 0)


## Returns each forbidden pattern found in code lines (comment lines are ignored).
func find_violations(source: String) -> Array[String]:
	var hits: Array[String] = []
	for line: String in source.split("\n"):
		if line.strip_edges().begins_with("#"):
			continue
		for pattern: String in FORBIDDEN:
			if line.contains(pattern) and not hits.has(pattern):
				hits.append(pattern)
	return hits


func _gd_files(dir_path: String) -> Array[String]:
	var files: Array[String] = []
	for file: String in DirAccess.get_files_at(dir_path):
		if file.ends_with(".gd"):
			files.append(dir_path.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir_path):
		files.append_array(_gd_files(dir_path.path_join(sub)))
	return files
