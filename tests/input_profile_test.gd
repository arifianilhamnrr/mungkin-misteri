extends SceneTree
const Profile = preload("res://scripts/input_profile.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	check(Profile.family("DualSense Wireless Controller") == "playstation", "DualSense detection")
	check(Profile.family("PS4 Controller") == "playstation", "DualShock detection")
	check(Profile.family("Unknown", 0x054c) == "playstation", "Sony USB vendor fallback")
	check(Profile.family("Xbox Series Controller") == "xbox", "Xbox detection")
	check(Profile.family("Unknown", 0x045e) == "xbox", "Microsoft USB vendor fallback")
	var profile := Profile.new()
	check(profile.icon("lighter") == "key_f" and profile.icon("interact") == "key_e", "Keyboard shows only letter assets")
	profile._set_profile("playstation", 3)
	check(profile.icon("lighter") == "ps_r2" and profile.icon("interact") == "ps_cross", "PS trigger and cross icons")
	profile.lighter_binding = "face"
	check(profile.icon("lighter") == "ps_triangle", "PS alternate face binding has its own icon")
	profile._set_profile("xbox", 4)
	check(profile.icon("lighter") == "xbox_rt" and profile.icon("interact") == "xbox_a", "Xbox trigger and A icons")
	var noise := InputEventJoypadMotion.new()
	noise.device = 2
	noise.axis = JOY_AXIS_LEFT_X
	noise.axis_value = 0.1
	profile.observe(noise)
	check(profile.kind == "xbox", "Stick drift does not replace input profile")
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_F
	profile.observe(key)
	check(profile.kind == "keyboard" and profile.device_id == -1, "Keyboard input immediately replaces gamepad prompts")
	var finger := InputEventScreenTouch.new()
	finger.pressed = true
	profile.observe(finger)
	check(profile.kind == "touch", "Real touch selects touch controls")
	var mouse := InputEventMouseMotion.new()
	mouse.device = -1
	mouse.relative = Vector2(30, 0)
	profile.observe(mouse)
	check(profile.kind == "touch", "Touch-emulated mouse does not switch back to keyboard")
	profile._set_profile("playstation", 3)
	profile.disconnected(3)
	check(profile.kind == "keyboard", "Unplugging active pad restores keyboard")
	profile.touch_available = true
	profile._set_profile("playstation", 3)
	profile.disconnected(3)
	check(profile.kind == "touch", "Unplugging pad on mobile restores touch")
	print("PASS: " if failures == 0 else "FAILED: ", checks, " input-profile checks")
	quit(0 if failures == 0 else 1)

func check(condition: bool, description: String) -> void:
	if not condition:
		push_error("FAIL: " + description)
		failures += 1
	checks += 1
