extends SceneTree
const Updater=preload("res://scripts/game_updater.gd")
var checks:=0
var failures:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool,text: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(text)
func envelope(data: Dictionary,key: CryptoKey) -> PackedByteArray:
	var payload:=JSON.stringify(data).to_utf8_buffer()
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(payload)
	var signature:=Crypto.new().sign(HashingContext.HASH_SHA256,hash.finish(),key)
	return JSON.stringify({"algorithm":"rsa-sha256","payload":Marshalls.raw_to_base64(payload),"signature":Marshalls.raw_to_base64(signature)}).to_utf8_buffer()
func run() -> void:
	check(Updater.is_newer("0.10.0","0.2.0"),"Semantic versions compare numerically")
	check(not Updater.is_newer("0.1.0","0.1.0") and not Updater.is_newer("0.0.9","0.1.0"),"Same/older versions never install")
	for invalid in ["01.0.0","-1.0.0","1.2","1.2.3.4","1.2.3-beta","9999.0.0"]:
		check(Updater.version_parts(invalid).is_empty(),"Reject malformed version: "+invalid)
	var key:=Crypto.new().generate_rsa(2048)
	var public_key:=key.save_to_string(true)
	var data: Dictionary={"schema":1,"version":"0.2.0","platforms":{}}
	for system in ["Android","Windows"]:
		data.platforms[system]={"url":Updater.REPO+"/releases/download/v0.2.0/RumahSinggah-0.2.0-"+("android.apk" if system=="Android" else "windows-x64.zip"),"size":2048,"sha256":"a".repeat(64)}
	var good:=envelope(data,key)
	check(Updater.verify_manifest(good,public_key).version=="0.2.0","Valid RSA-signed manifest is accepted")
	check(Updater.verify_manifest(good).is_empty(),"A different signing key cannot authorize releases")
	var modified=JSON.parse_string(good.get_string_from_utf8())
	modified.payload=Marshalls.raw_to_base64(JSON.stringify({"schema":1}).to_utf8_buffer())
	check(Updater.verify_manifest(JSON.stringify(modified).to_utf8_buffer(),public_key).is_empty(),"Changing signed payload invalidates the signature")
	var bad=data.duplicate(true)
	bad.platforms.Android.url="https://example.com/untrusted.apk"
	check(Updater.verify_manifest(envelope(bad,key),public_key).is_empty(),"Even signed packages must come from this repository")
	bad=data.duplicate(true)
	bad.platforms.Windows.size=Updater.MAX_PACKAGE+1
	check(Updater.verify_manifest(envelope(bad,key),public_key).is_empty(),"Oversized packages are rejected")
	bad=data.duplicate(true)
	bad.platforms.Android.sha256="oops"
	check(Updater.verify_manifest(envelope(bad,key),public_key).is_empty(),"Malformed checksums are rejected")
	var updater=Updater.new()
	updater.auto_check_enabled=false
	root.add_child(updater)
	updater.platform="Android"
	updater._manifest_received(HTTPRequest.RESULT_SUCCESS,200,[],good)
	check(updater.phase=="error","Network response still requires the production signing key")
	updater._manifest_received(HTTPRequest.RESULT_CANT_CONNECT,0,[],PackedByteArray())
	check(updater.phase=="error" and updater.message.contains("koneksi"),"Offline state is recoverable and does not block gameplay")
	updater._manifest_received(HTTPRequest.RESULT_SUCCESS,404,[],PackedByteArray())
	check(updater.phase=="current","No release yet is handled without a crash")
	var folder:="user://tests/updater"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var bytes:="test-game-package".repeat(128).to_utf8_buffer()
	var file:=FileAccess.open(folder+"/package.part",FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	# Verification must never touch the actual user's update folder in this test.
	updater.package={"size":bytes.size(),"sha256":"0".repeat(64)}
	updater.downloaded_path=folder+"/package.part"
	updater._verify_package()
	check(updater.phase=="error" and not FileAccess.file_exists(folder+"/package.part"),"Bad package bytes are deleted before any installer runs")
	updater.phase="downloading"
	updater._cancel_download()
	check(updater.phase=="available","Canceled downloads can be retried")
	updater.queue_free()
	await process_frame
	print("PASS: " if failures==0 else "FAILED: ",checks," updater checks")
	quit(0 if failures==0 else 1)
