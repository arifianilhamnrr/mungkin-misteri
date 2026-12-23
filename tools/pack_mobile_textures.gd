extends SceneTree
## Run on a copy of the project right before the Android export (never commit the result).
## Stores the model textures as ASTC 8x8. A phone GPU reads those directly: a fourteenth
## of the memory traffic of unpacked pixels, at about the same download size.
##
##   godot --headless --path . --script tools/pack_mobile_textures.gd

const FOLDER := "res://assets/runtime"
const SLOTS: Array[String] = ["albedo_texture", "normal_texture", "roughness_texture",
	"metallic_texture", "ao_texture", "emission_texture"]
var before := 0
var after := 0

func _init() -> void:
	# Loaded textures drop their packed pixels unless told otherwise, and saving would
	# then write empty ones.
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".scn"):
			_convert(FOLDER + "/" + file)
	print("Textures in GPU memory: %.1f MB -> %.1f MB" % [before / 1e6, after / 1e6])
	quit()

func _convert(path: String) -> void:
	var scene: Node = load(path).instantiate()
	var done := {}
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
			if not material is BaseMaterial3D:
				continue
			for slot in SLOTS:
				var texture: Texture2D = material.get(slot)
				if texture == null or done.values().has(texture):
					continue
				if not done.has(texture):
					done[texture] = _pack(texture, slot == "normal_texture")
				material.set(slot, done[texture])
	if not done.is_empty():
		var packed := PackedScene.new()
		packed.pack(scene)
		if ResourceSaver.save(packed, path, ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_REPLACE_SUBRESOURCE_PATHS) != OK:
			printerr("FAILED: could not save " + path)
			quit(1)
	scene.free()

func _pack(texture: Texture2D, is_normal: bool) -> Texture2D:
	var image := texture.get_image().duplicate() as Image
	if image.is_compressed():
		image.decompress()
	if not image.has_mipmaps():
		image.generate_mipmaps(is_normal)
	before += image.get_data().size()
	# Relief keeps finer blocks; flat colour in the dark does not need them.
	image.compress(Image.COMPRESS_ASTC, Image.COMPRESS_SOURCE_GENERIC, Image.ASTC_FORMAT_4x4 if is_normal else Image.ASTC_FORMAT_8x8)
	after += image.get_data().size()
	return ImageTexture.create_from_image(image)
