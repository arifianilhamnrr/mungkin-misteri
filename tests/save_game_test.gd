extends SceneTree
const Store=preload("res://scripts/save_game.gd")
const PATH="user://tests/save_game_test.json"
var checks:=0
var failures:=0
func _initialize() -> void: call_deferred("_run")
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func fresh(scene: String, packet: Dictionary={}) -> Node:
	if not packet.is_empty(): set_meta("saved_game_restore",packet)
	var game=load(scene).instantiate()
	game.saving_enabled=true
	game.save_store=Store.new(PATH)
	game.haunt_enabled=false
	root.add_child(game)
	current_scene=game
	game.player.set_physics_process(false)
	return game
func remove(game) -> void:
	game.queue_free()
	await process_frame
func clean() -> void:
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(PATH+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH+suffix))
func _run() -> void:
	clean()
	var store=Store.new(PATH)
	var game=fresh(Store.SCENES[0])
	check(not game.hud.continue_button.visible,"Empty save offers a fresh game")
	game.begin_game()
	check(not store.load_game().is_empty(),"Starting creates the first checkpoint")
	game.pick_up_lighter()
	game.player.rotation.y=.4
	game.autosave_elapsed=14.99
	game._process(.02)
	check(is_equal_approx(store.load_game().player.yaw,.4),"Periodic autosave captures progress without opening the menu")
	game.chapter_time=169.25
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(is_equal_approx(store.load_game().elapsed,169.25),"Switching away from the application writes a checkpoint")
	game.chapter.has_fuse=true
	game.chapter.power_on=true
	for id in ["witness_0","witness_1","witness_2"]: game.chapter.read_note(id)
	game.chapter.digits.assign([2,4,6])
	game.chapter.open_chest()
	var candle: StaticBody3D
	for node in game.get_children():
		if node is StaticBody3D and node.get_meta("kind","")=="candle":
			candle=node
			break
	game._set_candle(candle,true)
	game.player.position=Vector3(0,.06,-4)
	game.save_anchor=game.player.position
	game.player.rotation.y=.75
	game.player.camera.rotation.x=-.25
	game.player.lighter.state=2
	game.player.lighter.heat_seconds=27.5
	game.chapter_time=181.5
	game._toggle_pause()
	var saved=store.load_game()
	check(not saved.is_empty(),"JSON round trip accepts Godot's numeric values")
	check(saved.chapter.has_key and saved.chapter.witnesses.size()==3,"Puzzle inventory persists on pause")
	check(Vector3(saved.player.position[0],saved.player.position[1],saved.player.position[2]).distance_to(Vector3(0,.06,-4))<.001,"Stable player position persists")
	check(FileAccess.file_exists(PATH+".bak"),"A known-good previous save is retained")
	await remove(game)
	game=fresh(Store.SCENES[0])
	check(paused and game.hud.continue_button.visible,"A later launch offers Continue")
	check(game.hud.continue_button.has_focus(),"Continue gets keyboard/gamepad focus")
	game._start_requested()
	check(game.hud.new_game_dialog.visible and not game.started,"New game asks before replacing existing progress")
	game.hud.new_game_dialog.hide()
	check(store.load_game().elapsed==181.5,"Canceling new game keeps the saved progress")
	game._continue_game()
	for frame in 60:
		await process_frame
		if current_scene!=game: break
	game=current_scene
	game.haunt_enabled=false
	game.player.set_physics_process(false)
	check(game.restored_from_save and game.started and not paused,"Continue starts a fresh scene with restored state")
	check(not has_meta("saved_game_restore"),"Continue packet is consumed once")
	check(game.player.position.distance_to(Vector3(0,.06,-4))<.1,"Chapter 1 restores the saved location")
	check(is_equal_approx(game.player.rotation.y,.75) and is_equal_approx(game.player.camera.rotation.x,-.25),"View direction is restored")
	check(game.chapter.has_key and game.chapter.power_on and game.chapter.digits==[2,4,6],"Chapter 1 puzzle remains solved")
	check(game.lit_candles==1 and game.first_candle_lit,"Lit candles and atmosphere progress survive")
	await process_frame
	check(not is_instance_valid(game.lighter_pickup) and not is_instance_valid(game.fuse_pickup),"Collected items do not respawn")
	check(not is_instance_valid(game.power_gate) and not is_instance_valid(game.north_gate),"Unlocked gates remain removed")
	check(game.player.lighter.is_lit() and absf(game.player.lighter.heat_seconds-27.5)<.3,"Lighter burn state is not reset by loading")
	check(not game.saving_enabled,"Regression launch cannot overwrite the real user save")
	await remove(game)
	# A corrupt primary recovers from the previous valid checkpoint.
	var backup=store._read(PATH+".bak")
	var file=FileAccess.open(PATH,FileAccess.WRITE)
	file.store_string("{truncated")
	file.close()
	check(store.load_game()==backup,"Corrupt primary falls back to the backup")
	var invalid=saved.duplicate(true)
	invalid.scene="res://arbitrary.tscn"
	check(not store.write_game(invalid) and store.load_game()==backup,"Invalid scene cannot replace a good backup")
	invalid=saved.duplicate(true)
	invalid.player.position[0]=NAN
	check(not Store.valid(invalid),"Nonfinite coordinates are rejected")
	invalid=saved.duplicate(true)
	invalid.chapter.digits[0]=1.5
	check(not Store.valid(invalid),"Fractional puzzle indices are rejected")
	check(store.write_game(saved) and store.load_game()==saved,"A new valid save repairs the corrupt primary")
	# Chapter 1 ending can be resumed directly at the chapter transition.
	var ending=saved.duplicate(true)
	ending.finished=true
	game=fresh(Store.SCENES[0],ending)
	check(game.chapter_finished and paused and game.hud.start_button.text.contains("CHAPTER 2"),"A completed chapter resumes at its Continue interlude")
	await remove(game)
	# Arrival handoff writes an actual Chapter 2 checkpoint, including lighter heat.
	set_meta("chapter_handoff",{"target":Store.SCENES[1],"state":3,"heat":24.0,"cooldown":3.0,"extinguished":true})
	game=fresh(Store.SCENES[1])
	check(store.load_game().scene==Store.SCENES[1],"Arriving in Chapter 2 replaces the Chapter 1 checkpoint")
	check(game.player.position==game.START and game.player.lighter.state==3,"Authored chapter spawn and cooling state carry over")
	game.chapter.take_wheel()
	game.chapter.mount_pump()
	game.chapter.turn_valve(1)
	game.chapter.read_note("record_darma")
	game._open_source_door(game.pump_door)
	game.player.position=Vector3(-.4,.05,23)
	game.save_anchor=game.player.position
	game.player.lighter.state=4
	game.climbing=true
	game.player.climbing=true
	game.player.position=Vector3(0,2,-25)
	game._save_progress()
	saved=store.load_game()
	check(Vector3(saved.player.position[0],saved.player.position[1],saved.player.position[2]).distance_to(Vector3(-.4,.05,23))<.001,"Saving while climbing uses the last stable footing")
	check(saved.player.lighter.state==1,"An unfinished ignition does not resume while holding")
	check(is_equal_approx(absf(saved.world.doors.Object_250),PI/2),"An opening door saves its completed angle")
	await remove(game)
	game=fresh(Store.SCENES[1],saved)
	check(game.player.position.distance_to(Vector3(-.4,.05,23))<.01,"Chapter 2 does not overwrite the restored position with START")
	check(game.chapter.pump_progress==1 and game.chapter.pump_mounted,"Partial pump progress survives loading")
	check(game.mounted_wheel.visible and game.valve_handles[1].rotation.x>1,"Mounted wheel and valve visuals are restored")
	check(game.chapter.records.has("record_darma"),"Collected archive record persists")
	check(not game.climbing and not game.player.climbing and game.player.input_enabled,"Loading never resumes a traversal tween")
	check(game.pump_door.get_meta("opened") and absf(game.pump_door.get_meta("hinge").rotation.y)>1.5,"Door rotation and opened flag restore together")
	await process_frame
	check(not is_instance_valid(game.wheel_pickup),"Collected wheel does not respawn")
	game.chapter.turn_valve(0)
	game.chapter.turn_valve(2)
	game.chapter.advance(1)
	game._save_progress()
	saved=store.load_game()
	check(is_equal_approx(saved.chapter.drain_remaining,1.5),"An in-progress drain timer is saved")
	await remove(game)
	game=fresh(Store.SCENES[1],saved)
	game._process(1.6)
	check(game.chapter.drained and game.service_links[0].enabled,"Drain finishes and unlocks service links after reload")
	check(not game.water_meshes[0].visible,"Water visual follows restored drain progression")
	game.chapter.read_note("record_ari")
	game.chapter.read_note("record_mira")
	game.chapter.placements.assign([2,0,1])
	game.chapter.restore_register()
	game._save_progress()
	saved=store.load_game()
	await remove(game)
	game=fresh(Store.SCENES[1],saved)
	check(game.chapter.restored and game.chapter.records.size()==3,"Restored register survives loading")
	check(game.name_labels[0].text=="Darma" and game.name_labels[2].text=="Mira","Name cards match the loaded puzzle")
	check(game.service_links[1].enabled and not game.water_meshes[0].visible,"Already drained world stays drained")
	game.save_store=Store.new("/proc/rumah-singgah-test.json")
	check(not game._save_progress(),"Write failure is reported instead of claiming success")
	game._save_and_quit()
	check(is_instance_valid(game) and game.hud.toast.text.contains("belum tersimpan"),"Save & Quit keeps the game open when saving fails")
	await remove(game)
	clean()
	await create_timer(.2).timeout
	print("PASS: " if failures==0 else "FAILED: ",checks," save game checks")
	quit(0 if failures==0 else 1)
