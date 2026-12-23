## Moving parts of the lighter (lid, striker wheel, sparks) and the thumb that drives them.
extends Node

const Grip = preload("res://scripts/hand_grip.gd")
const Lighter = preload("res://scripts/lighter_state.gd")
const HINGE := Vector3(0.0201, 0.0374, 0.0)
const WHEEL := Vector3(-0.013, 0.0452, 0.0)
const CLOSED_ANGLE := 135.0 * PI / 180.0
## Top of the wick, centred inside the perforated chimney and just below its rim.
const WICK_TIP := Vector3(-0.001, 0.0505, 0.0)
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
	model.get_node("WickAnchor").position = WICK_TIP
	var length := WICK_TIP.y - WICK_BASE
	for part in [[0.0, length - 0.002, Color(0.72, 0.66, 0.52)], [length - 0.002, length, Color(0.05, 0.035, 0.03)]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0012
		mesh.bottom_radius = 0.0012
		mesh.height = part[1] - part[0]
		mesh.radial_segments = 8
		mesh.rings = 1
		var material := StandardMaterial3D.new()
		material.albedo_color = part[2]
		material.roughness = 1.0
		var strand := MeshInstance3D.new()
		strand.name = "Wick"
		strand.mesh = mesh
		strand.material_override = material
		strand.position = Vector3(WICK_TIP.x, WICK_BASE + (part[0] + part[1]) * 0.5, WICK_TIP.z)
		strand.layers = 2
		strand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(strand)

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
	lid_open = move_toward(lid_open, 1.0 if opening else 0.0, delta * (11.0 if opening else 8.0))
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
