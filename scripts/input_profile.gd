extends RefCounted
signal changed
var kind := "keyboard"
var device_id := -1
var touch_available := false
var last_pad_msec := -1000

func observe(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed or event is InputEventScreenDrag:
		_set_profile("touch", -1)
	elif event is InputEventKey and event.pressed and not event.echo:
		_set_profile("keyboard", -1)
	elif event is InputEventMouseButton and event.pressed and event.device != -1:
		_set_profile("keyboard", -1)
	elif event is InputEventMouseMotion and event.relative.length() > 2.0 and event.device != -1 and Time.get_ticks_msec() - last_pad_msec > 350:
		_set_profile("keyboard", -1)
	elif event is InputEventJoypadButton and event.pressed:
		_set_pad(event.device)
	elif event is InputEventJoypadMotion:
		var intentional: bool = event.axis_value > 0.18 if event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] else absf(event.axis_value) > 0.28
		if intentional:
			_set_pad(event.device)

func _set_pad(id: int) -> void:
	last_pad_msec = Time.get_ticks_msec()
	var info := Input.get_joy_info(id) if id in Input.get_connected_joypads() else {}
	var name := Input.get_joy_name(id) if id in Input.get_connected_joypads() else ""
	_set_profile(family(name + " " + str(info.get("raw_name", "")), int(info.get("vendor_id", 0))), id)

static func family(name: String, vendor: int = 0) -> String:
	name = name.to_lower()
	if vendor == 0x054c or "dualshock" in name or "dualsense" in name or "playstation" in name or "ps4" in name or "ps5" in name or "sony" in name:
		return "playstation"
	if vendor == 0x045e or "xbox" in name or "xinput" in name or "x-input" in name:
		return "xbox"
	return "gamepad"

func _set_profile(next: String, id: int) -> void:
	if next == kind and id == device_id:
		return
	kind = next
	device_id = id
	changed.emit()

func disconnected(id: int) -> void:
	if id == device_id:
		_set_profile("touch" if touch_available else "keyboard", -1)

func icon(action: String) -> String:
	if kind == "keyboard":
		return "key_e" if action == "interact" else "key_f"
	if kind == "touch":
		return "touch"
	if action == "interact":
		return "ps_cross" if kind == "playstation" else "xbox_a"
	return "ps_r2" if kind == "playstation" else "xbox_rt"

func instruction(action: String) -> String:
	if kind == "keyboard":
		return "E" if action == "interact" else "F"
	if kind == "touch":
		return "ikon tangan" if action == "interact" else "ikon korek"
	if action == "interact":
		return "tombol silang" if kind == "playstation" else "A"
	return "R2" if kind == "playstation" else "RT"
