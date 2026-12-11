extends SceneTree
var game
var updater
func _initialize() -> void: call_deferred("run")
func shot(name: String) -> void:
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/updater/"+name+".png")
func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://artifacts/updater")
	root.size=Vector2i(960,540)
	updater=root.get_node_or_null("GameUpdater")
	if updater==null:
		updater=load("res://scripts/game_updater.gd").new()
		updater.name="GameUpdater"
		updater.auto_check_enabled=false
		root.add_child(updater)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.saved_progress={"scene":"res://scenes/chapter2.tscn"}
	game._refresh_save_menu()
	await shot("menu-small")
	updater.platform="Android"
	updater._set_status("available","Versi 0.2.0 tersedia untuk Android (125.4 MB). Save game tetap tersimpan.\nAndroid akan meminta konfirmasi pemasangan.")
	updater.open_menu()
	await shot("android-ready")
	updater._set_status("downloading","Mengunduh pembaruan…")
	updater.set_process(false)
	updater.progress.value=42
	updater.details.text="Mengunduh untuk Android\n52.7 / 125.4 MB • 42%"
	await shot("download-progress")
	updater._set_status("error","Pembaruan belum bisa diperiksa. Periksa koneksi lalu coba lagi; game tetap bisa dimainkan.")
	await shot("offline-error")
	game.queue_free()
	updater.queue_free()
	await process_frame
	await create_timer(.2).timeout
	quit()
