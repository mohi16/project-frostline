class_name AutoInteract
extends Node
## Test helper (QOL-B): holds the interact input like a player who wants every interaction, and lets
## go for one frame whenever a held interaction ended, so the next one can start. Add it as a child in
## tests that rely on deliveries, storage, caches or rescues.


func _physics_process(_delta: float) -> void:
	var interaction: InteractionComponent = get_tree().get_first_node_in_group(&"player_interaction")
	if interaction != null:
		# A player who wants every interaction uses storage's quick step, not its panel.
		interaction.storage_opens_panel = false
		# Walking past a ruin does not search it (P3 salvage sites).
		interaction.takes_salvage = false
	if interaction != null and interaction.awaiting_release:
		Input.action_release(&"interact")
	else:
		Input.action_press(&"interact")


func _exit_tree() -> void:
	Input.action_release(&"interact")
