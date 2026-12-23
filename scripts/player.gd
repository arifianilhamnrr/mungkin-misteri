extends CharacterBody3D

signal interaction_requested
signal pause_requested
signal message_requested(text: String)
signal haptic_requested(pattern: String)
## Every frame while the thumb is on the wheel; 0 to 1 until the strike.
signal striking(progress: float, delta: float)
signal rescued

const Lighter = preload("res://scripts/lighter_state.gd")
const SFX = preload("res://scripts/sfx.gd")
const Grip = preload("res://scripts/hand_grip.gd")
const Flame = preload("res://scripts/flame.gd")
const LighterRig = preload("res://scripts/lighter_rig.gd")
var audio
const STEADY_SPEED := 1.25
const ANALOG_MAX_SPEED := 2.65
const FAST_SPEED := 3.3
const MOUSE_SENSITIVITY := 0.0022
const STICK_LOOK_SPEED := 2.1
const JUMP_SPEED := 4.0
## Low obstacles are simply stepped over; higher ones up to CLIMB_HEIGHT need a jump.
const STEP_HEIGHT := 0.36
const CLIMB_HEIGHT := 1.45
const CLIMB_SECONDS := 0.5
const EYE_HEIGHT := 1.61
## Hand and lighter are drawn at this share of their distance: always in front of a wall.
const HELD_DEPTH := 0.2

# Posisi & rotasi genggaman (tangan + korek) relatif terhadap view_rig.
const LIGHTER_HOLD_POS := Grip.HOLD_POS
const LIGHTER_HOLD_ROT_DEG := Grip.HOLD_ROT_DEG
const ENABLE_GRIP_TUNER := true # Ubah ke false setelah posisi pas

var climb_from := Vector3.ZERO
var climb_to := Vector3.ZERO
var climb_elapsed := -1.0
var airborne := 0.0
## How far the eyes still have to catch up with a step the feet already made.
var step_lag := 0.0
## Recent footholds, for getting out of a gap nobody foresaw.
var trail: Array[Vector3] = []
var stuck_seconds := 0.0
var wall_fold := 0.0
var stuck_spot := Vector2.INF
var tried: Dictionary = {}
var lighter = Lighter.new()
var camera: Camera3D
var flame_light: OmniLight3D
var flame_visual: MeshInstance3D
var held_lighter: Node3D
var grip_root: Node3D
var lighter_rig
var touch_move := Vector2.ZERO
var touch_look := Vector2.ZERO
var analog_movement := false
var input_enabled := false
var horizontal_speed := 0.0
var elapsed := 0.0
var view_rig: Node3D
var right_hand: Node3D
var left_hand: Node3D
var hand_fill: OmniLight3D
var touch_sprinting := false
var touch_lighter_held := false
var block_hold_until_release := false
var spark_time := 0.0
var reach_elapsed := -1.0
var reach_offset := Vector3.ZERO
var reach_contact: Callable
var reach_contact_done := false
var left_hand_blend := 0.0
var wick_anchor: Marker3D
var uses_military := false
## Camera shock from slams and lunges, 1 = strongest; fades by itself.
var jolt := 0.0

func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.27
	capsule.height = 1.72
	shape.shape = capsule
	shape.position.y = 0.86
	add_child(shape)
	# Slide off corners and door posts even when walking almost straight into them.
	wall_min_slide_angle = 0.0
	camera = Camera3D.new()
	camera.name = "FirstPersonCamera"
	camera.position.y = 1.61
	camera.fov = 72.0
	camera.near = 0.018
	camera.far = 45.0
	camera.rotation.x = -0.12
	add_child(camera)
	camera.make_current()
	_build_viewmodel()
	audio = SFX.new()
	add_child(audio)
	lighter.strike.connect(audio.play_lighter)
	lighter.strike.connect(func(_failed: bool): lighter_rig.strike())
	lighter_rig.part_moved.connect(audio.play_lighter_part)
	lighter.ignited.connect(func(): audio.play_lighter_part("flame_on"))
	lighter.extinguished.connect(func(_reason: String): audio.play_lighter_part("flame_out"))
	lighter.extinguished.connect(_on_extinguished)
	lighter.strike.connect(_on_strike)
	lighter.ignited.connect(func(): haptic_requested.emit("ignite"))

func _build_viewmodel() -> void:
	view_rig = Node3D.new()
	camera.add_child(view_rig)
	uses_military = ResourceLoader.exists("res://assets/runtime/military_right.scn") and ResourceLoader.exists("res://assets/runtime/military_left.scn")
	right_hand = load("res://assets/runtime/military_right.scn" if uses_military else "res://assets/runtime/hand_right.scn").instantiate()
	right_hand.name = "MilitaryRightHand"
	left_hand = load("res://assets/runtime/military_left.scn" if uses_military else "res://assets/runtime/hand_left.scn").instantiate()
	left_hand.name = "MilitaryLeftHand"
	view_rig.add_child(left_hand)
	if uses_military:
		_soften_skin(left_hand)
	# Hand and lighter share one root, so moving it never breaks the grip.
	grip_root = Node3D.new()
	grip_root.name = "GripRoot"
	grip_root.position = LIGHTER_HOLD_POS
	grip_root.rotation_degrees = LIGHTER_HOLD_ROT_DEG
	view_rig.add_child(grip_root)
	grip_root.add_child(right_hand)
	if uses_military:
		_soften_skin(right_hand)
	held_lighter = Node3D.new()
	held_lighter.name = "HeldLighter"
	grip_root.add_child(held_lighter)
	var skeleton: Skeleton3D = null
	if uses_military:
		right_hand.transform = Grip.HAND_IN_LIGHTER
		skeleton = _find_skeleton(right_hand)
		for bone_name in Grip.BONES:
			var bone := skeleton.find_bone(bone_name)
			var pose: Array = Grip.BONES[bone_name]
			skeleton.set_bone_pose_position(bone, pose[0])
			skeleton.set_bone_pose_rotation(bone, pose[1])
			skeleton.set_bone_pose_scale(bone, pose[2])
	else:
		right_hand.transform = grip_root.transform.affine_inverse() * Transform3D(
			Basis.from_euler(Vector3(-0.55, -0.2, -0.2)), Vector3(0.21, -0.31, -0.46))
		left_hand.rotation = Vector3(-0.55, 0.15, -0.5)
	var model: Node3D = load("res://assets/runtime/lighter.scn").instantiate()
	held_lighter.add_child(model)
	wick_anchor = model.get_node("WickAnchor")
	lighter_rig = LighterRig.new()
	add_child(lighter_rig)
	lighter_rig.setup(model, skeleton)
	# Bind the case to the wrist rig so changes to the hand pose carry the prop.
	if skeleton != null:
		var bone_idx := skeleton.find_bone("hand_r")
		var grip := BoneAttachment3D.new()
		grip.name = "LighterGrip"
		grip.bone_name = "hand_r"
		grip.bone_idx = bone_idx
		skeleton.add_child(grip)
		skeleton.force_update_all_bone_transforms()
		grip.global_transform = skeleton.global_transform * skeleton.get_bone_global_pose(bone_idx)
		held_lighter.reparent(grip, true)
	_set_viewmodel_layers(view_rig)
	_keep_in_front(view_rig)
	flame_visual = Flame.create(0.034, 0.013)
	flame_visual.material_override.set_shader_parameter("held", HELD_DEPTH)
	flame_visual.layers = 2
	flame_visual.material_override.set_shader_parameter("hollow", 0.88)
	wick_anchor.add_child(flame_visual)
	flame_light = OmniLight3D.new()
	flame_light.name = "LighterLight"
	flame_light.light_color = Color(1.0, 0.60, 0.32)
	flame_light.light_cull_mask = 1
	flame_light.omni_range = 4.6
	flame_light.omni_attenuation = 1.35
	flame_light.light_energy = 1.05
	flame_light.shadow_enabled = true
	flame_light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	flame_light.shadow_bias = 0.025
	flame_light.shadow_normal_bias = 0.08
	# Skin and walls bounce some light back, so shadows are deep but not ink.
	flame_light.shadow_opacity = 0.8
	camera.add_child(flame_light)
	hand_fill = OmniLight3D.new()
	hand_fill.light_cull_mask = 2
	hand_fill.name = "HandLight"
	hand_fill.light_color = Color(1.0, 0.66, 0.40)
	hand_fill.omni_range = 0.7
	hand_fill.omni_attenuation = 0.25
	hand_fill.light_energy = 0.008
	camera.add_child(hand_fill)
	view_rig.visible = false
	flame_visual.visible = false
	flame_light.visible = false

## The skin normal map is far too deep for this renderer and reads as lumps and
## dark blotches on the palm; keep only a hint of it.
func _soften_skin(hand: Node) -> void:
	for mesh in hand.find_children("*", "MeshInstance3D", true, false):
		var skin := mesh.get_active_material(0).duplicate() as BaseMaterial3D
		skin.normal_scale = 0.3
		mesh.set_surface_override_material(0, skin)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _set_viewmodel_layers(node: Node) -> void:
	if node is MeshInstance3D:
		node.layers = 2
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_set_viewmodel_layers(child)

func _keep_in_front(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		for surface in node.mesh.get_surface_count():
			var material: Material = node.get_active_material(surface)
			if material is BaseMaterial3D:
				# A copy: the same lighter also lies on a table in the world.
				material = material.duplicate()
				material.use_z_clip_scale = true
				material.z_clip_scale = HELD_DEPTH
				node.set_surface_override_material(surface, material)
	for child in node.get_children():
		_keep_in_front(child)

## Facing a wall, the arm folds back a little, as anyone would do with a flame.
func _fold_arm(delta: float) -> void:
	var from := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * 0.95, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var near := clampf(1.0 - (from.distance_to(hit.position) - 0.25) / 0.6, 0.0, 1.0) if hit else 0.0
	wall_fold = lerpf(wall_fold, near, minf(delta * 7.0, 1.0))

func _process(delta: float) -> void:
	if not (ENABLE_GRIP_TUNER and OS.is_debug_build() and grip_root != null and view_rig != null and view_rig.visible and input_enabled):
		return
	# Tune in the same camera-relative space used by the saved constants.
	var pose := view_rig.global_transform.affine_inverse() * grip_root.global_transform
	var rotation_deg := pose.basis.get_euler() * (180.0 / PI)
	var step := 0.04 * delta
	var rot_step := 45.0 * delta
	var rot_mode := Input.is_key_pressed(KEY_SHIFT)
	if not rot_mode:
		if Input.is_key_pressed(KEY_J): pose.origin.x -= step
		if Input.is_key_pressed(KEY_L): pose.origin.x += step
		if Input.is_key_pressed(KEY_I): pose.origin.y += step
		if Input.is_key_pressed(KEY_K): pose.origin.y -= step
		if Input.is_key_pressed(KEY_U): pose.origin.z -= step
		if Input.is_key_pressed(KEY_O): pose.origin.z += step
	else:
		if Input.is_key_pressed(KEY_I): rotation_deg.x += rot_step
		if Input.is_key_pressed(KEY_K): rotation_deg.x -= rot_step
		if Input.is_key_pressed(KEY_J): rotation_deg.y += rot_step
		if Input.is_key_pressed(KEY_L): rotation_deg.y -= rot_step
		if Input.is_key_pressed(KEY_U): rotation_deg.z += rot_step
		if Input.is_key_pressed(KEY_O): rotation_deg.z -= rot_step
	pose.basis = Basis.from_euler(rotation_deg * (PI / 180.0))
	grip_root.global_transform = view_rig.global_transform * pose

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game"):
		return
	if ENABLE_GRIP_TUNER and OS.is_debug_build() and grip_root != null and view_rig != null and view_rig.visible and input_enabled:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P:
			var local_to_rig := view_rig.global_transform.affine_inverse() * grip_root.global_transform
			print("LIGHTER_HOLD_POS := ", local_to_rig.origin)
			print("LIGHTER_HOLD_ROT_DEG := ", local_to_rig.basis.get_euler() * (180.0 / PI))
	if event.is_action_pressed("interact"):
		interaction_requested.emit()
	if not input_enabled:
		return
	if event.is_action_pressed("jump"):
		jump()
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * MOUSE_SENSITIVITY, -1.35, 1.35)
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] and absf(event.axis_value) > 0.18:
		analog_movement = true
	elif event is InputEventKey and event.pressed:
		analog_movement = false

func cancel_actions() -> void:
	touch_sprinting = false
	touch_lighter_held = false
	lighter.set_holding(false)
	block_hold_until_release = Input.is_action_pressed("lighter")
	reach_elapsed = -1.0
	reach_contact = Callable()

func _sample_lighter_input() -> void:
	var held := Input.is_action_pressed("lighter") or touch_lighter_held
	if block_hold_until_release:
		if not held:
			block_hold_until_release = false
		held = false
	lighter.set_holding(held and input_enabled and reach_elapsed < 0.0)

func reach_to_candle(target: Vector3, contact: Callable) -> bool:
	if reach_elapsed >= 0.0 or not lighter.is_lit():
		return false
	lighter.set_holding(false)
	block_hold_until_release = Input.is_action_pressed("lighter") or touch_lighter_held
	reach_elapsed = 0.0
	reach_contact_done = false
	reach_contact = contact
	reach_offset = (camera.to_local(target) - camera.to_local(wick_anchor.global_position)).limit_length(0.32)
	return true

func _physics_process(delta: float) -> void:
	_sample_lighter_input()
	if lighter.state == Lighter.State.IGNITING:
		striking.emit(lighter.ignition_progress(), delta)
	if climb_elapsed >= 0.0:
		_advance_climb(delta)
		return
	if not input_enabled:
		horizontal_speed = 0.0
		audio.advance_footsteps(delta, 0.0, is_on_floor(), false)
		lighter.advance(delta, 0.0)
		_update_flame(delta)
		return
	var movement := Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.18)
	var use_analog := analog_movement
	if touch_move.length() > 0.01:
		movement = touch_move.limit_length(1.0)
		use_analog = true
	var speed := ANALOG_MAX_SPEED if use_analog else STEADY_SPEED
	if Input.is_action_pressed("move_fast") or touch_sprinting:
		speed = FAST_SPEED
	var direction := global_basis * Vector3(movement.x, 0, movement.y)
	var desired := direction * speed * (0.25 if reach_elapsed >= 0.0 else 1.0)
	velocity.x = move_toward(velocity.x, desired.x, 8.0 * delta)
	velocity.z = move_toward(velocity.z, desired.z, 8.0 * delta)
	if not is_on_floor():
		velocity.y -= 14.0 * delta
		airborne += delta
	elif velocity.y <= 0.0:
		if airborne > 0.28:
			audio.play_landing()
		airborne = 0.0
		velocity.y = -0.15
	var before := global_position
	move_and_slide()
	if direction.length() > 0.1:
		_step_over(direction.normalized(), before, delta)
	_watch_for_trap(direction, delta)
	if step_lag != 0.0:
		step_lag = move_toward(step_lag, 0.0, delta * 1.9)
		camera.position.y = EYE_HEIGHT - step_lag
	var real_velocity := get_real_velocity()
	horizontal_speed = Vector2(real_velocity.x, real_velocity.z).length()
	audio.advance_footsteps(delta, horizontal_speed, is_on_floor(), input_enabled)
	lighter.advance(delta, horizontal_speed)
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.18)
	rotate_y(-look.x * STICK_LOOK_SPEED * delta)
	camera.rotation.x = clampf(camera.rotation.x - look.y * STICK_LOOK_SPEED * delta - touch_look.y * 0.004, -1.35, 1.35)
	rotate_y(-touch_look.x * 0.004)
	touch_look = Vector2.ZERO
	_update_flame(delta)

## A ledge within reach is climbed; otherwise this is a plain hop.
func jump() -> void:
	if not input_enabled or climb_elapsed >= 0.0 or airborne > 0.15 or reach_elapsed >= 0.0:
		return
	var ledge := find_ledge()
	if ledge.is_finite():
		climb_from = global_position
		climb_to = ledge
		climb_elapsed = 0.0
		velocity = Vector3.ZERO
	else:
		velocity.y = JUMP_SPEED
		airborne = 0.2

func _advance_climb(delta: float) -> void:
	climb_elapsed += delta
	var t := clampf(climb_elapsed / CLIMB_SECONDS, 0.0, 1.0)
	# Hands first: up, then over the edge.
	var up := smoothstep(0.0, 0.65, t)
	var over := smoothstep(0.45, 1.0, t)
	global_position = Vector3(lerpf(climb_from.x, climb_to.x, over), lerpf(climb_from.y, climb_to.y, up), lerpf(climb_from.z, climb_to.z, over))
	camera.rotation.z = sin(t * PI) * 0.035
	horizontal_speed = 0.0
	lighter.advance(delta, 0.0)
	_update_flame(delta)
	if t >= 1.0:
		climb_elapsed = -1.0
		airborne = 0.0
		audio.play_landing()

## Where the feet would stand after climbing what is in front, or Vector3.INF.
func find_ledge() -> Vector3:
	var wish := touch_move if touch_move.length() > 0.2 else Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.18)
	var ahead := global_basis * (Vector3(wish.x, 0, wish.y).normalized() if wish.length() > 0.2 else Vector3.FORWARD)
	var space := get_world_3d().direct_space_state
	for turn in [0.0, 0.5, -0.5]:
		var way: Vector3 = ahead.rotated(Vector3.UP, turn)
		for reach in [0.45, 0.65, 0.85]:
			var above: Vector3 = global_position + way * reach
			var height := _surface(space, above)
			if is_nan(height) or height < STEP_HEIGHT - 0.06 or height > CLIMB_HEIGHT:
				continue
			# A railing or a fence top is no place to stand.
			var firm := 0
			for offset in [way * 0.14, way * -0.1, way.cross(Vector3.UP) * 0.14, way.cross(Vector3.UP) * -0.14]:
				var near := _surface(space, above + offset)
				firm += int(not is_nan(near) and absf(near - height) < 0.16)
			if firm < 3:
				continue
			var foot := Vector3(above.x, global_position.y + height + 0.04, above.z)
			# Room to rise, room to move across, room to stand.
			var lift := Vector3(0, height + 0.06, 0)
			if test_move(global_transform, lift) or test_move(global_transform.translated(lift), (foot - global_position) * Vector3(1, 0, 1)):
				continue
			# Never climb into a pocket with no way on.
			if is_wedged(Transform3D(global_basis, foot)):
				continue
			return foot
	return Vector3.INF

## Height of the topmost flat surface under a point, relative to the feet.
func _surface(space: PhysicsDirectSpaceState3D, point: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3(0, CLIMB_HEIGHT + 0.1, 0), point + Vector3(0, 0.05, 0), collision_mask, [get_rid()])
	var hit := space.intersect_ray(query)
	return hit.position.y - global_position.y if hit and hit.normal.y > 0.7 else NAN

## Lifts the feet over a pipe, a sill or a fallen rail when walking into it.
func _step_over(way: Vector3, before: Vector3, delta: float) -> void:
	if not is_on_floor() or not is_on_wall():
		return
	var moved := (global_position - before) * Vector3(1, 0, 1)
	var wanted := Vector2(velocity.x, velocity.z).length() * delta
	if moved.dot(way) > maxf(wanted, FAST_SPEED * delta * 0.3) * 0.6:
		return
	var lift := Vector3(0, STEP_HEIGHT, 0)
	if test_move(global_transform, lift):
		return
	var raised := global_transform.translated(lift)
	var across := way * 0.16
	if test_move(raised, across):
		return
	var landing := KinematicCollision3D.new()
	if not test_move(raised.translated(across), -lift, landing) or landing.get_normal().y < 0.6:
		return
	var rise := STEP_HEIGHT + landing.get_travel().y
	if rise < 0.03:
		return
	global_position += across + Vector3(0, rise, 0)
	step_lag = minf(step_lag + rise, STEP_HEIGHT)

## Nobody should ever have to restart because of a gap between two props. Counts how long
## the player has been trying to leave one small spot, and in which directions.
func _watch_for_trap(way: Vector3, delta: float) -> void:
	if is_on_floor() and (trail.is_empty() or trail[-1].distance_to(global_position) > 1.2):
		trail.append(global_position)
		if trail.size() > 12: trail.pop_front()
	var flat := Vector2(global_position.x, global_position.z)
	if flat.distance_to(stuck_spot) > 0.45:
		stuck_spot = flat
		stuck_seconds = 0.0
		tried.clear()
	if way.length() < 0.3:
		return
	stuck_seconds += delta
	tried[wrapi(roundi(atan2(way.x, way.z) / (TAU / 8.0)), 0, 8)] = true
	# Leaning on one wall is not being stuck; pushing every which way for a while is.
	if stuck_seconds > 2.0 and is_wedged() or stuck_seconds > 3.5 and tried.size() >= 4:
		stuck_seconds = 0.0
		tried.clear()
		rescue()

func is_wedged(at := global_transform) -> bool:
	for turn in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 8.0)
		if not test_move(at.translated(Vector3(0, 0.03, 0)), way * 0.55):
			return false
	return true

func rescue() -> void:
	for index in range(trail.size() - 1, -1, -1):
		var spot := trail[index]
		if spot.distance_to(global_position) < 0.9:
			continue
		global_position = spot + Vector3(0, 0.05, 0)
		velocity = Vector3.ZERO
		trail.resize(index + 1)
		rescued.emit()
		return

func _update_flame(delta: float) -> void:
	elapsed += delta
	spark_time = maxf(0.0, spark_time - delta)
	view_rig.visible = lighter.state != Lighter.State.MISSING
	left_hand_blend = move_toward(left_hand_blend, 1.0 if reach_elapsed >= 0.0 else 0.0, delta * 6.0)
	left_hand.visible = left_hand_blend > 0.01
	flame_visual.visible = lighter.is_lit() or spark_time > 0.0
	flame_light.visible = lighter.is_lit() or spark_time > 0.0
	if lighter.is_lit():
		var flicker := sin(elapsed * 17.3) * 0.045 + sin(elapsed * 31.0) * 0.02
		# Eyes adjust: a flame held against plaster must not burn the picture out.
		flame_light.light_energy = (1.2 + flicker) * lerpf(1.0, 0.13, pow(wall_fold, 0.7))
		flame_visual.scale = Vector3(1.0 + flicker, 1.0 + sin(elapsed * 11.0) * 0.08 + flicker, 1.0)
		hand_fill.light_energy = 0.42 + flicker * 0.5
	else:
		flame_light.light_energy = 0.25
		hand_fill.light_energy = 0.14 if spark_time > 0.0 else 0.035
	var shake := 0.009 if lighter.haunted else 0.0015
	var offset := Vector3(sin(elapsed * 31.0), cos(elapsed * 26.0), 0) * shake
	_fold_arm(delta)
	view_rig.position = offset + Vector3(0.012, -0.035, 0.075) * wall_fold
	view_rig.rotation = Vector3(0.10 * wall_fold, 0.0, 0.0)
	jolt = move_toward(jolt, 0.0, delta * 1.6)
	var shock := jolt * jolt
	camera.rotation.z = sin(elapsed * 18.0) * (0.004 if lighter.haunted else 0.0) + sin(elapsed * 53.0) * shock * 0.035
	camera.h_offset = sin(elapsed * 61.0) * shock * 0.03
	camera.v_offset = sin(elapsed * 47.0) * shock * 0.035
	var left_target := Vector3.ZERO
	lighter_rig.advance(delta, lighter.state, lighter.ignition_progress(), lighter.holding)
	if lighter.state == Lighter.State.IGNITING:
		# The wrist dips as the thumb drags the wheel.
		var press := smoothstep(0.55, 1.0, lighter.ignition_progress())
		view_rig.position.y -= press * 0.004
		view_rig.rotation.z = press * 0.01

	if reach_elapsed >= 0.0:
		reach_elapsed += delta
		var t := clampf(reach_elapsed / 0.9, 0.0, 1.0)
		view_rig.position += reach_offset * sin(t * PI)
		left_target = Vector3(-0.035, -0.035, 0.03)
		if t >= 0.48 and not reach_contact_done:
			reach_contact_done = true
			if reach_contact.is_valid():
				reach_contact.call()
		if t >= 1.0:
			reach_elapsed = -1.0
			reach_contact = Callable()

	left_hand.position = Vector3(0, -0.40, 0.13).lerp(left_target, left_hand_blend)
	if not uses_military:
		left_hand.position += Vector3(0.03, -0.27, -0.51)
	_place_flame_lights()

## Both lights sit in the flame, so the room and the fingers are lit from it.
func _place_flame_lights() -> void:
	var source := camera.to_local(flame_visual.global_position) + Vector3(0, 0.014, 0)
	# The flame leans and stretches; its shadows move with it.
	flame_light.position = source + Vector3(sin(elapsed * 8.3) * 0.004, sin(elapsed * 12.7) * 0.004, cos(elapsed * 6.9) * 0.004)
	hand_fill.position = source + Vector3(-0.015, 0.035, 0.05)
	# With the hand against a wall the flame would end up behind the plaster and leave
	# the wall black: keep the light on this side of it.
	var from := camera.global_position
	var to := flame_light.global_position
	var way := (to - from).normalized()
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to + way * 0.16, 1, [get_rid()]))
	if hit:
		flame_light.global_position = from + way * maxf(from.distance_to(hit.position) - 0.16, 0.03)

func _on_strike(failed: bool) -> void:
	spark_time = 0.045 if failed else 0.075
	haptic_requested.emit("strike")

func _on_extinguished(reason: String) -> void:
	if reason == "heat":
		haptic_requested.emit("overheat")
		message_requested.emit("Api padam.")
	elif reason == "wind":
		message_requested.emit("Api padam.")
	flame_light.visible = false
	flame_visual.visible = false
