extends "res://scripts/chapter.gd"
## Chapter 2: repair a pump, recover three accounts, reconstruct the register.
const NAMES: Array[String] = ["Ari", "Mira", "Darma"]
const ACTIONS: Array[String] = ["Membangunkan", "Membuka pintu", "Membawa air"]
const PUMP_ORDER: Array[int] = [1,0,2]
const REGISTER_ORDER: Array[int] = [2,0,1]
var has_wheel := false
var pump_mounted := false
var pump_progress := 0
var drain_remaining := -1.0
var drained := false
var records: Dictionary = {}
var placements: Array[int] = [-1,-1,-1]
var restored := false
const ARCHIVE_NOTES := {
	"maintenance": ["CATATAN TEKNISI • KOLAM PENAMPUNG", "Arsip bawah menempati bekas kolam penampung bangunan. Pintu kolam terkunci selama saluran belum dikuras.\n\nRoda katup cadangan disimpan di lorong servis BARAT: keluar dari ruang ini, ikuti lorong sampai simpang, lalu belok kiri. Ambil roda sebelum pagar saluran, lalu kembali ke panel di ruangan masuk ini.\n\nPasang roda, kemudian putar: SIRKULASI → PEMBUANGAN → PENGAMAN. Jika salah, ulang dari awal.\n\nTurun ke dasar kolam lewat tangga servis. Jembatan besi yang ambruk sudah kututup papan, jadi bisa diseberangi pelan-pelan. Tangga di sisi BARAT kolam naik ke pintu hijau, menuju ruang perawat.\n\nDaftar nama asli tersebar di sekitar kolam. Bawa ketiga kesaksian kembali ke meja pencatatan. Cocokkan orang dengan tindakannya, bukan dengan keyakinannya."],
	"record_darma": ["BERKAS DARMA • DUA KETUKAN", "Namaku Darma. Ketika asap memenuhi lorong, aku mengetuk setiap kamar. Dua ketukan, lalu menunggu jawaban. Aku tidak bertanya bagaimana mereka beribadah sebelum membangunkannya.\n\nSetelah penghuni terbangun, Ari membuka pintu-pintu yang macet. Sesudah itu Mira dan para penghuni kembali membawa air.\n\nPada daftar yang baru, namaku ditutup tinta. Tindakanku tetap bisa dibaca pada lembar aslinya: MEMBANGUNKAN.\n\nCatat namaku di meja ruangan masuk, setelah ketiga berkas ditemukan."],
	"record_ari": ["BERKAS ARI • EMPAT PINTU", "Aku Ari, penjaga malam. Darma membangunkan penghuni sebelum aku berhasil membuka empat pintu. Kami menyisihkan tempat bagi setiap orang untuk berdoa dengan caranya sendiri. Tidak ada yang diminta mengganti keyakinan agar boleh berlindung.\n\nSaat pintu terakhir terbuka, Mira mengumpulkan orang untuk membawa air.\n\nBeberapa hari kemudian beredar kabar bahwa hanya satu kelompok yang menolong. Catatan ini membuktikan kami bekerja bersama. Tindakanku: MEMBUKA PINTU."],
	"record_mira": ["BERKAS MIRA • ENAM PEMBAWA AIR", "Aku Mira, perawat rumah singgah. Sesudah Darma membangunkan penghuni dan Ari membuka pintu, aku mengajak lima orang kembali membawa air. Enam orang, beberapa cara berdoa, satu pekerjaan yang harus diselesaikan.\n\nKami menolak ajakan untuk menolong kelompok sendiri saja. Orang yang membutuhkan pertolongan tetap manusia, siapa pun ia.\n\nNama kami hilang dari salinan, tetapi daftar asli masih utuh. Tindakanku: MEMBAWA AIR.\n\nKembalikan urutan tindakan ke meja pencatatan. Pintu pemeriksaan di belakang kolam membutuhkan daftar yang telah dipulihkan."],
	"restored": ["DAFTAR ASLI • NAMA-NAMA YANG DIPULIHKAN", "Darma membangunkan penghuni. Ari membuka pintu. Mira membawa air bersama lima orang lain.\n\nNama mereka dihapus agar kisah pertolongan itu tampak milik satu kelompok. Daftar asli menunjukkan hal sebaliknya: perbedaan keyakinan tidak menghalangi mereka saling menjaga.\n\nDaftar telah disalin kembali tanpa menghapus siapa pun. Bawa ke pintu pemeriksaan di BELAKANG kolam. Arsip ini milik semua orang yang pernah berlindung di sini."]
}
func read_note(id: String) -> Array:
	if id.begins_with("record_") and ARCHIVE_NOTES.has(id):
		records[id] = true
		witnesses[id] = true
	return ARCHIVE_NOTES.get(id,ARCHIVE_NOTES.maintenance)
func take_wheel() -> void:
	has_wheel = true
	has_fuse = true
func mount_pump() -> String:
	if not has_wheel: return "Roda katup hilang. Cari di lorong servis barat, sebelum pagar saluran."
	if pump_mounted: return "Roda sudah terpasang. Ikuti urutan katup pada catatan teknisi."
	pump_mounted = true
	return "Roda terpasang. Atur tiga katup sesuai catatan teknisi."
func turn_valve(index: int) -> String:
	if not pump_mounted: return "Pasang roda katup terlebih dahulu."
	if drained: return "Kolam sudah dikuras. Cari tiga berkas di area kolam."
	if drain_remaining >= 0: return "Pompa sedang menguras saluran."
	if index != PUMP_ORDER[pump_progress]:
		pump_progress = 0
		return "Urutan keliru. Ulangi: periksa kembali catatan teknisi."
	pump_progress += 1
	if pump_progress == 3:
		drain_remaining = 2.5
		return "Pompa bekerja. Pintu kolam akan terbuka setelah saluran surut."
	return "Katup bergerak. Lanjutkan urutan berikutnya."
func advance(delta: float) -> bool:
	if drain_remaining < 0 or drained: return false
	drain_remaining = maxf(0,drain_remaining-delta)
	if drain_remaining == 0:
		drained = true
		power_on = true
		return true
	return false
func cycle_name(index: int) -> String:
	if records.size() < 3: return "Temukan ketiga berkas sebelum menyusun daftar."
	if restored: return "Nama-nama sudah dipulihkan. Bawa daftar ke pintu belakang kolam."
	placements[index] = (placements[index]+1)%3
	return NAMES[placements[index]]
func restore_register() -> String:
	if not drained or records.size() < 3: return "Daftar belum lengkap. Cari tiga berkas di sekitar kolam."
	if placements != REGISTER_ORDER: return "Nama belum sesuai tindakan. Baca kembali ketiga kesaksian."
	restored = true
	return "Daftar asli berhasil dipulihkan. Bawa ke pintu pemeriksaan di belakang kolam."

func save_data() -> Dictionary:
	var data:=super.save_data()
	data.merge({"has_wheel":has_wheel,"pump_mounted":pump_mounted,"pump_progress":pump_progress,"drain_remaining":drain_remaining,"drained":drained,"records":records.keys(),"placements":placements.duplicate(),"restored":restored})
	return data
func restore_data(data: Dictionary) -> void:
	super.restore_data(data)
	has_wheel=data.has_wheel
	pump_mounted=data.pump_mounted
	pump_progress=data.pump_progress
	drain_remaining=data.drain_remaining
	drained=data.drained
	restored=data.restored
	records.clear()
	witnesses.clear()
	for id in data.records:
		if id is String and id.begins_with("record_") and ARCHIVE_NOTES.has(id):
			records[id]=true
			witnesses[id]=true
	for i in 3: placements[i]=int(data.placements[i])
