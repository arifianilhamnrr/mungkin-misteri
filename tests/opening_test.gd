extends SceneTree
const Opening = preload("res://scripts/opening.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func _run() -> void:
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/boot.tscn", "The game starts with the opening")
	for file in ["app_icon", "icon_foreground", "icon_background", "icon_monochrome", "splash_icon"]:
		check(ResourceLoader.exists("res://assets/ui/boot/%s.png" % file), "Icon exists: " + file)
	var opening = Opening.new()
	opening.target = "res://scenes/main.tscn"
	opening.with_house = true
	root.add_child(opening)
	check(opening.parts.size() == 8 and opening.letters.size() == "RUMAH SINGGAH".length(), "House and name are built from their pieces")
	await create_timer(0.4).timeout
	check(opening.named_for < 0.0 and current_scene == null, "The house is shown first")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	opening._input(tap)
	check(opening.named_for >= 0.0 and opening.world == null, "A tap skips to the name")
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and is_instance_valid(opening): await process_frame
	check(not is_instance_valid(opening), "The opening leaves by itself")
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn" and current_scene.hud.menu.visible, "And the menu is there")
	if current_scene != null: current_scene.queue_free()
	await create_timer(0.2).timeout
	print("PASS: " if failures == 0 else "FAILED: ", checks, " opening checks")
	quit(0 if failures == 0 else 1)
