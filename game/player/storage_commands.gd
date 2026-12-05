class_name StorageCommands
extends RefCounted
## QOL-C: the player's deliberate storage and backpack commands (FB-04, FB-05, FB-12). Every move
## goes through the ResourceLedger's validated transfer; nothing here changes an amount itself.
## Results carry a reason the interface can show; refusals are never silent.

const PLAYER: String = Simulation.PLAYER_INVENTORY
const STORAGE: String = Simulation.STORAGE
## Reasons beyond the ledger's own.
const FUEL_RESERVE: String = "fuel_reserve"
const NOTHING_TO_MOVE: String = "nothing_to_move"
## Distance in front of the player where dropped resources land: beyond the automatic pickup range,
## so they are not picked straight back up.
const DROP_DISTANCE: float = 1.8


## Moves up to amount (milli-units) of a resource from the backpack into storage.
static func deposit(resource_id: String, amount: int) -> TransactionResult:
	var sim: Simulation = Sim.simulation
	var carried: int = sim.ledger.get_amount(PLAYER, resource_id)
	if carried <= 0:
		return TransactionResult.rejection(amount, NOTHING_TO_MOVE)
	return sim.ledger.transfer(PLAYER, STORAGE, resource_id, mini(amount, carried))


## Moves up to amount from storage into the backpack. The fuel reserve stays in storage unless
## include_reserve is set (an explicit choice in the interface).
static func withdraw(resource_id: String, amount: int, include_reserve: bool) -> TransactionResult:
	var sim: Simulation = Sim.simulation
	var stored: int = sim.ledger.get_amount(STORAGE, resource_id)
	if stored <= 0:
		return TransactionResult.rejection(amount, NOTHING_TO_MOVE)
	var reserve: int = 0 if include_reserve else reserved(resource_id)
	var available: int = maxi(stored - reserve, 0)
	if available <= 0:
		return TransactionResult.rejection(amount, FUEL_RESERVE)
	return sim.ledger.transfer(STORAGE, PLAYER, resource_id, mini(amount, available))


## Everything carried that storage has room for. Returns the milli-units moved.
static func deposit_all() -> int:
	var moved: int = 0
	var ledger: ResourceLedger = Sim.simulation.ledger
	for resource_id: String in ledger.get_resources(PLAYER):
		var amount: int = ledger.get_amount(PLAYER, resource_id)
		if amount > 0:
			moved += ledger.transfer(PLAYER, STORAGE, resource_id, amount).accepted
	return moved


## Puts up to amount of a carried resource on the ground in front of the player (a pickup again,
## never deleted). Returns the drop id, or "" if nothing was carried.
static func drop(resource_id: String, amount: int, player: Node3D) -> String:
	var forward: Vector3 = -player.global_basis.z
	forward.y = 0.0
	var at: Vector3 = player.global_position + (forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD) * DROP_DISTANCE
	return Sim.simulation.harvesting.drop_from(PLAYER, resource_id, amount, Vector2(at.x, at.z))


## Milli-units of a resource storage keeps for the fires (0 if nothing burns it).
static func reserved(resource_id: String) -> int:
	var sim: Simulation = Sim.simulation
	return mini(sim.fuel_reserve_milli(resource_id), sim.ledger.get_amount(STORAGE, resource_id)) if sim.heat.is_fuel(resource_id) else 0


## A sentence for a refused or partial move.
static func reason_text(result: TransactionResult, resource_id: String) -> String:
	var name: String = resource_id.capitalize()
	match result.reason:
		"":
			return ""
		NOTHING_TO_MOVE:
			return "No %s there to move." % name.to_lower()
		FUEL_RESERVE:
			return "%d %s is kept for the fires. Tick \"Take fuel reserve too\" to take it anyway." % [_units(Sim.simulation.fuel_reserve_milli(resource_id)), name.to_lower()]
		"destination_full":
			return "No room left for %s there." % name.to_lower()
		"source_empty":
			return "Not enough %s." % name.to_lower()
	return "%s: %s" % [name, result.reason]


static func _units(milli: int) -> int:
	return floori(milli / float(ResourceLedger.MILLI_PER_UNIT))
