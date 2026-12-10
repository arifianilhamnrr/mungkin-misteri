extends SceneTree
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
func items(kind: String) -> Array:
	var found := []
	for node in game.find_children("*","StaticBody3D",true,false):
		if node.get_meta("kind","") == kind: found.append(node)
	return found
func aim_point(target: StaticBody3D) -> Vector3:
	var collision: CollisionShape3D = target.get_child(0)
	return (collision.global_transform*collision.shape.get_debug_mesh().get_aabb()).get_center()
func clear_at(foot: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = .27
	shape.height = 1.72
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	query.exclude = [game.player.get_rid()]
	query.transform = Transform3D(Basis.IDENTITY,foot+Vector3(0,.86,0))
	return game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()
func approach(target: StaticBody3D) -> bool:
	var aim := aim_point(target)
	for direction in [Vector3.BACK,Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3(1,0,1).normalized(),Vector3(-1,0,1).normalized()]:
		var near := NavigationServer3D.map_get_closest_point(game.navigation_map,aim+direction*1.3-Vector3(0,.8,0))
		var query := PhysicsRayQueryParameters3D.create(near+Vector3(0,.3,0),near-Vector3(0,.5,0))
		query.exclude = [game.player.get_rid()]
		query.collision_mask = 1
		var floor: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(query)
		if floor.is_empty(): continue
		var stand: Vector3 = floor.position+Vector3(0,.05,0)
		if not clear_at(stand): continue
		game.player.position = stand
		game.player.camera.look_at(aim)
		await physics_frame
		if game._find_target() == target: return true
	return false
func use(target: StaticBody3D) -> void:
	var reachable: bool = await approach(target)
	check(reachable,"Clear standing point and real ray reach "+str(target.get_meta("kind")))
	if reachable: game._interact()
	await process_frame
func _run() -> void:
	game = load("res://scenes/chapter2.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	game.set_process(false)
	game.player.set_physics_process(false)
	await process_frame
	game.begin_game()
	await create_timer(.6).timeout
	check(game.authored_map.get_meta("source_asset") == "blood_pool__location","Uses the user's finished map")
	check(game.authored_map.get_meta("source_mesh_count") == 128 and game.authored_map.get_meta("authored_layout_preserved"),"Preserves all authored source meshes and layout")
	check(game.cells.is_empty(),"Does not generate a replacement modular map")
	check(game.player.lighter.state == 1 and game.has_node("SourceStairCollision"),"Player brings lighter and can climb source stairs")
	check(game.water_meshes.size() > 0,"Authored liquid meshes are identified")
	check(clear_at(game.START),"Spawn has physical standing clearance")
	await use(game.pump_door)
	check(not game.pump_door.get_meta("opened"),"Pool door stays closed before drainage")
	await use(items("pump_install")[0])
	check(not game.chapter.pump_mounted,"Cannot mount missing wheel")
	await use(items("valve")[0])
	check(game.chapter.pump_progress == 0,"Cannot bypass wheel mission with valve inputs")
	await use(items("wheel")[0])
	check(game.chapter.has_wheel,"Wheel is collectible from actual map")
	await use(items("pump_install")[0])
	check(game.chapter.pump_mounted and game.mounted_wheel.visible,"Installed wheel appears on panel")
	await use(items("valve")[0])
	check(game.chapter.pump_progress == 0,"Wrong first valve resets sequence")
	var valves := items("valve")
	for index in game.chapter.PUMP_ORDER:
		await use(valves[index])
	check(not game.chapter.drained and game.chapter.drain_remaining > 0,"Pump starts a drain before releasing gate")
	game._process(2.6)
	check(game.chapter.drained and not game.water_meshes[0].visible,"Drain removes authored liquid")
	check(game.service_links[0].enabled,"Drain makes traversal links available")
	await use(game.pump_door)
	check(game.pump_door.get_meta("opened"),"Original map door opens after pump puzzle")
	await create_timer(.6).timeout
	var map: RID = game.navigation_map
	var start := NavigationServer3D.map_get_closest_point(map,game.START)
	for target in items("archive_record"):
		var end := NavigationServer3D.map_get_closest_point(map,target.position-Vector3(0,.8,0))
		var path := NavigationServer3D.map_get_path(map,start,end,true)
		check(not path.is_empty() and path[-1].distance_to(end)<.6,"Authored floor and service links reach "+str(target.get_meta("note_id")))
	await use(items("register")[0])
	check(not game.chapter.restored,"Cannot guess final solution without records")
	for record in items("archive_record"):
		await use(record)
		check(game.hud.note_panel.visible,"Record opens readable testimony")
		game._interact()
	check(game.chapter.records.size() == 3,"All three records are collected")
	await use(items("register")[0])
	check(not game.chapter.restored,"Incorrect name assignment stays locked")
	for slot in items("name_slot"):
		var index: int = slot.get_meta("index")
		for n in game.chapter.REGISTER_ORDER[index]+1:
			await use(slot)
		check(game.name_labels[index].text == game.chapter.NAMES[game.chapter.REGISTER_ORDER[index]],"Physical name slot displays chosen record")
	await use(items("register")[0])
	check(game.chapter.restored and game.hud.note_panel.visible,"Matching actions restores the original register")
	game._interact()
	# Verify both authored ledge transitions have safe landing space.
	for ladder in items("service_ladder"):
		check(clear_at(ladder.get_meta("landing")+Vector3(0,.05,0)),"Service ladder landing is physically clear")
	var ladder: StaticBody3D = items("service_ladder")[0]
	game.player.position = ladder.position-Vector3(0,.9,0)
	game._use_ladder(ladder)
	check(game.climbing and not game.player.input_enabled,"Ladder traversal owns player motion")
	await create_timer(.15).timeout
	game._toggle_pause()
	var stopped: Vector3 = game.player.position
	await create_timer(.15).timeout
	check(game.player.position.is_equal_approx(stopped),"Pause freezes ladder traversal")
	game.begin_game()
	check(not game.player.input_enabled,"Resume button does not release movement mid-climb")
	await create_timer(.1).timeout
	game._toggle_pause()
	var paused_again: Vector3 = game.player.position
	await create_timer(.1).timeout
	check(game.player.position.is_equal_approx(paused_again),"Second pause still freezes traversal")
	game._toggle_pause()
	check(not game.player.input_enabled,"Escape resume retains ladder control")
	await create_timer(1.6).timeout
	check(not game.climbing and game.player.position.distance_to(ladder.get_meta("landing"))<.15,"Ladder finishes at its destination")
	# Return upstairs over the original mesh, rather than assuming a visual staircase works.
	game.player.position = Vector3(0,-1.16,-23)
	game.player.velocity = Vector3.ZERO
	var stair_top := Vector3(-.4,.04,-17)
	for frame in 240:
		var offset: Vector3 = stair_top-game.player.position
		var planar := Vector2(offset.x,offset.z)
		if planar.length()<.3: break
		game.player.touch_move = planar.normalized()
		game.player._physics_process(1.0/60)
		await physics_frame
	check(game.player.position.distance_to(stair_top)<.6,"Player can ascend the original staircase to return the records: " + str(game.player.position))
	await use(items("archive_exit")[0])
	check(game.chapter_finished and paused,"Restored register completes chapter at the original exit")
	game.input_profile._set_profile("xbox",7)
	check(game.hud.controls_label.text.contains("Darma"),"Changing input preserves ending text")
	paused = false
	game.queue_free()
	await process_frame
	await create_timer(.2).timeout
	print("PASS: " if failures == 0 else "FAILED: ",checks," Chapter 2 checks")
	quit(0 if failures == 0 else 1)
