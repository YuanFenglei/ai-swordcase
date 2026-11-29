extends RefCounted
## Scope lifetime follows the function, including early returns. No game references.
var token := -1
var close: Callable


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and close.is_valid():
		close.call(token)
