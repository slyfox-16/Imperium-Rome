extends RefCounted
## Base class for test suites. Extend it in tests/test_*.gd files.

var failures: Array[String] = []
var checks: int = 0


func expect_eq(actual: Variant, expected: Variant, what: String = "") -> void:
	checks += 1
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s: expected %s, got %s" % [what, str(expected), str(actual)])


func expect_true(condition: bool, what: String = "") -> void:
	checks += 1
	if not condition:
		failures.append("%s: expected true" % what)
