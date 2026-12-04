class_name TransactionResult
extends RefCounted
## Outcome of a ledger command. Amounts in milli-units.

## Part of the requested amount that was moved or created.
var accepted: int = 0
## Part that was not; it stays where it came from (spec 12).
var rejected: int = 0
## Why something was rejected; empty when everything was accepted.
var reason: String = ""
var ok: bool:
	get:
		return accepted > 0


func _init(p_accepted: int, p_rejected: int, p_reason: String) -> void:
	accepted = p_accepted
	rejected = p_rejected
	reason = p_reason


static func rejection(amount: int, why: String) -> TransactionResult:
	return TransactionResult.new(0, maxi(amount, 0), why)
