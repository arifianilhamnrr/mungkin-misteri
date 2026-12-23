extends SceneTree
const Settings = preload("res://scripts/settings.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func count(map) -> int:
	var total := 0
	for cell in map.seen: total += cell
	return total
func _run() -> void:
	for scene in ["main", "chapter2"]:
		var game = load("res://scenes/%s.tscn" % scene).instantiate()
		root.add_child(game)
		game.haunt_enabled = false
		await process_frame
		var map = game.hud.minimap
		map.update(0.1, false)
		check(not map.visible, "No map over the menu")
		game.begin_game()
		game.set_process(false)
		game.player.set_physics_process(false)
		game.hud._process(0.1)
		check(map.visible, scene + ": the map shows while playing")
		var first := count(map)
		check(first > 20 and first < map.open.count(1) / 3, scene + ": only the surroundings are known: %d" % first)
		var start: Vector3 = game.player.position
		game.player.position = start + (Vector3(0, 0, -6) if scene == "main" else Vector3(0, 0, -9))
		map.update(0.1, true)
		check(count(map) > first and map.has_seen(start), scene + ": walking uncovers more and nothing is forgotten")
		var memory: String = map.memory()
		var known := count(map)
		check(memory.length() < 8192, "The explored part fits in the save")
		map.setup(game, 1 if scene == "main" else 2, memory)
		check(count(map) == known, scene + ": loading brings the explored part back")
		map.setup(game, 1 if scene == "main" else 2, "rusak")
		check(count(map) == 0, "A damaged entry only empties the map")
		check(game.objective_position().is_finite(), scene + ": it points at the first task")
		if scene == "main":
			game.pick_up_lighter()
			check(game.objective_position().distance_to(game.fuse_pickup.global_position) < 0.1, "Then at the fuse")
			check(not map.known_goal().is_finite(), "But the map keeps quiet about places nobody has found")
			game.player.position = game.fuse_pickup.global_position * Vector3(1, 0, 1) + Vector3(0, 0.05, 1.6)
			map.update(0.1, true)
			check(map.known_goal().is_finite(), "It is marked after the character has been there")
			game.chapter.has_fuse = true
			check(game.objective_position().z > -4.0, "Then back to the panel")
			game.chapter.power_on = true
			var note: Vector3 = game.objective_position()
			game.chapter.read_note("witness_0")
			game.chapter.read_note("witness_1")
			game.chapter.read_note("witness_2")
			check(note.is_finite() and game.objective_position().distance_to(game.archive_chest.global_position) < 0.1, "Then the chest once all is read")
			game.chapter.has_key = true
			check(game.objective_position().z < -30.0, "And finally the way down")
		else:
			game.chapter.has_wheel = true
			check(game.objective_position().x > 2.0, "Wheel first, then the pump")
			game.chapter.drained = true
			check(game.objective_position().z < -15.0, "Then the pool door")
			game.player.position = Vector3(5, -1.2, -24)
			check(game.objective_position().distance_to(Vector3(9, -0.4, -25)) < 0.8, "Inside, the nearest file")
		var before: bool = Settings.values.minimap
		game.hud.toggle_minimap()
		game.hud._process(0.1)
		check(Settings.values.minimap != before and not map.visible, "M switches it off")
		game.hud.toggle_minimap()
		game.hud._process(0.1)
		check(map.visible, "And on again")
		var tap := InputEventScreenTouch.new()
		tap.pressed = true
		tap.position = map.get_global_rect().get_center()
		map._input(tap)
		for i in 60: map.update(0.05, true)
		check(map.size.x > 400.0, "A tap enlarges it")
		game.queue_free()
		await process_frame
	await create_timer(0.2).timeout
	print("PASS: " if failures == 0 else "FAILED: ", checks, " minimap checks")
	quit(0 if failures == 0 else 1)
