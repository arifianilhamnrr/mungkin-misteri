extends SceneTree
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.begin_game()
	game.pick_up_lighter()
	game.player.set_physics_process(false)
	game.player.lighter.calm_failure_chance = 0.0
	game.player.lighter.set_holding(true)
	game.player.lighter.advance(1.0, 0)
	game.player.lighter.set_holding(false)
	game.player._update_flame(0.1)
	check_sleeve(game.player.camera, game.player.right_hand, "rest")
	game.player.position = Vector3(-2.5, 0.05, -5)
	var candle: StaticBody3D
	for child in game.get_children():
		if child is StaticBody3D and child.get_meta("kind", "") == "candle":
			candle = child
			break
	game.player.camera.look_at(candle.global_position)
	game.player.reach_to_candle(candle.global_position + Vector3(0, 0.23, 0), func(): pass)
	game.player._update_flame(0.45)
	check_sleeve(game.player.camera, game.player.right_hand, "maximum reach right")
	check_sleeve(game.player.camera, game.player.left_hand, "maximum reach left")
	print("PASS: " if failures == 0 else "FAILED: ", checks, " sleeve framing checks")
	game.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

func check_sleeve(camera: Camera3D, hand: Node3D, description: String) -> void:
	var mesh: MeshInstance3D = hand.get_child(0)
	var box := mesh.get_aabb()
	var visible := Rect2(Vector2.ZERO, Vector2(root.size))
	var on_screen := 0
	for surface in mesh.mesh.get_surface_count():
		var arrays := mesh.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			if vertex.y > box.position.y + 0.02:
				continue
			var world := mesh.to_global(vertex)
			if not camera.is_position_behind(world) and visible.has_point(camera.unproject_position(world)):
				on_screen += 1
	checks += 1
	if on_screen > 0:
		failures += 1
		push_error("Cropped sleeve end is visible: " + description)
