extends SceneTree
## Builds small Godot-native copies. The original GLBs are never modified.

var texture_cache: Dictionary = {}
var material_cache: Dictionary = {}
const OUT := "res://assets/runtime/"

func _initialize() -> void:
	call_deferred("_prepare")

func _prepare() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	if "--extra-ghosts" in OS.get_cmdline_user_args():
		for id in ["creeping_flesh","flyboy","doll_head"]:
			_prepare_ghost(id,id,"mobile.glb")
		quit(0)
		return
	if "--new-enemies" in OS.get_cmdline_user_args():
		var body := _read_glb("dead_body_from_resident_evil_orc")
		_save_model(body, "resident_body")
		body.free()
		_prepare_ghost("zombie", "zombie")
		quit(0)
		return
	if "--military" in OS.get_cmdline_user_args():
		for id in ["right", "left", "character"]:
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			assert(doc.append_from_file("res://assets/third_party/military_survivalist/" + id + ".glb", state) == OK)
			var model := doc.generate_scene(state)
			root.add_child(model)
			var meshes: Array[MeshInstance3D] = []
			_collect_meshes(model, meshes)
			for mesh in meshes:
				mesh.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
				mesh.mesh = mesh.mesh.duplicate()
				for surface in mesh.mesh.get_surface_count():
					var material := _optimized_material(mesh.get_active_material(surface))
					mesh.mesh.surface_set_material(surface, material)
					mesh.set_surface_override_material(surface, null)
			for child in model.get_children():
				_own_children(child, model)
			model.set_meta("dimensions", Vector3.ONE)
			_store(model, "military_" + id)
			model.free()
		quit(0)
		return
	if "--lighter-only" in OS.get_cmdline_user_args():
		var lighter_source := _read_glb("zippo_lighter_-_4096px2")
		_save_model(lighter_source, "lighter")
		lighter_source.free()
		quit(0)
		return
	if "--hands-ghost" in OS.get_cmdline_user_args():
		_prepare_hands()
		_prepare_ghost()
		quit(0)
		return
	var kit := _read_glb("horror_game_floor_generator_free")
	if kit == null:
		quit(1)
		return
	var pieces: Array[MeshInstance3D] = []
	_collect_meshes(kit, pieces)
	for piece in pieces:
		var id := str(piece.name).to_lower()
		if "wall_02_0" in id:
			_save_piece(piece, "wall")
		elif "floor_carpet_0" in id:
			_save_piece(piece, "floor")
		elif "wood_box_0" in id:
			_save_piece(piece, "crate")
		elif "cabinet_short_0" in id:
			_save_piece(piece, "cabinet")
		elif "door_door_0" in id:
			_save_piece(piece, "door")
	kit.free()
	if "--kit-only" in OS.get_cmdline_user_args():
		quit(0)
		return
	for pair in [
		["zippo_lighter_-_4096px2", "lighter"],
		["lowpoly_candle", "candle"],
		["antique_book_with_quill_and_key", "book_open"],
		["antique_leather_book_big", "book_closed"],
		["psx_-_corkevidence_board", "evidence_board"],
		["key", "key"],
	]:
		var scene := _read_glb(pair[0])
		if scene == null:
			quit(1)
			return
		_save_model(scene, pair[1])
		scene.free()
	print("PREPARED: runtime models; all texture dimensions capped at 512 px.")
	quit(0)

func _read_glb(id: String, filename: String = "") -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var path := "res://assets/third_party/%s/%s" % [id, id + ".glb" if filename.is_empty() else filename]
	var result := doc.append_from_file(path, state)
	if result != OK:
		push_error("Cannot load %s: %s" % [path, result])
		return null
	var scene := doc.generate_scene(state)
	root.add_child(scene)
	return scene

func _collect_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		_collect_meshes(child, result)

func _optimized_material(original: Material) -> Material:
	if original == null or not original is StandardMaterial3D:
		return original
	var id := original.get_instance_id()
	if material_cache.has(id):
		return material_cache[id]
	var material: StandardMaterial3D = original.duplicate()
	material.emission_enabled = false
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for slot in [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL,
		BaseMaterial3D.TEXTURE_METALLIC, BaseMaterial3D.TEXTURE_ROUGHNESS,
		BaseMaterial3D.TEXTURE_AMBIENT_OCCLUSION]:
		var texture := material.get_texture(slot)
		if texture == null:
			continue
		var texture_id := texture.get_instance_id()
		if not texture_cache.has(texture_id):
			var image := texture.get_image()
			if image == null:
				continue
			if image.is_compressed():
				image.decompress()
			var longest := maxi(image.get_width(), image.get_height())
			if longest > 512:
				var factor := 512.0 / longest
				image.resize(maxi(1, roundi(image.get_width() * factor)),
					maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_LANCZOS)
			image.generate_mipmaps()
			texture_cache[texture_id] = ImageTexture.create_from_image(image)
		material.set_texture(slot, texture_cache[texture_id])
	material_cache[id] = material
	return material

func _copy_piece(original: MeshInstance3D) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = str(original.name)
	piece.mesh = original.mesh.duplicate()
	if "wall_02_0" in str(original.name).to_lower():
		piece.mesh = _wall_without_floor(original)
	piece.transform = Transform3D(original.global_basis, Vector3.ZERO)
	for i in piece.mesh.get_surface_count():
		piece.mesh.surface_set_material(i, _optimized_material(original.get_active_material(i)))
	return piece

func _wall_without_floor(original: MeshInstance3D) -> ArrayMesh:
	# The source wall includes a floor apron. Keep its authored wall UVs but
	# remove that apron so separate floor modules do not overlap each other.
	var bounds: AABB = Transform3D(original.global_basis, Vector3.ZERO) * original.mesh.get_aabb()
	var cutoff := bounds.position.y + bounds.size.y * 0.055
	var output := ArrayMesh.new()
	for surface in original.mesh.get_surface_count():
		var arrays := original.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var count := indices.size() if not indices.is_empty() else vertices.size()
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		for triangle in range(0, count, 3):
			var corners: Array[int] = []
			var highest := -INF
			for corner in 3:
				var index := indices[triangle + corner] if not indices.is_empty() else triangle + corner
				corners.append(index)
				highest = maxf(highest, (original.global_basis * vertices[index]).y)
			if highest <= cutoff:
				continue
			for index in corners:
				if not normals.is_empty():
					builder.set_normal(normals[index])
				if not uvs.is_empty():
					builder.set_uv(uvs[index])
				if not tangents.is_empty():
					builder.set_tangent(Plane(Vector3(tangents[index * 4], tangents[index * 4 + 1], tangents[index * 4 + 2]), tangents[index * 4 + 3]))
				builder.add_vertex(vertices[index])
		builder.index()
		builder.commit(output)
	return output

func _save_piece(original: MeshInstance3D, id: String) -> void:
	var model := Node3D.new()
	model.name = id.to_pascal_case()
	var piece := _copy_piece(original)
	model.add_child(piece)
	piece.owner = model
	var bounds: AABB = piece.transform * piece.get_aabb()
	piece.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	model.set_meta("dimensions", bounds.size)
	_store(model, id)
	model.free()

func _save_model(original: Node3D, id: String) -> void:
	var source: Array[MeshInstance3D] = []
	_collect_meshes(original, source)
	var model := Node3D.new()
	model.name = id.to_pascal_case()
	var bounds := AABB()
	var initialized := false
	for item in source:
		var piece := _copy_piece(item)
		piece.position = item.global_position
		model.add_child(piece)
		piece.owner = model
		var part: AABB = piece.transform * piece.get_aabb()
		bounds = bounds.merge(part) if initialized else part
		initialized = true
	for child in model.get_children():
		child.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	if id == "lighter":
		_annotate_lighter(model)
	model.set_meta("dimensions", bounds.size)
	_store(model, id)
	model.free()

func _annotate_lighter(model: Node3D) -> void:
	var body: MeshInstance3D
	var wick: MeshInstance3D
	for child in model.get_children():
		if "LighterBody" in str(child.name):
			body = child
		elif "LighterButton" in str(child.name):
			wick = child
	assert(body != null and wick != null)
	var bounds: AABB = body.transform * body.get_aabb()
	var grip_origin := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	for child in model.get_children():
		child.position -= grip_origin
	var wick_bounds: AABB = wick.transform * wick.get_aabb()
	# "LighterButton" is really the flint tube; scripts/lighter_rig.gd moves the anchor
	# into the chimney when the game loads.
	var anchor := Marker3D.new()
	anchor.name = "WickAnchor"
	anchor.position = Vector3(wick_bounds.get_center().x, wick_bounds.end.y, wick_bounds.get_center().z)
	model.add_child(anchor)
	anchor.owner = model
	model.set_meta("body_dimensions", bounds.size)

func _store(model: Node3D, id: String) -> void:
	var packed := PackedScene.new()
	packed.pack(model)
	var result := ResourceSaver.save(packed, OUT + id + ".scn", ResourceSaver.FLAG_BUNDLE_RESOURCES)
	assert(result == OK, "Failed saving " + id)
	print("Saved ", id, " ", model.get_meta("dimensions"))

func _prepare_hands() -> void:
	var human := _read_glb("handsome_man_in_casual_clothes_in_a-pose_86")
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(human, meshes)
	var original := meshes[0]
	var bounds: AABB = original.global_transform * original.get_aabb()
	var scale_factor := 1.8 / bounds.size.y
	for side in [-1.0, 1.0]:
		var model := Node3D.new()
		model.name = "LeftHand" if side < 0 else "RightHand"
		var mesh := ArrayMesh.new()
		var arm_basis := Basis(Vector3(0.894427, side * 0.447214, 0), Vector3(side * 0.447214, -0.894427, 0), Vector3(0, 0, -1))
		var center := Vector3(bounds.get_center().x + side * bounds.size.y * 0.281, bounds.position.y + bounds.size.y * 0.49, bounds.get_center().z)
		for surface in original.mesh.get_surface_count():
			var arrays := original.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var count := indices.size() if not indices.is_empty() else vertices.size()
			var builder := SurfaceTool.new()
			builder.begin(Mesh.PRIMITIVE_TRIANGLES)
			var added := 0
			for triangle in range(0, count, 3):
				var corners: Array[int] = []
				var keep := true
				for corner in 3:
					var index := indices[triangle + corner] if not indices.is_empty() else triangle + corner
					corners.append(index)
					var world: Vector3 = original.global_transform * vertices[index]
					if side * (world.x - bounds.get_center().x) < bounds.size.y * 0.222 or world.y > bounds.position.y + bounds.size.y * 0.65:
						keep = false
				if not keep:
					continue
				for index in corners:
					var point: Vector3 = arm_basis.transposed() * (original.global_transform * vertices[index] - center) * scale_factor
					var normal: Vector3 = (arm_basis.transposed() * original.global_basis * normals[index]).normalized()
					# Continue the cropped sleeve below the first-person frame even
					# at full reach; the cut edge must never float in front of view.
					if point.y < -0.14:
						point.y = -0.14 + (point.y + 0.14) * 4.0
						normal.y /= 4.0
					builder.set_normal(normal.normalized())
					builder.set_uv(uvs[index])
					builder.add_vertex(point)
					added += 1
			if added == 0:
				continue
			builder.generate_tangents()
			builder.index()
			builder.commit(mesh)
			var hand_material: StandardMaterial3D = _optimized_material(original.get_active_material(surface)).duplicate()
			hand_material.set_texture(BaseMaterial3D.TEXTURE_METALLIC, null)
			hand_material.set_texture(BaseMaterial3D.TEXTURE_ROUGHNESS, null)
			hand_material.metallic = 0.0
			hand_material.roughness = 0.85
			hand_material.metallic_specular = 0.25
			mesh.surface_set_material(mesh.get_surface_count() - 1, hand_material)
		var piece := MeshInstance3D.new()
		piece.name = "ScannedHand"
		piece.mesh = mesh
		model.add_child(piece)
		piece.owner = model
		model.set_meta("dimensions", mesh.get_aabb().size)
		_store(model, "hand_left" if side < 0 else "hand_right")
		model.free()
	human.free()

func _prepare_ghost(source_id: String = "zombie_monster_slasher_necromorph", output_id: String = "ghost", filename: String = "") -> void:
	var original := _read_glb(source_id, filename)
	var model := Node3D.new()
	model.name = "Apparition"
	root.add_child(model)
	original.reparent(model)
	var pieces: Array[MeshInstance3D] = []
	_collect_meshes(original, pieces)
	var bounds := AABB()
	var initialized := false
	for piece in pieces:
		piece.mesh = piece.mesh.duplicate()
		var box: AABB = piece.global_transform * piece.get_aabb()
		bounds = bounds.merge(box) if initialized else box
		initialized = true
		for surface in piece.mesh.get_surface_count():
			var material := _optimized_material(piece.get_active_material(surface))
			piece.mesh.surface_set_material(surface, material)
			piece.set_surface_override_material(surface, null)
		if source_id in ["zombie","creeping_flesh","flyboy","doll_head"]:
			var importer := ImporterMesh.new()
			for surface in piece.mesh.get_surface_count():
				var arrays := piece.mesh.surface_get_arrays(surface)
				var flags: int = piece.mesh.surface_get_format(surface)
				importer.add_surface(piece.mesh.surface_get_primitive_type(surface), arrays, [], {}, piece.mesh.surface_get_material(surface), "", flags)
			importer.generate_lods(25, 60, [])
			piece.mesh = importer.get_mesh()
			piece.lod_bias = 0.3
	# Skinning uses meter-sized bone poses even though the bind mesh AABB is
	# centimeter-scaled. Normalize from the skeleton, not the bind mesh.
	var skeletons: Array[Skeleton3D] = []
	_collect_skeletons(original, skeletons)
	if not skeletons.is_empty():
		var bone_box := AABB()
		var first := true
		for skeleton in skeletons:
			for bone in skeleton.get_bone_count():
				var point: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
				bone_box = AABB(point, Vector3.ZERO) if first else bone_box.expand(point)
				first = false
		bounds = bone_box.grow(0.05)
		for piece in pieces:
			piece.custom_aabb = piece.global_transform.affine_inverse() * bounds
	original.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	_own_children(original, model)
	model.set_meta("dimensions", bounds.size)
	_store(model, output_id)
	model.free()

func _own_children(node: Node, owner_node: Node) -> void:
	node.owner = owner_node
	for child in node.get_children():
		_own_children(child, owner_node)

func _collect_skeletons(node: Node, result: Array[Skeleton3D]) -> void:
	if node is Skeleton3D:
		result.append(node)
	for child in node.get_children():
		_collect_skeletons(child, result)
