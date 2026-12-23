extends SceneTree
## Jumping, climbing, stepping over things, and never being stuck for good.
var game
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func fresh(scene: String) -> void:
	game = load(scene).instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	await process_frame
	game.begin_game()
	game.set_process(false)
	game.scares.set_process(false)
	game.player.set_physics_process(false)
	await physics_frame
	await physics_frame
func put(at: Vector3) -> void:
	var player = game.player
	player.position = at
	player.velocity = Vector3.ZERO
	player.rotation = Vector3.ZERO
	player.touch_move = Vector2.ZERO
	player.climb_elapsed = -1.0
	player.stuck_seconds = 0.0
	run_for(0.3)
func run_for(seconds: float) -> void:
	for i in int(seconds * 60.0): game.player._physics_process(1.0 / 60.0)
func _run() -> void:
	await fresh("res://scenes/chapter2.tscn")
	var player = game.player
	# --- the gap beside the fallen railing, where a tester got stuck
	var free := 0
	var climbed := 0
	for turn in 8:
		put(Vector3(3.63, -2.38, -33.59))
		var from: Vector3 = player.position
		player.touch_move = Vector2.from_angle(turn * TAU / 8.0)
		run_for(0.7)
		if Vector2(player.position.x - from.x, player.position.z - from.z).length() > 0.7: free += 1
		put(Vector3(3.63, -2.38, -33.59))
		player.touch_move = Vector2.from_angle(turn * TAU / 8.0)
		player.jump()
		if player.climb_elapsed >= 0.0: climbed += 1
		run_for(1.0)
		if Vector2(player.position.x - from.x, player.position.z - from.z).length() > 0.7: free += 1
	check(free >= 4, "The gap beside the catwalk can be left: %d ways, %d by climbing" % [free, climbed])
	check(climbed >= 1, "The catwalk can be climbed from below")
	# --- a hop
	put(Vector3(0, 0.05, 20))
	var ground: float = player.position.y
	player.jump()
	var top := ground
	for i in 60:
		player._physics_process(1.0 / 60.0)
		top = maxf(top, player.position.y)
	check(top - ground > 0.4 and top - ground < 0.8 and absf(player.position.y - ground) < 0.03, "A hop goes up %.2f m and lands again" % (top - ground))
	player.input_enabled = false
	player.jump()
	run_for(0.1)
	check(absf(player.position.y - ground) < 0.03, "No jumping while reading")
	player.input_enabled = true
	# --- the closed shaft stays closed
	put(Vector3(-18.3, 0.05, 0))
	player.touch_move = Vector2(-1, 0)
	for i in 5:
		player.jump()
		run_for(1.2)
	check(player.position.x > -19.0, "The barrier cannot be climbed: %s" % player.position)
	# --- wedged between things that leave no way out
	put(Vector3(0, 0.05, 20))
	player.trail.clear()
	player.touch_move = Vector2(0, -1)
	run_for(1.6)
	var safe: Array = player.trail.duplicate()
	var box := StaticBody3D.new()
	for side in 8:
		var wall := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.5, 5, 0.1)
		wall.shape = shape
		var way := Vector3.FORWARD.rotated(Vector3.UP, side * TAU / 8.0)
		wall.position = way * 0.42 + Vector3(0, 2.5, 0)
		wall.rotation.y = side * TAU / 8.0
		box.add_child(wall)
	game.add_child(box)
	box.global_position = player.global_position
	await physics_frame
	await physics_frame
	var caught: Vector3 = player.position
	check(player.is_wedged(), "Test cage really holds the player")
	var saved: Array = []
	player.rescued.connect(func(): saved.append(player.position); player.touch_move = Vector2.ZERO)
	run_for(3.0)
	check(saved.size() == 1 and player.position.distance_to(caught) > 0.8 and safe.size() > 1, "After two seconds the player is back on an earlier foothold")
	game.queue_free()
	await process_frame
	# --- the house: gates and doors still need solving
	await fresh("res://scenes/main.tscn")
	player = game.player
	for start in [[Vector3(0, 0.05, -21.6), Vector2(0, -1), "north"], [Vector3(0, 0.05, -16.0), Vector2(1, 0), "east"]]:
		put(start[0])
		player.touch_move = start[1]
		for i in 5:
			player.jump()
			run_for(1.2)
		check(player.position.z > -23.0 if start[2] == "north" else player.position.x < 1.0, "The %s gate cannot be climbed: %s" % [start[2], player.position])
	# --- the thumb on the wheel
	var felt: Array = []
	game.pick_up_lighter()
	player.striking.connect(func(progress: float, _delta: float): felt.append(progress))
	player.touch_lighter_held = true
	run_for(0.6)
	check(felt.size() > 20 and felt[-1] > felt[0], "Holding the lighter rumbles more and more")
	player.touch_lighter_held = false
	var count := felt.size()
	run_for(0.3)
	check(felt.size() == count, "Letting go stops it")
	game.queue_free()
	await process_frame
	await create_timer(0.2).timeout
	print("PASS: " if failures == 0 else "FAILED: ", checks, " traversal checks")
	quit(0 if failures == 0 else 1)
