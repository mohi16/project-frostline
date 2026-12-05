extends Node3D
## Rescued settlers as figures (Phase 8A): each walks from where they were found to the nearest
## finished shelter and potters about near it. Presentation only. Settlers with a job are shown by
## their Worker node instead (Phase 8B), so their figure goes away when they are employed.

const WALK_SPEED: float = 1.6
const WANDER_RADIUS: float = 2.6
const WANDER_PAUSE_MIN: float = 2.0
const WANDER_PAUSE_MAX: float = 6.0
const ARRIVED: float = 0.1
const COAT_COLORS: Array[Color] = [Color(0.35, 0.45, 0.55), Color(0.45, 0.38, 0.5), Color(0.3, 0.5, 0.42)]

## survivor id -> {"node": Node3D, "target": Vector3, "pause": float}
var _figures: Dictionary[String, Dictionary] = {}


func _ready() -> void:
	var population: Population = Sim.simulation.population
	population.rescued.connect(_on_rescued)
	Sim.simulation.workforce.assigned.connect(_on_assigned)
	for survivor_id: String in population.get_members():
		if Sim.simulation.workforce.get_job(survivor_id).is_empty():
			_spawn(survivor_id, _home_for(survivor_id))


func _process(delta: float) -> void:
	for survivor_id: String in _figures:
		var figure: Dictionary = _figures[survivor_id]
		var node: Node3D = figure["node"]
		var target: Vector3 = figure["target"]
		var to_target: Vector3 = target - node.global_position
		to_target.y = 0.0
		if to_target.length() > ARRIVED:
			var step: float = minf(WALK_SPEED * delta, to_target.length())
			node.global_position += to_target.normalized() * step
			node.rotation.y = atan2(to_target.x, to_target.z)
			continue
		figure["pause"] = float(figure["pause"]) - delta
		if float(figure["pause"]) <= 0.0:
			var home: Vector3 = _home_for(survivor_id)
			figure["target"] = home + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * randf_range(0.8, WANDER_RADIUS)
			figure["pause"] = randf_range(WANDER_PAUSE_MIN, WANDER_PAUSE_MAX)


func _on_assigned(settler_id: String, _site_id: String) -> void:
	if _figures.has(settler_id):
		(_figures[settler_id]["node"] as Node3D).queue_free()
		_figures.erase(settler_id)


func _on_rescued(survivor_id: String) -> void:
	var found: Vector2 = Sim.simulation.population.get_survivor_position(survivor_id)
	_spawn(survivor_id, Vector3(found.x, 0.0, found.y))


func _spawn(survivor_id: String, at: Vector3) -> void:
	var node: Node3D = Node3D.new()
	var body: MeshInstance3D = MeshInstance3D.new()
	var mesh: CapsuleMesh = CapsuleMesh.new()
	mesh.radius = 0.3
	mesh.height = 1.45
	mesh.radial_segments = 10
	mesh.rings = 3
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = COAT_COLORS[_figures.size() % COAT_COLORS.size()]
	material.roughness = 0.9
	mesh.material = material
	body.mesh = mesh
	body.position.y = 0.72
	node.add_child(body)
	# Says why they wander (playtest 1: "unclear what he does, do they just walk around").
	var label: NearLabel = NearLabel.new()
	label.text = "Settler - no job yet\nBuild a workplace"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.007
	label.font_size = 30
	label.outline_size = 10
	label.position.y = 2.0
	node.add_child(label)
	add_child(node)
	node.global_position = at
	_figures[survivor_id] = {"node": node, "target": _home_for(survivor_id), "pause": 0.0}


# Nearest finished building with beds to where the survivor was found (the campsite if none).
func _home_for(survivor_id: String) -> Vector3:
	var found: Vector2 = Sim.simulation.population.get_survivor_position(survivor_id)
	var best: Vector3 = Vector3.ZERO
	var best_distance: float = INF
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		var site: ConstructionSite = node
		if site.def.housing > 0 and site.get_state() == ConstructionLedger.COMPLETE:
			var distance: float = Vector2(site.global_position.x, site.global_position.z).distance_to(found)
			if distance < best_distance:
				best = site.global_position
				best_distance = distance
	return best
