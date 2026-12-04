extends GutTest

const BALANCE: Balance = preload("res://data/balance/default_balance.tres")


func test_tick_advances_tick_count() -> void:
	var sim: Simulation = Simulation.new(BALANCE)
	sim.tick()
	sim.tick()
	assert_eq(sim.tick_count, 2)


func test_tick_emits_ticked_signal() -> void:
	var sim: Simulation = Simulation.new(BALANCE)
	watch_signals(sim)
	sim.tick()
	assert_signal_emitted_with_parameters(sim, "ticked", [1])


func test_save_data_survives_json_round_trip() -> void:
	var sim: Simulation = Simulation.new(BALANCE)
	for i: int in 5:
		sim.tick()
	var restored: Simulation = Simulation.new(BALANCE)
	restored.load_save_data(JSON.parse_string(JSON.stringify(sim.to_save_data())))
	assert_eq(restored.tick_count, 5)
	assert_typeof(restored.tick_count, TYPE_INT)


func test_new_game_starts_with_configured_storage() -> void:
	var sim: Simulation = Simulation.new(BALANCE)
	assert_eq(sim.ledger.get_amount(Simulation.STORAGE, "food"), BALANCE.starting_storage_milli["food"])
	assert_eq(sim.ledger.get_free_capacity(Simulation.PLAYER_INVENTORY, "wood"), BALANCE.backpack_capacity_milli)
