extends SceneTree
var checks:=0
var failures:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func run() -> void:
	var music=load("res://scripts/menu_music.gd").new()
	root.add_child(music)
	if music.player.stream==null:
		check(not music.player.playing,"Public checkout without private menu track remains playable")
	else:
		check(music.player.stream.loop,"The supplied menu track is looped")
		paused=true
		music.enter_menu()
		check(music.player.playing,"Menu BGM plays while the boot menu pauses the scene")
		await create_timer(.25,true).timeout
		check(music.player.volume_db > -55,"Menu BGM fades in")
		var position: float=music.player.get_playback_position()
		music.enter_menu()
		check(music.player.get_playback_position()>=position,"Refreshing the menu does not restart the song")
		music.leave_menu()
		await create_timer(1.2,true).timeout
		check(not music.player.playing,"Entering gameplay fades out and stops the menu track")
		music.enter_menu()
		music._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		check(music.player.stream_paused,"Switching apps silences the menu music")
		music._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		check(not music.player.stream_paused,"Returning to the menu resumes its music")
	music.player.stop()
	paused=false
	await create_timer(.2).timeout
	music.queue_free()
	await process_frame
	var game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled=false
	await process_frame
	if game.menu_audio.player.stream!=null:
		check(game.menu_audio.player.playing and not game.music.wind.playing,"Initial menu plays only menu BGM, not corridor ambience")
	game.begin_game()
	check(game.menu_audio.leaving or game.menu_audio.player.stream==null,"New Game starts the menu fade-out")
	check(game.music.wind.playing or game.music.wind.stream==null,"Gameplay starts the existing ambience")
	game._toggle_pause()
	await create_timer(1.2,true).timeout
	check(not game.menu_audio.player.playing,"Opening pause cannot restart the initial menu music")
	game.queue_free()
	await process_frame
	await create_timer(.2).timeout
	print("PASS: " if failures==0 else "FAILED: ",checks," menu BGM checks")
	quit(0 if failures==0 else 1)
