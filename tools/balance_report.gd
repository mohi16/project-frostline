extends Node
## Prints the Phase 7 balance checks and pacing table (spec 14). Opens no window.
##   godot --headless --path . res://tools/balance_report.tscn


func _ready() -> void:
	var result: Dictionary = BalanceChecks.evaluate(self)
	print("BALANCE ", JSON.stringify(result))
	get_tree().quit()
