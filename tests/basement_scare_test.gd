extends SceneTree
## Chapter 2 doors can slam shut on their own and must always open again.
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + description)
func _run() -> void:
	var game = load("res://scenes/chapter2.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	await process_frame
	game.begin_game()
	game.player.set_physics_process(false)
	game.scares.set_process(false)
	var doors: Array = game.scares._doors()
	check(doors.size() >= 4, "Authored doors are known to the scares")
	check(not doors.any(func(d): return d.get_meta("kind") == "archive_exit"), "The exit is never slammed")
	var door: StaticBody3D = doors.filter(func(d): return d.get_meta("kind") == "authored_door")[0]
	game._open_source_door(door)
	await create_timer(0.55).timeout
	check(door.get_meta("opened") and absf(door.get_meta("hinge").rotation.y) > 1.0, "The door opens")
	game.scares._slam(door)
	await create_timer(0.35).timeout
	check(not door.get_meta("opened") and is_zero_approx(door.get_meta("hinge").rotation.y), "It throws itself shut")
	check(is_zero_approx(game._world_save_data().doors[door.get_meta("source_mesh")]), "The save remembers it closed")
	game._open_source_door(door)
	await create_timer(0.55).timeout
	check(door.get_meta("opened"), "The player can open it again")
	game.player.lighter.state = 2
	game.scares.all_flames_die()
	for i in 40: game.scares._keep_visible(0.03)
	check(not game.player.lighter.is_lit() and game.scares.glow.light_energy > 0.25, "The basement goes dark but stays readable")
	print("PASS: " if failures == 0 else "FAILED: ", checks, " basement scare checks")
	game.queue_free()
	await process_frame
	await create_timer(0.2).timeout
	quit(0 if failures == 0 else 1)
