extends CharacterBody3D

signal interaction_requested
signal pause_requested
signal message_requested(text: String)
signal haptic_requested(pattern: String)

const Lighter = preload("res://scripts/lighter_state.gd")
const SFX = preload("res://scripts/sfx.gd")
var audio
const STEADY_SPEED := 1.25
const ANALOG_MAX_SPEED := 2.65
const FAST_SPEED := 3.3
const MOUSE_SENSITIVITY := 0.0022
const STICK_LOOK_SPEED := 2.1

# Kalibrasi posisi & rotasi korek api di genggaman tangan kanan (relatif terhadap view_rig)
const LIGHTER_HOLD_POS := Vector3(0.168, -0.268, -0.422)
const LIGHTER_HOLD_ROT_DEG := Vector3(12.0, -24.0, 18.0)
const ENABLE_GRIP_TUNER := true # Ubah ke false setelah posisi pas

var lighter = Lighter.new()
var camera: Camera3D
var flame_light: OmniLight3D
var flame_visual: MeshInstance3D
var held_lighter: Node3D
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

func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.27
	capsule.height = 1.72
	shape.shape = capsule
	shape.position.y = 0.86
	add_child(shape)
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
	lighter.extinguished.connect(_on_extinguished)
	lighter.strike.connect(_on_strike)
	lighter.ignited.connect(func(): haptic_requested.emit("ignite"))

func _build_viewmodel() -> void:
	view_rig = Node3D.new()
	camera.add_child(view_rig)
	uses_military = ResourceLoader.exists("res://assets/runtime/military_right.scn") and ResourceLoader.exists("res://assets/runtime/military_left.scn")
	right_hand = load("res://assets/runtime/military_right.scn" if uses_military else "res://assets/runtime/hand_right.scn").instantiate()
	right_hand.name = "MilitaryRightHand"
	view_rig.add_child(right_hand)
	left_hand = load("res://assets/runtime/military_left.scn" if uses_military else "res://assets/runtime/hand_left.scn").instantiate()
	left_hand.name = "MilitaryLeftHand"
	view_rig.add_child(left_hand)
	if not uses_military:
		right_hand.position = Vector3(0.21, -0.31, -0.46)
		right_hand.rotation = Vector3(-0.55, -0.2, -0.2)
		left_hand.rotation = Vector3(-0.55, 0.15, -0.5)
	held_lighter = Node3D.new()
	held_lighter.name = "HeldLighter"
	held_lighter.position = LIGHTER_HOLD_POS
	held_lighter.rotation_degrees = LIGHTER_HOLD_ROT_DEG
	view_rig.add_child(held_lighter)
	if uses_military:
		# The imported fingers were posed around the previous camera-space grip.
		# Move that pose with the new case transform so fingertips retain contact.
		var authored_grip := Transform3D(Basis.IDENTITY, Vector3(0.145, -0.254, -0.445))
		right_hand.transform = held_lighter.transform * authored_grip.affine_inverse() * right_hand.transform
	var model: Node3D = load("res://assets/runtime/lighter.scn").instantiate()
	held_lighter.add_child(model)
	wick_anchor = model.get_node("WickAnchor")
	# Bind the case to the wrist rig so changes to the hand pose carry the prop.
	var skeleton: Skeleton3D = _find_skeleton(right_hand)
	if skeleton != null:
		var bone_idx := -1
		var bone_name := ""
		for candidate in ["hand_r", "RightHand", "mixamorig:RightHand", "wrist_r", "Hand_R"]:
			var idx := skeleton.find_bone(candidate)
			if idx != -1:
				bone_idx = idx
				bone_name = candidate
				break
		if bone_idx != -1:
			var grip := BoneAttachment3D.new()
			grip.name = "LighterGrip"
			grip.bone_name = bone_name
			grip.bone_idx = bone_idx
			skeleton.add_child(grip)
			skeleton.force_update_all_bone_transforms()
			grip.global_transform = skeleton.global_transform * skeleton.get_bone_global_pose(bone_idx)
			held_lighter.reparent(grip, true)
	_set_viewmodel_layers(view_rig)
	flame_visual = MeshInstance3D.new()
	var flame := SphereMesh.new()
	flame.radius = 0.0035
	flame.height = 0.032
	flame_visual.mesh = flame
	flame_visual.position = Vector3(0, flame.height * 0.5, 0)
	var fire := StandardMaterial3D.new()
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.albedo_color = Color(1.0, 0.64, 0.18)
	flame_visual.material_override = fire
	flame_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_visual.layers = 2
	wick_anchor.add_child(flame_visual)
	flame_light = OmniLight3D.new()
	flame_light.name = "LighterLight"
	flame_light.light_color = Color(1.0, 0.60, 0.32)
	flame_light.light_cull_mask = 1
	flame_light.omni_range = 3.2
	flame_light.omni_attenuation = 1.55
	flame_light.light_energy = 1.05
	flame_light.shadow_enabled = true
	flame_light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	flame_light.shadow_bias = 0.025
	flame_light.shadow_normal_bias = 0.08
	camera.add_child(flame_light)
	hand_fill = OmniLight3D.new()
	hand_fill.light_cull_mask = 2
	hand_fill.position = Vector3(0.05, -0.1, -0.18)
	hand_fill.light_color = Color(1.0, 0.78, 0.60)
	hand_fill.omni_range = 0.8
	hand_fill.light_energy = 0.008
	camera.add_child(hand_fill)
	view_rig.visible = false
	flame_visual.visible = false
	flame_light.visible = false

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
	if not (ENABLE_GRIP_TUNER and OS.is_debug_build() and held_lighter != null and view_rig != null and view_rig.visible and input_enabled):
		return
	# Tune in the same camera-relative space used by the saved constants.
	var pose := view_rig.global_transform.affine_inverse() * held_lighter.global_transform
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
	held_lighter.global_transform = view_rig.global_transform * pose

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_game"):
		return
	if ENABLE_GRIP_TUNER and OS.is_debug_build() and held_lighter != null and view_rig != null and view_rig.visible and input_enabled:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P:
			var local_to_rig := view_rig.global_transform.affine_inverse() * held_lighter.global_transform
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
	left_hand_blend = move_toward(left_hand_blend, 1.0 if lighter.state == Lighter.State.IGNITING or reach_elapsed >= 0.0 or climbing else 0.0, delta * 6.0)
	left_hand.visible = left_hand_blend > 0.01
	flame_visual.visible = lighter.is_lit() or spark_time > 0.0
	flame_light.visible = lighter.is_lit() or spark_time > 0.0
	flame_light.position = camera.to_local(flame_visual.global_position) + Vector3(0, 0.005, 0)
	if lighter.is_lit():
		flame_light.light_energy = 1.05 + sin(elapsed * 17.3) * 0.045 + sin(elapsed * 31.0) * 0.02
		flame_visual.scale.x = 1.0 + sin(elapsed * 21.0) * 0.12
	else:
		flame_light.light_energy = 0.25
	hand_fill.light_energy = 0.6 if lighter.is_lit() else (0.05 if lighter.state == Lighter.State.IGNITING else 0.008)
	var shake := 0.009 if lighter.haunted else 0.0015
	var offset := Vector3(sin(elapsed * 31.0), cos(elapsed * 26.0), 0) * shake
	view_rig.position = offset
	view_rig.rotation.z = 0.0
	camera.rotation.z = sin(elapsed * 18.0) * (0.004 if lighter.haunted else 0.0)
	var left_target := Vector3.ZERO
	if lighter.state == Lighter.State.IGNITING:
		var stroke := pow(sin(lighter.ignition_progress() * PI), 4.0)
		left_target = Vector3(stroke * 0.008, stroke * 0.012, stroke * 0.006)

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
	flame_light.position = camera.to_local(flame_visual.global_position) + Vector3(0, 0.005, 0)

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
