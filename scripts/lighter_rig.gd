## Moving parts of the lighter (lid, striker wheel, sparks) and the thumb that drives them.
extends Node

signal part_moved(kind: String)

const Grip = preload("res://scripts/hand_grip.gd")
const Lighter = preload("res://scripts/lighter_state.gd")
const HINGE := Vector3(0.0201, 0.0374, 0.0)
const WHEEL := Vector3(-0.013, 0.0452, 0.0)
const CLOSED_ANGLE := 135.0 * PI / 180.0
## Top of the wick, centred in the perforated chimney and peeking over its rim.
const WICK_TIP := Vector3(-0.001, 0.0555, 0.0)
## How much of the wick end burns: the flame starts this far down the cord.
const WICK_BURN := 0.0095
const WICK_BASE := 0.0385

var lid: Node3D
var wheel: Node3D
var sparks: CPUParticles3D
var skeleton: Skeleton3D
var thumb_bones: PackedInt32Array = []
var thumb_pose: Array = []
var lid_open := 0.0
var wheel_speed := 0.0
var since_strike := 10.0
var keep_open := 0.0

func setup(model: Node3D, hand_skeleton: Skeleton3D) -> void:
	lid = _pivot(model, "LighterTop_Lighter_MTL_0", HINGE)
	wheel = _pivot(model, "LighterWheel_Lighter_MTL_0", WHEEL)
	skeleton = hand_skeleton
	if skeleton != null:
		for index in 3:
			thumb_bones.append(skeleton.find_bone("thumb_0%d_r" % (index + 1)))
		thumb_pose = Grip.THUMB.rest.duplicate()
	_polish(model)
	_add_wick(model)
	sparks = _make_sparks()
	sparks.position = WHEEL + Vector3(0.002, 0.002, 0)
	model.add_child(sparks)
	_apply_lid()

func _pivot(model: Node3D, part: String, origin: Vector3) -> Node3D:
	var mesh: Node3D = model.get_node_or_null(part)
	var pivot := Node3D.new()
	pivot.name = part.get_slice("_", 0) + "Pivot"
	pivot.position = origin
	model.add_child(pivot)
	if mesh != null:
		var placed := mesh.transform
		model.remove_child(mesh)
		pivot.add_child(mesh)
		mesh.transform = Transform3D(Basis.IDENTITY, -origin) * placed
	return pivot

## The imported model has no wick, and its anchor sat on the flint tube under the
## striker wheel, so the flame burned beside the chimney.
func _add_wick(model: Node3D) -> void:
	# The flame wraps the charred end rather than sitting on top of it.
	model.get_node("WickAnchor").position = _wick_point(1.0) - Vector3(0, WICK_BURN, 0)
	var wick := MeshInstance3D.new()
	wick.name = "Wick"
	wick.mesh = _braided_cotton()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	material.metallic_specular = 0.1
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	wick.material_override = material
	wick.layers = 2
	wick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(wick)

## Centre line of the wick: a soft cord that leans a little, not a straight stick.
func _wick_point(t: float) -> Vector3:
	return Vector3(WICK_TIP.x + sin(t * 2.6) * 0.0007 - 0.0002, lerpf(WICK_BASE, WICK_TIP.y, t), sin(t * 4.1) * 0.00035)

func _cotton_colour(t: float, ridge: float) -> Color:
	var cotton := Color(0.36, 0.28, 0.19).lerp(Color(0.90, 0.84, 0.71), ridge)
	# Scorching creeps down from the tip: tan, then brown, then soft charcoal.
	cotton = cotton.lerp(Color(0.50, 0.30, 0.14), smoothstep(0.55, 0.78, t))
	return cotton.lerp(Color(0.10, 0.07, 0.055).lerp(Color(0.22, 0.15, 0.11), ridge), smoothstep(0.74, 0.93, t))

## Plaited strands in little V shapes, rounded and frayed at the top.
func _braided_cotton() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	var rows := 90
	var around := 36
	for row in rows + 1:
		var t := float(row) / rows
		var centre := _wick_point(t)
		var radius := 0.00165 * (1.0 - 0.6 * smoothstep(0.86, 1.0, t)) * (1.0 - smoothstep(0.985, 1.0, t))
		for side in around:
			var angle := TAU * side / around
			# Three braided columns around the cord; each stitch bends into a V.
			var column := fposmod(float(side) / around * 3.0, 1.0)
			var strand := absf(sin((t * 11.0 + absf(column - 0.5) * 1.7) * PI))
			var seam := smoothstep(0.0, 0.14, minf(column, 1.0 - column))
			var fuzz := sin(side * 12.9 + row * 78.2) * 0.03
			var bulge := 0.74 + 0.34 * sqrt(strand) * (0.55 + 0.45 * seam) + fuzz
			tool.set_color(_cotton_colour(t, smoothstep(0.1, 0.75, strand) * seam))
			tool.add_vertex(centre + Vector3(cos(angle), 0, sin(angle)) * radius * bulge)
	for row in rows:
		for side in around:
			var here := row * around + side
			var next := row * around + (side + 1) % around
			for index in [here, here + around, next, next, here + around, next + around]:
				tool.add_index(index)
	# A few loose fibres soften the outline.
	var first := (rows + 1) * around
	for i in 22:
		var t := 0.35 + 0.62 * fposmod(i * 0.618, 1.0)
		var angle := i * 2.399
		var out := Vector3(cos(angle), 0, sin(angle))
		var root := _wick_point(t) + out * 0.0015 * (1.0 - 0.5 * smoothstep(0.86, 1.0, t))
		var tip := root + out * (0.0007 + 0.0005 * fposmod(i * 0.37, 1.0)) + Vector3(0, 0.0006, 0)
		var width := out.cross(Vector3.UP) * 0.00009
		for vertex in [root - width, root + width, tip]:
			tool.set_color(_cotton_colour(t, 1.0))
			tool.add_vertex(vertex)
			tool.add_index(first)
			first += 1
	tool.generate_normals()
	return tool.commit()

## A little sheen lets the flame pick out the edges of the black case.
func _polish(model: Node) -> void:
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var material := mesh.get_active_material(0).duplicate() as BaseMaterial3D
		material.roughness_texture = null
		material.roughness = 0.34
		material.metallic_texture = null
		material.metallic = 0.25
		mesh.set_surface_override_material(0, material)

func _make_sparks() -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.name = "Sparks"
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = 22
	particles.lifetime = 0.16
	particles.local_coords = true
	particles.direction = Vector3(0.7, 1.0, 0.0)
	particles.spread = 40.0
	particles.initial_velocity_min = 0.18
	particles.initial_velocity_max = 0.45
	particles.gravity = Vector3(0, -1.6, 0)
	particles.scale_amount_min = 0.4
	particles.scale_amount_max = 1.0
	var dot := QuadMesh.new()
	dot.size = Vector2(0.0016, 0.0016)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glow.billboard_keep_scale = true
	glow.albedo_color = Color(1.0, 0.78, 0.35)
	dot.material = glow
	particles.mesh = dot
	particles.layers = 2
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles

func strike() -> void:
	since_strike = 0.0
	wheel_speed = 38.0
	part_moved.emit("flint")
	sparks.restart()
	sparks.emitting = true

## Called every frame with the simulation state; never changes it.
func advance(delta: float, state: int, progress: float, holding: bool) -> void:
	since_strike += delta
	var igniting := state == Lighter.State.IGNITING
	var lit := state == Lighter.State.LIT
	if lit or (igniting and progress > 0.2) or (since_strike < 0.3):
		keep_open = 1.1 if not lit else 0.0
	else:
		# A released or failed attempt leaves the cap open for a moment.
		keep_open = maxf(0.0, keep_open - delta)
	if state == Lighter.State.COOLING:
		keep_open = 0.0
	var opening := lit or since_strike < 0.3 or (igniting and progress > 0.2) or keep_open > 0.0
	var closing := lid_open > 0.02 and not opening
	var before := lid_open
	lid_open = move_toward(lid_open, 1.0 if opening else 0.0, delta * (11.0 if opening else 8.0))
	if before < 0.25 and lid_open >= 0.25:
		part_moved.emit("lid_open")
	elif before > 0.06 and lid_open <= 0.06:
		part_moved.emit("lid_close")
	_apply_lid()
	wheel.rotate_z(-wheel_speed * delta)
	wheel_speed = move_toward(wheel_speed, 0.0, delta * 220.0)
	if skeleton == null:
		return
	var target: Array = Grip.THUMB.rest
	var rate := 14.0
	if since_strike < 0.16:
		target = Grip.THUMB.struck
		rate = 40.0
	elif igniting:
		if progress < 0.3:
			target = Grip.THUMB.lid
		else:
			target = Grip.THUMB.wheel
	elif closing or (lid_open > 0.02 and lid_open < 0.98):
		target = Grip.THUMB.lid
	var weight := 1.0 - exp(-rate * delta)
	for index in 3:
		var pose: Quaternion = thumb_pose[index]
		thumb_pose[index] = pose.slerp(target[index], weight)
		skeleton.set_bone_pose_rotation(thumb_bones[index], thumb_pose[index])

func _apply_lid() -> void:
	lid.rotation.z = CLOSED_ANGLE * (1.0 - lid_open)
