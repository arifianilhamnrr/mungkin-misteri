extends SceneTree
var game

func _initialize() -> void:
	call_deferred("_capture")

func _frames(count: int = 6) -> void:
	for i in count:
		await process_frame

func _light() -> void:
	if game.player.lighter.is_lit():
		return
	game.player.lighter.set_holding(false)
	game.player.lighter.calm_failure_chance = 0.0
	game.player.lighter.haunted_failure_chance = 0.0
	game.player.lighter.set_holding(true)
	game.player.lighter.advance(1.5, 0)
	game.player.lighter.set_holding(false)
	game.player._update_flame(0)

func _capture() -> void:
	root.size = Vector2i(1280, 720)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	await process_frame
	await _shot("menu")
	game.begin_game()
	game.set_process_input(false)
	game.player.set_physics_process(false)
	await _frames()
	await _shot("entrance")
	game.pick_up_lighter()
	game.player.position = Vector3(0, 0.05, -4)
	game.player.camera.rotation = Vector3(-0.04, 0, 0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.hud.toast_remaining = 0.0
	await _frames()
	await _shot("dark")
	_light()
	await _frames()
	assert(not game.hud.heat_group.visible, "First flame must have no timer")
	await _shot("lit")
	game.player.lighter.extinguish("manual")
	game.player.lighter.advance(5, 0)
	game.player.set_physics_process(false)
	game.player.lighter.set_holding(false)
	game.player.lighter.set_holding(true)
	game.player.lighter.advance(0.40, 0)
	game.player._update_flame(0.25)
	await _frames()
	await _shot("keyboard_hold")
	game.input_profile._set_profile("playstation", 7)
	await _frames()
	await _shot("ps_hold")
	game.input_profile._set_profile("xbox", 7)
	await _frames()
	await _shot("xbox_hold")
	game.input_profile._set_profile("keyboard", -1)
	_light()
	game.player.lighter.advance(40, 0)
	await _frames()
	await _shot("cooldown")
	game.player.lighter.advance(5, 0)
	_light()
	game.player.position = Vector3(-2.5, 0.05, -5)
	var candle: StaticBody3D
	for child in game.get_children():
		if child is StaticBody3D and child.get_meta("kind", "") == "candle":
			candle = child
			break
	game.player.camera.look_at(candle.global_position)
	await physics_frame
	game._interact()
	game.player._update_flame(0.35)
	game.hud.toast.text = ""
	game.hud.toast_remaining = 0
	await _frames()
	await _shot("candle_reach")
	game.player._update_flame(0.2)
	game.player.lighter.extinguish("manual")
	await _frames()
	await _shot("candle")
	game.player._update_flame(0.5)
	game.player.position = Vector3(0, 0.05, -8)
	game.player.camera.rotation = Vector3(-0.04, 0, 0)
	game._start_haunt()
	game._advance_ghost(0.6)
	game.hud.toast.text = ""
	game.hud.toast_remaining = 0
	game.player._update_flame(0)
	await _frames()
	await _shot("ghost")
	game._advance_ghost(game.GHOST_DURATION + 0.1)
	game.player.position = Vector3(-2.5, 0.05, -5)
	game.player.camera.look_at(candle.global_position)
	game.input_profile._set_profile("touch", -1)
	root.size = Vector2i(960, 540)
	await _frames()
	assert(not game.hud.heat_group.visible, "Cold unlit lighter needs no timer")
	assert(not game.hud.prompt_group.get_global_rect().intersects(game.hud.touch.get_child(0).get_global_rect()), "Prompt must not overlap touch action")
	await _shot("touch")
	game.hud.show_note("CATATAN PENGELOLA", game.chapter.NOTES.ledger[1])
	game.hud.note_panel.visible = true
	await _frames()
	await _shot("note_mobile")
	game.hud.note_panel.visible = false
	root.size = Vector2i(1280, 720)
	game.player.position = Vector3(-12, 0.05, -14)
	game.player.rotation = Vector3.ZERO
	game.player.camera.rotation = Vector3(-0.08, 0, 0)
	for variant in [1, 2]:
		game._start_haunt(variant)
		game._advance_ghost(0.6)
		await _frames()
		await _shot("ghost_" + str(variant))
		game._advance_ghost(game.GHOST_DURATION + 0.1)
	print("PREVIEW CAPTURE COMPLETE")
	game.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit(0)

func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var directory := "res://artifacts/preview/"
	DirAccess.make_dir_recursive_absolute(directory)
	image.save_png(directory + id + ".png")
