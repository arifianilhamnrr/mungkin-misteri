extends SceneTree
var game
func _initialize() -> void: call_deferred("run")
func shot(name: String) -> void:
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/features/"+name+".png")
func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://artifacts/features")
	root.size=Vector2i(1280,720)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled=false
	game.saved_progress={"scene":"res://scenes/chapter2.tscn"}
	game._refresh_save_menu()
	await shot("continue-desktop")
	root.size=Vector2i(960,540)
	await shot("continue-small")
	game._start_requested()
	await shot("new-game-confirmation")
	game.hud.new_game_dialog.hide()
	root.size=Vector2i(1280,720)
	game.begin_game()
	game.player.set_physics_process(false)
	game.set_process(false)
	game.pick_up_lighter()
	game.player.lighter.state=3
	game.player.lighter.cooldown_remaining=5
	game.player.lighter.heat_seconds=40
	game.player.lighter.has_extinguished=true
	game.player._update_flame(0)
	game.hud.toast.text=""
	game.hud.update_lighter(game.player.lighter,0)
	game.hud.set_prompt("interact", "")
	await shot("no-heat-hud")
	game._start_haunt(5)
	game._advance_ghost(.8)
	await shot("doll-in-game")
	game._begin_blackout(7)
	game._advance_blackout(.8)
	await shot("blackout")
	game._toggle_pause()
	await shot("paused-blackout")
	game.queue_free()
	await process_frame
	paused=false
	# Bright standalone QA views make shape/orientation of the assets reviewable.
	var stage:=Node3D.new()
	root.add_child(stage)
	var camera:=Camera3D.new()
	camera.position=Vector3(0,1,4.0)
	camera.fov=45
	stage.add_child(camera)
	camera.look_at(Vector3(0,.85,0))
	camera.make_current()
	var environment:=WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color(.025,.03,.04)
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color(.8,.85,1)
	environment.environment.ambient_light_energy=.65
	stage.add_child(environment)
	var light:=DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-30,-35,0)
	light.light_energy=1.5
	stage.add_child(light)
	for id in ["creeping_flesh","flyboy","doll_head"]:
		var model=load("res://assets/runtime/"+id+".scn").instantiate()
		var dimensions: Vector3=model.get_meta("dimensions")
		model.scale=Vector3.ONE*1.7/dimensions.y
		stage.add_child(model)
		await shot(id)
		model.queue_free()
		await process_frame
	stage.queue_free()
	await process_frame
	await create_timer(.3).timeout
	quit()
