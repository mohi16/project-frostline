extends Node3D
## Rescued settlers as figures (Phase 8A): each walks from where they were found to the nearest
## finished shelter and potters about near it. Presentation only. Settlers with a job are shown by
## their Worker node instead (Phase 8B), so their figure goes away when they are employed.
## FB-10: they wandered to random points around the shelter's centre and walked through its walls.
## Now they keep to a ring around it and step along the ring, so every straight walk between two ring
## points stays outside the building (chord distance >= RING_MIN x cos(MAX_STEP / 2)).

const WALK_SPEED: float = 1.6
const RING_MIN: float = 2.6
const RING_MAX: float = 3.4
## Largest step along the ring, radians.
const MAX_STEP: float = 0.9
const MIN_STEP: float = 0.25
## QOL-E: idle settlers no longer wander; they walk to their spot by the shelter and wait there.
const WANDER: bool = false
const LABEL_DISTANCE: float = 10.0
const WANDER_PAUSE_MIN: float = 2.0
const WANDER_PAUSE_MAX: float = 6.0
const ARRIVED: float = 0.1
const FIGURE_HEIGHT: float = 1.6
## Character B: a rescued survivor cheers where they were found, then walks to the shelter.
const RESCUE_CLIP: StringName = &"Cheering"
const RESCUE_SECONDS: float = 1.6

## survivor id -> {"node": Node3D, "target": Vector3, "pause": float, "angle": float}
var _figures: Dictionary[String, Dictionary] = {}


func _ready() -> void:
	var population: Population = Sim.simulation.population
	population.rescued.connect(_on_rescued)
	Sim.simulation.workforce.assigned.connect(_on_assigned)
	Sim.simulation.workforce.unassigned.connect(_on_unassigned)
	for survivor_id: String in population.get_members():
		if Sim.simulation.workforce.get_job(survivor_id).is_empty():
			_spawn(survivor_id, _home_for(survivor_id))


func _process(delta: float) -> void:
	for survivor_id: String in _figures:
		var figure: Dictionary = _figures[survivor_id]
		var node: Node3D = figure["node"]
		if float(figure.get("hold", 0.0)) > 0.0:
			figure["hold"] = float(figure["hold"]) - delta
			continue
		var target: Vector3 = figure["target"]
		var to_target: Vector3 = target - node.global_position
		to_target.y = 0.0
		if to_target.length() > ARRIVED:
			var step: float = minf(WALK_SPEED * delta, to_target.length())
			node.global_position += to_target.normalized() * step
			node.rotation.y = atan2(to_target.x, to_target.z)
			continue
		(figure["label"] as Label3D).text = idle_text(survivor_id)
		figure["pause"] = float(figure["pause"]) - delta
		# QOL-E: an idle settler stands by the shelter instead of wandering about (it read as aimless).
		if not WANDER and float(figure["pause"]) <= 0.0:
			continue
		if float(figure["pause"]) <= 0.0:
			var step: float = randf_range(MIN_STEP, MAX_STEP) * (1.0 if randf() < 0.5 else -1.0)
			figure["angle"] = float(figure["angle"]) + step
			figure["target"] = ring_point(_home_for(survivor_id), float(figure["angle"]), randf_range(RING_MIN, RING_MAX))
			figure["pause"] = randf_range(WANDER_PAUSE_MIN, WANDER_PAUSE_MAX)


func _on_assigned(settler_id: String, _site_id: String) -> void:
	if _figures.has(settler_id):
		(_figures[settler_id]["node"] as Node3D).queue_free()
		_figures.erase(settler_id)


func _on_unassigned(settler_id: String, _site_id: String) -> void:
	if not _figures.has(settler_id):
		var home: Vector3 = _home_for(settler_id)
		_spawn(settler_id, home + Vector3(RING_MAX + 0.5, 0.0, 0.0))


## Why an idle settler is not working (QOL-E: idle reason).
static func idle_text(settler_id: String) -> String:
	var name: String = Sim.simulation.population.settler_name(settler_id)
	if Sim.simulation.workforce.is_kept_idle(settler_id):
		return "%s - off work\nAssign a job in the settlers list (Tab)" % name
	return "%s - no job yet\nBuild a workplace (lumber camp, fishing station)" % name


func _on_rescued(survivor_id: String) -> void:
	var found: Vector2 = Sim.simulation.population.get_survivor_position(survivor_id)
	_spawn(survivor_id, Vector3(found.x, 0.0, found.y))
	_figures[survivor_id]["hold"] = RESCUE_SECONDS
	((_figures[survivor_id]["node"] as Node3D).get_child(0) as CharacterVisual).play_once(RESCUE_CLIP)


func _spawn(survivor_id: String, at: Vector3) -> void:
	var node: Node3D = Node3D.new()
	# Character A: the shared survivor figure in settler colours.
	var body: CharacterVisual = CharacterVisual.new()
	body.variant = CharacterVisual.Variant.WORKER
	body.profession = "settler"
	body.height = FIGURE_HEIGHT
	node.add_child(body)
	var label: NearLabel = NearLabel.new()
	label.show_distance = LABEL_DISTANCE
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.007
	label.font_size = 30
	label.outline_size = 10
	label.position.y = 2.0
	node.add_child(label)
	add_child(node)
	node.global_position = at
	# Walk in from the side they come from, to the ring, never across the shelter.
	var home: Vector3 = _home_for(survivor_id)
	var angle: float = atan2(at.z - home.z, at.x - home.x)
	_figures[survivor_id] = {"node": node, "target": ring_point(home, angle, RING_MAX), "pause": 0.0, "angle": angle, "label": label}


static func ring_point(home: Vector3, angle: float, radius: float) -> Vector3:
	return home + Vector3(cos(angle), 0.0, sin(angle)) * radius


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
