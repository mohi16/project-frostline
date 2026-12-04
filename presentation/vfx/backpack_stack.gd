extends Node3D
## Shows carried resources as a physical stack on the backpack, one block per whole unit.
## Reads the ledger only; blocks pop in on pickup and fly to storage on deposit.

const PLAYER: String = Simulation.PLAYER_INVENTORY
const ITEM_SIZE: Vector3 = Vector3(0.5, 0.15, 0.36)
const ITEM_SPACING: float = 0.16
const POP_SECONDS: float = 0.25
const POP_DROP_HEIGHT: float = 0.5
const POP_SQUASH: Vector3 = Vector3(1.3, 0.6, 1.3)
const SETTLE_SECONDS: float = 0.12
const FLY_SECONDS: float = 0.32
const FLY_ARC_HEIGHT: float = 1.6
const DEPOT_DROP_HEIGHT: float = 0.8
const DEPOSIT_GROUP: StringName = &"deposit_points"

var _items: Array[MeshInstance3D] = []
var _item_resources: Array[String] = []
var _meshes: Dictionary[String, BoxMesh] = {}


func _ready() -> void:
	var ledger: ResourceLedger = Sim.simulation.ledger
	ledger.changed.connect(_on_changed)
	for resource_id: String in ledger.get_resources(PLAYER):
		_on_changed(PLAYER, resource_id, ledger.get_amount(PLAYER, resource_id))


func _on_changed(inventory_id: String, resource_id: String, amount: int) -> void:
	if inventory_id != PLAYER:
		return
	@warning_ignore("integer_division") # a block per whole unit
	var units: int = amount / ResourceLedger.MILLI_PER_UNIT
	var shown: int = _item_resources.count(resource_id)
	for i: int in range(shown, units):
		_push(resource_id)
	for i: int in range(units, shown):
		_pop(resource_id)


func _push(resource_id: String) -> void:
	var item: MeshInstance3D = MeshInstance3D.new()
	item.mesh = _mesh_for(resource_id)
	add_child(item)
	_items.append(item)
	_item_resources.append(resource_id)
	var rest: Vector3 = _slot(_items.size() - 1)
	item.position = rest + Vector3.UP * POP_DROP_HEIGHT
	item.scale = Vector3.ONE * 0.3
	var tween: Tween = _tween()
	tween.tween_property(item, "position", rest, POP_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(item, "scale", POP_SQUASH, POP_SECONDS)
	tween.tween_property(item, "scale", Vector3.ONE, SETTLE_SECONDS).set_trans(Tween.TRANS_BACK)


func _pop(resource_id: String) -> void:
	var index: int = _item_resources.rfind(resource_id)
	var item: MeshInstance3D = _items[index]
	_items.remove_at(index)
	_item_resources.remove_at(index)
	for i: int in range(index, _items.size()):
		_tween().tween_property(_items[i], "position", _slot(i), SETTLE_SECONDS)
	var depot: Node3D = _nearest_depot()
	if depot == null:
		item.queue_free()
		return
	var start: Vector3 = item.global_position
	var end: Vector3 = depot.global_position + Vector3.UP * DEPOT_DROP_HEIGHT
	item.top_level = true
	item.global_position = start
	var tween: Tween = _tween()
	var fly: Callable = func(t: float) -> void: item.global_position = start.lerp(end, t) + Vector3.UP * sin(t * PI) * FLY_ARC_HEIGHT
	tween.tween_method(fly, 0.0, 1.0, FLY_SECONDS)
	tween.parallel().tween_property(item, "scale", Vector3.ONE * 0.4, FLY_SECONDS)
	tween.tween_callback(item.queue_free)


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


func _nearest_depot() -> Node3D:
	var best: Node3D = null
	for node: Node in get_tree().get_nodes_in_group(DEPOSIT_GROUP):
		var depot: Node3D = node
		if best == null or depot.global_position.distance_to(global_position) < best.global_position.distance_to(global_position):
			best = depot
	return best


func _tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
