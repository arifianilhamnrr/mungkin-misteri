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
func walk(label: String, start: Vector3, points: Array) -> void:
	var player = game.player
	player.position = start
	player.velocity = Vector3.ZERO
	player.rotation = Vector3.ZERO
	player.input_enabled = true
	for point in points:
		var arrived := false
		var flat: float = Vector2(point.x-player.position.x,point.z-player.position.z).length()
		for frame in int(flat*110)+90:
			var offset: Vector3 = point-player.position
			var planar := Vector2(offset.x,offset.z)
			if planar.length()<.25:
				arrived = absf(offset.y)<.5
				break
			player.touch_move = planar.normalized()
			player._physics_process(1.0/60)
		if not arrived:
			check(false,"Walk %s: stopped at %s before %s" % [label,player.position,point])
			player.touch_move = Vector2.ZERO
			return
	player.touch_move = Vector2.ZERO
	check(true,label)
	await physics_frame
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
	# The whole pool can be explored on foot: no button, no teleport, no automatic walk.
	check(items("service_ladder").is_empty(),"Stairs need no interaction")
	for door in items("authored_door"): game._open_source_door(door)
	await create_timer(.6).timeout
	await walk("down the entrance stairs",Vector3(-.4,.05,-16.5),[Vector3(-.4,-1.2,-22.3)])
	await walk("service stairs into the pool",game.player.position,[Vector3(-.5,-1.2,-23.2),Vector3(-.5,-2.4,-29.6)])
	await walk("across the pool to Ari's drum",game.player.position,[Vector3(-4,-2.4,-30.6),Vector3(-11.6,-2.4,-30.6),Vector3(-11.2,-2.4,-34.95)])
	await walk("up to the western walkway",game.player.position,[Vector3(-15.5,-1.13,-34.95)])
	await walk("western walkway and back",game.player.position,[Vector3(-15.7,-1.13,-33),Vector3(-15.7,-1.1,-23.5),Vector3(-15.7,-1.13,-33),Vector3(-15.5,-1.13,-34.7)])
	await walk("through the green door to Mira's file",game.player.position,[Vector3(-15.4,-1.1,-36.4),Vector3(-15.2,-2.3,-38.7),Vector3(-13.6,-2.3,-36.9),Vector3(-12.5,-2.3,-36.9),Vector3(-12.5,-1.13,-41),Vector3(-10,-1.13,-41.2)])
	await walk("and all the way back",game.player.position,[Vector3(-12.5,-1.13,-41),Vector3(-12.5,-2.3,-36.9),Vector3(-13.6,-2.3,-36.9),Vector3(-15.2,-2.3,-38.7),Vector3(-15.4,-1.1,-36.4),Vector3(-15.5,-1.13,-34.95),Vector3(-11.2,-2.4,-34.95)])
	await walk("northern service stairs",Vector3(-1.5,-2.35,-34),[Vector3(0,-2.4,-34.6),Vector3(0,-1.13,-41.4)])
	await walk("over the repaired catwalk",game.player.position,[Vector3(4.75,-1.13,-41.4),Vector3(4.75,-1.2,-23.2)])
	await walk("catwalk the other way",game.player.position,[Vector3(4.75,-1.13,-41.4)])
	await walk("back down to the pool",game.player.position,[Vector3(0,-1.13,-41.5),Vector3(0,-2.4,-34.6)])
	await walk("up to the entrance again",game.player.position,[Vector3(-.5,-2.4,-30),Vector3(-.5,-1.2,-23.0),Vector3(-.4,-1.2,-22.3),Vector3(-.4,.04,-17)])
	# Nothing ever stands in a crawl space or walks out of a wall.
	var places := 0
	for x in range(-14,6,2):
		for z in range(-38,-22,2):
			var floor_y: float = game._floor_height(Vector3(x,-2.0,z))
			if is_nan(floor_y) or floor_y>-1.9 or not clear_at(Vector3(x,floor_y+.05,z)): continue
			for turn in 4:
				game.player.position = Vector3(x,floor_y+.02,z)
				game.player.rotation.y = turn*PI/2
				var spot: Vector3 = game.find_ghost_spot()
				if not spot.is_finite(): continue
				places += 1
				var sane: bool = clear_at(spot+Vector3(0,.12,0)) and absf(spot.y-floor_y)<.7
				if not sane: check(false,"Ghost in a bad spot: "+str(spot)+" for player "+str(game.player.position))
	check(places>60,"Ghosts still find room to appear: "+str(places))
	game.player.position = Vector3(-11.2,-2.38,-33.4)
	game.player.rotation.y = 0
	game._start_haunt(1)
	for i in 240:
		if game.ghost_elapsed<0: break
		game.lunge_at = -1.0
		game._advance_ghost(1.0/30)
		if game.ghost_elapsed>=0 and not game.get_world_3d().direct_space_state.intersect_shape(game._body_query(game.ghost.position,.2),1).is_empty():
			check(false,"Ghost walked into something at "+str(game.ghost.position))
			break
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
