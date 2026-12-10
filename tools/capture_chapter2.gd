extends SceneTree
var game
func _initialize() -> void:
	call_deferred("_run")
func shot(id: String) -> void:
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/location/chapter2_"+id+".png")
func _run() -> void:
	root.size = Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute("res://artifacts/location")
	game = load("res://scenes/chapter2.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	game.set_process_input(false)
	game.begin_game()
	game.player.set_physics_process(false)
	game.player.camera.rotation = Vector3(-.08,0,0)
	await shot("entry")
	game.player.position = Vector3(1.1,.06,25)
	game.player.camera.look_at(Vector3(2.7,1.2,24.9))
	await shot("pump")
	game.player.lighter.calm_failure_chance = 0
	game.player.lighter.set_holding(true)
	game.player.lighter.advance(1,0)
	game.player.lighter.set_holding(false)
	game.player._update_flame(0)
	game.player.position = Vector3(-.3,-1.16,-23)
	game.player.camera.look_at(Vector3(-.5,-1.5,-32))
	await shot("pool")
	game.player.position = Vector3(-.5,-2.3,-28)
	game.player.camera.look_at(Vector3(-13,-1.6,-34))
	await shot("basin")
	game.player.position = Vector3(-1.4,.06,30.5)
	game.player.camera.look_at(Vector3(-1.4,1.04,28.75))
	for i in 3: game.name_labels[i].text = game.chapter.NAMES[game.chapter.REGISTER_ORDER[i]]
	await shot("register")
	game._finish_chapter()
	await shot("ending")
	paused = false
	game.queue_free()
	await process_frame
	await create_timer(.2).timeout
	print("CHAPTER 2 PREVIEWS COMPLETE")
	quit()
