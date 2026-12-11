extends RefCounted
## Progress is driven by discoveries, not a minimum-duration timer.
var has_fuse := false
var power_on := false
var witnesses: Dictionary = {}
var digits: Array[int] = [0, 0, 0]
var has_key := false
const CODE: Array[int] = [2, 4, 6]
const NOTES := {
	"ledger": ["CATATAN PENGELOLA", "Lampu darurat padam. Sekring cadangan tersimpan di ujung gudang barat. Dari simpang masuk, belok kiri dan ikuti lorong mengitari ruang saksi. Bawa kembali ke panel dekat pintu masuk.\n\nSetelah listrik pulih, carilah tiga kesaksian: ruang saksi barat, arsip timur, dan ruang penjaga. Angkanya membuka peti di ruang pengelola, jalur barat. Kunci di dalamnya membuka pintu arsip bawah.\n\nBangunan ini pernah menerima siapa pun tanpa menanyakan keyakinannya. Mengapa nama para penolong justru dicoret?"],
	"witness_0": ["KESAKSIAN I • RUANG SAKSI", "Aku mendengar dua ketukan saat asap menutup pintu. Orang yang membangunkanku tidak pernah beribadah di tempat yang sama denganku. Ia tetap kembali untuk memastikan kamarku kosong.\n\nKami belajar mendengarkan sebelum menghakimi. Perbedaan bukan alasan untuk membiarkan seseorang dalam bahaya.\n\nAngka PERTAMA peti: jumlah ketukan, 2. Kesaksian berikutnya disimpan di arsip timur. Pintu timur memerlukan listrik."],
	"witness_1": ["KESAKSIAN II • ARSIP TIMUR", "Empat kamar sudah terbuka. Di kamar terakhir, orang-orang masih mencari seseorang untuk disalahkan. Penjaga meminta kami berhenti menyebut nama kelompok dan mulai menghitung siapa yang belum keluar.\n\nTidak seorang pun boleh dipaksa mengikuti ibadah orang lain. Malam itu, kami menyediakan ruang bagi setiap orang dan menjaga pintu mereka bersama.\n\nAngka KEDUA peti: kamar yang terbuka, 4. Kesaksian terakhir ada di ruang penjaga, ujung jalur timur."],
	"witness_2": ["KESAKSIAN III • RUANG PENJAGA", "Enam orang kembali membawa air. Mereka berdoa dengan cara berbeda; mereka mengangkat ember yang sama. Kami menolong karena ada manusia yang membutuhkan, bukan karena kami memiliki keyakinan yang sama.\n\nSimpan perbedaan itu tanpa kekerasan. Jaga kebebasan orang lain seperti menjaga kebebasanmu sendiri.\n\nAngka KETIGA peti: pembawa air, 6. Kembali lewat lorong utara, lalu turun ke ruang pengelola di jalur barat. Peti menyimpan kunci arsip bawah."]
}

func read_note(id: String) -> Array:
	if id.begins_with("witness_") and NOTES.has(id):
		witnesses[id] = true
	return NOTES.get(id, NOTES.ledger)

func turn_dial(index: int) -> void:
	if index >= 0 and index < 3 and not has_key:
		digits[index] = (digits[index] + 1) % 10

func open_chest() -> String:
	if has_key:
		return "Peti sudah kosong. Bawa kunci ke pintu arsip bawah di ujung utara."
	if not power_on:
		return "Kunci pengaman peti belum aktif. Pulihkan panel listrik dekat pintu masuk."
	if witnesses.size() < 3:
		return "Ada tiga kolom kesaksian pada peti. Temukan catatan ruang saksi, arsip timur, dan ruang penjaga."
	if digits != CODE:
		return "Angka belum cocok. Putar tiga roda sesuai urutan kesaksian I, II, dan III."
	has_key = true
	return "Peti terbuka. Kunci arsip ditemukan. Pergi ke pintu arsip bawah di ujung utara."

func save_data() -> Dictionary:
	return {"has_fuse":has_fuse,"power_on":power_on,"has_key":has_key,"witnesses":witnesses.keys(),"digits":digits.duplicate()}
func restore_data(data: Dictionary) -> void:
	has_fuse=data.has_fuse
	power_on=data.power_on
	has_key=data.has_key
	witnesses.clear()
	for id in data.witnesses:
		if id is String and id.begins_with("witness_") and NOTES.has(id): witnesses[id]=true
	for i in 3: digits[i]=int(data.digits[i])
