# Rumah Singgah — Chapters 1 & 2

Proyek horor first person Godot 4.7.2 untuk tugas kuliah bertema moderasi beragama.
Buka `project.godot`, lalu F5. Setelah memperbarui map atau pose tangan, hentikan sesi
sebelumnya dengan F8 dan jalankan lagi: objek dibuat ketika scene dimulai.

## Genggaman korek

Pose tangan kanan ada di `scripts/hand_grip.gd`: posisi tiap ruas jari dihitung
terhadap bentuk korek supaya jari menempel tanpa menembus. Jempol membuka tutup,
menggesek roda, lalu kembali; bagian bergerak korek diatur `scripts/lighter_rig.gd`.

Untuk menggeser posisi genggaman di layar (build debug, setelah mengambil korek):
J/L kiri/kanan, I/K atas/bawah, U/O maju/mundur; tahan Shift untuk memutar. Tangan
dan korek bergerak bersama. P mencetak hasilnya ke Output; salin ke konstanta
`LIGHTER_HOLD_POS` dan `LIGHTER_HOLD_ROT_DEG` di `scripts/player.gd`.
Kalibrasi tidak aktif saat kontrol pemain dinonaktifkan atau pada build rilis.

## Permainan

Dua jalur melingkar menghubungkan gudang barat, ruang saksi, arsip timur, ruang penjaga,
ruang pengelola, dan pintu arsip bawah. Cari sekring, kembali ke panel, temukan tiga
kesaksian, pecahkan kode peti, dan bawa kunci ke pintu akhir. Catatan berisi petunjuk
rute dan kisah orang berbeda keyakinan yang saling melindungi.

Target durasi 5–10 menit, tergantung eksplorasi dan membaca. Durasi tersebut belum
terukur lewat playtest manusia; tidak ada waktu tunggu minimum yang dipaksakan.

Area masuk diberi cahaya agar pickup terlihat. Pencahayaan meredup bertahap setelah
korek ditemukan dan lilin pertama dinyalakan. Lilin menjadi titik cahaya yang bisa
kembali digunakan selama menjelajah.

## Chapter 2 — Kolam Ingatan

Akhir Chapter 1 kini menawarkan **LANJUT KE CHAPTER 2**. Nyala korek, panas,
pendinginan, dan profil kontrol dibawa ke area berikutnya; hold yang masih ditekan
harus dilepas sebelum dipakai lagi. Untuk menguji langsung di editor, buka
`scenes/chapter2.tscn` lalu F6. Scene ini juga bisa dijalankan sendiri.

Chapter 2 menggunakan **Blood Pool Location** yang sudah diunduh pengguna, dengan
128 mesh dan susunan ruangan aslinya. Salinan runtime menambahkan collision,
LOD, dan tekstur maksimal 512 px. Tidak ada pengganti map dari lorong modular.
Pintu bawaan menjadi interaktif, berporos di sisi engsel yang berseberangan dengan
gagang dan membuka menjauhi sisi pemain. Tangga servis menghubungkan tepian,
dasar kolam, pelataran barat, dan ruang berkas Mira; semuanya dijalani manual tanpa
tombol. Papan darurat menutup jembatan besi yang ambruk. Akses saluran yang terlalu dalam ditutup; jatuh di luar jalur
mengembalikan pemain ke pijakan terakhir.

Cari roda katup di lorong servis barat, kembali ke panel ruangan masuk, lalu
jalankan urutan pompa dari catatan teknisi. Setelah surut, pintu kolam dan tangga
servis dapat dipakai untuk mencari tiga berkas. Kembalikan berkas ke meja pencatatan,
cocokkan nama dengan tindakan dalam kesaksiannya, kemudian bawa daftar asli ke
pintu pemeriksaan di belakang kolam. Darma, Ari, dan Mira merupakan tokoh fiktif
yang saling menolong tanpa memilih keyakinan orang yang ditolong.

Target durasi Chapter 2 juga 5–10 menit; belum diukur dengan playtest manusia.
Jeda menghentikan musik, SFX, dan waktu permainan. Nyala korek
tetap menghitung panas saat membaca, seperti saat berjalan biasa.

## Ikon dan pembuka

Rumahnya adalah wajahnya: jendela jadi mata, pintu jadi mulut dengan gigi hantu. Ikon,
splash, dan lapisan animasi dibuat oleh `python tools/build_boot_art.py`.
`scenes/boot.tscn` memutar pembuka (`scripts/opening.gd`) sambil memuat game di latar;
satu ketukan melewatinya. Layar yang sama, tanpa rumah, dipakai saat pindah chapter.

## Peta kecil

`scripts/minimap.gd`: kosong di awal dan tergambar hanya di tempat yang sudah dilewati;
tersimpan bersama save. Bisa dimatikan di Pengaturan, tombol M, atau tombol Back/Share.
Denahnya dibuat oleh `tools/record_floor.gd` lalu `tools/build_maps.py`; ulangi kalau
area yang bisa diinjak berubah.

## Performa

Target: 60 fps di tablet kelas Helio G100 (Mali-G57 MC2), minimal 45. Belum diukur di
perangkat itu; pakai **Pengaturan → Meter performa** (menyala otomatis di APK uji, fitur ekspor `uji`).

- `scripts/batcher.gd` menggabungkan perabot statis saat level dimuat.
- `tools/split_location.gd` memotong peta Chapter 2 menjadi blok dan membuang bagian yang
  tidak mungkin terlihat. `scripts/visible_zones.gd` menyembunyikan blok yang terhalang
  tembok, memakai daftar rekaman `tools/record_visible_blocks.gd`. Kalau peta atau area
  yang bisa diinjak berubah, rekam ulang.
- `scripts/quality.gd` memilih Ringan/Sedang/Tinggi dari GPU; `scripts/frame_keeper.gd`
  menurunkan resolusi gambar 3D (bukan tombol/teks) saat fps turun.
- `tools/pack_mobile_textures.gd` mengubah tekstur model ke ASTC, hanya untuk APK.

## Dekorasi dan suasana

Perabot, tangga servis, gerbang, dan dokumen dibuat dari `scripts/props.gd`;
penataan Chapter 1 ada di `scripts/decor.gd`, kejadian kecil (ketukan, bayangan,
potret jatuh, jejak tangan) di `scripts/scares.gd` dengan bunyi sintetis dari
`scripts/sounds.gd`. Tekstur di `assets/textures` dibuat oleh
`python tools/build_textures.py`.

## Pengaturan, stik, dan kejutan

Menu **PENGATURAN** (menu awal dan jeda) mengatur volume utama, musik, efek,
getaran, dan kedipan lampu; tersimpan di `user://settings.cfg`. Seluruh menu bisa
dipakai dengan stik: analog kiri/D-pad memilih, A/silang OK, B/bulat kembali.

Getaran di Android dikirim lewat plugin proyek (`ControllerRumble.java`) karena
Godot tidak menyediakannya di sana. Saat bermain dengan sentuhan, HP yang bergetar.

`scripts/scares.gd` mengatur kejutan tanpa hantu: pintu membanting, semua api padam
serentak, langkah berlari, dan lampu yang nyala-mati. Selalu ada cahaya dingin tipis
supaya jalan tetap terlihat. Mematikan "Kedipan lampu" mengganti kedipan dengan
redup, untuk pemain yang sensitif cahaya.

Efek suara di `assets/audio/fx` dipotong dari rekaman CC0 (domain publik) freesound.org oleh
`python tools/build_recordings.py --cache <folder>`. Pembuat dan tautan tiap rekaman ada di
`assets/audio/fx-sources.json`. Sisanya disintesis oleh `python tools/build_sounds.py`.

## Save game

Progres disimpan otomatis saat mulai, setiap 15 detik, setelah interaksi/puzzle,
saat jeda, aplikasi masuk latar, dan sebelum keluar. Gunakan **SIMPAN & KELUAR**
di menu jeda; saat membuka game kembali, pilih **LANJUTKAN • CHAPTER 1/2**.
**MAIN BARU** meminta konfirmasi sebelum mengganti progres sebelumnya.

Satu slot menyimpan chapter, posisi/pandangan pada pijakan terakhir, barang,
catatan, puzzle, lilin, pintu terbuka, serta panas/pendinginan korek. Saat memanjat,
posisi simpan menggunakan pijakan terakhir. Nyala baru tetap memerlukan hold baru.
Berkas JSON versi 1 berada di `user://savegame.json`, dengan cadangan `.bak`.
Save rusak mencoba cadangan; kegagalan menulis ditampilkan dan membatalkan keluar.
Penyimpanan lokal per perangkat; belum ada sinkronisasi lintas perangkat.

Skrip CLI `--script` menonaktifkan save pemain; tes save memakai lokasi uji terpisah.

## Tampilan dan kontrol Android

Menu, tombol, panel catatan, dialog pembaruan, serta ikon keyboard/PlayStation/Xbox
memakai PNG buatan pengguna dari `rumah_singgah_ui_assets.zip`. Android memakai
joystick dan tombol korek/interaksi/lari/pause dari `rumah_singgah_android_touch_ui.zip`.
Gambar asli dipertahankan; panel/tombol memakai pembagian tepi agar tidak rusak saat
layar berubah ukuran. Label aksi tetap dinamis. Aset jongkok/jurnal/periksa disimpan
sebagai sumber; tombolnya belum ditampilkan karena aksi tersebut belum tersedia.

Kontrol sentuh melacak setiap jari secara terpisah. Berjalan, melihat, menahan korek,
dan lari dapat dipakai bersama. Melepas sentuhan, jeda, membaca catatan, atau beralih
ke keyboard/stik membersihkan input agar tidak tertahan. Font judul/bacaan menggunakan
Liberation Serif yang disertakan dengan lisensi OFL di `assets/ui/fonts`.

## Versi web

Game bisa dimainkan di browser (Compatibility/WebGL 2, tanpa thread, jadi cukup
hosting statis). Dua cara:

- **GitHub Pages:** jalankan workflow **Publish web build** secara manual dari tab
  Actions, lalu di Settings > Pages pilih branch `gh-pages`. Workflow memakai secret
  `BUILD_ASSETS_PASSWORD` yang sama dengan rilis. Setelah diterbitkan, game bisa
  dibuka siapa saja.
- **Lokal:** `GODOT_EXE=/lokasi/godot python .ci/build_web.py`, lalu
  `python -m http.server -d build/web` dan buka `http://localhost:8000`.

Di browser tombol Keluar/Pembaruan disembunyikan, dan game otomatis jeda saat
browser melepas mouse (Esc). Progres disimpan di browser tersebut.

## Ukuran dan layar pemuatan

`tools/optimize_assets.gd` menyimpan tekstur model sebagai WebP (model turun dari
sekitar 153 MB ke 27 MB). Jalankan lagi setiap kali aset runtime dibuat ulang; CI
menjalankannya otomatis. Gambar layar pemuatan dibuat oleh
`python tools/build_boot_art.py`; logo engine tidak ditampilkan, kredit Godot ada di
`assets/runtime/ATTRIBUTION.txt`.

## Rilis dan pembaruan

Rilis pertama: **0.1.0**. Workflow `.github/workflows/release.yml` membangun APK
Android ARM64/ARMv7 dan Windows x64, menjalankan seluruh tes, menandatangani APK/EXE,
lalu menerbitkan paket serta manifest pembaruan bertanda tangan ke GitHub Releases.
Jalankan workflow manual dengan tag `v0.1.0`, atau push tag versi berikutnya setelah
menaikkan versi `project.godot` dan `export_presets.cfg`.

Menu **PEMBARUAN** mendeteksi OS, memeriksa rilis dan mengunduh paket dari dalam game.
Manifest diverifikasi RSA-SHA256 dengan kunci publik yang disertakan; ukuran dan SHA-256
paket dicek sebelum pemasangan. Android memakai plugin Java buatan proyek untuk
membuka installer OS, memeriksa package ID, versi lebih baru dan sertifikat yang sama.
Konfirmasi/izin instalasi Android tetap dilakukan pengguna. Windows menjalankan helper
PowerShell setelah menyimpan progres dan menutup game; EXE/PCK lama dicadangkan dan
dikembalikan bila penggantian gagal. Save berada di folder data pengguna, terpisah
folder instalasi. Tidak ada unduhan otomatis tanpa tombol pengguna; pemeriksaan versi
saja berjalan di latar dan tidak mengganggu permainan.

EXE versi awal memakai Authenticode dengan sertifikat pengembangan mandiri,
**bukan sertifikat penerbit komersial tepercaya**; SmartScreen dapat menampilkan
peringatan. Kunci Android, PFX Windows, private key manifest dan sandi aset berada di
GitHub Actions Secrets, dengan backup privat di komputer pemilik. Kunci harus tetap
sama pada versi berikutnya. Jangan masukkan private key/sandi ke repository.

Aset yang tidak dibagikan mentah masuk `.ci/build-assets.zip.enc`, arsip build
terenkripsi yang hanya dibuka pada runner dengan secret. Daftar file/hash ada di
`.ci/build-assets.json`. Workflow tidak memakai marketplace Actions; distribusi Godot
dan Gradle diperiksa SHA-256. Detail review toolchain: `.ci/TOOLCHAIN.md`.
Panduan pemasangan untuk pemain: `docs/INSTALL.txt`.

## Kontrol

| Perangkat | Bergerak / melihat | Interaksi | Korek | Jeda |
|---|---|---|---|---|
| Keyboard | WASD / mouse | E | Tahan F | Esc |
| PlayStation | Analog kiri / kanan | Cross | Tahan R2 | Options |
| Xbox | Analog kiri / kanan | A | Tahan RT | Menu |
| Android | Joystick / geser | AMBIL | Tahan API | Tombol jeda |

Segitiga/Y tidak menyalakan korek. Petunjuk otomatis mengikuti perangkat terakhir.
Penyalaan memiliki kegagalan acak: normal 12%, saat penampakan 68%. Setiap kegagalan
atau api padam memerlukan pelepasan tombol dan hold baru. Hold normal 0,85 detik,
saat penampakan 1,35 detik. Bergerak cepat memadamkan api. Batas panas 40 detik dan
jeda pendinginan 5 detik. Tidak ada indikator panas, hitungan detik, atau pesan
“Tangan kepanasan”; api padam tanpa penjelasan panas. Getaran stik tetap dipicu.

Rumble standar dikirim ke stik aktif saat percikan, api menyala, penampakan, dan
kepanasan. Belum diuji pada stik fisik; tidak menggunakan adaptive trigger.

## BGM menu awal

`rumah_singgah_menu_bgm.ogg` dari pengguna diputar berulang hanya pada menu awal.
Volume naik perlahan saat menu tampil dan turun selama satu detik saat Mulai atau
Lanjutkan dipilih. Pemutar bertahan saat scene berganti agar fade tetap selesai.
BGM menu tidak dimulai lagi pada jeda, dan berhenti sementara ketika aplikasi
kehilangan fokus. Ambience Wind/Designed tetap digunakan selama permainan.
Audio menu tetap lokal dan dibawa sebagai masukan build terenkripsi, sama seperti
rekaman lainnya. Untuk memperbarui masukan build setelah mengganti audio/aset:

```sh
python .ci/pack_assets.py --password-file /lokasi/privat/assets-password
```

## Penampakan dan audio

Setiap permainan memilih 6–7 lokasi potensial dari tujuh kandidat di kedua jalur.
Jeda antarkemunculan 12–22 detik; lokasi dapat aktif lagi setelah 60–90 detik.
Enam jenis model dipilih melalui giliran yang diacak, tanpa pengulangan langsung.
Delay 0,7–2,1 detik dan durasi penampakan 4,8–8,5 detik. Penampakan mendekati
pemain dan berhenti sejarak lengan; belum AI mengejar antar ruangan.

Gerak dibuat di `scripts/apparition.gd`: model bertulang berjalan dengan kaki yang
menapak, `flyboy` dan `creeping_flesh` diberi tulang saat dimuat memakai bobot di
`assets/rigs` (dihitung sekali oleh `tools/build_rigs.py`), mayat tanpa kepala
menyeret diri, dan kepala boneka melayang sambil menoleh. Jika mesh sumber diganti,
hitung ulang bobotnya; tanpa bobot yang cocok model tampil diam.
Kepala boneka melayang dan membuat pemain pingsan acak 5–10 detik setelah terlihat.
Kamera turun dan pandangan menghitam, korek padam, gerak/interaksi terkunci sampai sadar.
Pemain bangun di posisi yang sama; jeda menghentikan durasi pingsan. Penampakan baru
menunggu ketika pemain membaca atau memanjat. Loading saat pingsan mengembalikan
pemain dalam keadaan sadar pada pijakan terakhir.

Dua rekaman pengguna menjadi ambience berulang: Wind sebagai latar; Designed
bergelombang pelan saat eksplorasi, naik saat ketegangan/penampakan, lalu turun.
Volume bergerak bertahap dan audio ikut berhenti saat jeda. Rekaman dikonversi
ke Ogg Vorbis 44,1 kHz untuk mengecilkan ukuran.

## SFX langkah, korek, dan hantu

Rekaman langkah pengguna dipotong menjadi enam hentakan tunggal: tiga kiri dan tiga
kanan. Suara bergantian dari posisi kaki yang sesuai. Jarak tempuh nyata menentukan
ritmenya: sekitar 0,58 detik per langkah saat berjalan normal dan 0,27 detik saat
lari penuh. Volume dan pitch sedikit meningkat saat lari, serta lebih pelan saat
merayap. Berhenti, tertahan tembok, di udara, membaca, dan jeda tidak menambah langkah.

Klik korek dipotong dari bunyi mekanisnya; bagian sunyi dibuang. Klik hanya dipicu
ketika percobaan penyalaan benar-benar terjadi, baik berhasil maupun gagal. Hold
yang dibatalkan dan menahan terus setelah gagal tidak menghasilkan klik tambahan.

Tiga potongan teriakan dipilih acak tanpa pengulangan langsung. Posisi suara mengikuti
penampakan di dunia, dengan sedikit variasi pitch/volume. Ambience diturunkan selama
teriakan agar tetap terdengar jelas. Sisa teriakan memudar saat penampakan berakhir.
Seluruh SFX memakai WAV mono 44,1 kHz, tidak loop; total potongan sekitar 1,4 MB.

File MP3 asli ada di `assets/audio/originals`, potongan di `assets/audio/sfx`.
Keduanya tetap lokal. Waktu potong dan hash tercatat di `assets/audio/sfx-sources.json`.
Untuk mengolah ulang tiga rekaman pengguna, jalankan `python tools/prepare_sfx.py`.

## Aset di repository publik

Aset Creative Commons yang digunakan disertakan sebagai salinan runtime, dengan
sumber dan perubahan di `assets/runtime/ATTRIBUTION.txt` dan `sources.json`.
Lisensi tiap aset tetap berlaku, termasuk batas nonkomersial/ShareAlike pada aset
tertentu. Lisensi aset bukan lisensi kode seluruh proyek.

Paket asli, Military Survivalist (Slayver/Cubebrush), zombie berlisensi Standard,
evidence board, dan rekaman Epidemic Sound tidak dibagikan sebagai file terpisah
di repo publik. File tersebut tetap tersimpan di proyek lokal pemilik. Repo bisa
dijalankan tanpa paket itu: tangan scan cadangan dan model slasher digunakan,
dan ambience kosong dilewati tanpa error.

Untuk mendapatkan tampilan/audio lengkap, pasang aset dengan hak penggunaan sendiri:

- Military Survivalist: https://cubebrush.co/slayver/products/digzoa/survivalist
- Zombie: https://sketchfab.com/3d-models/zombie-6ff73b06cf63405d9557720c78cf5e0c
- Audio: cocokkan rekaman dengan `assets/audio/sources.json`; taruh hasil konversi
  di `assets/audio/wind.ogg` dan `assets/audio/designed.ogg`.

Rig FPS lokal memiliki ruas jari, pose genggaman, dan lengan yang ditekuk. Korek
ukuran asli berdiri tanpa rotasi tambahan, terikat pada pergelangan. Api berada
pada `WickAnchor` yang dihitung dari geometri sumbu, bukan tinggi tutup korek.
Karakter lengkap juga sudah dikonversi sebagai sumber lokal; kamera menggunakan
lengan FPS, sehingga seluruh tubuh tidak dirender di depan kamera.

## Mengolah ulang sumber lokal

Paket asli berada di `assets/third_party/<nama_aset>/`. Folder ini memakai
`.gdignore` agar paket besar tidak ikut diimpor otomatis. Semua tekstur runtime
maksimum 512 px. Zombie mempertahankan rig dan memakai LOD yang dibuat Godot.

```sh
godot --headless --path . --script tools/prepare_assets.gd
godot --headless --path . --script tools/prepare_assets.gd -- --hands-ghost
godot --headless --path . --script tools/prepare_assets.gd -- --new-enemies
godot --headless --path . --script tools/prepare_location.gd
godot --headless --path . --script tools/bake_location_navigation.gd
```

Pembuatan tangan Military memerlukan `.blend` dan hasil ekspor FPS UE Viewer dari
arsip Unreal milik pengguna. UE Viewer resmi: https://www.gildor.org/en/projects/umodel
Ekspor `SK_Military_FPS_Survivalist_1` dengan opsi `-gltf -png -export -game=ue4.18`,
`-path=.../unreal/Military/Content`, dan `-out=.../military_survivalist/converted`.
Kemudian:

```sh
blender --background --factory-startup --disable-autoexec --python tools/prepare_military.py
godot --headless --path . --script tools/prepare_assets.gd -- --military
```

Tiga unduhan hantu baru dapat diolah ulang dengan:

```sh
blender --background --factory-startup --disable-autoexec --python tools/prepare_extra_ghosts.py
godot --headless --path . --script tools/prepare_assets.gd -- --extra-ghosts
```

Creeping Flesh dan Flyboy tetap lokal karena lisensi tidak tertanam di GLB.
Creepy Doll Head menyertakan lisensi CC BY 4.0 dari metadata sumber.

## Pemeriksaan

```sh
godot --headless --path . --script tests/lighter_test.gd
godot --headless --path . --script tests/input_profile_test.gd
godot --headless --path . --script tests/world_test.gd
godot --headless --path . --script tests/viewmodel_test.gd
godot --headless --path . --script tests/chapter_test.gd
godot --headless --path . --script tests/ambience_test.gd
godot --headless --path . --script tests/sfx_test.gd
godot --headless --path . --script tests/chapter2_test.gd
godot --headless --path . --script tests/chapter_transition_test.gd
godot --headless --path . --script tests/door_test.gd
godot --headless --path . --script tests/save_game_test.gd
godot --headless --path . --script tests/haunt_test.gd
godot --headless --path . --script tests/updater_test.gd
godot --headless --path . --script tests/atmosphere_test.gd
godot --headless --path . --script tests/basement_scare_test.gd
```

Uji visual: `tools/capture_preview.gd`, dengan display dan renderer OpenGL 3.
Target laptop/Android memakai Compatibility. APK Android, performa GPU perangkat
nyata, getaran stik fisik, dan evaluasi audio melalui speaker belum diuji langsung.
