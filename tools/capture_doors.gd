extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func shot(id: String) -> void:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/doors/"+id+".png")
func _run() -> void:
	root.size=Vector2i(1000,720)
	DirAccess.make_dir_recursive_absolute("res://artifacts/doors")
	var game=load("res://scenes/chapter2.tscn").instantiate()
	root.add_child(game)
	game.begin_game()
	game.haunt_enabled=false
	game.set_process(false)
	game.player.set_physics_process(false)
	game.hud.visible=false
	game.atmosphere.ambient_light_color=Color.WHITE
	game.atmosphere.ambient_light_energy=.45
	var camera:=Camera3D.new()
	camera.fov=65
	game.add_child(camera)
	camera.make_current()
	var light:=OmniLight3D.new()
	light.omni_range=6
	light.light_energy=2
	game.add_child(light)
	for door in game.find_children("*","StaticBody3D",true,false):
		var id: String=door.get_meta("source_mesh","")
		if id not in ["Object_254","Object_246"] or not door.has_meta("hinge"):continue
		var centre: Vector3=door.get_meta("leaf_center")
		camera.global_position=centre+Vector3(2.6,.55,.55)
		camera.look_at(centre)
		light.global_position=centre+Vector3(1.5,1,.5)
		game.player.global_position=centre+Vector3(1.3,0,0)
		await shot(id+"_closed")
		game._open_source_door(door)
		await create_timer(.5).timeout
		await shot(id+"_open")
	game.music.wind.stop()
	game.music.designed.stop()
	await create_timer(.2).timeout
	game.queue_free()
	await process_frame
	await create_timer(.2).timeout
	print("DOOR PREVIEWS COMPLETE")
	quit()
