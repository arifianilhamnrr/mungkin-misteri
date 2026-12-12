extends SceneTree
var failures := 0
var checks := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)
func validate(player) -> void:
	var flame = player.flame_visual
	var base: Vector3 = flame.to_global(Vector3(0, -flame.mesh.height * 0.5, 0))
	check(base.distance_to(player.wick_anchor.global_position) < 0.0001, "Flame base meets actual wick")
	check(player.held_lighter.global_basis.y.normalized().dot(player.camera.global_basis.y) > cos(deg_to_rad(35)), "Calibrated lighter remains mostly upright relative to camera")
	check((player.camera.global_transform.affine_inverse() * player.held_lighter.global_transform).basis.get_scale().is_equal_approx(Vector3.ONE), "Lighter retains authored physical scale")
	check(player.held_lighter.global_position.distance_to(player.right_hand.global_position) < 0.7, "Prop remains within hand rig")
func _run() -> void:
	root.size = Vector2i(1280, 720)
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	await process_frame
	game.begin_game()
	game.pick_up_lighter()
	game.player.set_physics_process(false)
	game.player.set_process(false)
	game.set_process_input(false)
	game.player.lighter.calm_failure_chance = 0.0
	game.player.lighter.set_holding(true)
	game.player.lighter.advance(1.0, 0)
	game.player.lighter.set_holding(false)
	game.player._update_flame(0.1)
	await process_frame
	validate(game.player)
	if game.player.uses_military:
		var skeleton = game.player._find_skeleton(game.player.right_hand)
		check(skeleton.find_bone("index_03_r") >= 0 and skeleton.find_bone("thumb_03_r") >= 0, "New FPS character retains finger joints")
		check(game.player.held_lighter.get_parent() is BoneAttachment3D, "Lighter follows wrist attachment")
		for finger in ["index", "middle", "ring", "pinky"]:
			var joint: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(finger + "_03_r")).origin
			var contact: Vector3 = game.player.held_lighter.to_local(joint)
			check(absf(contact.x) < 0.045 and absf(contact.z) < 0.035 and contact.y > -0.035 and contact.y < 0.065, "Curled " + finger + " surrounds lighter case")
	# The tuner must use camera axes even after the prop is parented to a wrist.
	var original_pose: Transform3D = game.player.held_lighter.global_transform
	var key := InputEventKey.new()
	key.keycode = KEY_L
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	game.player.input_enabled = false
	game.player._process(0.5)
	check(game.player.held_lighter.global_transform.is_equal_approx(original_pose), "Tuner ignores input while player controls are disabled")
	game.player.input_enabled = true
	game.player._process(0.5)
	var displacement: Vector3 = game.player.view_rig.global_basis.inverse() * (game.player.held_lighter.global_position - original_pose.origin)
	check(displacement.is_equal_approx(Vector3(0.02, 0, 0)), "Tuner moves along the camera axis after wrist attachment")
	var release := InputEventKey.new()
	release.keycode = KEY_L
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	game.player.held_lighter.global_transform = original_pose
	var candle: StaticBody3D
	for n in game.get_children():
		if n is StaticBody3D and n.get_meta("kind", "") == "candle":
			candle = n
			break
	game.player.position = Vector3(-2.5, 0.05, -5)
	game.player.camera.look_at(candle.global_position)
	check(game.player.reach_to_candle(candle.global_position + Vector3(0, 0.23, 0), func(): pass), "Candle reach accepts lit lighter")
	game.player._update_flame(0.45)
	await process_frame
	validate(game.player)
	check(game.player.left_hand.visible, "Supporting hand appears during reach")
	print("PASS: " if failures == 0 else "FAILED: ", checks, " viewmodel checks")
	game.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit(0 if failures == 0 else 1)
