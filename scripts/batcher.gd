## Joins the hundreds of small static pieces of a level into a few large meshes.
## Every box, bar and wall panel used to be its own draw call, several times over once
## shadows were counted; phones choke on that long before they run out of triangles.
extends RefCounted

## Big enough to join a lot, small enough that the camera still culls whole blocks.
const BLOCK := 12.0
## Tints above 1 are common here; vertex colours are not, so they are stored against this.
const BRIGHTEST := Color(1.7, 1.7, 1.7)
static var _uv_cache: Dictionary = {}
static var _flat_materials: Dictionary = {}
static var _shared_materials: Dictionary = {}

## `movable` holds nodes that a script animates, hides or removes later.
static func run(root: Node3D, movable: Array) -> Dictionary:
	var skip := {}
	for node in movable:
		if node != null:
			skip[node] = true
	var groups := {}
	var joined: Array[MeshInstance3D] = []
	_collect(root, Transform3D.IDENTITY, skip, groups, joined)
	var made := 0
	for key in groups:
		var group: Dictionary = groups[key]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = group.points
		arrays[Mesh.ARRAY_NORMAL] = group.normals
		arrays[Mesh.ARRAY_TEX_UV] = group.uvs
		if not group.colours.is_empty():
			arrays[Mesh.ARRAY_COLOR] = group.colours
		arrays[Mesh.ARRAY_INDEX] = group.index
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if group.material is BaseMaterial3D and group.material.normal_enabled:
			var tool := SurfaceTool.new()
			tool.create_from(mesh, 0)
			tool.generate_tangents()
			mesh = tool.commit()
		var instance := MeshInstance3D.new()
		instance.name = "Batch%d" % made
		instance.mesh = mesh
		instance.material_override = group.material
		instance.cast_shadow = group.cast_shadow
		root.add_child(instance)
		made += 1
	for instance in joined:
		instance.free()
	return {"pieces": joined.size(), "batches": made}

## Things that move or get taken still draw as one piece each instead of a dozen bars.
static func join_parts(node: Node) -> void:
	for child in node.get_children():
		if child is StaticBody3D and child.has_meta("kind"):
			for part in child.get_children():
				if part is Node3D and not part is GeometryInstance3D and not part is CollisionShape3D and not part is Light3D and part.name != "Flame":
					run(part, [])
		elif child is Node3D:
			join_parts(child)

static func _collect(node: Node, placed: Transform3D, skip: Dictionary, groups: Dictionary, joined: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if skip.has(child) or not child is Node3D or not child.visible or child is Skeleton3D:
			continue
		# Everything the player can touch may be taken, opened or lit.
		if child is StaticBody3D and child.has_meta("kind"):
			continue
		var at: Transform3D = placed * child.transform
		_collect(child, at, skip, groups, joined)
		if child is MeshInstance3D and child.mesh != null and child.get_child_count() == 0 and child.get_script() == null:
			_add(child, at, groups)
			joined.append(child)

static func _add(instance: MeshInstance3D, at: Transform3D, groups: Dictionary) -> void:
	for surface in instance.mesh.get_surface_count():
		var material := instance.get_active_material(surface)
		var arrays: Array = instance.mesh.surface_get_arrays(surface) if instance.mesh is ArrayMesh else (instance.mesh as PrimitiveMesh).get_mesh_arrays()
		var points: PackedVector3Array = at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var uvs: PackedVector2Array
		if material is BaseMaterial3D and material.uv1_triplanar:
			uvs = _grain(instance.mesh, arrays, material.uv1_scale.x)
			material = _flat(material)
		elif arrays[Mesh.ARRAY_TEX_UV] != null:
			uvs = arrays[Mesh.ARRAY_TEX_UV]
		if uvs.size() != points.size():
			uvs = PackedVector2Array()
			uvs.resize(points.size())
		var tint := Color(-1, 0, 0)
		if material is StandardMaterial3D and _tintable(material):
			tint = _against_brightest(material.albedo_color)
			material = _shared(material)
		var middle := at * instance.mesh.get_aabb().get_center()
		var key := [material, floori(middle.x / BLOCK), floori(middle.z / BLOCK), instance.cast_shadow]
		if not groups.has(key):
			groups[key] = {"material": material, "cast_shadow": instance.cast_shadow, "points": PackedVector3Array(),
				"normals": PackedVector3Array(), "uvs": PackedVector2Array(), "colours": PackedColorArray(), "index": PackedInt32Array()}
		var group: Dictionary = groups[key]
		var start: int = group.points.size()
		group.points.append_array(points)
		# Vertex normals are renormalised when packed, so scale needs no extra care.
		group.normals.append_array(Transform3D(at.basis.inverse().transposed(), Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		group.uvs.append_array(uvs)
		if tint.r >= 0.0:
			var colours := PackedColorArray()
			colours.resize(points.size())
			colours.fill(tint)
			group.colours.append_array(colours)
		var index: PackedInt32Array
		if arrays[Mesh.ARRAY_INDEX] != null:
			index = arrays[Mesh.ARRAY_INDEX]
		else:
			index = PackedInt32Array(range(points.size()))
		var mirrored := at.basis.determinant() < 0.0
		var shifted := PackedInt32Array()
		shifted.resize(index.size())
		for i in range(0, index.size(), 3):
			shifted[i] = index[i] + start
			shifted[i + 1] = index[i + (2 if mirrored else 1)] + start
			shifted[i + 2] = index[i + (1 if mirrored else 2)] + start
		group.index.append_array(shifted)

## The same wood grain as the three-way projection, as ordinary coordinates: one
## texture read per pixel instead of three.
static func _grain(mesh: Mesh, arrays: Array, scale: float) -> PackedVector2Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var size := mesh.get_aabb().size
	var key := "%s|%s|%s|%d" % [mesh.get_class(), size, scale, points.size()]
	if mesh is PrimitiveMesh and _uv_cache.has(key):
		return _uv_cache[key]
	var result := PackedVector2Array()
	result.resize(points.size())
	if mesh is CylinderMesh or mesh is SphereMesh:
		var own: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var around := maxf(size.x, size.z) * PI * scale
		for i in points.size():
			result[i] = Vector2(own[i].x * around, own[i].y * size.y * scale)
	else:
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in points.size():
			var p := points[i] * scale
			var n := normals[i].abs()
			if n.y >= n.x and n.y >= n.z:
				result[i] = Vector2(p.x, p.z)
			elif n.x >= n.z:
				result[i] = Vector2(-p.z, -p.y)
			else:
				result[i] = Vector2(p.x, -p.y)
	if mesh is PrimitiveMesh:
		_uv_cache[key] = result
	return result

## Same picture, different tint: that is a vertex colour, not another draw call.
static func _tintable(material: StandardMaterial3D) -> bool:
	return not material.normal_enabled and not material.emission_enabled and material.roughness_texture == null \
		and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not material.vertex_color_use_as_albedo \
		and material.albedo_color.a >= 1.0 and maxf(material.albedo_color.r, maxf(material.albedo_color.g, material.albedo_color.b)) <= BRIGHTEST.r

static func _against_brightest(colour: Color) -> Color:
	var top := BRIGHTEST.srgb_to_linear()
	var linear := colour.srgb_to_linear()
	return Color(linear.r / top.r, linear.g / top.g, linear.b / top.b).linear_to_srgb()

static func _shared(material: StandardMaterial3D) -> StandardMaterial3D:
	var key := [material.albedo_texture, snappedf(material.roughness, 0.25), snappedf(material.metallic, 0.35), material.cull_mode, material.shading_mode, material.uv1_scale]
	if not _shared_materials.has(key):
		var copy: StandardMaterial3D = material.duplicate()
		copy.albedo_color = BRIGHTEST
		copy.vertex_color_use_as_albedo = true
		copy.vertex_color_is_srgb = true
		_shared_materials[key] = copy
	return _shared_materials[key]

static func _flat(material: BaseMaterial3D) -> BaseMaterial3D:
	if not _flat_materials.has(material):
		var copy: BaseMaterial3D = material.duplicate()
		copy.uv1_triplanar = false
		copy.uv1_scale = Vector3.ONE
		_flat_materials[material] = copy
	return _flat_materials[material]
