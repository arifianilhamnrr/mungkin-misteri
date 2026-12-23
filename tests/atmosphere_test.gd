extends SceneTree
## Gamepad menus, settings, doors, sound coverage and the scares that need no ghost.
const Settings = preload("res://scripts/settings.gd")
const Sounds = preload("res://scripts/sounds.gd")
var checks := 0
var failures := 0
var game
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + description)
func pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
func stick(axis: JoyAxis, value: float) -> void:
	for amount in [value, 0.0]:
		var event := InputEventJoypadMotion.new()
		event.axis = axis
		event.axis_value = amount
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
func focus() -> Control:
	return root.gui_get_focus_owner()
func candles() -> Array:
	return game.get_children().filter(func(n): return n is StaticBody3D and n.get_meta("kind", "") == "candle")
func _run() -> void:
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	await process_frame
	await process_frame
	# --- menus with nothing but a gamepad
	check(focus() == game.hud.start_button, "Menu opens with a focused button")
	await stick(JOY_AXIS_LEFT_Y, 1.0)
	check(focus() == game.hud.settings_button, "Left stick moves the menu selection")
	await pad(JOY_BUTTON_A)
	check(game.hud.settings_panel.visible, "A / Cross confirms the selection")
	check(focus() == game.hud.settings_first, "Settings focus their first row")
	var before: float = Settings.values.master
	await stick(JOY_AXIS_LEFT_X, -1.0)
	check(Settings.values.master < before, "Stick left lowers the focused volume")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(is_equal_approx(Settings.values.master, before), "D-pad right raises it again")
	var quiet := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects"))
	check(quiet >= 6.0, "Effects play clearly louder than the first release")
	Settings.set_value("effects", 0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Effects")), "Zero volume is silent")
	Settings.set_value("effects", 1.0)
	await pad(JOY_BUTTON_B)
	check(not game.hud.settings_panel.visible and focus() == game.hud.settings_button, "B / Circle returns to the menu")
	root.gui_release_focus()
	await stick(JOY_AXIS_LEFT_Y, 1.0)
	check(focus() != null, "A lost focus comes back with the next stick movement")
	game.hud.start_button.grab_focus()
	await pad(JOY_BUTTON_A)
	check(game.started and not paused, "A starts the game")
	await pad(JOY_BUTTON_START)
	check(paused, "Menu button pauses")
	await pad(JOY_BUTTON_B)
	check(not paused, "B leaves the pause menu")
	game.player.set_physics_process(false)
	game.hud.show_note("KESAKSIAN", "uji")
	game.hud.note_panel.visible = true
	game.player.input_enabled = false
	await pad(JOY_BUTTON_B)
	check(not game.hud.note_panel.visible and game.player.input_enabled, "B closes a note")
	# --- rumble
	game.haptics.play("strike")
	check(game.haptics.pulses[0][2] >= game.haptics.SHORTEST_PULSE, "No pulse is too short for Bluetooth")
	game.haptics.play("slam")
	check(game.haptics.current_pattern == "slam", "A slam overrides the lighter tick")
	game.haptics.stop()
	# --- every effect named in the scripts exists
	var missing: Array = []
	for file in DirAccess.get_files_at("res://scripts"):
		if not file.ends_with(".gd"): continue
		var text := RegEx.create_from_string("get_meta\\([^)]*\\)").sub(FileAccess.get_file_as_string("res://scripts/" + file), "0", true)
		for found in RegEx.create_from_string("Sounds\\.play(?:_at)?\\([^\"\\n]*\"([a-z_]+)\"").search_all(text):
			if Sounds.get_stream(found.get_string(1)) == null: missing.append(found.get_string(1))
	for voice in game.player.audio.VOICES + game.player.audio.CRIES + ["faint", "lid_open", "lid_close", "flint", "flame_on", "flame_out"]:
		if Sounds.get_stream(voice) == null: missing.append(voice)
	check(missing.is_empty(), "Missing sound effects: " + str(missing))
	var parts: Array = []
	game.player.lighter_rig.part_moved.connect(func(kind): parts.append(kind))
	game.pick_up_lighter()
	var lighter = game.player.lighter
	lighter.calm_failure_chance = 0.0
	lighter.set_holding(true)
	for i in 70:
		lighter.advance(0.016, 0)
		game.player._update_flame(0.016)
	lighter.set_holding(false)
	check(parts == ["lid_open", "flint"], "Lighting opens the lid, then strikes: " + str(parts))
	# --- doors
	var door: StaticBody3D = game.swing_doors[0]
	game.player.position = Vector3(0, 0.05, -11)
	game.swing_door(door, false)
	await create_timer(0.8).timeout
	check(not door.get_meta("open") and is_zero_approx(door.get_meta("hinge_node").rotation.y), "A corridor door closes")
	await physics_frame
	game.player.camera.look_at(Vector3(0, 1.2, -13))
	check(game._find_target() == door and game._target_description(door) == "Buka pintu", "A closed door can be opened again")
	game.swing_door(door, true)
	await create_timer(1.15).timeout
	check(door.get_meta("open"), "It opens")
	game.swing_door(door, false, true)
	await create_timer(0.3).timeout
	check(not door.get_meta("open") and game.player.jolt > 0.1, "A slam shuts it and shakes the view")
	# --- everything goes dark, but never black
	for candle in candles(): game._set_candle(candle, true)
	check(lighter.is_lit() and game.lit_candles == candles().size(), "Flames burn before the event")
	game.scares.all_flames_die()
	check(not lighter.is_lit() and game.lit_candles == 0, "Lighter and every candle die together")
	check(candles().all(func(c): return not c.get_meta("lit") and not c.get_node("CandleLight").visible), "No candle light is left over")
	for i in 60:
		game.scares._keep_visible(0.02)
		game.scares._animate_lamps(0.02)
		game._process(0.02)
	check(game.scares.lamps.all(func(l): return not l.get_node("Swing/Light").visible), "Lamps fail as well")
	check(game.scares.glow.light_energy > 0.25 and game.atmosphere.ambient_light_energy > 0.35, "A cold glow keeps the room readable")
	for i in 60:
		game.scares._keep_visible(0.2)
		game.scares._animate_lamps(0.2)
	check(game.scares.dark_time == 0.0 and game.scares.glow.light_energy < 0.05, "The lights recover")
	game._set_candle(candles()[0], true)
	check(game.lit_candles == 1, "Candles can be lit again afterwards")
	# --- lunge
	game.scares.set_process(false)
	game.player.position = Vector3(0, 0.05, -24.5)
	game.player.rotation = Vector3.ZERO
	await physics_frame
	await physics_frame
	game._start_haunt(0)
	game.lunge_at = game.haunt_duration - 1.6
	game._advance_ghost(game.lunge_at)
	game._advance_ghost(0.05)
	check(not game.ghost.visible, "The lunge starts with a beat of darkness")
	game._advance_ghost(0.45)
	var gap: float = Vector2(game.ghost.position.x - game.player.position.x, game.ghost.position.z - game.player.position.z).length()
	check(game.ghost.visible and gap < 0.95, "Then it is right in front of the player")
	game._advance_ghost(1.0)
	check(not game.ghost.visible and is_equal_approx(game.player.camera.fov, 72.0) and game.scare_light.light_energy == 0.0, "And leaves no trace")
	print("PASS: " if failures == 0 else "FAILED: ", checks, " atmosphere checks")
	game.queue_free()
	await process_frame
	await create_timer(0.2).timeout
	quit(0 if failures == 0 else 1)
