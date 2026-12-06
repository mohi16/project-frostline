extends Node
## The single autoload (spec 16.2 rule 9): owns the Simulation and drives its fixed tick.

## Phase 10: a save was applied to the simulation (SaveLoader); nodes that drew state earlier redraw.
signal loaded

## Upper bound on ticks per frame so a long stall cannot freeze the game catching up.
const MAX_TICKS_PER_FRAME: int = 10
const BALANCE: Balance = preload("res://data/balance/default_balance.tres")

var balance: Balance = BALANCE
var simulation: Simulation = Simulation.new(BALANCE)

## Phase 10: a validated save waiting for the reloaded level (SaveGame.load_slot -> SaveLoader).
var pending_load: Dictionary = {}

var _accumulator: float = 0.0


func _process(delta: float) -> void:
	var step: float = 1.0 / balance.sim_tick_rate_hz
	_accumulator += delta
	var ticks: int = 0
	while _accumulator >= step and ticks < MAX_TICKS_PER_FRAME:
		simulation.tick()
		_accumulator -= step
		ticks += 1
	if ticks == MAX_TICKS_PER_FRAME:
		_accumulator = 0.0


## Starts a fresh simulation (new game). Nodes connected to the old one must reconnect.
func reset() -> void:
	Goals.reset()
	simulation = Simulation.new(balance)
	_accumulator = 0.0
