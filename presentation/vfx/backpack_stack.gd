extends Node3D
## Shows carried resources as a physical stack on the backpack, one block per whole unit.
## Reads the ledger only. Blocks fly between the backpack and whatever sent or received them
## (storage, a construction site or a log/fragment on the ground); gathered blocks drop in from above.

const PLAYER: String = Simulation.PLAYER_INVENTORY
const ITEM_SIZE: Vector3 = Vector3(0.5, 0.15, 0.36)
const ITEM_SPACING: float = 0.16
const POP_SECONDS: float = 0.25
const POP_DROP_HEIGHT: float = 0.5
const POP_SQUASH: Vector3 = Vector3(1.3, 0.6, 1.3)
const SETTLE_SECONDS: float = 0.12
const FLY_SECONDS: float = 0.32
const FLY_ARC_HEIGHT: float = 1.6
## Height above a storage or site origin where flying blocks land or start.
const POINT_HEIGHT: float = 0.8
const DEPOSIT_GROUP: StringName = &"deposit_points"
const CACHE_GROUP: StringName = &"death_cache_marker"

var _items: Array[MeshInstance3D] = []
var _item_resources: Array[String] = []
var _meshes: Dictionary[String, BoxMesh] = {}
## Other end of the transfer currently being applied (ledger emits `transferred` before `changed`).
var _counterpart: String = ""


func _ready() -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	ledger.transferred.connect(_on_transferred)
	ledger.changed.connect(_on_changed)
	for resource_id: String in ledger.get_resources(PLAYER):
		_on_changed(PLAYER, resource_id, ledger.get_amount(PLAYER, resource_id))


func _on_transferred(from_id: String, to_id: String, _resource_id: String, _amount: int) -> void:
	if from_id == PLAYER:
		_counterpart = to_id
	elif to_id == PLAYER:
		_counterpart = from_id


func _on_changed(inventory_id: String, resource_id: String, amount: int) -> void:
	if inventory_id != PLAYER:
		return
	var point: Node3D = _point_for(_counterpart)
	_counterpart = ""
	@warning_ignore("integer_division") # a block per whole unit
	var units: int = amount / ResourceLedger.MILLI_PER_UNIT
	var shown: int = _item_resources.count(resource_id)
	for i: int in range(shown, units):
		_push(resource_id, point)
	for i: int in range(units, shown):
		_pop(resource_id, point)


func _push(resource_id: String, source: Node3D) -> void:
	var item: MeshInstance3D = MeshInstance3D.new()
	item.mesh = _mesh_for(resource_id)
	add_child(item)
	_items.append(item)
	_item_resources.append(resource_id)
	var index: int = _items.size() - 1
	if source != null:
		_fly(item, source.global_position + Vector3.UP * POINT_HEIGHT, index)
		return
	var rest: Vector3 = _slot(index)
	item.position = rest + Vector3.UP * POP_DROP_HEIGHT
	item.scale = Vector3.ONE * 0.3
	var tween: Tween = _tween()
	tween.tween_property(item, "position", rest, POP_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(item, "scale", POP_SQUASH, POP_SECONDS)
	tween.tween_property(item, "scale", Vector3.ONE, SETTLE_SECONDS).set_trans(Tween.TRANS_BACK)


func _pop(resource_id: String, destination: Node3D) -> void:
	var index: int = _item_resources.rfind(resource_id)
	var item: MeshInstance3D = _items[index]
	_items.remove_at(index)
	_item_resources.remove_at(index)
	for i: int in range(index, _items.size()):
		_tween().tween_property(_items[i], "position", _slot(i), SETTLE_SECONDS)
	if destination == null:
		item.queue_free()
		return
	var start: Vector3 = item.global_position
	var end: Vector3 = destination.global_position + Vector3.UP * POINT_HEIGHT
	item.top_level = true
	item.global_position = start
	var tween: Tween = _tween()
	var fly: Callable = func(t: float) -> void: item.global_position = start.lerp(end, t) + Vector3.UP * sin(t * PI) * FLY_ARC_HEIGHT
	tween.tween_method(fly, 0.0, 1.0, FLY_SECONDS)
	tween.parallel().tween_property(item, "scale", Vector3.ONE * 0.4, FLY_SECONDS)
	tween.tween_callback(item.queue_free)


## Flies a new block from a world point into its stack slot, following the moving player.
func _fly(item: MeshInstance3D, start: Vector3, index: int) -> void:
	item.top_level = true
	item.global_position = start
	item.scale = Vector3.ONE * 0.4
	var tween: Tween = _tween()
	var fly: Callable = func(t: float) -> void:
		if is_instance_valid(item) and item.top_level and _items.has(item):
			item.global_position = start.lerp(to_global(_slot(_items.find(item))), t) + Vector3.UP * sin(t * PI) * FLY_ARC_HEIGHT
	tween.tween_method(fly, 0.0, 1.0, FLY_SECONDS)
	tween.parallel().tween_property(item, "scale", Vector3.ONE, FLY_SECONDS)
	tween.tween_callback(func() -> void:
		if is_instance_valid(item) and _items.has(item):
			item.top_level = false
			item.position = _slot(_items.find(item)))


func _point_for(inventory_id: String) -> Node3D:
	if inventory_id.is_empty():
		return null
	if inventory_id == Simulation.STORAGE:
		return _nearest(get_tree().get_nodes_in_group(DEPOSIT_GROUP))
	if inventory_id == PlayerSurvival.CACHE:
		return get_tree().get_first_node_in_group(CACHE_GROUP)
	if inventory_id.begins_with(Harvesting.DROP_PREFIX):
		for piece: Node in get_tree().get_nodes_in_group(GroundDrops.GROUP):
			if piece.get_meta(&"drop_id", "") == inventory_id:
				return piece
		return null
	for node: Node in get_tree().get_nodes_in_group(ConstructionSite.GROUP):
		if (node as ConstructionSite).site_id == inventory_id:
			return node
	return null


func _nearest(nodes: Array[Node]) -> Node3D:
	var best: Node3D = null
	for node: Node in nodes:
		var point: Node3D = node
		if best == null or point.global_position.distance_to(global_position) < best.global_position.distance_to(global_position):
			best = point
	return best


func _slot(index: int) -> Vector3:
	return Vector3.UP * ITEM_SPACING * index


func _mesh_for(resource_id: String) -> BoxMesh:
	if not _meshes.has(resource_id):
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = ResourceColors.of(resource_id)
		material.roughness = 1.0
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = ITEM_SIZE
		mesh.material = material
		_meshes[resource_id] = mesh
	return _meshes[resource_id]


func _tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
