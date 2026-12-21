# Silver Palace Launcher untuk Mac: FAQ

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · **Bahasa Indonesia**

Masalah yang sering muncul, cara mengatasinya, dan pengaturan mana yang dipakai. Pengaturan punya lima tab: **Umum**, **Grafis**, dan **Game** untuk sehari-hari, **Lanjutan** dan **Eksperimental** untuk mengatasi masalah. Kalau di sini tidak membantu, kirim laporan dari launcher atau tanya di [Discord](https://discord.gg/y9mxJv2ctT).

## Instalasi dan unduhan

### 1. macOS tidak mau membuka aplikasinya pertama kali

Buka dari folder Aplikasi. Aplikasinya belum dinotarisasi, jadi macOS memblokir pembukaan pertama: buka **Pengaturan Sistem > Privasi & Keamanan** lalu klik **Tetap Buka** sekali.

### 2. Unduhan macet di “Memeriksa installer resmi”

Di beberapa jaringan server resmi tidak menjawab. Launcher menunggu paling lama 45 detik per percobaan lalu mengambil installer langsung dari CDN resmi, jadi perbarui launcher dulu. Masih macet? Unduh sendiri installer PC dari situs resmi lalu pilih lewat **Game > Pasang dari file instalasi…**.

### 3. Instalasi pertama: apa yang terjadi setelah launcher resmi terbuka?

Di instalasi baru, launcher menekan tombol unduh di launcher resmi untukmu. Kalau tidak tertekan (misalnya ada jendela lain muncul duluan), jendela launcher resmi tetap terbuka supaya kamu bisa menekannya sendiri. Progresnya tetap tampil di layar utama.

### 4. Tertulis “Unduhan berhenti” padahal launcher resmi menampilkan “Menginstal” (mis. berhenti di 44,1 GB)

Unduhan sudah selesai dan launcher resmi sedang mengekstrak. Foldernya tidak bertambah besar selama itu, jadi versi lama mengira macet. Sekarang tertulis “Mengekstrak file game”. Jangan tekan **Lanjutkan**, tunggu saja, dan sisakan ruang disk untuk ekstraksi.

### 5. Saat instal ke disk eksternal, installer bilang `Storage available: -1B`

Sudah diperbaiki di Silver Wine sp12. Cek versinya di **Lanjutan** > Wine. Biarkan folder instal bawaan `C:\Program Files\SilverPalaceLauncherGlobal`: folder itu ada di disk tempat data launcher, jadi tetap masuk ke disk eksternal.

### 6. Aku mau memindahkan game ke disk lain

Pakai **Game > Pindahkan ke disk lain…**. Ini memindahkan data launcher (Wine, lingkungan Windows, dan game) dan mengecek ruang kosong dulu. Kalau disk itu dicabut, launcher memberi tahu disk mana yang harus dicolok lagi.

### 7. Game sudah terinstal, tapi launcher minta unduh ulang (sekitar 123 GB)

Launcher kehilangan jejak game. Selama terbuka ia mencari ulang tiap 30 detik; untuk mencari sekarang tekan **Lanjutan > Cari dan periksa game > Cari lagi**. Kalau masih tidak ketemu, pakai **Lanjutan > Cari dan periksa game > Pilih file eksekusi secara manual**, atau **Game > Impor folder game…** kalau folder game ada di tempat lain. Kirim laporan sebelum mengunduh 123 GB lagi. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

### 8. Bagaimana memeriksa atau memperbaiki file game?

Launcher tidak pernah menyentuh file game. Mengunduh, menambal, dan memperbaiki adalah tugas launcher resmi; untuk melihatnya tekan **Tampilkan launcher** di layar utama.

### 9. Bisakah launcher mengunduh update berikutnya lebih dulu?

Belum. Launcher resmi Silver Palace sejauh ini belum pernah membuka pra-unduh. Kalau nanti ada, launcher akan ikut memakainya. Patch sendiri diunduh otomatis, lihat **Lanjutan > Mulai game dan launcher resmi > Periksa patch game otomatis**.

## Membuka dan menutup

### 10. Menekan Main tidak terjadi apa-apa, dan Show Launcher menampilkan “no Qt platform plugin could be initialized”

Launcher resmi kehilangan satu file (d3d9.dll) setelah ganti engine. Sekarang file itu dikembalikan otomatis saat kamu menekan Main. Kalau masih terjadi, tekan **Lanjutan > Pemecahan masalah > Perbaiki Launcher**. Ini mematikan proses Wine yang tersisa dan menyiapkan ulang Wine, lingkungan Windows, dan file grafis; file game tidak disentuh.

### 11. Jendela game tidak pernah muncul dan memori terus naik

Ini terjadi di macOS 26.2 dan lebih lama (15 juga). Update ke macOS 27 membereskannya untuk semua yang mencoba. Pengawas memori launcher (selalu aktif) menghentikan game sebelum memori habis.

### 12. Game membeku, atau Wine masih jalan setelah keluar

Tekan tombol merah **Paksa keluar** di layar utama, atau ⌃⌥⌘G dari mana saja (**Paksa keluar game**). Ini mematikan game, launcher resmi yang tersembunyi, dan semua proses Wine sisa dari launcher ini, bahkan saat Wine sendiri macet. Aplikasi lain (CrossOver, Whisky, …) tidak disentuh. Supaya otomatis, nyalakan **Lanjutan > Pemecahan masalah > Tutup otomatis game yang macet**: kalau game di depan dan tidak merespons 30 detik, ia menunggu satu menit lagi lalu menutupnya.

### 13. Bisakah game langsung jalan saat launcher dibuka?

Bisa, nyalakan **Umum > Mulai game saat launcher dibuka**. Supaya lebih cepat, biarkan **Lanjutan > Mulai game dan launcher resmi > Buka launcher resmi lebih dulu saat launcher ini dibuka** menyala: launcher resmi jalan tanpa jendela, mengecek update, lalu istirahat tanpa memakai CPU. Launcher resmi tidak bisa dilewati: game hanya menerima start dari launcher resmi.

### 14. Main kadang gagal

**Lanjutan > Mulai game dan launcher resmi > Coba lagi jika Main gagal** menekan lagi sampai tiga kali (setelah 5, 10, dan 20 detik).

### 15. Layar game hitam atau terlihat membeku

Klik jendela game supaya ada di depan. Kalau tertutup jendela lain, game berhenti menggambar.

### 16. Membuka User Center memunculkan “fatal error” lalu game tertutup

Halaman web di dalam game memakai browser bawaan yang tidak bisa memakai GPU di Wine. Launcher menulis `r.CEFGPUAcceleration=0` ke Engine.ini sebelum setiap start, jadi cukup perbarui. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

### 17. Mode Game macOS

**Lanjutan > Mulai game dan launcher resmi > Aktifkan Mode Game macOS saat bermain** memaksa Mode Game menyala selama bermain dan mengembalikannya setelahnya. Butuh Xcode terpasang (memakai gamepolicyctl dari Xcode).

## Login dan akun

### 18. Login berakhir dengan “Authentication failed”

Login terbuka di browser bawaanmu. Dengan Safari sebagai bawaan, sebagian orang gagal; mengganti bawaan ke Chrome atau browser lain membereskannya.

### 19. Jendela login di dalam game hitam

Itu DX11. Atur **Grafis > Engine grafis** > DirectX ke **Otomatis** atau DX12.

### 20. Login gagal dengan error -21001, atau halaman login terus memuat

Game tidak bisa mencapai server konfigurasi atau loginnya. Pemain Windows juga mengalaminya, jadi ini masalah jaringan, bukan Wine. Cek apakah `login.elementagames.com` terbuka di browser, lalu coba jaringan lain (hotspot HP berhasil untuk satu pemain) atau VPN ke Singapura atau Jepang. Kalau kamu pakai proxy, isi di **Lanjutan > Variabel lingkungan > Proksi** sebagai `host:port` atau `socks5://host:port`. Proxy ini diberikan ke launcher resmi, game, dan halaman login-nya, tapi belum dipastikan mana yang benar-benar memakainya. Kosongkan untuk mematikannya.

### 21. Aku main pakai beberapa akun. Bisa ganti cepat?

Ada fitur eksperimen: nyalakan **Eksperimental > Akun > Ganti akun**. Login di game, tutup game, lalu tekan **Simpan login sekarang**. Nanti pilih akun dan tekan **Pakai ini**. Keadaan sebelum ganti disimpan sebagai “sebelumnya”. **Baca peringatannya:** fitur ini menyalin file login dan nilai registry game, dan kalau perusahaan game menganggapnya berbagi akun, akunmu bisa dibanned. Akun yang disimpan hanya ada di Mac ini (tidak pernah masuk laporan atau ekspor). Kamu hanya bisa ganti antar akun yang disimpan dengan jenis Wine yang sama. Kalau setelah ganti game minta login lagi, login lalu simpan ulang akun itu.

## Gambar dan grafis

### 22. Engine mana yang dipakai?

**Grafis > Engine grafis > Engine**: D3DMetal (bawaan) menjalankan DX11 dan DX12 dan punya MetalFX. DXMT hanya DX11 dan punya beberapa masalah grafis yang diketahui. Kalau D3DMetal 4.0 beta membeku atau tidak mau jalan, ganti ke 3.0 di bagian yang sama.

### 23. Gambarnya pucat, terlalu terang dan keabu-abuan

Itu output HDR game. Launcher mematikan HDR sebelum setiap start, jadi tutup game lalu jalankan lagi dari launcher. Masih pucat? Pakai D3DMetal.

### 24. Bintik hitam atau lubang di pohon, rambut, pilar

Masalah DXMT yang sudah diketahui. Ganti engine ke D3DMetal. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 25. Di monitor 4K game dirender di 8K

Matikan **Grafis > Layar > Resolusi Retina (lebih tajam tetapi lebih berat)**. Ini mati sendiri kalau skala layar macOS 1x.

### 26. Game membeku total (GPU hang), kadang dengan pemberitahuan “Matikan Metal 4”

Semua GPU hang yang kami lihat sejauh ini terjadi dengan Metal 4. Sekarang bawaannya mati; kalau kamu menyalakannya, matikan **Eksperimental > Grafis > Render dengan Metal 4** atau tekan **Matikan Metal 4** di pemberitahuan. Kalau masih membeku di adegan berat, matikan juga **Grafis > Engine grafis > Upscaler MetalFX (DLSS)** dan turunkan kabut volumetrik dan pencahayaan di game.

### 27. Macet di cutscene, grafis rusak, atau Mac spek rendah

Coba dulu **Lanjutan > Pemecahan masalah > Mode spesifikasi rendah**. Satu sakelar mematikan Metal 4, MetalFX, ray tracing, dan FSR frame generation, mengurangi memori grafis, mengatur grafis game ke **Senyap**, dan memilih Wine ringan kalau sudah siap. Mematikannya mengembalikan persis pengaturanmu sebelumnya.

### 28. Bisa membatasi FPS di DX11?

Bisa, **Grafis > Layar > Batas frame DX11** (30/40/60/90/120 atau Otomatis). Hanya bekerja dengan DXMT (dan di Wine arm64). Otomatis membagi refresh rate secara rata: 120 Hz → 60, 144 Hz → 72. Ini terpisah dari batas di dalam game.

### 29. Bagaimana melihat FPS?

Nyalakan **Grafis > Layar > Metal HUD (menampilkan FPS dan waktu GPU)**.

### 30. Sesi-sesi pertama sangat patah-patah

Engine grafis sedang membangun cache shader. Ini hilang setelah beberapa sesi dan tetap ada walau launcher atau Wine dipasang ulang. Di **Lanjutan > Cache shader** kamu bisa **Cadangkan** (disimpan dua) dan **Pulihkan cadangan** kalau update macOS atau D3DMetal menghapusnya. **Ekspor…** / **Impor…** memindahkannya ke Mac lain; hanya dipakai kalau generasi GPU dan versi D3DMetal sama, nama file menunjukkan versi game dan chip.

### 31. Ray tracing di game?

Eksperimen: **Eksperimental > Grafis > Ray tracing**. Game hanya menampilkan opsi ini di kartu NVIDIA kelas atas, jadi launcher memberi tahu game bahwa Mac ini NVIDIA RTX 5090. Sangat berat dan anti-cheat (ACE) mungkin tidak suka, jadi ada risiko banned. Hanya D3DMetal.

### 32. FSR frame generation dengan MetalFX?

Eksperimen: **Eksperimental > Grafis > Pembuatan frame FSR lewat MetalFX (eksperimental)**. MetalFX dari Apple membuat frame tambahannya. Butuh upscaler MetalFX menyala. Game memakai file launcher, bukan file yang ditandatangani AMD, jadi ACE bisa menandainya: risiko banned.

## Controller, input, dan suara

### 33. Controller tidak terdeteksi, atau tombolnya kacau

Cek di **Lanjutan** > Wine bahwa Silver Wine sp11 atau lebih baru, lalu sambungkan ulang controller. Masih kacau? Nyalakan **Game > Kontroler > Kompatibilitas kontroler (baca lewat SDL)**, controller hanya dibaca lewat SDL. Berlaku mulai start berikutnya.

### 34. Aku pakai DualSense tapi yang muncul tombol Xbox (Y A X)

Pilih PlayStation di **Game > Kontroler > Ikon tombol**. Berlaku saat game tertutup.

### 35. Huruf Korea / Jepang / Tiongkok rusak di chat

Biarkan **Game > Input > Perbaiki input teks di dalam game (Korea, Jepang, Tionghoa)** menyala. Kalau huruf Korea terakhir baru muncul setelah Spasi, tekan Spasi sekali sebelum Enter.

### 36. Aku mau Command berfungsi seperti Ctrl

Nyalakan **Game > Input > Gunakan tombol Command kiri sebagai Ctrl**.

### 37. Sudut aktif terpicu saat layar penuh / suara pecah atau tersendat

Keduanya sudah diperbaiki di Silver Wine sp14 (launcher 0.4.2): sudut aktif tidak lagi terpicu saat layar penuh ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14)) dan suara pecah saat game membuka web helper-nya sudah hilang. Perbarui, Wine baru dipasang otomatis.

## Performa, Wine, dan pengaturan lanjutan

### 38. Memori kurang dari 16 GB, dan game patah-patah atau keluar sendiri

Game butuh 16 GB atau lebih. Tutup aplikasi lain, lalu coba **Lanjutan** > Wine > **Jenis** > **Spesifikasi rendah**, biarkan **Lanjutan > Grafis > Kurangi memori grafis di Mac 16 GB** menyala, atau cukup nyalakan **Lanjutan > Pemecahan masalah > Mode spesifikasi rendah**.

### 39. Kipasnya berisik

Pilih **Grafis > Grafis game > Senyap** (60 FPS, kualitas lebih rendah) dan nyalakan **Pakai ‘Senyap’ saat memakai baterai**. Biarkan juga **Lanjutan > Mulai game dan launcher resmi > Tutup launcher resmi setelah jendela game muncul** menyala, kalau tidak launcher resmi terus memakai satu inti CPU.

### 40. Apa itu Wine arm64?

**Eksperimental > Wine > Wine arm64 (tanpa Rosetta)** menjalankan Wine dan grafis tanpa Rosetta. Butuh macOS 27 atau lebih baru. Ini eksperimen: baru dicek sampai jendela game muncul, menggambar dengan penerjemah lain sebagai ganti D3DMetal (MetalFX hanya kalau kamu memilih DirectX 11), dan belum diketahui bagaimana anti-cheat melihatnya. Mematikannya kembali ke Wine biasa.

### 41. Variabel lingkungan sendiri

**Lanjutan > Variabel lingkungan**: ketik `NAMA=nilai` dipisah spasi lalu tekan Return. Wine, launcher resmi, dan game semuanya menerimanya, mulai start berikutnya. **Tambah nilai saran** punya nilai siap pakai (Metal HUD, batas DX11 60/30 fps). Nama yang dibutuhkan Wine untuk jalan (DYLD_*, WINEPREFIX, PATH, …) diblokir. Kalau game tidak mau jalan lagi, kosongkan kolomnya.

### 42. Memasang ulang atau mematikan Wine

**Lanjutan** > Wine > **Pasang ulang Silver Wine** mengunduhnya lagi. **Alat** > **Tutup semua Wine** mematikan semua proses Wine dari launcher ini, **Folder log** membuka log.

### 43. Wine meninggalkan proses setelah keluar

Tekan **Paksa keluar** (atau **Tutup semua Wine**). Kalau sering terjadi, kirim laporan.

## Tentang launcher ini

### 44. Aku nggak ngerti apa-apa, tolong benerin aja

Jujur, kalau gitu main di PC Windows aja. Ini launcher Mac tidak resmi tanpa dukungan resmi, yang menjalankan game Windows lewat Wine, jadi kadang pasti ada yang rusak. Supaya bisa dibenerin, kami perlu kamu cerita apa yang terjadi dan kirim **Lanjutan > Pemecahan masalah > Laporkan masalah…**. Kalau itu terlalu ribet, Windows jauh lebih gampang dan itu pilihan yang tepat.

## Masih belum beres?

- Nyalakan **Lanjutan > Pemecahan masalah > Log diagnostik (game jadi lebih lambat)**, ulangi masalahnya sekali, kirim **Lanjutan > Pemecahan masalah > Laporkan masalah…** (bahasa apa saja boleh), lalu matikan lagi log-nya.
- Tanya di [komunitas Discord](https://discord.gg/y9mxJv2ctT).
- Masalah yang diketahui dan laporan lain: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
