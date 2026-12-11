extends SceneTree
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func key_event(code: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func ignite(game) -> void:
	if game.player.lighter.is_lit():
		return
	game.player.lighter.set_holding(false)
	game.player.lighter.calm_failure_chance = 0.0
	game.player.lighter.haunted_failure_chance = 0.0
	game.player.lighter.set_holding(true)
	game.player.lighter.advance(1.5, 0)
	game.player.lighter.set_holding(false)
	game.player._update_flame(0)

func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	await process_frame
	check(paused and game.hud.menu.visible, "Starts in menu")
	game.begin_game()
	await physics_frame
	check(not paused and game.player.camera.current, "Starts first person")
	check(game.player.lighter.state == 0 and not "heat_group" in game.hud, "No timer before discovering flame")
	game.player.camera.look_at(game.lighter_pickup.global_position)
	await physics_frame
	check(game._find_target() == game.lighter_pickup, "Pickup ray reaches lighter")
	game._interact()
	await process_frame
	game.player.lighter.calm_failure_chance = 0.0
	check(game.player.lighter.state == 1, "Pickup unlocks hold interaction")
	key_event(KEY_F, true)
	for i in 16:
		await physics_frame
	check(not game.player.lighter.is_lit(), "Quick press is not enough")
	key_event(KEY_F, false)
	await physics_frame
	check(game.player.lighter.state == 1, "Early release cancels ignition")
	key_event(KEY_F, true)
	for i in 58:
		await physics_frame
	check(game.player.lighter.is_lit() and game.player.flame_light.visible, "Actual held F ignites light")
	key_event(KEY_F, false)
	await physics_frame
	check(game.player.right_hand.visible, "First-person hand is present")
	game.hud.update_lighter(game.player.lighter, 0)
	check(not "heat_group" in game.hud, "First flame keeps timer hidden")
	var haptic_events: Array[String] = []
	game.haptics.pulse_requested.connect(func(pattern: String): haptic_events.append(pattern))
	game.player.lighter.advance(40.0, 0)
	check(game.player.lighter.state == 3 and not game.player.flame_light.visible, "Heat extinguishes actual light immediately")
	check("overheat" in haptic_events, "Forty-second heat event requests controller rumble")
	game.hud.update_lighter(game.player.lighter, 0)
	check("heat_group" not in game.hud, "Heat readout remains absent after extinction")
	game.player.lighter.advance(5, 0)
	ignite(game)
	game.player.input_enabled = false
	game.hud.note_panel.visible = true
	var before: float = game.player.lighter.heat_seconds
	for i in 4:
		await physics_frame
	check(game.player.lighter.heat_seconds > before, "Reading doesn't freeze burning heat")
	game._interact()
	check(game.player.input_enabled and not game.hud.note_panel.visible, "Note closes through interaction")
	key_event(KEY_ESCAPE, true)
	await process_frame
	check(paused, "Escape opens pause")
	before = game.player.lighter.heat_seconds
	for i in 5:
		await process_frame
	check(is_equal_approx(game.player.lighter.heat_seconds, before), "Pause freezes heat")
	check(game.haptics.pulses.is_empty(), "Pause stops rumble")
	key_event(KEY_ESCAPE, false)
	key_event(KEY_ESCAPE, true)
	await process_frame
	key_event(KEY_ESCAPE, false)
	check(not paused, "Escape resumes")
	game.player.position = Vector3(0, 0.05, -4)
	game.player.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	for i in 35:
		await physics_frame
	check(game.player.lighter.is_lit(), "Real slow movement preserves flame")
	Input.action_press("move_fast")
	for i in 40:
		await physics_frame
	check(not game.player.lighter.is_lit(), "Real fast movement extinguishes flame")
	Input.action_release("move_forward")
	Input.action_release("move_fast")
	game.player.position = Vector3(0, 0.05, -4)
	game.player.velocity = Vector3.ZERO
	Input.action_press("move_right")
	for i in 80:
		await physics_frame
	Input.action_release("move_right")
	check(game.player.position.x < 0.8, "Wall collision still works")
	var candle: StaticBody3D
	for child in game.get_children():
		if child is StaticBody3D and child.get_meta("kind", "") == "candle":
			candle = child
			break
	ignite(game)
	game.player.position = Vector3(-2.5, 0.05, -5)
	game.player.velocity = Vector3.ZERO
	game.player.camera.look_at(candle.global_position)
	for i in 3:
		await physics_frame
	check(game._find_target() == candle, "Candle is reachable")
	game._interact()
	check(game.player.reach_elapsed >= 0 and not candle.get_meta("lit"), "Lighting starts an actual hand reach")
	for i in 33:
		await physics_frame
	check(candle.get_meta("lit") and candle.get_node("CandleLight").visible, "Candle ignites at animation contact")
	game._set_candle(candle, false)
	check(not candle.get_node("CandleLight").visible, "Snuffing removes candle light")
	for i in 30:
		await physics_frame
	game._start_haunt()
	check(game.player.lighter.haunted and game.ghost.visible, "Apparition activates haunting")
	check("ghost" in haptic_events, "Apparition requests controller rumble")
	check(not game.player.lighter.is_lit(), "Apparition extinguishes flame")
	game._advance_ghost(game.GHOST_DURATION + 0.1)
	check(not game.ghost.visible and not game.player.lighter.haunted, "Haunting ends and ignition difficulty recovers")
	game.input_profile._set_profile("playstation", 7)
	check(game.hud.profile.icon("lighter") == "ps_r2", "HUD adapts to PS trigger")
	game.input_profile._set_profile("xbox", 7)
	check(game.hud.profile.icon("interact") == "xbox_a", "HUD adapts to Xbox")
	game.input_profile._set_profile("keyboard", -1)
	check(game.hud.profile.icon("lighter") == "key_f" and not game.hud.touch.visible, "Keyboard hides gamepad and touch prompts")
	for action in ["interact", "lighter", "pause_game", "move_fast"]:
		var keyboard := false
		var controller := false
		for event in InputMap.action_get_events(action):
			keyboard = keyboard or event is InputEventKey
			controller = controller or event is InputEventJoypadButton or event is InputEventJoypadMotion
		check(keyboard and controller, "Input mappings remain complete: " + action)
	print("PASS: " if failures == 0 else "FAILED: ", checks, " integrated world checks")
	game.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit(0 if failures == 0 else 1)

func check(condition: bool, description: String) -> void:
	if not condition:
		push_error("FAIL: " + description)
		failures += 1
	checks += 1
