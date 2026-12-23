extends CharacterBody3D

signal interaction_requested
signal pause_requested
signal message_requested(text: String)
signal haptic_requested(pattern: String)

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

# Posisi & rotasi genggaman (tangan + korek) relatif terhadap view_rig.
const LIGHTER_HOLD_POS := Grip.HOLD_POS
const LIGHTER_HOLD_ROT_DEG := Grip.HOLD_ROT_DEG
const ENABLE_GRIP_TUNER := true # Ubah ke false setelah posisi pas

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
var climbing := false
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
	camera.near = 0.035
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
	flame_visual = Flame.create(0.034, 0.013)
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
	else:
		velocity.y = -0.15
	move_and_slide()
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
		flame_light.light_energy = 1.2 + flicker
		flame_visual.scale = Vector3(1.0 + flicker, 1.0 + sin(elapsed * 11.0) * 0.08 + flicker, 1.0)
		hand_fill.light_energy = 0.42 + flicker * 0.5
	else:
		flame_light.light_energy = 0.25
		hand_fill.light_energy = 0.14 if spark_time > 0.0 else 0.035
	var shake := 0.009 if lighter.haunted else 0.0015
	var offset := Vector3(sin(elapsed * 31.0), cos(elapsed * 26.0), 0) * shake
	view_rig.position = offset
	view_rig.rotation.z = 0.0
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
