extends Node
## Runs all test suites headless:
##   godot --headless --path . res://tests/test_runner.tscn -- --suite=solver
## Exit code 0 = all passed. See docs/TESTING.md.

const SUITES := {
	"solver": "res://tests/unit/test_solver.gd",
	"components": "res://tests/unit/test_components.gd",
	"compiler": "res://tests/unit/test_compiler.gd",
	"mcu": "res://tests/unit/test_mcu.gd",
	"network": "res://tests/unit/test_network.gd",
	"industrial": "res://tests/unit/test_industrial.gd",
	"integration": "res://tests/integration/test_scenarios.gd",
	"missions": "res://tests/integration/test_missions.gd",
	"tools": "res://tests/unit/test_tools.gd",
	"gameplay": "res://tests/gameplay/test_gameplay.gd",
}


func _ready() -> void:
	var only := ""
	var match_test := ""             # --test=<part of a method name>
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--suite="):
			only = a.trim_prefix("--suite=")
		elif a.begins_with("--test="):
			match_test = a.trim_prefix("--test=")
	var trap := ErrorTrap.new()
	OS.add_logger(trap)
	await get_tree().process_frame           # the root accepts new children from now on
	var total := 0
	var failed := 0
	var t0 := Time.get_ticks_msec()
	for nm: String in SUITES:
		if only != "" and not nm in only.split(","):
			continue
		if not ResourceLoader.exists(SUITES[nm]):
			if only != "":
				print("suite %s not found" % nm)
				failed += 1
			continue
		var script: GDScript = load(SUITES[nm])
		if script == null or not script.can_instantiate():
			print("[%s] SCRIPT ERROR: suite could not be loaded" % nm)
			failed += 1
			continue
		var suite: TestCase = script.new()
		suite.scene_tree = get_tree()
		var ts := Time.get_ticks_msec()
		var count := 0
		for m in suite.get_method_list():
			if String(m.name).begins_with("test_") and (match_test == "" or String(m.name).contains(match_test)):
				suite.current = m.name
				var before := suite.passed + suite.failures.size()
				await suite.call(m.name)
				for e in trap.take():
					suite.failures.append("%s: script error: %s" % [m.name, e])
				if suite.passed + suite.failures.size() == before:
					suite.failures.append("%s: finished without any assertion" % m.name)
				count += 1
		total += suite.passed + suite.failures.size()
		failed += suite.failures.size()
		print("[%s] %d tests, %d checks, %d failed (%d ms)" % [nm, count, suite.passed + suite.failures.size(), suite.failures.size(), Time.get_ticks_msec() - ts])
		for f in suite.failures:
			print("   FAIL " + f)
	print("RESULT %s: %d checks, %d failed, %d ms" % ["PASS" if failed == 0 else "FAIL", total, failed, Time.get_ticks_msec() - t0])
	get_tree().quit(0 if failed == 0 else 1)
