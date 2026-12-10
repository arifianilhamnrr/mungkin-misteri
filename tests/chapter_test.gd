extends SceneTree
var checks := 0
var failures := 0
var game

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func item(kind: String, note_id: String = "") -> StaticBody3D:
	for n in game.get_children():
		if n is StaticBody3D and n.get_meta("kind", "") == kind and (note_id.is_empty() or n.get_meta("note_id", "") == note_id):
			return n
	return null

func interact(target: StaticBody3D, stand: Vector3) -> void:
	game.player.position = stand
	game.player.velocity = Vector3.ZERO
	game.player.camera.look_at(target.global_position)
	await physics_frame
	check(game._find_target() == target, "Actual ray reaches " + str(target.get_meta("kind")) + " " + str(target.get_meta("note_id", "")))
	game._interact()
	await process_frame

func navigation() -> Dictionary:
	# Test capsule clearance at cell centers and connecting midpoints against real colliders.
	var graph := {}
	var shape := CapsuleShape3D.new()
	shape.height = 1.72
	shape.radius = 0.27
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.exclude = [game.player.get_rid()]
	for cell in game.cells:
		graph[cell] = []
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if not game.cells.has(next):
				continue
			var mid := (Vector2(cell) + Vector2(next)) * 0.5
			for offset in [0.0, -0.48, 0.48]:
				var center := Vector3(mid.x * 2 - step.y * offset, 0.90, -mid.y * 2 + step.x * offset)
				query.transform = Transform3D(Basis.IDENTITY, center)
				if game.get_world_3d().direct_space_state.intersect_shape(query).is_empty():
					graph[cell].append(next)
					break
	return graph

func reachable(graph: Dictionary, start: Vector2i) -> Dictionary:
	var visited := {start: 0}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for next in graph[cell]:
			if not visited.has(next):
				visited[next] = visited[cell] + 1
				queue.append(next)
	return visited

func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	await process_frame
	game.begin_game()
	game.player.set_physics_process(false)
	game.set_process_input(false)
	await physics_frame
	check(game.atmosphere.ambient_light_energy >= 0.09, "Entrance has readable ambient light before pickup")
	check(not game.chapter.has_key and not game.chapter.power_on, "Fresh chapter has locked progression")
	var before := reachable(navigation(), Vector2i.ZERO)
	check(before.has(Vector2i(-6, 10)), "Fuse is reachable before restoring power")
	check(not before.has(Vector2i(6, 10)) and not before.has(Vector2i(4, 18)), "Both routes into east archive are power gated")
	check(game.chapter.open_chest().contains("listrik"), "Cannot skip fuse mission with a guessed code")
	for event in InputMap.action_get_events("lighter"):
		check(not event is InputEventJoypadButton, "Lighter has no Triangle/Y binding")
	game.pick_up_lighter()
	await process_frame
	await interact(item("fuse"), Vector3(-12, 0.05, -18.8))
	check(game.chapter.has_fuse, "Fuse pickup advances mission")
	await interact(item("fusebox"), Vector3(0, 0.05, -2.7))
	check(game.chapter.power_on, "Panel restores power only with fuse")
	await physics_frame
	var graph := navigation()
	var after := reachable(graph, Vector2i.ZERO)
	for target in [Vector2i(-4, 5), Vector2i(4, 10), Vector2i(4, 16), Vector2i(-2, 9), Vector2i(0, 18)]:
		check(after.has(target), "Mission destination physically reachable: " + str(target))
	var edges := 0
	for cell in graph:
		edges += graph[cell].size()
	check(edges / 2 - graph.size() + 1 >= 2, "Map provides multiple circulation loops")
	for i in 3:
		var book := item("book", "witness_" + str(i))
		await interact(book, Vector3(book.position.x, 0.05, book.position.z + 1.3))
		check(game.hud.note_panel.visible, "Witness opens reading panel")
		game._interact()
	check(game.chapter.witnesses.size() == 3, "All three testimonies are recorded")
	check(game.chapter.open_chest().contains("belum cocok"), "Wrong dial combination does not release key")
	for n in game.get_children():
		if n is StaticBody3D and n.get_meta("kind", "") == "dial":
			var index: int = n.get_meta("index")
			game.player.position = Vector3(n.position.x, 0.05, -16.5)
			game.player.camera.look_at(n.global_position)
			await physics_frame
			for count in game.chapter.CODE[index]:
				game._interact()
			check(n.get_node("Digit").text == str(game.chapter.CODE[index]), "Physical dial updates digit " + str(index))
	await interact(item("chest"), Vector3(-4.0, 0.05, -18))
	check(game.chapter.has_key, "Correct combination gives archive key")
	for variant in 3:
		game._start_haunt(variant)
		check(game.ghost.visible and game.ghost == game.ghost_variants[variant] and game.player.lighter.haunted, "Distinct apparition " + str(variant))
		game._advance_ghost(game.GHOST_DURATION + 0.1)
		check(not game.ghost.visible and not game.player.lighter.haunted, "Apparition restores normal ignition")
	check(game.haunt_events.size() >= 7, "Multiple encounters along both loops")
	await interact(item("door"), Vector3(0, 0.05, -35.5))
	check(game.chapter_finished and paused and game.hud.menu.visible, "Door completes chapter and shows ending")
	game._toggle_pause()
	check(paused, "Pause cannot accidentally dismiss ending")
	print("PASS: " if failures == 0 else "FAILED: ", checks, " chapter checks")
	paused = false
	game.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit(0 if failures == 0 else 1)
