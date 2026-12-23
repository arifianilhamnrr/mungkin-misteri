extends SceneTree
## For every standing point, records which blocks of the split map can be seen from it.
## Walls hide what is behind them; grates let the view through (drawn as a sparse dither).
##   godot --path . --script tools/record_visible_blocks.gd -- <part> <parts> <out.json> <standing.json>
const Zones = preload("res://scripts/visible_zones.gd")
const EYE := 1.61

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var view := SubViewport.new()
	view.size = Vector2i(320, 320)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var map: Node3D = load("res://assets/runtime/blood_pool.scn").instantiate()
	view.add_child(map)
	var solid := Shader.new()
	solid.code = "shader_type spatial; render_mode unshaded,cull_disabled,fog_disabled; uniform vec3 id; void fragment(){ ALBEDO=id; }"
	var sparse := Shader.new()
	sparse.code = "shader_type spatial; render_mode unshaded,cull_disabled,fog_disabled; uniform vec3 id; uniform float seed; void fragment(){ if (fract(sin(dot(floor(FRAGCOORD.xy)+vec2(seed),vec2(12.9898,78.233)))*43758.5453)>0.3) discard; ALBEDO=id; }"
	var blocks := Zones.blocks_of(map)
	for node in map.get_children():
		if node is MeshInstance3D and node not in blocks: node.visible = false
	for i in blocks.size():
		var n := i + 1
		var material := ShaderMaterial.new()
		material.shader = solid if blocks[i].get_active_material(0).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED else sparse
		material.set_shader_parameter("id", Vector3(64 + (n & 31) * 6, 64 + ((n >> 5) & 31) * 6, 64) / 255.0)
		material.set_shader_parameter("seed", float(i % 97))
		blocks[i].material_override = material
	var camera := Camera3D.new()
	camera.fov = 92
	camera.near = 0.04
	camera.far = 140
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	camera.environment = env
	view.add_child(camera)
	camera.current = true
	var points: Array = []
	var taken := {}
	for p in JSON.parse_string(FileAccess.get_file_as_string(a[3]))[0]:
		var spot := Vector3i(roundi(p[0] / 1.1), roundi(p[1]), roundi(p[2] / 1.1))
		if not taken.has(spot):
			taken[spot] = true
			points.append(Vector3(p[0], p[1], p[2]))
	for i in 3: await process_frame
	var zones := {}
	var bad := 0
	for i in range(int(a[0]), points.size(), int(a[1])):
		camera.position = points[i] + Vector3(0, EYE, 0)
		var key := str(Zones.key_at(points[i]))
		var found: Dictionary = zones.get_or_add(key, {})
		for turn in [Vector3.ZERO, Vector3(0, PI / 2, 0), Vector3(0, PI, 0), Vector3(0, -PI / 2, 0), Vector3(PI / 2, 0, 0), Vector3(-PI / 2, 0, 0)]:
			camera.rotation = turn
			await process_frame
			await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			var pixels := image.get_data()
			var last := -1
			for q in range(0, pixels.size(), 3):
				var raw := pixels[q] | (pixels[q + 1] << 8)
				if raw == last: continue
				last = raw
				if raw == 0: continue
				var low := (pixels[q] - 64) / 6.0
				var high := (pixels[q + 1] - 64) / 6.0
				var n := roundi(low) | (roundi(high) << 5)
				if absf(low - roundf(low)) > 0.34 or absf(high - roundf(high)) > 0.34 or n < 1 or n > blocks.size(): bad += 1
				else: found[n - 1] = true
	var result := {}
	for key in zones: result[key] = zones[key].keys()
	FileAccess.open(a[2], FileAccess.WRITE).store_string(JSON.stringify({"blocks": blocks.map(func(b): return str(b.name)), "zones": result}))
	print("ZONES part ", a[0], " points ", points.size(), " blocks ", blocks.size(), " zones ", zones.size(), " bad ", bad)
	quit()
