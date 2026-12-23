extends Node
## Downloads verified releases only. Installation always follows an explicit button press.
const UISkin=preload("res://scripts/ui_skin.gd")
signal status_changed(text: String)
const REPO := "https://github.com/arifianilhamnrr/mungkin-misteri"
const FEED := REPO+"/releases/latest/download/update-manifest.json"
const PUBLIC_KEY := "res://assets/security/update-signing.pub"
const MAX_PACKAGE := 536870912
var phase := "idle"
var message := ""
var release: Dictionary = {}
var package: Dictionary = {}
var platform := ""
var downloaded_path := ""
var manifest_request: HTTPRequest
var package_request: HTTPRequest
var panel: ConfirmationDialog
var details: Label
var progress: ProgressBar
var cancel_download: Button
var auto_check_enabled := not ("--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args())

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	platform=OS.get_name()
	manifest_request=HTTPRequest.new()
	manifest_request.timeout=20
	manifest_request.body_size_limit=65536
	manifest_request.use_threads=true
	add_child(manifest_request)
	manifest_request.request_completed.connect(_manifest_received)
	package_request=HTTPRequest.new()
	package_request.timeout=600
	package_request.body_size_limit=MAX_PACKAGE
	package_request.use_threads=true
	add_child(package_request)
	package_request.request_completed.connect(_package_received)
	_build_panel()
	if auto_check_enabled and platform in ["Android","Windows"]:
		get_tree().create_timer(3).timeout.connect(check_updates)

static func version_parts(version: String) -> Array[int]:
	var parts: Array[int]=[]
	var values:=version.split(".")
	if values.size()!=3: return parts
	for value in values:
		if value.is_empty() or not value.is_valid_int() or str(int(value))!=value or int(value)<0 or int(value)>999: return []
		parts.append(int(value))
	return parts

static func is_newer(candidate: String,current: String) -> bool:
	var a:=version_parts(candidate)
	var b:=version_parts(current)
	if a.size()!=3 or b.size()!=3: return false
	for i in 3:
		if a[i]!=b[i]: return a[i]>b[i]
	return false

static func verify_manifest(bytes: PackedByteArray,key_text: String="") -> Dictionary:
	if bytes.size()>65536: return {}
	var parser:=JSON.new()
	if parser.parse(bytes.get_string_from_utf8())!=OK or not parser.data is Dictionary: return {}
	var envelope: Dictionary=parser.data
	if envelope.get("algorithm")!="rsa-sha256" or not envelope.get("payload") is String or not envelope.get("signature") is String: return {}
	var payload:=Marshalls.base64_to_raw(envelope.payload)
	var signature:=Marshalls.base64_to_raw(envelope.signature)
	var key:=CryptoKey.new()
	if key.load_from_string(FileAccess.get_file_as_string(PUBLIC_KEY) if key_text.is_empty() else key_text,true)!=OK: return {}
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(payload)
	if not Crypto.new().verify(HashingContext.HASH_SHA256,hash.finish(),signature,key): return {}
	if parser.parse(payload.get_string_from_utf8())!=OK or not parser.data is Dictionary: return {}
	var data: Dictionary=parser.data
	if data.get("schema")!=1 or not data.get("version") is String or version_parts(data.version).size()!=3: return {}
	if not data.get("platforms") is Dictionary: return {}
	for system in ["Android","Windows"]:
		var entry=data.platforms.get(system)
		if not entry is Dictionary or not entry.get("url") is String or not entry.get("sha256") is String: return {}
		var suffix: String="android.apk" if system=="Android" else "windows-x64.zip"
		if entry.url!=REPO+"/releases/download/v"+data.version+"/RumahSinggah-"+data.version+"-"+suffix: return {}
		if entry.sha256.length()!=64 or not entry.sha256.is_valid_hex_number(false): return {}
		if not (entry.get("size") is int or entry.get("size") is float) or not is_finite(entry.size) or entry.size<1024 or entry.size>MAX_PACKAGE or entry.size!=floor(entry.size): return {}
	return data

func _build_panel() -> void:
	var layer:=CanvasLayer.new()
	layer.layer=40
	add_child(layer)
	panel=ConfirmationDialog.new()
	panel.theme=UISkin.theme()
	panel.title="Pembaruan Rumah Singgah"
	panel.min_size=Vector2i(560,250)
	panel.cancel_button_text="TUTUP"
	panel.dialog_hide_on_ok=false
	panel.get_ok_button().custom_minimum_size=Vector2(190,48)
	panel.get_cancel_button().custom_minimum_size=Vector2(140,48)
	panel.confirmed.connect(_primary_action)
	panel.close_requested.connect(_closed)
	panel.canceled.connect(_closed)
	layer.add_child(panel)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",18)
	panel.add_child(stack)
	details=Label.new()
	details.custom_minimum_size=Vector2(520,110)
	details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	details.add_theme_font_size_override("font_size",19)
	stack.add_child(details)
	progress=ProgressBar.new()
	progress.custom_minimum_size.y=12
	progress.show_percentage=false
	progress.visible=false
	stack.add_child(progress)
	cancel_download=panel.add_button("BATALKAN UNDUHAN",false,"cancel_download")
	cancel_download.custom_minimum_size=Vector2(190,48)
	cancel_download.visible=false
	cancel_download.pressed.connect(_cancel_download)

func open_menu() -> void:
	panel.popup_centered(Vector2i(620,285))
	panel.get_cancel_button().grab_focus()
	if phase in ["idle","error","current"]: check_updates()
	else: _render()

func _set_status(next: String,text: String) -> void:
	phase=next
	message=text
	status_changed.emit(text)
	_render()

func _render() -> void:
	if details==null: return
	details.text="Versi terpasang: %s • %s\n\n%s" % [ProjectSettings.get_setting("application/config/version","0.1.0"),platform,message]
	var primary:=panel.get_ok_button()
	primary.visible=phase not in ["checking","downloading","verifying","installing"]
	primary.text="UNDUH & PASANG" if phase=="available" else ("PASANG PEMBARUAN" if phase=="ready" else "PERIKSA LAGI")
	primary.disabled=platform not in ["Android","Windows"]
	progress.visible=phase=="downloading"
	cancel_download.visible=phase=="downloading"
	panel.get_cancel_button().disabled=phase=="installing"

func check_updates() -> void:
	if phase in ["checking","downloading","verifying","ready","installing"]: return
	_set_status("checking","Memeriksa pembaruan…")
	var error:=manifest_request.request(FEED,["Accept: application/json","User-Agent: RumahSinggah-Updater"])
	if error!=OK: _set_status("error","Tidak bisa memulai pemeriksaan. Coba lagi.")

func _manifest_received(result: int,code: int,_headers: PackedStringArray,body: PackedByteArray) -> void:
	if code==404:
		_set_status("current","Belum ada pembaruan yang diterbitkan.")
		return
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		_set_status("error","Pembaruan belum bisa diperiksa. Periksa koneksi lalu coba lagi; game tetap bisa dimainkan.")
		return
	release=verify_manifest(body)
	if release.is_empty():
		_set_status("error","Tanda tangan informasi pembaruan tidak valid. Unduhan dibatalkan.")
		return
	if platform not in ["Android","Windows"]:
		_set_status("current","Pemasangan dalam aplikasi tersedia untuk Android dan Windows.")
		return
	if not is_newer(release.version,ProjectSettings.get_setting("application/config/version","0.1.0")):
		_set_status("current","Kamu sudah memakai versi terbaru.")
		return
	package=release.platforms[platform]
	_set_status("available","Versi %s tersedia untuk %s (%.1f MB). Save game tetap tersimpan.\n%s" % [release.version,platform,package.size/1048576.0,"Android akan meminta konfirmasi pemasangan." if platform=="Android" else "Game akan ditutup sebentar, diperbarui, lalu dibuka kembali."])

func _primary_action() -> void:
	# ConfirmationDialog hides on confirmation; keep progress and installer guidance visible.
	panel.popup_centered(Vector2i(620,285))
	match phase:
		"available": _download()
		"ready": _install()
		_: check_updates()

func _download() -> void:
	if OS.has_feature("editor"):
		_set_status("error","Pembaruan hanya dipasang dari aplikasi rilis, bukan sesi editor.")
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://updates"))!=OK:
		_set_status("error","Folder pembaruan tidak bisa dibuat. Periksa ruang penyimpanan.")
		return
	downloaded_path="user://updates/package.part"
	package_request.download_file=downloaded_path
	_set_status("downloading","Mengunduh pembaruan…")
	var error:=package_request.request(package.url,["User-Agent: RumahSinggah-Updater"])
	if error!=OK: _set_status("error","Unduhan tidak bisa dimulai. Coba lagi.")

func _process(_delta: float) -> void:
	if phase=="downloading":
		var received:=package_request.get_downloaded_bytes()
		progress.value=100.0*received/maxf(1,package.size)
		details.text="Mengunduh untuk %s\n%.1f / %.1f MB • %d%%" % [platform,received/1048576.0,package.size/1048576.0,int(progress.value)]

func _package_received(result: int,code: int,_headers: PackedStringArray,_body: PackedByteArray) -> void:
	if phase!="downloading": return
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		_remove_partial()
		_set_status("error","Unduhan terputus atau penyimpanan penuh. Coba lagi.")
		return
	_set_status("verifying","Memverifikasi paket pembaruan…")
	call_deferred("_verify_package")

func _verify_package() -> void:
	var file:=FileAccess.open(downloaded_path,FileAccess.READ)
	var size:=file.get_length() if file!=null else -1
	if file!=null: file.close()
	if size!=int(package.size) or FileAccess.get_sha256(downloaded_path)!=package.sha256.to_lower():
		_remove_partial()
		_set_status("error","Paket tidak cocok dengan tanda tangan rilis. Unduh ulang pembaruan.")
		return
	var target: String="user://updates/update.apk" if platform=="Android" else "user://updates/update.zip"
	if FileAccess.file_exists(target): DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(downloaded_path),ProjectSettings.globalize_path(target))!=OK:
		_set_status("error","Paket tidak bisa disiapkan. Periksa penyimpanan lalu coba lagi.")
		return
	downloaded_path=target
	_set_status("ready","Paket sudah diverifikasi. Pilih Pasang Pembaruan untuk melanjutkan.")

func _install() -> void:
	var scene:=get_tree().current_scene
	if scene!=null and scene.has_method("_prepare_update_install") and not scene._prepare_update_install():
		_set_status("ready","Save belum berhasil. Tutup panel, periksa penyimpanan, lalu coba lagi.")
		return
	if platform=="Android":
		if not Engine.has_singleton("RumahUpdateInstaller"):
			_set_status("error","Pemasang Android tidak tersedia pada build ini.")
			return
		var result: int=Engine.get_singleton("RumahUpdateInstaller").installUpdate(ProjectSettings.globalize_path(downloaded_path))
		if result==1:
			_set_status("ready","Izinkan pemasangan dari Rumah Singgah pada pengaturan Android, lalu kembali dan tekan Pasang Pembaruan.")
		elif result==0:
			_set_status("ready","Konfirmasi pemasangan pada layar Android. Jika dibatalkan, kamu bisa mencoba lagi.")
		else:
			_set_status("error","Android menolak paket pembaruan (%d). Paket harus lebih baru dan ditandatangani penerbit yang sama." % result)
	elif platform=="Windows":
		var script_path:=ProjectSettings.globalize_path("user://updates/install-update.ps1")
		var script:=FileAccess.open(script_path,FileAccess.WRITE)
		if script==null:
			_set_status("ready","Pemasang belum bisa disiapkan. Periksa penyimpanan lalu coba lagi.")
			return
		script.store_string(FileAccess.get_file_as_string("res://scripts/update/install-update.ps1"))
		script.close()
		var executable:=OS.get_executable_path()
		var probe_path:=executable.get_base_dir().path_join(".rumah-update-write-test")
		var probe:=FileAccess.open(probe_path,FileAccess.WRITE)
		if probe==null:
			_set_status("ready","Folder game tidak bisa ditulis. Pindahkan game ke folder milikmu, lalu coba lagi.")
			return
		probe.close()
		DirAccess.remove_absolute(probe_path)
		var pid:=OS.create_process("powershell.exe",PackedStringArray(["-NoProfile","-ExecutionPolicy","Bypass","-File",script_path,"-ParentPid",str(OS.get_process_id()),"-Archive",ProjectSettings.globalize_path(downloaded_path),"-InstallDir",executable.get_base_dir(),"-ExpectedHash",package.sha256]))
		if pid<0:
			_set_status("ready","Pemasang Windows tidak bisa dibuka. Coba lagi.")
			return
		_set_status("installing","Memasang pembaruan. Game akan dibuka kembali…")
		get_tree().quit()

func _remove_partial() -> void:
	if not downloaded_path.is_empty() and FileAccess.file_exists(downloaded_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(downloaded_path))
func _cancel_download() -> void:
	package_request.cancel_request()
	_remove_partial()
	_set_status("available","Unduhan dibatalkan. Pilih Unduh & Pasang untuk mencoba lagi.")
func _closed() -> void:
	# Closing the panel does not interrupt a download. It remains visible when reopened.
	pass
