extends Node
## Survives scene changes so Continue can fade the menu track into gameplay smoothly.
var player: AudioStreamPlayer
var fade: Tween
var leaving:=false
func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	player=AudioStreamPlayer.new()
	player.name="MenuBGM"
	player.process_mode=Node.PROCESS_MODE_ALWAYS
	preload("res://scripts/settings.gd").ensure()
	player.bus="Music"
	player.volume_db=-55
	var path:="res://assets/audio/menu.ogg"
	if ResourceLoader.exists(path):
		var stream: AudioStreamOggVorbis=load(path)
		stream.loop=true
		player.stream=stream
	add_child(player)
func enter_menu() -> void:
	if player.stream==null or player.playing and not leaving: return
	if fade!=null and fade.is_valid(): fade.kill()
	leaving=false
	if not player.playing:
		player.volume_db=-55
		player.play()
	fade=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_property(player,"volume_db",-20.0,1.2)
func leave_menu() -> void:
	if not player.playing or leaving: return
	if fade!=null and fade.is_valid(): fade.kill()
	leaving=true
	fade=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_property(player,"volume_db",-55.0,1.0)
	fade.tween_callback(player.stop)
func _notification(what: int) -> void:
	if player==null: return
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_APPLICATION_PAUSED:
		player.stream_paused=true
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN or what==NOTIFICATION_APPLICATION_RESUMED:
		player.stream_paused=false
func _exit_tree() -> void:
	if is_instance_valid(player):
		player.stop()
		player.stream=null
