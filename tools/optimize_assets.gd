extends SceneTree
## Re-packs the textures embedded in assets/runtime/*.scn as lossy WebP.
## Raw RGB pixels made the game several times larger than it needs to be.
## Models with far more triangles than their size on screen deserves are thinned too.
## Safe to run repeatedly: already packed textures are left untouched, so CI runs
## it after unpacking the local-only assets.
##
##   godot --headless --path . --script tools/optimize_assets.gd

const FOLDER := "res://assets/runtime"
const QUALITY := 0.85
const SLOTS: Array[String] = ["albedo_texture", "normal_texture", "roughness_texture",
	"metallic_texture", "ao_texture", "emission_texture"]

## Triangle budgets. The scanned zombie had 109 000, the lighter in the hand 20 000.
const BUDGET := {"zombie.scn": 16000, "lighter.scn": 7000, "key.scn": 3000}

var packed: Dictionary = {}
var changed := false

func _initialize() -> void:
	# Loaded textures drop their packed pixels unless told otherwise, and saving would
	# then write empty ones.
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var before_total := 0
	var after_total := 0
	for file in DirAccess.get_files_at(FOLDER):
		if not file.ends_with(".scn"):
			continue
		var path := FOLDER + "/" + file
		var before := _size(path)
		if not _optimize(path):
			printerr("FAILED: could not save " + path)
			quit(1)
			return
		var after := _size(path)
		before_total += before
		after_total += after
		if changed:
			print("%-24s %7.2f MB -> %6.2f MB" % [file, before / 1e6, after / 1e6])
	print("Runtime models: %.1f MB -> %.1f MB" % [before_total / 1e6, after_total / 1e6])
	quit()

func _size(path: String) -> int:
	return FileAccess.get_file_as_bytes(path).size()

func _optimize(path: String) -> bool:
	changed = false
	var source: PackedScene = load(path)
	var scene := source.instantiate()
	var pending: Array[Node] = [scene]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		pending.append_array(node.get_children())
		if not node is MeshInstance3D or node.mesh == null:
			continue
		var materials: Array = [node.material_override]
		for surface in node.mesh.get_surface_count():
			materials.append(node.mesh.surface_get_material(surface))
			materials.append(node.get_surface_override_material(surface))
		for material in materials:
			if material is BaseMaterial3D:
				for slot in SLOTS:
					var texture: Texture2D = material.get(slot)
					if texture != null:
						material.set(slot, _pack(texture, slot == "normal_texture"))
	var budget: int = BUDGET.get(path.get_file(), 0)
	if budget > 0 and not scene.has_meta("thinned"):
		_thin(scene, budget)
		scene.set_meta("thinned", true)
		changed = true
	if not changed:
		scene.free()
		return true
	var result := PackedScene.new()
	result.pack(scene)
	var error := ResourceSaver.save(result, path, ResourceSaver.FLAG_COMPRESS
		| ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_REPLACE_SUBRESOURCE_PATHS)
	scene.free()
	return error == OK

func _thin(scene: Node, budget: int) -> void:
	var instances := scene.find_children("*", "MeshInstance3D", true, false)
	var total := 0
	for instance in instances:
		for surface in instance.mesh.get_surface_count():
			total += instance.mesh.surface_get_array_index_len(surface) / 3
	if total <= budget:
		return
	for instance in instances:
		var source: ArrayMesh = instance.mesh
		var result := ArrayMesh.new()
		for surface in source.get_surface_count():
			var arrays := source.surface_get_arrays(surface)
			var full: int = arrays[Mesh.ARRAY_INDEX].size() / 3
			var wanted := maxi(60, int(full * float(budget) / total))
			var importer := ImporterMesh.new()
			importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
			importer.generate_lods(60, 60, [])
			var best: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for lod in importer.get_surface_lod_count(0):
				var candidate := importer.get_surface_lod_indices(0, lod)
				if candidate.size() / 3 >= wanted * 0.7 and candidate.size() < best.size():
					best = candidate
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _keep_used(arrays, best), [], {},
				source.surface_get_format(surface) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES))
			if result.get_surface_count() != surface + 1:
				printerr("FAILED: could not thin " + str(instance.name))
				quit(1)
				return
			result.surface_set_material(surface, source.surface_get_material(surface))
			result.surface_set_name(surface, source.surface_get_name(surface))
			print("  %s surface %d: %d -> %d triangles" % [instance.name, surface, full, best.size() / 3])
		instance.mesh = result

## Drops the vertices the thinner index list no longer uses.
func _keep_used(arrays: Array, index: PackedInt32Array) -> Array:
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var place := PackedInt32Array()
	place.resize(count)
	place.fill(-1)
	var used := PackedInt32Array()
	var renamed := PackedInt32Array()
	renamed.resize(index.size())
	for i in index.size():
		if place[index[i]] < 0:
			place[index[i]] = used.size()
			used.append(index[i])
		renamed[i] = place[index[i]]
	var result: Array = []
	result.resize(Mesh.ARRAY_MAX)
	for slot in Mesh.ARRAY_MAX:
		# Spare channels from the scanning software; no material here reads them.
		if arrays[slot] == null or slot == Mesh.ARRAY_TEX_UV2 or (slot >= Mesh.ARRAY_CUSTOM0 and slot <= Mesh.ARRAY_CUSTOM3):
			continue
		if slot == Mesh.ARRAY_INDEX:
			result[slot] = renamed
			continue
		var stride: int = arrays[slot].size() / count
		var values = arrays[slot].duplicate()
		values.resize(used.size() * stride)
		for i in used.size():
			for k in stride:
				values[i * stride + k] = arrays[slot][used[i] * stride + k]
		result[slot] = values
	return result

func _pack(texture: Texture2D, is_normal: bool) -> Texture2D:
	if texture is PortableCompressedTexture2D:
		return texture
	if packed.has(texture):
		changed = true
		return packed[texture]
	var image := texture.get_image()
	if image == null:
		return texture
	image = image.duplicate()
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.generate_mipmaps(is_normal)
	var result := PortableCompressedTexture2D.new()
	# Without this the pixels are dropped when saving from a headless run.
	result.keep_compressed_buffer = true
	result.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, is_normal, QUALITY)
	packed[texture] = result
	changed = true
	return result
