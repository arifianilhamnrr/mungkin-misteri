extends RefCounted
## Data only: a versioned JSON snapshot, written atomically with one known-good backup.
const VERSION := 1
const SCENES := ["res://scenes/main.tscn","res://scenes/chapter2.tscn"]
var path: String
var last_error := ""
func _init(file_path: String = "user://savegame.json") -> void:
	path=file_path
static func _number(value) -> bool:
	return (value is int or value is float) and is_finite(float(value))
static func _integer(value) -> bool:
	return _number(value) and value == floor(float(value))
static func valid(data) -> bool:
	if not data is Dictionary or data.get("version") != VERSION or data.get("scene") not in SCENES: return false
	for key in ["player","chapter","world"]:
		if not data.get(key) is Dictionary: return false
	var p: Dictionary=data.player
	if not p.get("position") is Array or p.position.size()!=3: return false
	for coordinate in p.position:
		if not _number(coordinate) or absf(coordinate)>150: return false
	if not _number(p.get("yaw")) or not _number(p.get("pitch")): return false
	if not p.get("lighter") is Dictionary: return false
	var lighter: Dictionary=p.lighter
	if not _integer(lighter.get("state")) or (lighter.state<0 or lighter.state>3): return false
	if not _number(lighter.get("heat")) or lighter.heat<0 or lighter.heat>40: return false
	if not _number(lighter.get("cooldown")) or lighter.cooldown<0 or lighter.cooldown>5: return false
	if not lighter.get("extinguished") is bool: return false
	if not _number(data.get("elapsed")) or data.elapsed<0 or not data.get("finished") is bool: return false
	var chapter: Dictionary=data.chapter
	for key in ["has_fuse","power_on","has_key"]:
		if not chapter.get(key) is bool: return false
	if not chapter.get("witnesses") is Array or chapter.witnesses.size()>3: return false
	if not _valid_indices(chapter.get("digits"),0,9): return false
	if data.scene==SCENES[1]:
		for key in ["has_wheel","pump_mounted","drained","restored"]:
			if not chapter.get(key) is bool: return false
		if not _integer(chapter.get("pump_progress")) or chapter.pump_progress<0 or chapter.pump_progress>3: return false
		if not _number(chapter.get("drain_remaining")) or chapter.drain_remaining< -1 or chapter.drain_remaining>2.5: return false
		if not chapter.get("records") is Array or chapter.records.size()>3: return false
		if not _valid_indices(chapter.get("placements"),-1,2): return false
	var world: Dictionary=data.world
	if not world.get("candles") is Array or world.candles.size()>16: return false
	for lit in world.candles:
		if not lit is bool: return false
	for key in ["first_candle","ghost_seen"]:
		if not world.get(key) is bool: return false
	if not _number(world.get("cooldown")) or world.cooldown<0 or world.cooldown>44: return false
	if not world.get("encounters") is Array or world.encounters.size()!=7: return false
	for event in world.encounters:
		if not event is Dictionary or not event.get("enabled") is bool or not event.get("done") is bool: return false
		if not _number(event.get("rearm",0)) or event.get("rearm",0)<0 or event.get("rearm",0)>90: return false
	if data.scene==SCENES[1]:
		if not world.get("doors") is Dictionary or world.doors.size()>5: return false
		for id in world.doors:
			if id not in ["Object_252","Object_250","Object_254","Object_241","Object_246"]: return false
			var angle=world.doors[id]
			if not _number(angle) or not (is_zero_approx(angle) or is_equal_approx(absf(angle),PI/2)): return false
	return true
static func _valid_indices(values, lower: int, upper: int) -> bool:
	if not values is Array or values.size()!=3: return false
	for value in values:
		if not _integer(value) or value<lower or value>upper: return false
	return true
func _read(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path): return {}
	var file:=FileAccess.open(file_path,FileAccess.READ)
	if file==null or file.get_length()>131072: return {}
	var parser:=JSON.new()
	if parser.parse(file.get_as_text())!=OK: return {}
	var data=parser.data
	return data if valid(data) else {}
func load_game() -> Dictionary:
	var data:=_read(path)
	return data if not data.is_empty() else _read(path+".bak")
func write_game(data: Dictionary) -> bool:
	last_error=""
	if not valid(data):
		last_error="Data simpan tidak valid."
		return false
	var absolute:=ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())!=OK:
		last_error="Folder penyimpanan tidak bisa dibuat."
		return false
	var temporary:=absolute+".tmp"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:
		last_error="Berkas simpan tidak bisa ditulis."
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var error:=file.get_error()
	file.close()
	if error!=OK:
		DirAccess.remove_absolute(temporary)
		last_error="Penyimpanan belum selesai."
		return false
	if FileAccess.file_exists(absolute):
		if not _read(path).is_empty():
			if FileAccess.file_exists(absolute+".bak"): DirAccess.remove_absolute(absolute+".bak")
			error=DirAccess.rename_absolute(absolute,absolute+".bak")
		else:
			error=DirAccess.remove_absolute(absolute)
		if error!=OK:
			DirAccess.remove_absolute(temporary)
			last_error="Berkas simpan lama tidak bisa diperbarui."
			return false
	if DirAccess.rename_absolute(temporary,absolute)!=OK:
		last_error="Berkas simpan baru belum bisa dipasang."
		return false
	return true
