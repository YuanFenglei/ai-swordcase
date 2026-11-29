extends SceneTree
const Trace = preload("res://full_game/startup_trace.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)


func early_return() -> int:
	var _span := Trace.scope("test.early_return")
	return 7


func nested() -> void:
	var _span := Trace.scope("test.parent")
	check(early_return() == 7, "return value preserved")


func execute() -> void:
	check(not Trace.active, "ordinary launch profiling disabled")
	check(Trace.scope("disabled") == null, "disabled scope allocates no object")
	check(Trace.begin("disabled") == -1, "disabled token")
	check(Trace.events.is_empty(), "disabled scopes record nothing")
	Trace.active = true
	Trace.start("test")
	Trace.output_path = "user://tests/startup_trace_test.json"
	nested()
	check(Trace.pending.is_empty(), "early return closes all scopes synchronously")
	check(Trace.stack.is_empty(), "no retained parent stack")
	check(Trace.problems.is_empty(), "LIFO ordering valid")
	var parent: Dictionary = {}
	var child: Dictionary = {}
	for event in Trace.events:
		if event.name == "test.parent":
			parent = event
		if event.name == "test.early_return":
			child = event
	check(not parent.is_empty() and not child.is_empty(), "both spans recorded")
	if not parent.is_empty() and not child.is_empty():
		check(child.parent == parent.id, "child owns correct parent")
		check(child.start_usec >= parent.start_usec and child.end_usec <= parent.end_usec, "nested intervals")
		check(parent.self_usec + child.inclusive_usec == parent.inclusive_usec, "self time excludes child once")
	Trace.finish("test.completed")
	check(not Trace.active, "finish disables future profiling")
	var count := Trace.events.size()
	early_return()
	check(Trace.events.size() == count, "post-cover work not recorded")
	var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(Trace.output_path))
	check(report is Dictionary, "report is valid JSON")
	if report is Dictionary:
		check(report.open_scopes.is_empty() and report.problems.is_empty(), "report closes cleanly")
		check(report.engine_ticks_at_finish_usec >= report.engine_ticks_at_first_hook_usec, "clock monotonic")
	Trace.active = true
	Trace.serial = Trace.LIMIT
	check(Trace.scope("overflow") == null, "cap does not retain scope")
	check(Trace.problems.has("Scope limit exceeded"), "cap reports incomplete trace")
	Trace.active = false
	print("STARTUP_TRACE checks=", checks, " failures=", failures)
	quit(0 if failures.is_empty() else 1)
