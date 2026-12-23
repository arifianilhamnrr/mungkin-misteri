extends SceneTree
## Makes the Chapter 2 map cheap to draw without changing how it looks.
##
## The authored map is a handful of huge meshes, so the whole level was drawn from
## everywhere, and again for every shadow. This keeps only what can be seen from places
## the player can stand (tools/blood_pool_visible.json, recorded by
## tools/record_visible_map.gd), cuts it into blocks the camera can cull, and trims
## collision that nobody can touch. Run once; it refuses to run twice.
##
##   godot --headless --path . --script tools/split_location.gd

const PATH := "res://assets/runtime/blood_pool.scn"
const VISIBLE := "res://tools/blood_pool_visible.json"
## Doors move, so they stay whole and untouched.
const DOORS := ["Object_252", "Object_250", "Object_254", "Object_241", "Object_243", "Object_246", "Object_248"]
const CLUSTER := 1.5
const BLOCK := 13.0
const REACH := AABB(Vector3(-22, -4.5, -48), Vector3(37, 11, 84))

func _init() -> void:
	# Loaded textures drop their packed pixels unless told otherwise, and saving would
	# then write empty ones.
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var map: Node3D = load(PATH).instantiate()
	if map.has_meta("split"):
		print("Already split.")
		quit()
		return
	var seen := {}
	var seen_cells := {}
	for key in JSON.parse_string(FileAccess.get_file_as_string(VISIBLE)):
		# Neighbours too: a triangle smaller than a pixel must not leave a hole.
		var part: PackedStringArray = key.split("|")
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				for z in [-1, 0, 1]:
					var near := Vector3i(int(part[1]) + x, int(part[2]) + y, int(part[3]) + z)
					seen["%s|%d|%d|%d" % [part[0], near.x, near.y, near.z]] = true
					seen_cells[near] = true
	var before := 0
	var after := 0
	var blocks := 0
	for node in map.get_children():
		if node is StaticBody3D:
			if str(node.name).trim_suffix("_Collision") not in DOORS:
				_trim_collision(node, map)
			continue
		if not node is MeshInstance3D or str(node.name) in DOORS:
			continue
		var groups := {}
		var materials := {}
		var normal_basis: Basis = node.transform.basis.inverse().transposed()
		for surface in node.mesh.get_surface_count():
			var material: Material = node.get_active_material(surface)
			materials[surface] = material
			var arrays: Array = node.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = node.transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var solid: bool = material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
			for i in range(0, index.size(), 3):
				before += 1
				var centre := (points[index[i]] + points[index[i + 1]] + points[index[i + 2]]) / 3.0
				var cell := centre / CLUSTER
				if solid:
					if not seen.has("%s|%d|%d|%d" % [node.name, floori(cell.x), floori(cell.y), floori(cell.z)]):
						continue
				# Grates and stains were not recorded; keep them wherever something is seen.
				elif not seen_cells.has(Vector3i(floori(cell.x), floori(cell.y), floori(cell.z))):
					continue
				after += 1
				var key := Vector3i(floori(centre.x / BLOCK), surface, floori(centre.z / BLOCK))
				if not groups.has(key):
					var tool := SurfaceTool.new()
					tool.begin(Mesh.PRIMITIVE_TRIANGLES)
					groups[key] = tool
				for corner in 3:
					var vertex := index[i + corner]
					groups[key].set_normal((normal_basis * normals[vertex]).normalized())
					if not uvs.is_empty():
						groups[key].set_uv(uvs[vertex])
					groups[key].add_vertex(points[vertex])
		var number := 0
		for key in groups:
			var tool: SurfaceTool = groups[key]
			tool.index()
			tool.optimize_indices_for_cache()
			var piece := MeshInstance3D.new()
			piece.mesh = tool.commit()
			piece.mesh.surface_set_material(0, materials[key.y])
			for meta in node.get_meta_list():
				piece.set_meta(meta, node.get_meta(meta))
			piece.name = "%s_Block%d" % [node.name, number]
			piece.cast_shadow = node.cast_shadow
			map.add_child(piece)
			piece.owner = map
			number += 1
		blocks += number
		map.remove_child(node)
		node.free()
	map.set_meta("split", true)
	var packed := PackedScene.new()
	assert(packed.pack(map) == OK)
	assert(ResourceSaver.save(packed, PATH, ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES) == OK)
	print("Triangles %d -> %d in %d blocks." % [before, after, blocks])
	map.free()
	quit()

func _trim_collision(body: StaticBody3D, map: Node3D) -> void:
	for child in body.get_children():
		if not child is CollisionShape3D or not child.shape is ConcavePolygonShape3D:
			continue
		var kept := PackedVector3Array()
		var faces: PackedVector3Array = child.shape.get_faces()
		for i in range(0, faces.size(), 3):
			var box := AABB(faces[i], Vector3.ZERO).expand(faces[i + 1]).expand(faces[i + 2])
			if box.grow(0.01).intersects(REACH):
				kept.append_array([faces[i], faces[i + 1], faces[i + 2]])
		if kept.is_empty():
			map.remove_child(body)
			body.free()
			return
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(kept)
		shape.backface_collision = child.shape.backface_collision
		child.shape = shape
