extends SceneTree
## Stores the recorded views inside the map: tools/bake_visible_zones.gd -- part0.json part1.json ...
const Zones = preload("res://scripts/visible_zones.gd")
const PATH := "res://assets/runtime/blood_pool.scn"

func _init() -> void:
	# Without this, saving again would write empty textures.
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var map: Node3D = load(PATH).instantiate()
	var names := Zones.blocks_of(map).map(func(b): return str(b.name))
	var seen := {}
	for file in OS.get_cmdline_user_args():
		var part: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
		assert(part.blocks == names, "Recorded from another version of the map")
		for key in part.zones:
			var zone: Vector3i = str_to_var("Vector3i" + key)
			for index in part.zones[key]:
				seen.get_or_add(zone, {})[int(index)] = true
	# A step into the next zone must never reveal something missing: include neighbours.
	var zones := {}
	var total := 0
	for zone in seen:
		var union := {}
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				for z in [-1, 0, 1]:
					union.merge(seen.get(zone + Vector3i(x, y, z), {}))
		zones[zone] = PackedInt32Array(union.keys())
		total += union.size()
	map.set_meta("zones", zones)
	var packed := PackedScene.new()
	assert(packed.pack(map) == OK)
	assert(ResourceSaver.save(packed, PATH, ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES) == OK)
	print("%d zones, on average %d of %d blocks visible." % [zones.size(), total / maxi(zones.size(), 1), names.size()])
	map.free()
	quit()
