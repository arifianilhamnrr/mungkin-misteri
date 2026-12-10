RUMAH SINGGAH — PROTOTIPE CHAPTER 1

Buka project.godot dengan Godot 4.7.2 lalu tekan F5.

KONTROL OTOMATIS
Perangkat yang terakhir benar-benar digunakan menentukan petunjuk di layar.
Keyboard: WASD, mouse, Shift; E interaksi; tahan F untuk korek; Esc jeda.
PlayStation: analog kiri/kanan; Cross interaksi; tahan R2 untuk korek; Options jeda.
Xbox: analog kiri/kanan; A interaksi; tahan RT untuk korek; Menu jeda.
Triangle/Y juga dapat dipakai untuk korek; ikon mengikuti binding yang ditekan.
Sentuh: joystick kiri, geser kanan-tengah, AMBIL dan tombol API yang ditahan.
Noise analog kecil dan mouse emulasi sentuh tidak mengganti profil input.

KOREK
Ambil korek di meja masuk. Tahan tombol 0.85 detik untuk satu percobaan nyala.
Peluang gagal biasa 12%; saat kemunculan hantu menjadi 68% dan hold 1.35 detik.
Setelah setiap kegagalan atau api padam, lepaskan tombol lalu tahan lagi.
Menahan terus tidak menghasilkan percobaan ulang otomatis.
Ketika sudah menyala, menekan tombol korek memadamkannya.
Kecepatan nyata >1.75 m/s selama 0.16 detik memadamkan api.
Panas mencapai batas setelah 40 detik dari dingin; cooldown wajib 5 detik.
Panas tersimpan saat padam, lalu berkurang bertahap saat tidak menyala.
Tidak ada judul permainan, pengingat berjalan pelan, atau timer pada nyala pertama.
Timer panas baru muncul setelah api pertama benar-benar padam.

TANGAN, LILIN, DAN BAYANGAN
Lengan first person memakai bagian karakter pilihan pengguna; UV dan tekstur asli dipertahankan.
Pergelangan bergerak saat mencoba korek dan tangan menjangkau lilin sebelum kontak nyala.
Jari masih pose scan asli; belum ada rig jari individual.
Viewmodel tidak mencetak bayangan besar ke dunia.
Korek dan lilin terdekat memakai bayangan; lilin lain tidak menghabiskan shadow atlas.
Api visual tidak berfungsi sebagai penghalang cahaya.

GANGGUAN HANTU
Satu kemunculan di tengah lorong mengganggu api dan meningkatkan kesulitan penyalaan.
Kesulitan kembali normal ketika penampakan menghilang. Bukan AI musuh lengkap.

GETARAN
Rumble standar dikirim hanya ke gamepad aktif yang terhubung dan mendukung getaran.
Pola terpisah: percikan, berhasil menyala, penampakan hantu, dan batas panas.
Jeda, ganti perangkat, kehilangan fokus dan pelepasan stik menghentikan getaran.
Tidak memakai adaptive trigger atau motor trigger khusus DualSense/Xbox.
Pemicu diuji dengan input sintetis; stik fisik dan APK Android belum diuji langsung.

CAKUPAN
Lorong dan tiga ruangan, pickup korek/kunci, catatan, lilin, kemunculan hantu, dan pintu arsip.
Chapter cerita 5–10 menit, AI musuh, dan build APK belum lengkap.

ASET DAN LISENSI
16 GLB asli di assets/third_party tidak diimpor otomatis oleh Godot.
Salinan runtime di assets/runtime memakai tekstur maksimum 512 px.
Sumber, lisensi, hash asli dan perubahan tercatat di assets/runtime/sources.json dan ATTRIBUTION.txt.
Ikon tombol adalah SVG orisinal buatan proyek di assets/ui/input.

REBUILD
 godot --headless --path . --script tools/prepare_assets.gd
 godot --headless --path . --script tools/prepare_assets.gd -- --hands-ghost
 python tools/build_input_icons.py

PENGUJIAN
 godot --headless --path . --script tests/lighter_test.gd
 godot --headless --path . --script tests/input_profile_test.gd
 godot --headless --path . --script tests/world_test.gd
 godot --headless --path . --script tests/viewmodel_test.gd

TUNING
scripts/lighter_state.gd: peluang gagal, durasi hold, panas, cooldown, dan ambang angin.
scripts/player.gd: gerakan, kamera, tangan, dan cahaya korek.
scripts/main.gd: denah, lilin, bayangan, dan kemunculan hantu.
