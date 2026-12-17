extends SceneTree
## Headless test runner.
##
##   godot --headless --path . --script res://tests/run_tests.gd
##
## Runs every method named test_* in every tests/test_*.gd file and exits
## with status 1 if any check failed.

const TEST_DIR := "res://tests"


func _init() -> void:
	var failures := 0
	var checks := 0
	var files: Array[String] = []
	for file in DirAccess.get_files_at(TEST_DIR):
		if file.begins_with("test_") and file.ends_with(".gd"):
			files.append(file)
	files.sort()
	for file in files:
		var script: GDScript = load(TEST_DIR + "/" + file)
		if script == null or not script.can_instantiate():
			print("FAIL  %s could not be loaded" % file)
			failures += 1
			continue
		var suite: RefCounted = script.new()
		for method in suite.get_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			suite.failures.clear()
			suite.checks = 0
			suite.call(method_name)
			checks += suite.checks
			if suite.failures.is_empty():
				print("ok    %s.%s" % [file, method_name])
			else:
				failures += suite.failures.size()
				for message in suite.failures:
					print("FAIL  %s.%s: %s" % [file, method_name, message])
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 or checks == 0 else 0)
