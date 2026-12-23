## Procedural furniture and horror details. Every builder returns a Node3D whose
## origin sits on the floor (or on the wall surface for flat things), front = +Z.
extends RefCounted

static var _materials: Dictionary = {}

static func texture(name: String) -> Texture2D:
	var path := "res://assets/textures/%s.png" % name
	if not ResourceLoader.exists(path):
		path = "res://assets/textures/%s.jpg" % name
	return load(path)

## Opaque surface mapped in object space, so boxes of any size keep the same grain.
static func surface(name: String, colour := Color.WHITE, roughness := 0.9, metallic := 0.0, scale := 1.6) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%s" % [name, colour, roughness, metallic, scale]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		if not name.is_empty():
			material.albedo_texture = texture(name)
			material.uv1_triplanar = true
			material.uv1_scale = Vector3.ONE * scale
		material.albedo_color = colour
		material.roughness = roughness
		material.metallic = metallic
		_materials[key] = material
	return _materials[key]

static func wood(colour := Color(1, 1, 1)) -> StandardMaterial3D:
	return surface("wood", colour, 0.78)

static func iron(colour := Color(1, 1, 1)) -> StandardMaterial3D:
	return surface("rust", colour, 0.55, 0.35)

static func cloth(colour := Color(1, 1, 1)) -> StandardMaterial3D:
	return surface("cloth", colour, 1.0)

static func brass() -> StandardMaterial3D:
	return surface("", Color(0.62, 0.45, 0.18), 0.38, 0.6)

static func paint(colour: Color) -> StandardMaterial3D:
	return surface("", colour, 0.7)

static func _part(parent: Node3D, mesh: Mesh, position: Vector3, material: Material, rotation := Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.rotation = rotation
	parent.add_child(instance)
	return instance

static func box(parent: Node3D, size: Vector3, position: Vector3, material: Material, rotation := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, position, material, rotation)

static func tube(parent: Node3D, radius: float, length: float, position: Vector3, material: Material, rotation := Vector3.ZERO, top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = length
	mesh.radial_segments = 14
	mesh.rings = 1
	return _part(parent, mesh, position, material, rotation)

## A straight bar between two points.
static func bar(parent: Node3D, from: Vector3, to: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var instance := tube(parent, radius, from.distance_to(to), (from + to) * 0.5, material)
	var direction := (to - from).normalized()
	if absf(direction.dot(Vector3.UP)) < 0.999:
		instance.quaternion = Quaternion(Vector3.UP, direction)
	return instance

static func ball(parent: Node3D, radius: float, position: Vector3, material: Material, squash := Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var instance := _part(parent, mesh, position, material)
	instance.scale = squash
	return instance

# --- flat things on walls and floors -------------------------------------

## Alpha-cut picture lying in the XY plane, facing +Z.
static func decal(name: String, size: Vector2, shaded := true) -> MeshInstance3D:
	var key := "decal|" + name + str(shaded)
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_texture = texture(name)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.roughness = 0.9
		material.render_priority = 1
		if not shaded:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[key] = material
	var mesh := QuadMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _materials[key]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance

## A sheet of paper lying flat (facing up).
static func sheet(parent: Node3D, size: Vector2, position: Vector3, yaw: float, name := "paper") -> MeshInstance3D:
	var key := "sheet|" + name
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_texture = texture(name)
		material.roughness = 1.0
		_materials[key] = material
	var mesh := PlaneMesh.new()
	mesh.size = size
	return _part(parent, mesh, position, _materials[key], Vector3(0, yaw, 0))

static func scrawl(parent: Node3D, position: Vector3, yaw: float, count: int, width: float) -> void:
	# Lines of handwriting seen from reading distance.
	for i in count:
		var line := Node3D.new()
		line.position = position + Vector3(0, 0, i * 0.022).rotated(Vector3.UP, yaw)
		line.rotation.y = yaw
		parent.add_child(line)
		box(line, Vector3(width * (0.6 + 0.4 * absf(sin(i * 7.3))), 0.0006, 0.004), Vector3.ZERO, paint(Color(0.09, 0.06, 0.05)))

# --- furniture ------------------------------------------------------------

static func table(width: float, height: float, depth: float) -> Node3D:
	var root := Node3D.new()
	var dark := wood(Color(0.8, 0.72, 0.65))
	box(root, Vector3(width, 0.05, depth), Vector3(0, height, 0), wood())
	for x in [-1, 1]:
		for z in [-1, 1]:
			tube(root, 0.024, height - 0.025, Vector3(x * (width * 0.5 - 0.07), (height - 0.025) * 0.5, z * (depth * 0.5 - 0.07)), dark, Vector3.ZERO, 0.036)
	box(root, Vector3(width - 0.2, 0.12, depth - 0.16), Vector3(0, height - 0.085, 0), dark)
	box(root, Vector3(width * 0.32, 0.08, 0.012), Vector3(0, height - 0.085, depth * 0.5 - 0.075), wood())
	ball(root, 0.014, Vector3(0, height - 0.085, depth * 0.5 - 0.062), brass())
	return root

static func chair(tipped := false) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var w := wood(Color(0.75, 0.66, 0.58))
	box(body, Vector3(0.42, 0.04, 0.4), Vector3(0, 0.45, 0), w)
	for x in [-0.18, 0.18]:
		tube(body, 0.018, 0.45, Vector3(x, 0.225, 0.17), w)
		tube(body, 0.018, 0.95, Vector3(x, 0.475, -0.17), w)
	for y in [0.68, 0.8, 0.92]:
		box(body, Vector3(0.38, 0.045, 0.018), Vector3(0, y, -0.17), w)
	if tipped:
		body.rotation.x = PI / 2.0
		body.position = Vector3(0, 0.19, -0.3)
	return root

static func wardrobe() -> Node3D:
	var root := Node3D.new()
	var w := wood(Color(0.62, 0.52, 0.44))
	box(root, Vector3(0.9, 1.9, 0.04), Vector3(0, 0.99, -0.2), w)
	for x in [-0.45, 0.45]:
		box(root, Vector3(0.04, 1.9, 0.42), Vector3(x, 0.99, 0), w)
	for y in [0.06, 1.95]:
		box(root, Vector3(0.96, 0.06, 0.46), Vector3(0, y, 0), w)
	box(root, Vector3(0.43, 1.82, 0.03), Vector3(-0.22, 1.0, 0.21), wood(Color(0.7, 0.58, 0.48)))
	# One door hangs open onto darkness and old clothes.
	var hinge := Node3D.new()
	hinge.position = Vector3(0.44, 1.0, 0.21)
	hinge.rotation.y = 1.15
	root.add_child(hinge)
	box(hinge, Vector3(0.43, 1.82, 0.03), Vector3(-0.21, 0, 0), wood(Color(0.7, 0.58, 0.48)))
	ball(hinge, 0.02, Vector3(-0.38, 0, 0.03), brass())
	for i in 3:
		var x := 0.1 + i * 0.12
		bar(root, Vector3(x, 1.74, -0.02), Vector3(x, 1.62, -0.02), 0.006, iron())
		box(root, Vector3(0.09, 0.85 - i * 0.12, 0.24), Vector3(x, 1.2 + i * 0.06, -0.03), cloth(Color(0.32, 0.3, 0.28)))
	return root

static func shelf(seed: int) -> Node3D:
	var root := Node3D.new()
	var w := wood(Color(0.7, 0.6, 0.5))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for x in [-0.48, 0.48]:
		box(root, Vector3(0.04, 1.6, 0.28), Vector3(x, 0.8, 0), w)
	for y in [0.3, 0.75, 1.2, 1.58]:
		box(root, Vector3(1.0, 0.03, 0.28), Vector3(0, y, 0), w)
		if y > 1.5:
			continue
		var x := -0.42
		while x < 0.36:
			var kind := rng.randi_range(0, 3)
			if kind == 0:  # jar
				var glass := surface("", Color(0.22, 0.3, 0.24), 0.12, 0.3)
				tube(root, 0.045, 0.13, Vector3(x + 0.05, y + 0.08, 0), glass)
				tube(root, 0.032, 0.025, Vector3(x + 0.05, y + 0.155, 0), iron())
				x += 0.13
			elif kind == 1:  # row of books
				for i in rng.randi_range(2, 4):
					var tall := rng.randf_range(0.17, 0.27)
					var colour: Color = [Color(0.25, 0.07, 0.05), Color(0.08, 0.13, 0.1), Color(0.2, 0.15, 0.08), Color(0.07, 0.08, 0.14)][rng.randi_range(0, 3)]
					box(root, Vector3(0.035, tall, 0.19), Vector3(x + 0.02, y + tall * 0.5 + 0.015, 0), paint(colour), Vector3(0, 0, rng.randf_range(-0.08, 0.08)))
					x += 0.042
				x += 0.03
			elif kind == 2:  # tin box
				box(root, Vector3(0.16, 0.09, 0.18), Vector3(x + 0.08, y + 0.06, 0), iron(Color(0.8, 0.8, 0.75)), Vector3(0, rng.randf_range(-0.3, 0.3), 0))
				x += 0.2
			else:
				x += 0.14
	return root

static func bed() -> Node3D:
	var root := Node3D.new()
	var frame := iron(Color(0.7, 0.7, 0.72))
	for x in [-0.42, 0.42]:
		for z in [-0.92, 0.92]:
			tube(root, 0.022, 0.78 if z < 0 else 0.55, Vector3(x, 0.39 if z < 0 else 0.275, z), frame)
	for z in [-0.92, 0.92]:
		for y in [0.36, 0.52]:
			bar(root, Vector3(-0.42, y, z), Vector3(0.42, y, z), 0.016, frame)
	for i in range(-3, 4):
		bar(root, Vector3(i * 0.11, 0.36, -0.92), Vector3(i * 0.11, 0.74, -0.92), 0.008, frame)
	box(root, Vector3(0.84, 0.035, 1.82), Vector3(0, 0.3, 0), frame)
	box(root, Vector3(0.82, 0.14, 1.76), Vector3(0, 0.39, 0), cloth(Color(0.62, 0.56, 0.46)))
	box(root, Vector3(0.5, 0.09, 0.32), Vector3(0.02, 0.5, -0.66), cloth(Color(0.85, 0.82, 0.74)), Vector3(0, 0.2, 0))
	box(root, Vector3(0.88, 0.03, 0.95), Vector3(0.04, 0.475, 0.34), cloth(Color(0.36, 0.2, 0.18)), Vector3(0, -0.08, 0.02))
	box(root, Vector3(0.03, 0.26, 0.7), Vector3(0.45, 0.35, 0.3), cloth(Color(0.36, 0.2, 0.18)), Vector3(0, 0, 0.08))
	return root

## Furniture under a dust sheet; from the corner of the eye it looks like a person.
static func covered() -> Node3D:
	var root := Node3D.new()
	# Rings from the floor up: [height, half width, half depth, fold depth].
	var rings := [[0.01, 0.40, 0.34, 0.24], [0.22, 0.31, 0.27, 0.17], [0.5, 0.27, 0.23, 0.10],
		[0.72, 0.30, 0.21, 0.05], [0.93, 0.31, 0.17, 0.03], [1.03, 0.22, 0.14, 0.02],
		[1.09, 0.11, 0.11, 0.0], [1.2, 0.135, 0.14, 0.02], [1.31, 0.10, 0.11, 0.02], [1.37, 0.0, 0.0, 0.0]]
	var points: Array = []
	var around := 28
	for level in rings.size():
		var ring: Array = rings[level]
		var row: Array = []
		for i in around:
			var angle := i * TAU / around
			var fold: float = 1.0 + (sin(angle * 7.0 + level * 0.5) + 0.5 * sin(angle * 13.0 + 1.7)) * ring[3]
			row.append(Vector3(cos(angle) * ring[1] * fold, ring[0], sin(angle) * ring[2] * fold))
		points.append(row)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for level in rings.size() - 1:
		for i in around:
			var j := (i + 1) % around
			for corner in [points[level][i], points[level][j], points[level + 1][j], points[level][i], points[level + 1][j], points[level + 1][i]]:
				tool.add_vertex(corner)
	tool.index()
	tool.generate_normals()
	_part(root, tool.commit(), Vector3.ZERO, cloth(Color(0.82, 0.81, 0.76)))
	return root

static func trunk(size: Vector3) -> Node3D:
	var root := Node3D.new()
	box(root, Vector3(size.x, size.y * 0.66, size.z), Vector3(0, size.y * 0.33, 0), wood(Color(0.82, 0.62, 0.42)))
	var lid := tube(root, size.z * 0.5, size.x, Vector3(0, size.y * 0.66, 0), wood(Color(0.75, 0.55, 0.36)), Vector3(0, 0, PI / 2.0))
	lid.scale = Vector3((size.y * 0.34) / (size.z * 0.5), 1, 1)
	for x in [-0.36, 0.36]:
		box(root, Vector3(0.035, size.y * 0.68, size.z + 0.012), Vector3(x * size.x, size.y * 0.33, 0), iron())
		var band := tube(root, size.z * 0.508, 0.035, Vector3(x * size.x, size.y * 0.66, 0), iron(), Vector3(0, 0, PI / 2.0))
		band.scale = Vector3((size.y * 0.35) / (size.z * 0.508), 1, 1)
	box(root, Vector3(0.07, 0.08, 0.02), Vector3(0, size.y * 0.58, size.z * 0.5 + 0.008), brass())
	return root

static func suitcase() -> Node3D:
	var root := Node3D.new()
	var leather := surface("cloth", Color(0.34, 0.2, 0.11), 0.6)
	box(root, Vector3(0.52, 0.17, 0.34), Vector3(0, 0.09, 0), leather)
	box(root, Vector3(0.46, 0.15, 0.3), Vector3(0.02, 0.255, 0.01), surface("cloth", Color(0.24, 0.17, 0.12), 0.6), Vector3(0, 0.22, 0))
	for x in [-0.14, 0.14]:
		box(root, Vector3(0.028, 0.176, 0.346), Vector3(x, 0.09, 0), wood(Color(0.3, 0.2, 0.12)))
		box(root, Vector3(0.03, 0.02, 0.014), Vector3(x, 0.14, 0.176), brass())
	return root

static func bucket(water := false) -> Node3D:
	var root := Node3D.new()
	tube(root, 0.11, 0.24, Vector3(0, 0.12, 0), iron(Color(0.85, 0.85, 0.82)), Vector3.ZERO, 0.14)
	if water:
		tube(root, 0.13, 0.004, Vector3(0, 0.238, 0), surface("", Color(0.04, 0.06, 0.07), 0.05, 0.6))
	bar(root, Vector3(-0.135, 0.23, 0), Vector3(0, 0.34, 0), 0.006, iron())
	bar(root, Vector3(0.135, 0.23, 0), Vector3(0, 0.34, 0), 0.006, iron())
	return root

## A stopped wall clock; the hands show a few minutes to midnight.
static func clock() -> Node3D:
	var root := Node3D.new()
	tube(root, 0.19, 0.06, Vector3(0, 0, 0.03), wood(Color(0.55, 0.42, 0.32)), Vector3(PI / 2.0, 0, 0))
	tube(root, 0.15, 0.005, Vector3(0, 0, 0.063), surface("paper", Color(0.9, 0.86, 0.72), 0.9), Vector3(PI / 2.0, 0, 0))
	var ink := paint(Color(0.05, 0.04, 0.03))
	for i in 12:
		var angle := i * TAU / 12.0
		box(root, Vector3(0.008, 0.026, 0.002), Vector3(sin(angle) * 0.12, cos(angle) * 0.12, 0.067), ink, Vector3(0, 0, -angle))
	bar(root, Vector3(0, 0, 0.07), Vector3(-0.012, 0.076, 0.07), 0.006, ink)
	bar(root, Vector3(0, 0, 0.072), Vector3(-0.05, 0.1, 0.072), 0.004, ink)
	box(root, Vector3(0.1, 0.34, 0.05), Vector3(0, -0.34, 0.025), wood(Color(0.55, 0.42, 0.32)))
	bar(root, Vector3(0, -0.2, 0.055), Vector3(0.025, -0.42, 0.055), 0.004, brass())
	ball(root, 0.03, Vector3(0.027, -0.44, 0.055), brass(), Vector3(1, 1, 0.3))
	return root

static func portrait(index: int) -> Node3D:
	var root := Node3D.new()
	var w := wood(Color(0.42, 0.3, 0.2))
	for x in [-0.19, 0.19]:
		box(root, Vector3(0.04, 0.52, 0.035), Vector3(x, 0, 0.018), w)
	for y in [-0.245, 0.245]:
		box(root, Vector3(0.42, 0.04, 0.035), Vector3(0, y, 0.018), w)
	var key := "portrait|%d" % (index % 3)
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_texture = texture("portrait_%d" % (index % 3))
		material.roughness = 0.8
		_materials[key] = material
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.34, 0.45)
	_part(root, mesh, Vector3(0, 0, 0.012), _materials[key])
	return root

## Night window with its own cold moonlight.
static func window_frame() -> Node3D:
	var root := Node3D.new()
	var glass := decal("window", Vector2(0.72, 0.9), false)
	glass.position.z = 0.012
	root.add_child(glass)
	var w := wood(Color(0.5, 0.4, 0.3))
	for x in [-0.39, 0.39]:
		box(root, Vector3(0.07, 1.02, 0.06), Vector3(x, 0, 0.02), w)
	for y in [-0.48, 0.48]:
		box(root, Vector3(0.86, 0.07, 0.09), Vector3(0, y, 0.03), w)
	var light := OmniLight3D.new()
	light.name = "Moon"
	light.position = Vector3(0, 0.1, 0.45)
	light.light_color = Color(0.45, 0.6, 0.95)
	light.light_energy = 0.55
	light.omni_range = 3.6
	light.omni_attenuation = 1.3
	root.add_child(light)
	return root

## Hanging oil lamp. The origin is the ceiling hook.
static func hanging_lamp() -> Node3D:
	var root := Node3D.new()
	var swing := Node3D.new()
	swing.name = "Swing"
	root.add_child(swing)
	bar(swing, Vector3.ZERO, Vector3(0, -0.42, 0), 0.006, iron())
	tube(swing, 0.14, 0.09, Vector3(0, -0.47, 0), iron(), Vector3.ZERO, 0.03)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.72, 0.36)
	ball(swing, 0.045, Vector3(0, -0.53, 0), glow, Vector3(1, 1.25, 1)).name = "Bulb"
	var light := OmniLight3D.new()
	light.name = "Light"
	light.position = Vector3(0, -0.62, 0)
	light.light_color = Color(1.0, 0.66, 0.34)
	light.light_energy = 0.5
	light.omni_range = 6.0
	light.omni_attenuation = 1.2
	swing.add_child(light)
	return root

static func cobweb(size := 0.7) -> Node3D:
	# The picture's origin corner is its top-left; keep that corner at the root.
	var root := Node3D.new()
	var web := decal("cobweb", Vector2(size, size))
	web.position = Vector3(size * 0.5, -size * 0.5, 0)
	root.add_child(web)
	return root

## Wooden board with lettering, instead of words floating in the air.
static func signboard(text: String, font_size := 22) -> Node3D:
	var root := Node3D.new()
	var lines := text.split("\n")
	var longest := 0
	for line in lines:
		longest = maxi(longest, line.length())
	var width := longest * font_size * 0.00175 + 0.14
	var height := lines.size() * font_size * 0.0038 + 0.07
	box(root, Vector3(width, height, 0.025), Vector3(0, 0, -0.016), wood(Color(0.55, 0.44, 0.34)))
	for x in [-width * 0.5 + 0.025, width * 0.5 - 0.025]:
		ball(root, 0.009, Vector3(x, 0, -0.002), iron())
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size * 2
	label.pixel_size = 0.0015
	label.modulate = Color(0.88, 0.8, 0.6)
	label.outline_size = 6
	label.outline_modulate = Color(0.08, 0.05, 0.03)
	label.shaded = true
	label.position.z = 0.002
	root.add_child(label)
	return root

# --- documents ---------------------------------------------------------------

static func envelope() -> Node3D:
	var root := Node3D.new()
	var tone := surface("paper", Color(0.86, 0.74, 0.55), 1.0, 0.0, 3.0)
	box(root, Vector3(0.25, 0.008, 0.17), Vector3(-0.06, 0.004, 0.01), tone, Vector3(0, 0.35, 0))
	for side in [-1.0, 1.0]:
		box(root, Vector3(0.155, 0.002, 0.004), Vector3(-0.06 + side * 0.062, 0.0095, -0.012), wood(Color(0.55, 0.45, 0.35)), Vector3(0, 0.35 - side * 0.5, 0))
	tube(root, 0.022, 0.008, Vector3(-0.06, 0.012, 0.012), paint(Color(0.35, 0.02, 0.02)))
	sheet(root, Vector2(0.18, 0.25), Vector3(0.13, 0.006, -0.02), -0.25)
	scrawl(root, Vector3(0.12, 0.0075, -0.09), -0.25, 8, 0.12)
	return root

static func diary() -> Node3D:
	var root := Node3D.new()
	for i in 4:
		var at := Vector3(sin(i * 2.1) * 0.07, 0.004 + i * 0.0025, cos(i * 1.7) * 0.05)
		sheet(root, Vector2(0.17, 0.23), at, sin(i * 3.0) * 0.5, "paper_ledger")
		if i == 3:
			scrawl(root, at + Vector3(0, 0.001, -0.07), sin(i * 3.0) * 0.5, 7, 0.11)
	box(root, Vector3(0.09, 0.004, 0.11), Vector3(0.16, 0.013, 0.06), paint(Color(0.82, 0.78, 0.68)), Vector3(0, 0.4, 0))
	box(root, Vector3(0.07, 0.0045, 0.075), Vector3(0.16, 0.0133, 0.052), paint(Color(0.16, 0.12, 0.09)), Vector3(0, 0.4, 0))
	tube(root, 0.006, 0.17, Vector3(-0.17, 0.008, 0.03), wood(Color(0.25, 0.14, 0.08)), Vector3(PI / 2, 0.3, 0))
	return root

static func clipboard() -> Node3D:
	var root := Node3D.new()
	box(root, Vector3(0.24, 0.012, 0.33), Vector3(0, 0.006, 0), wood(Color(0.62, 0.47, 0.3)), Vector3(0, 0.18, 0))
	sheet(root, Vector2(0.2, 0.27), Vector3(0.002, 0.0135, 0.012), 0.18, "paper_ledger")
	scrawl(root, Vector3(-0.012, 0.0148, -0.07), 0.18, 9, 0.14)
	box(root, Vector3(0.1, 0.018, 0.035), Vector3(-0.028, 0.021, -0.145), iron(Color(1.2, 1.2, 1.2)), Vector3(0, 0.18, 0))
	return root

static func folder() -> Node3D:
	var root := Node3D.new()
	var card := surface("paper", Color(0.75, 0.55, 0.3), 1.0, 0.0, 3.0)
	box(root, Vector3(0.27, 0.008, 0.33), Vector3(0, 0.004, 0), card, Vector3(0, -0.12, 0))
	sheet(root, Vector2(0.23, 0.29), Vector3(0.012, 0.0095, 0.004), -0.06, "paper_file")
	scrawl(root, Vector3(0.01, 0.011, -0.09), -0.06, 8, 0.15)
	box(root, Vector3(0.1, 0.009, 0.035), Vector3(-0.05, 0.006, -0.178), card, Vector3(0, -0.12, 0))
	box(root, Vector3(0.28, 0.002, 0.016), Vector3(0.001, 0.0115, 0.08), paint(Color(0.4, 0.05, 0.04)), Vector3(0, -0.12, 0))
	return root

# --- industrial pieces (chapter 2) -----------------------------------------

static func valve_wheel(radius := 0.13) -> Node3D:
	var root := Node3D.new()
	var red := surface("rust", Color(1.5, 0.28, 0.2), 0.5, 0.3)
	var rim := TorusMesh.new()
	rim.inner_radius = radius * 0.8
	rim.outer_radius = radius
	rim.rings = 28
	rim.ring_segments = 8
	_part(root, rim, Vector3.ZERO, red)
	for i in 3:
		var angle := i * PI / 3.0
		bar(root, Vector3(cos(angle), 0, sin(angle)) * radius * 0.85, Vector3(cos(angle), 0, sin(angle)) * -radius * 0.85, radius * 0.07, red)
	tube(root, radius * 0.22, radius * 0.4, Vector3.ZERO, iron())
	ball(root, radius * 0.12, Vector3(0, radius * 0.22, 0), brass())
	return root

static func gauge() -> Node3D:
	var root := Node3D.new()
	tube(root, 0.085, 0.05, Vector3(0, 0, 0.025), iron(), Vector3(PI / 2.0, 0, 0))
	tube(root, 0.068, 0.006, Vector3(0, 0, 0.052), surface("paper", Color(0.95, 0.93, 0.85), 0.6), Vector3(PI / 2.0, 0, 0))
	for i in 9:
		var angle := -2.2 + i * 0.55
		box(root, Vector3(0.004, 0.013, 0.002), Vector3(sin(angle) * 0.053, cos(angle) * 0.053, 0.056), paint(Color(0.05, 0.05, 0.05) if i < 7 else Color(0.5, 0.05, 0.03)), Vector3(0, 0, -angle))
	bar(root, Vector3(0, 0, 0.059), Vector3(-0.038, 0.032, 0.059), 0.003, paint(Color(0.45, 0.04, 0.02)))
	ball(root, 0.008, Vector3(0, 0, 0.06), brass())
	return root

static func barrel() -> Node3D:
	var root := Node3D.new()
	tube(root, 0.27, 0.72, Vector3(0, 0.36, 0), iron(Color(0.6, 0.85, 0.8)))
	for y in [0.06, 0.25, 0.48, 0.68]:
		tube(root, 0.282, 0.035, Vector3(0, y, 0), iron())
	tube(root, 0.255, 0.01, Vector3(0, 0.722, 0), iron(Color(0.7, 0.7, 0.7)))
	tube(root, 0.04, 0.025, Vector3(0.12, 0.735, 0.05), iron())
	return root

static func filing_cabinet(open_drawer := true) -> Node3D:
	var root := Node3D.new()
	var steel := iron(Color(0.82, 0.9, 0.86))
	box(root, Vector3(0.52, 0.7, 0.55), Vector3(0, 0.35, 0), steel)
	for i in 2:
		var y := 0.52 - i * 0.31
		var z := 0.285 + (0.16 if open_drawer and i == 1 else 0.0)
		box(root, Vector3(0.46, 0.27, 0.02), Vector3(0, y, z), iron(Color(0.95, 1.0, 0.95)))
		box(root, Vector3(0.14, 0.022, 0.025), Vector3(0, y + 0.03, z + 0.022), brass())
		box(root, Vector3(0.1, 0.045, 0.004), Vector3(0, y + 0.085, z + 0.012), surface("paper", Color.WHITE))
		if open_drawer and i == 1:
			box(root, Vector3(0.44, 0.14, 0.18), Vector3(0, y - 0.05, z - 0.1), steel)
			for n in 4:
				box(root, Vector3(0.38, 0.19, 0.012), Vector3(0, y + 0.02, z - 0.03 - n * 0.038), surface("paper", Color(0.85, 0.75, 0.55)), Vector3(0.12 * (n % 2), 0, 0))
	return root

static func trolley() -> Node3D:
	var root := Node3D.new()
	var steel := iron(Color(1.15, 1.2, 1.2))
	for y in [0.28, 0.72]:
		box(root, Vector3(0.66, 0.025, 0.44), Vector3(0, y, 0), steel)
	for x in [-0.31, 0.31]:
		for z in [-0.2, 0.2]:
			tube(root, 0.014, 0.72, Vector3(x, 0.4, z), steel)
			ball(root, 0.035, Vector3(x, 0.035, z), paint(Color(0.03, 0.03, 0.03)))
	bar(root, Vector3(-0.31, 0.82, -0.2), Vector3(-0.31, 0.82, 0.2), 0.014, steel)
	tube(root, 0.05, 0.11, Vector3(0.18, 0.345, 0.05), surface("", Color(0.3, 0.16, 0.08), 0.15, 0.3))
	box(root, Vector3(0.2, 0.06, 0.16), Vector3(-0.14, 0.32, -0.04), cloth(Color(0.9, 0.88, 0.82)))
	return root

static func workbench() -> Node3D:
	var root := table(0.95, 0.72, 0.6)
	var steel := iron()
	bar(root, Vector3(-0.34, 0.755, -0.12), Vector3(-0.08, 0.755, -0.18), 0.012, steel)
	box(root, Vector3(0.09, 0.035, 0.045), Vector3(-0.35, 0.765, -0.11), steel, Vector3(0, 0.25, 0))
	tube(root, 0.06, 0.09, Vector3(0.34, 0.77, -0.15), iron(Color(0.7, 0.8, 1.0)))
	box(root, Vector3(0.2, 0.012, 0.035), Vector3(0.14, 0.735, 0.18), steel, Vector3(0, -0.5, 0))
	return root

static func iron_gate(width: float, height: float) -> Node3D:
	var root := Node3D.new()
	var steel := iron(Color(0.8, 0.8, 0.8))
	var bars := int(width / 0.16)
	for i in bars:
		var x := -width * 0.5 + 0.08 + i * (width - 0.16) / (bars - 1)
		tube(root, 0.018, height, Vector3(x, height * 0.5, 0), steel)
		tube(root, 0.0, 0.08, Vector3(x, height + 0.04, 0), steel, Vector3.ZERO, 0.0)
		tube(root, 0.028, 0.08, Vector3(x, height + 0.03, 0), steel, Vector3.ZERO, 0.002)
	for y in [0.12, 1.05, height - 0.16]:
		box(root, Vector3(width, 0.06, 0.05), Vector3(0, y, 0), steel)
	box(root, Vector3(0.18, 0.22, 0.09), Vector3(0.12, 1.12, 0), iron(Color(1.2, 1.1, 0.9)))
	for side in [-0.055, 0.055]:
		ball(root, 0.014, Vector3(0.12, 1.14, side), paint(Color(0.55, 0.05, 0.03)))
		for n in 5:
			var link := TorusMesh.new()
			link.inner_radius = 0.018
			link.outer_radius = 0.03
			link.rings = 10
			link.ring_segments = 6
			_part(root, link, Vector3(-0.02 - n * 0.045, 1.04 - sin(n * 0.8) * 0.07, side), steel, Vector3(PI / 2 if n % 2 else 0.0, 0, 0.3))
	return root

## Electrical panel with breaker levers and a dead indicator lamp.
static func fuse_panel() -> Node3D:
	var root := Node3D.new()
	box(root, Vector3(0.5, 0.65, 0.12), Vector3(0, 0, 0.06), iron(Color(0.75, 0.85, 0.8)))
	box(root, Vector3(0.44, 0.59, 0.015), Vector3(0, 0, 0.125), iron(Color(0.55, 0.6, 0.58)))
	var black := paint(Color(0.04, 0.04, 0.04))
	for row in 2:
		for i in 4:
			var at := Vector3(-0.15 + i * 0.1, 0.08 - row * 0.2, 0.14)
			box(root, Vector3(0.055, 0.11, 0.02), at, black)
			box(root, Vector3(0.03, 0.035, 0.035), at + Vector3(0, 0.025 if (row + i) % 3 else -0.025, 0.018), paint(Color(0.6, 0.55, 0.45)))
	tube(root, 0.028, 0.03, Vector3(0.13, 0.23, 0.14), paint(Color(0.4, 0.04, 0.02)), Vector3(PI / 2, 0, 0))
	box(root, Vector3(0.16, 0.06, 0.006), Vector3(-0.09, 0.23, 0.135), surface("paper", Color.WHITE))
	tube(root, 0.022, 0.18, Vector3(-0.14, 0.41, 0.05), black)
	tube(root, 0.022, 0.18, Vector3(0.1, 0.41, 0.05), black)
	return root

static func fuse() -> Node3D:
	var root := Node3D.new()
	box(root, Vector3(0.24, 0.035, 0.14), Vector3(0, 0.018, 0), surface("paper", Color(0.6, 0.45, 0.28), 1.0, 0.0, 3.0))
	tube(root, 0.03, 0.14, Vector3(0, 0.064, 0), surface("", Color(0.92, 0.9, 0.82), 0.3), Vector3(0, 0, PI / 2))
	for x in [-0.075, 0.075]:
		tube(root, 0.035, 0.035, Vector3(x, 0.064, 0), brass(), Vector3(0, 0, PI / 2))
	return root

## Metal service stairs along a path of floor points (flat runs become landings).
static func stairs(points: Array, width := 0.82) -> Node3D:
	var root := Node3D.new()
	var tread := iron(Color(1.25, 1.2, 1.15))
	var frame := iron(Color(0.85, 0.82, 0.8))
	var rail := surface("rust", Color(1.6, 1.15, 0.3), 0.55, 0.3)
	for index in points.size() - 1:
		var a: Vector3 = points[index]
		var b: Vector3 = points[index + 1]
		var run := Vector3(b.x - a.x, 0, b.z - a.z)
		var yaw := atan2(run.x, run.z)
		var side := Vector3(run.z, 0, -run.x).normalized() * width * 0.5
		var rise := b.y - a.y
		if absf(rise) < 0.02:
			box(root, Vector3(width, 0.035, run.length()), (a + b) * 0.5 - Vector3(0, 0.018, 0), tread, Vector3(0, yaw, 0))
		else:
			var steps := maxi(2, roundi(absf(rise) / 0.19))
			for n in steps:
				# The top of each tread sits on the walking line.
				var t := (n + 0.5) / float(steps)
				var at: Vector3 = a.lerp(b, t)
				box(root, Vector3(width, 0.032, run.length() / steps + 0.045), at - Vector3(0, 0.016, 0), tread, Vector3(0, yaw, 0))
				box(root, Vector3(width, 0.03, 0.014), at + Vector3(0, -0.004, 0) - run.normalized() * signf(rise) * (run.length() / steps * 0.5 + 0.02), rail, Vector3(0, yaw, 0))
		for offset in [side, -side]:
			var drop := Vector3(0, -0.07, 0)
			bar(root, a + offset + drop, b + offset + drop, 0.032, frame)
			bar(root, a + offset + Vector3(0, 0.92, 0), b + offset + Vector3(0, 0.92, 0), 0.022, rail)
			bar(root, a + offset + Vector3(0, 0.5, 0), b + offset + Vector3(0, 0.5, 0), 0.012, frame)
			for n in 3:
				var at: Vector3 = a.lerp(b, n / 2.0) + offset
				bar(root, at - Vector3(0, 0.07, 0), at + Vector3(0, 0.92, 0), 0.016, frame)
		# Legs carry the high end down to the floor below.
		var low := minf(points[0].y, points[points.size() - 1].y)
		for end in [a, b]:
			if end.y - low > 0.5:
				for offset in [side, -side]:
					bar(root, end + offset - Vector3(0, 0.05, 0), Vector3(end.x, low, end.z) + offset, 0.026, frame)
				bar(root, Vector3(end.x, low + 0.2, end.z) + side, end - side - Vector3(0, 0.2, 0), 0.012, frame)
	return root
