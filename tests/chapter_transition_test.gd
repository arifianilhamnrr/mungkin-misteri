extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(text)
func _run() -> void:
	var first = load("res://scenes/main.tscn").instantiate()
	root.add_child(first)
	current_scene = first
	first.haunt_enabled = false
	await process_frame
	first.begin_game()
	first.pick_up_lighter()
	first.player.set_physics_process(false)
	first.player.lighter.calm_failure_chance = 0
	first.player.lighter.set_holding(true)
	first.player.lighter.advance(1,0)
	first.player.lighter.set_holding(false)
	first.player.lighter.advance(31,0)
	first._finish_chapter()
	check(paused and first.hud.start_button.text.contains("CHAPTER 2"),"Chapter 1 offers the next chapter")
	first.input_profile._set_profile("keyboard",-1)
	check(first.hud.controls_label.text.contains("kolam"),"Interlude copy survives controller/keyboard refresh")
	Input.action_press("lighter")
	first.begin_game()
	for frame in 60:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://scenes/chapter2.tscn": break
	var second = current_scene
	check(second != null and second.scene_file_path == "res://scenes/chapter2.tscn","Continue switches the actual current scene")
	if second != null and second.scene_file_path == "res://scenes/chapter2.tscn":
		second.haunt_enabled = false
		second.player.set_physics_process(false)
		check(second.started and not paused and not second.hud.menu.visible,"Arrival starts gameplay without another start menu")
		check(second.player.lighter.is_lit(),"A burning lighter carries into the new chapter")
		check(absf(second.player.lighter.heat_seconds-31)<.2,"Burning heat is preserved instead of resetting")
		check(second.player.block_hold_until_release,"Held ignition input cannot accidentally toggle the transferred flame")
		check(not has_meta("chapter_handoff"),"Handoff data is consumed only once")
		check(not second.chapter.has_wheel and second.chapter.records.is_empty(),"Chapter 2 starts with its own unsolved objectives")
		check(second.player.position.distance_to(second.START)<.2,"Arrival uses the authored map's safe spawn")
	Input.action_release("lighter")
	if is_instance_valid(second): second.queue_free()
	await process_frame
	await create_timer(.2).timeout
	print("PASS: " if failures == 0 else "FAILED: ",checks," chapter transition checks")
	quit(0 if failures == 0 else 1)
