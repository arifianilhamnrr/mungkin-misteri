extends "res://tools/prepare_assets.gd"
## Preserve the authored map transforms and geometry; add static collision and visual LODs.
func _prepare() -> void:
	var original := _read_glb("blood_pool__location")
	var pieces: Array[MeshInstance3D] = []
	_collect_meshes(original, pieces)
	var model := Node3D.new()
	model.name = "BloodPoolLocation"
	root.add_child(model)
	var count := 0
	for source in pieces:
		var visual := MeshInstance3D.new()
		visual.name = source.name
		visual.transform = source.global_transform
		var importer := ImporterMesh.new()
		var water := false
		var transparent := false
		for surface in source.mesh.get_surface_count():
			var material: StandardMaterial3D = _optimized_material(source.get_active_material(surface))
			if "BloodWater" in str(material.resource_name): water = true
			transparent = transparent or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
			importer.add_surface(source.mesh.surface_get_primitive_type(surface), source.mesh.surface_get_arrays(surface), [], {}, material, "", source.mesh.surface_get_format(surface))
		importer.generate_lods(25,60,[])
		visual.mesh = importer.get_mesh()
		visual.lod_bias = 0.5
		model.add_child(visual)
		visual.set_meta("source_mesh", str(source.name))
		if water:
			visual.set_meta("water", true)
		# Decals and liquid must never form invisible walls. All solid source surfaces
		# retain exact authored triangles for stairs, doorways and uneven floors.
		if not transparent:
			var body := StaticBody3D.new()
			body.name = str(source.name) + "_Collision"
			var collision := CollisionShape3D.new()
			var shape := ConcavePolygonShape3D.new()
			var faces := source.mesh.get_faces()
			for i in faces.size(): faces[i] = source.global_transform * faces[i]
			shape.set_faces(faces)
			shape.backface_collision = true
			collision.shape = shape
			body.add_child(collision)
			model.add_child(body)
			body.set_meta("source_mesh", str(source.name))
		count += 1
		if count % 32 == 0: print("Prepared ",count," / ",pieces.size()," map meshes")
	for child in model.get_children(): _own_children(child,model)
	model.set_meta("source_asset", "blood_pool__location")
	model.set_meta("authored_layout_preserved", true)
	model.set_meta("source_mesh_count", pieces.size())
	var packed := PackedScene.new()
	assert(packed.pack(model) == OK)
	DirAccess.make_dir_recursive_absolute("res://assets/runtime")
	assert(ResourceSaver.save(packed,"res://assets/runtime/blood_pool.scn",ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES) == OK)
	print("Saved intact Blood Pool Location with collision and LODs.")
	model.free()
	original.free()
	quit()
