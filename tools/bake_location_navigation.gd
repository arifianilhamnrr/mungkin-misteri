extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var model: Node3D = load("res://assets/runtime/blood_pool.scn").instantiate()
	root.add_child(model)
	for id in ["Object_241","Object_243","Object_246","Object_248","Object_250","Object_252","Object_254"]:
		var door := model.get_node_or_null(id+"_Collision")
		if door != null: door.free()
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.agent_height = 1.75
	nav.agent_radius = .27
	nav.agent_max_climb = .30
	nav.agent_max_slope = 45
	nav.cell_size = .09
	nav.cell_height = .05
	nav.filter_baking_aabb = AABB(Vector3(-20,-4,-46),Vector3(34,9,82))
	var geometry := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav,geometry,model)
	print("Baking authored map navigation...")
	NavigationServer3D.bake_from_source_geometry_data(nav,geometry)
	assert(nav.get_polygon_count() > 0)
	assert(ResourceSaver.save(nav,"res://assets/runtime/blood_pool_navigation.res",ResourceSaver.FLAG_COMPRESS) == OK)
	print("Saved navigation: ",nav.get_polygon_count()," polygons")
	model.free()
	quit()
