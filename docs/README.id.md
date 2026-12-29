# Silver Palace Launcher untuk Mac (tidak resmi, eksperimental)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · **Bahasa Indonesia**

👉 **[Mulai di sini](START.id.md)** · [Instal dalam 4 langkah](START.id.md) · [Game tidak mau terbuka?](START.id.md#game-tidak-mau-terbuka) · [FAQ](FAQ.id.md)

Pertanyaan dan masalah: gabung ke [komunitas Discord](https://discord.gg/y9mxJv2ctT).

Launcher untuk menjalankan Silver Palace versi PC di Mac dengan chip Apple menggunakan Wine dan D3DMetal (Apple GPTK).
Proyek tidak resmi dan tidak berafiliasi dengan Elementa Games, Apple, atau CodeWeavers. Segala risiko terhadap akun game Anda menjadi tanggung jawab Anda sendiri.

## Yang dibutuhkan

| | |
|---|---|
| Chip | Chip Apple (M1 atau lebih baru). Mac Intel tidak didukung |
| macOS | Disarankan 27. Game terbukti bisa dibuka di 26.6 atau yang lebih baru. Di macOS 26.2 jendela game tidak pernah muncul dan memorinya terus bertambah ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)); Mac yang sama bisa membuka game setelah diperbarui ke macOS 27. 26.3 sampai 26.5 belum diuji. Launcher sendiri bisa dibuka mulai 14 Sonoma dan, di bawah 27, menyarankan pembaruan sekali sebelum main |
| Rosetta 2 | Wajib. Di Terminal: `softwareupdate --install-rosetta --agree-to-license` |
| Ruang disk | 115 GB untuk game (persyaratan resmi PC, sekitar 124 GB menurut hitungan macOS) dan sekitar 1 GB untuk Wine. Launcher memeriksa ruang kosong sebelum mengunduh game |
| Apple GPTK | Launcher mengunduh dan memasang D3DMetal untukmu (lihat [D3DMetal](#d3dmetal-apple-gptk) di bawah) |

### Perkiraan spesifikasi Mac (estimasi)

Ini perkiraan, bukan batas yang sudah diuji. Angkanya mengikuti laporan di tabel [Kompatibilitas Mac](#kompatibilitas-mac-laporan-yang-masuk-sejauh-ini) di bawah, yang akan diisi angka di lapangan dan saat bertarung seiring laporan masuk. Game ini adalah game PC Windows yang berjalan lewat Wine dan Rosetta 2, jadi Mac perlu lebih longgar daripada spesifikasi Windows resmi (minimum GTX 1060 dan RAM 12 GB, disarankan RTX 3060 dan 16 GB).

| | Minimum (estimasi) | Rekomendasi (estimasi) | Diuji |
|---|---|---|---|
| Chip | M1 Pro, M2 Pro, M3, atau M4 | M3 Max, M4 Pro, M5 Pro atau lebih baru | M5 Pro (GPU 16 inti) |
| Memori | 16 GB (dengan 8 GB sulit dimainkan, satu M2 hanya mendapat sekitar 1 sampai 10 FPS) | 24 GB atau lebih | |
| macOS | 26.6 | 27 atau lebih baru | 27 |
| Ruang kosong | 115 GB untuk game + sekitar 1 GB untuk Wine | Sama, plus ruang untuk patch | |
| Silver Wine | Ringan (unduhan sekitar 56 MB, sekitar 1 GB lebih hemat disk; tidak lebih cepat) | Standar | Keduanya |
| Pengaturan | Kualitas rendah, upscaler aktif, batas 30 FPS | Kualitas tinggi, DLSS (MetalFX), 60 FPS | Layar judul 3600x2338, kualitas tinggi: 60 FPS pada 60 Hz (GPU sekitar 12 ms per frame); 107-120 FPS pada 120 Hz dengan DLSS (MetalFX). Pada 60 FPS game memakai sekitar 2,2-2,8 GB memori dan 1,5-2,5 inti CPU |

### Kompatibilitas Mac (laporan yang masuk sejauh ini)

Hasil yang dilihat pemain dan pengembang di Mac mereka sendiri. Satu baris satu laporan; Mac yang tidak ada di tabel tetap mungkin bisa.

| Mac | Chip | Memori | macOS | Grafis | Hasil | Keterangan | Sumber |
|---|---|---|---|---|---|---|---|
| MacBook Pro (Mac17,9) | M5 Pro, 16-core GPU | 24 GB | 27.0.1 | DXMT | ✅ Bisa dimainkan | Main tanggal 14/12, diukur dengan Metal HUD (adegan tidak dicatat, frame mentok di 60): rata-rata 50-58 FPS; di sesi yang lebih panjang detik terburuk 10-36 FPS. Memori proses menurut Metal HUD paling tinggi sekitar 16 GB | pengembang |
| Mac17,2 | M5 | 16 GB | 27.2.1 | D3DMetal 4.0 beta 4 | ✅ Bisa dimainkan | Mac yang sama dengan baris 26.2, setelah macOS diperbarui. Halaman web dalam game (User Center) menutup game di DX11 sampai v0.3.32 | [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6), [#12](https://github.com/SELCORE/silver-palace-launcher/issues/12) |
| Mac mini | M6 (as reported) | 16 GB | 27.2 | D3DMetal 4.0 beta 4 | ✅ Bisa dimainkan | Layar 4K skala 1x: 3840x2160 dengan MetalFX sejak v0.3.21 | [#8](https://github.com/SELCORE/silver-palace-launcher/issues/8) |
| Mac16,9 | M4 Max | 64 GB | 27.2.1, 26.6.2 | DXMT, D3DMetal 3.0 | ⚠️ Bisa dimainkan, ada masalah | Jendela game muncul di keduanya. Login baru berhasil setelah browser default diganti dari Safari ke Chrome | [#7](https://github.com/SELCORE/silver-palace-launcher/issues/7) |
| MacBook Pro | M5 Max, 32-core GPU | — | 27.2.1 | D3DMetal 3.0 | ⚠️ Bisa dimainkan, ada masalah | 4K Sangat tinggi dengan DLSS Kualitas: GPU macet di adegan dialog setelah sekitar 15 menit. Aman dengan MetalFX mati serta kabut dan pencahayaan volumetrik di Sedang | Reddit |
| — | M4 Pro | — | 27.2.1 | D3DMetal, DX11 | ⚠️ Bisa dimainkan, ada masalah | Halaman login dalam game hitam di DX11. Aman dengan DirectX di Otomatis atau DX12 | Discord |
| Mac17,3 | M5 | 16 GB | 26.6.2 | DXMT | ✅ Bisa dimainkan | Pelapor sudah bermain dan bilang lancar | [#11](https://github.com/SELCORE/silver-palace-launcher/issues/11) |
| MacBook Pro 16" (MacBookPro18,1) | M1 Pro, 16-core GPU | 16 GB | 26.6.2 | D3DMetal 3.0, MetalFX | ✅ Bisa dimainkan | Pengaturan seimbang, upscaling aktif, 1728x1117, batas 60 FPS: sekitar 30 FPS saat menjelajah area awal (kata pelapor). Catatan launcher: rata-rata 51 FPS di 5 menit pertama, lalu 41 FPS (GPU sekitar 23 ms per frame), memori game sampai 12 GB | [#15](https://github.com/SELCORE/silver-palace-launcher/issues/15) |
| Mac17,2 | M5 | 16 GB | 26.2 | DXMT, D3DMetal | ❌ Jendela game tidak muncul | Memori naik sekitar 125 MB per detik dan jendela tidak pernah muncul, dengan kedua mesin | [#5](https://github.com/SELCORE/silver-palace-launcher/issues/5), [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6) |
| Mac16,6 | M4 Max | 36 GB | 15.5 | D3DMetal 3.0 | ❌ Jendela game tidak muncul | Memori naik sekitar 100 MB per detik sampai 27 GB dan jendela tidak muncul | [#9](https://github.com/SELCORE/silver-palace-launcher/issues/9) |

Belum ada laporan: macOS 26.3 sampai 26.5, chip M1 dan M2 standar dengan 16 GB, serta FPS dan memori di lapangan dan saat bertarung. **Tambahkan Mac kamu:** nyalakan **Pengaturan > Grafis > Metal HUD**, main sebentar dengan game di depan, lalu pilih **Laporkan masalah > Berjalan: bagikan hasil Mac saya**. Laporan berisi Mac, macOS, dan pengaturanmu, serta memori, CPU, dan FPS tiap menit dari permainan terakhir (5 menit pertama setelah jendela muncul, biasanya layar judul dan login, dihitung terpisah). Tanpa Metal HUD hanya ada memori dan CPU.

## Instalasi

1. Unduh `SilverPalaceLauncher.dmg` dari [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest).
2. Buka image disk, lalu seret **Silver Palace Launcher** ke folder **Aplikasi**.
3. Buka dari folder Aplikasi. Aplikasi ini belum dinotarisasi, jadi macOS memblokir pembukaan pertama: buka **Pengaturan Sistem > Privasi & Keamanan**, lalu klik **Tetap Buka** sekali.

## Memulai

Launcher terbuka dalam bahasa Mac-mu. Kamu bisa memilih bahasa lain dari 12 bahasa game di bagian atas layar pertama, atau nanti di **Pengaturan > Umum**, sekalian bahasa teks di dalam game kalau mau.

Klik **Instal** sekali. Launcher memakai pengaturan yang disarankan untuk Mac-mu dan menjalankan langkah 1 sampai 3 berurutan. Kalau terputus, tombol besar di kanan bawah menunjukkan langkah berikutnya:

1. **Siapkan**: mengunduh Wine yang dibuat khusus untuk Silver Palace (Silver Wine, sekitar 295 MB) dan membuat lingkungan Windows.
2. **Unduh**: mengunduh installer PC dari [situs resmi](https://silverpalace.elementagames.com), menjalankannya di Wine untuk memasang launcher resmi, lalu langsung lanjut ke langkah 3. Ikuti sendiri jendela installer dan setujui ketentuannya.
3. **Unduh game**: launcher resmi mengunduh game (sekitar 42 GB) di latar belakang dengan jendela tersembunyi. Progresnya terlihat di kartu kiri.
4. **Main**: launcher resmi yang tersembunyi membuka game. Game hanya jalan kalau dibuka oleh launcher resmi, jadi launcher ini menekan tombol mulainya untukmu. Kalau launcher resmi atau game tidak muncul, tombol ditekan lagi setelah 5, 10, dan 20 detik. Login akun dilakukan di dalam game.

Pembaruan game juga dilakukan launcher resmi di latar belakang. Untuk melihat jendelanya, klik **Tampilkan launcher**.

Layar utama menampilkan **Pengumuman** dan **Catatan patch** resmi, **Waktu bermain** di Mac ini, dan **FPS rata-rata** sesi terakhir. Latarnya gambar dari launcher resmi, dan di **Pengaturan > Umum** bisa diganti dengan video dari situs resmi. Gambar dan video hanya disimpan di Mac ini.

## D3DMetal (Apple GPTK)

Silver Palace adalah game Unreal Engine 5 dengan DX11 dan DX12. Mesin grafis bawaan adalah D3DMetal dari Apple GPTK, yang bisa keduanya. DXMT hanya bisa DX11.

- Di **Pengaturan > Grafis > Dapatkan D3DMetal…**, setujui lisensi Apple dan launcher akan mengunduh dan memasangnya: D3DMetal 4 (GPTK 4.0 beta) di macOS 27, dan 3.0 di versi yang lebih lama. Checksum dan tanda tangan Apple diperiksa sebelum dipasang.
- Kalau gambar membeku atau game tidak mau jalan dengan 4.0 beta, ganti ke 3.0 di tempat yang sama.
- Kamu juga bisa mengunduh sendiri "Evaluation environment for Windows games" dari developer.apple.com lalu mengimpornya.
- Tanpa D3DMetal, game dibuka dalam mode DX11 dengan DXMT.

## Pengaturan (⌘,)

Tab sehari-hari:

- **Umum**: bahasa, apa yang terjadi setelah game ditutup, jendela launcher dan ikon bar menu, video latar, pembaruan launcher dan kembali ke versi sebelumnya, pintasan
- **Grafis**: mesin grafis (D3DMetal/DXMT), DirectX, ambil D3DMetal, MetalFX (DLSS), tingkat grafis game (**Senyap**, **Seimbang**, **Performa**) dan cadangannya, senyap saat pakai baterai, Retina, Metal HUD, batas frame DX11, refresh rate monitor
- **Game**: game terpasang dan launcher resmi, impor folder game, folder data (pindah ke disk eksternal), pembersihan, input teks, controller

Tab **Untuk pemecahan masalah** (biasanya tidak perlu diubah):

- **Lanjutan**: Mode spesifikasi rendah, tutup otomatis game yang macet, log diagnostik, perbaiki launcher, laporkan masalah, pemeriksaan, Wine (standar/ringan), cari game, cache shader, variabel lingkungan dan proxy, mulai game dan launcher resmi, Mode Game macOS, batas memori grafis di Mac 16 GB, hapus log otomatis, copot launcher
- **Eksperimental**: fitur yang belum banyak diuji atau bisa membuat akun diblokir: kompatibilitas tpshell, Metal 4, ray tracing, frame generation FSR lewat MetalFX, Wine arm64 (tanpa Rosetta), ganti akun. Nyalakan hanya kalau kamu tahu fungsinya.

## Fitur praktis

- **Ikon bar menu**: status dan waktu main hari ini, main, tangkapan layar, paksa keluar, laporkan masalah. Dengan ikon menyala, launcher tetap ada di bar menu walau jendelanya ditutup
- **Pintasan** (saat game di depan): ⌘⇧9 memotret jendela game (disimpan di Gambar > Silver Palace), ⌃⌥⌘G memaksa keluar game, launcher resmi, dan Wine
- **Saat bermain**: jendela launcher turun ke Dock dan muncul lagi setelah game selesai (bisa diubah)
- **Waktu main**: hari ini, 7 hari terakhir, total. Hanya disimpan di Mac ini
- **Tingkat grafis game**: hanya mengubah batas frame dan kualitas di file pengaturan game. Pengaturan sebelumnya dicadangkan, dan setelah dibuka dalam mode "senyap" saat pakai baterai, pengaturan kembali saat Mac dicolok ke listrik
- **Deteksi macet**: memberi tahu kalau jendela game tidak merespons lebih dari 30 detik dan, kalau kamu mau, menutup game semenit kemudian
- **Penjaga memori**: kalau sebelum jendela game muncul proses Wine memakai lebih dari 70% memori Mac (40% saat tekanan memori kritis), ia menyimpan laporan memori dan menutup game. Game yang jendelanya sudah muncul tidak pernah ditutup karena memori
- **Pengelolaan launcher resmi**: selama jendela launcher terbuka, launcher resmi dijalankan lebih dulu secara tersembunyi lalu dijeda, jadi game mulai lebih cepat. Dua menit setelah jendela game muncul, launcher resmi ditutup karena kalau tidak ia terus memakai satu inti CPU (**Lanjutan > Mulai game dan launcher resmi**)
- **Ikon tombol controller**: game juga mengenali DualSense sebagai controller Xbox. Pilih PlayStation di **Game > Kontroler** untuk ikon PS5
- **Halaman web di dalam game**: agar pusat pengguna atau jendela login tidak menutup game, akselerasi GPU untuk halaman itu dimatikan di file pengaturan game (Engine.ini). File game tidak diubah
- **Perbaikan input teks**: mencegah huruf Korea, Jepang, dan Tionghoa terpecah di dalam game
- **Mode Game macOS**: bisa tetap menyala selama bermain (butuh `gamepolicyctl` dari Xcode)
- **Penyimpanan**: pindahkan folder data (Wine, lingkungan Windows, game) ke SSD eksternal, bersihkan log dan file sementara, atau copot semuanya dengan atau tanpa game

## Silver Wine

Launcher hanya memakai satu Wine, dibuat khusus untuk Silver Palace (sumber CrossOver 26.3 + DXMT, dengan patch ACE). Saat ada versi baru, launcher menggantinya di tempat begitu game dan launcher resmi sudah tertutup. Di **Lanjutan > Wine** kamu bisa memilih versi standar atau ringan (unduhan lebih kecil dan hemat ruang disk). Wine arm64, yang berjalan tanpa Rosetta, adalah versi uji coba di **Eksperimental** (macOS 27 ke atas).

## Pembaruan launcher

Launcher mengecek versi baru saat dibuka dan setiap 30 menit. Kalau **Pengaturan > Umum > Perbarui launcher otomatis** menyala (bawaan), versi baru diunduh lebih dulu lalu dipasang saat jendelanya tertutup atau saat kamu keluar. Pembaruan kecil (0.4.5 → 0.4.6) masuk tanpa pemberitahuan, perubahannya ada di [halaman rilis](https://github.com/SELCORE/silver-palace-launcher/releases). Untuk pembaruan besar muncul banner dengan **Perbarui** dan **Lihat yang baru**. Saat kamu sedang bermain, memulai game, atau mengunduh, ia menunggu. Checksum dan tanda tangan file diperiksa, dan versi sebelumnya disimpan supaya kamu bisa kembali di **Pengaturan > Umum**. Pembaruan game dilakukan launcher resmi.

## Jika ada masalah

- Kalau layar game hitam atau terlihat macet, klik jendela game supaya ada di depan. Kalau tertutup jendela lain, game berhenti menggambar.
- **Lanjutan > Pemeriksaan > Periksa Semua** hanya memeriksa Wine, lingkungan Windows, file game, ruang kosong, launcher resmi, dan koneksi internet, lalu menampilkan tombol perbaikan kalau ada.
- Kalau belum beres, coba **Lanjutan > Perbaiki Launcher**. Ini menutup proses Wine yang tersisa dan menyiapkan ulang Wine, lingkungan Windows, dan file grafis (tanpa menyentuh file game).
- Kalau game macet di cutscene atau grafisnya rusak, nyalakan **Lanjutan > Mode spesifikasi rendah**.
- Kalau masih bermasalah, kirim lewat **Laporkan masalah…** laporan berbahasa Inggris tanpa data pribadi sebagai issue GitHub. Deskripsinya boleh pakai bahasa Indonesia. Kalau semuanya lancar, kabari kami lewat **Berjalan: bagikan hasil Mac saya**.
- Pertanyaan umum ada di [FAQ](FAQ.id.md), detail teknis (baris perintah, build, runtime Wine) ada di [README bahasa Inggris](../README.md).
