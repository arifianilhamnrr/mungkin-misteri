extends SceneTree
var checks := 0
var failures := 0
# Expected hinge edges measured from the authored handle geometry, not gameplay metadata.
const EDGES := {"Object_250":[0,-1],"Object_252":[0,-1],"Object_254":[2,1],"Object_241":[0,-1],"Object_246":[2,1]}
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)
func _run() -> void:
	var game = load("res://scenes/chapter2.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	game.begin_game()
	game.set_process(false)
	game.player.set_physics_process(false)
	await physics_frame
	for body in game.find_children("*","StaticBody3D",true,false):
		var id: String = body.get_meta("source_mesh","")
		if not EDGES.has(id) or not body.has_meta("hinge"): continue
		var leaf: MeshInstance3D = body.get_meta("leaf")
		var hinge: Node3D = body.get_meta("hinge")
		var bounds: AABB = leaf.global_transform*leaf.get_aabb()
		var axis: int = EDGES[id][0]
		var edge: float = bounds.position[axis] if EDGES[id][1]<0 else bounds.end[axis]
		check(absf(hinge.global_position[axis]-edge)<.005,id+": hinge uses the edge opposite the authored handle")
		var original := leaf.global_transform
		var moving_vertex := Vector3.ZERO
		var fixed_vertex := Vector3.ZERO
		var nearest := INF
		var furthest := -1.0
		for surface in leaf.mesh.get_surface_count():
			var arrays := leaf.mesh.surface_get_arrays(surface)
			for vertex in arrays[Mesh.ARRAY_VERTEX]:
				var world: Vector3 = original*vertex
				var radius := Vector2(world.x-hinge.global_position.x,world.z-hinge.global_position.z).length()
				if radius<nearest:
					nearest=radius
					fixed_vertex=vertex
				if radius>furthest:
					furthest=radius
					moving_vertex=vertex
		var along: Vector3 = (bounds.get_center()-hinge.global_position)*Vector3(1,0,1)
		var normal := Vector3.UP.cross(along).normalized()
		for side in [-1.0,1.0]:
			hinge.rotation.y=0
			body.set_meta("opened",false)
			game.player.global_position=bounds.get_center()+normal*side*1.5
			var before_fixed: Vector3=leaf.to_global(fixed_vertex)
			var before_latch: Vector3=leaf.to_global(moving_vertex)
			game._open_source_door(body)
			await create_timer(.5).timeout
			check(absf(absf(hinge.rotation.y)-PI/2)<.001,id+": opens ninety degrees")
			check(leaf.to_global(fixed_vertex).distance_to(before_fixed)<.10,id+": hinge edge stays anchored")
			check(leaf.to_global(moving_vertex).distance_to(before_latch)>.8,id+": latch edge moves with the leaf")
			var movement: Vector3=leaf.to_global(moving_vertex)-before_latch
			check(movement.dot(normal*side)<-.4,id+": opens away from the player on either side")
			var collision: CollisionShape3D=body.get_child(0)
			var collision_box: AABB=collision.global_transform*collision.shape.get_debug_mesh().get_aabb()
			var leaf_box: AABB=leaf.global_transform*leaf.get_aabb()
			check(collision_box.get_center().distance_to(leaf_box.get_center())<.01,id+": collision follows the visible door")
			var capsule := CapsuleShape3D.new()
			capsule.radius=.27
			capsule.height=1.72
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape=capsule
			query.collision_mask=1
			query.exclude=[game.player.get_rid()]
			var doorway := bounds.get_center()
			doorway.y=bounds.position.y+.92
			query.transform=Transform3D(Basis.IDENTITY,doorway)
			check(game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(),id+": open doorway admits the player capsule")
			hinge.rotation.y=0
			body.set_meta("opened",false)
	game.queue_free()
	await process_frame
	await create_timer(.2).timeout
	print("PASS: " if failures==0 else "FAILED: ",checks," door hinge checks")
	quit(0 if failures==0 else 1)
