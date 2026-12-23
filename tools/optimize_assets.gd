extends SceneTree
## Re-packs the textures embedded in assets/runtime/*.scn as lossy WebP.
## Raw RGB pixels made the game several times larger than it needs to be.
## Safe to run repeatedly: already packed textures are left untouched, so CI runs
## it after unpacking the local-only assets.
##
##   godot --headless --path . --script tools/optimize_assets.gd

const FOLDER := "res://assets/runtime"
const QUALITY := 0.85
const SLOTS: Array[String] = ["albedo_texture", "normal_texture", "roughness_texture",
	"metallic_texture", "ao_texture", "emission_texture"]

var packed: Dictionary = {}
var changed := false

func _initialize() -> void:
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
	if not changed:
		scene.free()
		return true
	var result := PackedScene.new()
	result.pack(scene)
	var error := ResourceSaver.save(result, path, ResourceSaver.FLAG_COMPRESS
		| ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_REPLACE_SUBRESOURCE_PATHS)
	scene.free()
	return error == OK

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
