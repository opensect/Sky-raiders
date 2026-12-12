extends SceneTree


## Quick test runner for spawn system tests
## 
## Run from command line:
##   godot --script res://tests/run_spawn_tests.gd
##
## Or load in game:
##   var runner = load("res://tests/run_spawn_tests.gd").new()
##   get_tree().root.call_deferred("add_child", runner)


func _init() -> void:
	var separator := "="
	var line := ""
	for i in range(80):
		line += separator
	
	print("\n" + line)
	print("SPAWN SYSTEM TEST RUNNER")
	print(line + "\n")
	
	# Load game scene
	print("Loading game scene...")
	var game_scene: PackedScene = load("res://game.tscn")
	if game_scene == null:
		print("❌ ERROR: Could not load game.tscn")
		quit(1)
		return
	
	# Instantiate game
	var game_instance := game_scene.instantiate()
	root.add_child(game_instance)
	
	# Wait for game to initialize
	await root.process_frame
	await root.process_frame
	
	# Load and run tests
	print("Loading test suite...")
	var test_script: Script = load("res://tests/spawn_system_test.gd")
	if test_script == null:
		print("❌ ERROR: Could not load spawn_system_test.gd")
		quit(1)
		return
	
	var test_instance: Node = test_script.new()
	root.add_child(test_instance)
	
	# Tests will run from their _ready() function
	# and quit automatically when complete
