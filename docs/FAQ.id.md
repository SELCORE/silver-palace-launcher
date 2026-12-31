# Launcher Silver Palace untuk Mac: pertanyaan umum

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · **Bahasa Indonesia**

Cari sesuai masalahmu. Tiap jawaban berisi penyebab, cara memperbaiki, dan pengaturan yang dipakai (launcher 0.5.0). Buka pengaturan lewat tombol **Pengaturan** di layar utama atau ⌘,. Ada tujuh tab: **Umum**, **Grafis**, **Game**, dan **Ruang** untuk sehari-hari, lalu **Pemecahan masalah**, **Lanjutan**, dan **Eksperimental** untuk mengatasi masalah. Pengaturan yang jarang dipakai dilipat jadi satu baris, klik untuk membukanya. Bingung mulai dari mana? Tekan **Pemecahan masalah > Perbaiki otomatis**, lalu **Periksa saja**. Kalau masih gagal, laporkan masalahnya atau tanya di [Discord](https://discord.gg/y9mxJv2ctT).

- [Sebelum mulai](#sebelum-mulai) (9)
- [Instalasi dan unduhan](#instalasi-dan-unduhan) (18)
- [Pembaruan](#pembaruan) (8)
- [Membuka dan menutup](#membuka-dan-menutup) (14)
- [Login dan akun](#login-dan-akun) (7)
- [Layar dan grafis](#layar-dan-grafis) (21)
- [Kontroler, input, dan suara](#kontroler-input-dan-suara) (13)
- [Bahasa](#bahasa) (4)
- [Performa, panas, dan memori](#performa-panas-dan-memori) (8)
- [Wine dan pengaturan lanjutan](#wine-dan-pengaturan-lanjutan) (8)
- [Memakai launcher](#memakai-launcher) (4)
- [Laporan dan bantuan](#laporan-dan-bantuan) (7)

## Sebelum mulai

### 1. Launcher apa ini? Resmi?

Bukan resmi. Ini launcher gratis yang menjalankan versi Windows Silver Palace di Mac Apple Silicon, memakai Wine (software untuk menjalankan program Windows di Mac) dan D3DMetal dari Apple. Tidak ada hubungannya dengan Elementa Games, Apple, atau CodeWeavers.

Unduhan, instalasi, dan patch game tetap dikerjakan launcher resmi dari penerbit. Launcher ini menjalankannya tersembunyi di latar belakang dan mengatur semuanya supaya cocok dengan Mac kamu. Dukungan game tidak melayani Mac, jadi laporkan masalah launcher ke sini.

### 2. Bisa kena ban kalau pakai ini?

Tidak ada yang bisa menjamin aman. Penerbit tidak resmi mendukung Mac atau Wine, dan dari luar tidak bisa diketahui bagaimana anti-cheat (ACE) memutuskan. Apa pun yang terjadi pada akunmu adalah risikomu sendiri.

Untuk memperkecil risiko, jangan sentuh tab **Eksperimental**. Ray tracing, MetalFX untuk frame generation FSR, penanganan tpshell, Wine arm64, dan ganti akun masing-masing punya peringatan ban. Kalau akunmu tidak boleh hilang, paling aman main di Windows.

### 3. Bisa jalan di Mac saya?

- **Chip**: hanya Apple Silicon (M1 atau lebih baru). Mac Intel tidak bisa.
- **macOS**: disarankan 27. Dari 26.6 ke atas game juga sudah terbukti bisa dibuka. Di 26.2 dan 15.5 jendela game tidak pernah muncul. Untuk 26.3 sampai 26.5 belum ada laporan. Launcher-nya sendiri bisa dibuka mulai macOS 14.
- **Memori**: minimal 16 GB. Dengan 8 GB game ini sulit dimainkan: di M2 8 GB, ada yang hanya mendapat sekitar 1 sampai 10 FPS, padahal **Spesifikasi rendah** sudah aktif dan grafis paling rendah.
- **Ruang kosong**: sekitar 124 GB untuk unduhan pertama, ditambah beberapa GB untuk Wine dan lingkungan Windows.
- **Rosetta 2**: wajib.

Mac yang sudah dicoba ada di [tabel kompatibilitas](README.id.md#kompatibilitas-mac-laporan-yang-masuk-sejauh-ini).

### 4. Dapat berapa FPS?

Sangat tergantung Mac, resolusi, dan adegannya. Beberapa laporan sejauh ini:

- **M1 Pro 16 GB** (Seimbang, upscaling, 1728x1117, batas 60): sekitar 30 di area awal, rata-rata 41 sampai 51 FPS menurut catatan launcher
- **M5 Pro 24 GB** (batas 60): rata-rata 50 sampai 58 FPS saat main lama, turun ke 10 sampai 36 di momen berat

Beberapa kali pertama lebih lambat karena shader masih dibuat. Untuk membagikan hasilmu, buka **Laporkan masalah…** dan pilih **Berjalan: bagikan hasil Mac saya**.

### 5. Game-nya 42 GB. Kenapa butuh 124 GB?

Unduhannya sekitar 42 GB, tapi potongan terkompresi dan file game yang sudah diekstrak sempat ada bersamaan di disk. Syarat resmi PC juga 115 GB (hitungan Windows), atau sekitar 124 GB di Mac.

Launcher memeriksa ruang kosong sebelum unduhan pertama. Kalau kurang, kamu diberi tahu dan bisa memilih **Tetap unduh**, tapi kalau disk penuh di tengah jalan, instalasinya gagal. Kalau tidak cukup, pindah ke SSD eksternal dulu sebelum mengunduh.

### 6. Bagaimana memasang Rosetta 2?

Buka Terminal, tempel baris ini, lalu tekan Return.

`softwareupdate --install-rosetta --agree-to-license`

Setelah selesai, kembali ke launcher dan tekan lagi tombol besarnya. Cukup sekali saja. Kamu bisa mengecek sudah terpasang atau belum lewat **Pemecahan masalah > Periksa saja**.

### 7. Bisa memindahkan game dari PC Windows?

Bisa. Salin folder game ke Mac, misalnya lewat disk eksternal, lalu pilih dengan **Game > Impor folder game…**. Folder itu disalin ke `C:\Games\SilverPalace` di lingkungan Windows milik launcher.

- Selesaikan dulu persiapan Wine dengan **Siapkan**.
- Game yang sudah ada di tempat itu akan diganti.
- Kalau dari disk lain, kamu butuh ruang kosong untuk seluruh game.
- Kalau launcher resmi tidak mengenali foldernya, ia mungkin tetap minta mengunduh ulang.
- Untuk main juga perlu launcher resmi. Kalau belum ada, pasang lewat **Unduh** atau **Game > Pasang dari file instalasi…**.

### 8. Saya sudah punya CrossOver atau Whisky. Tidak apa-apa?

Tidak apa-apa. Launcher ini memakai Wine dan lingkungan Windows sendiri, dan **Paksa keluar** hanya menutup prosesnya sendiri. Kalau game sudah diunduh di sana, **Game > Cari game yang sudah diunduh…** akan menemukan dan mengimpornya. Disk eksternal juga dicari.

### 9. File disimpan di mana?

Wine, lingkungan Windows, game, pengaturan, dan log semuanya ada di satu folder.

`~/Library/Application Support/Silver Palace Launcher`

Di **Ruang > Folder data** kamu bisa melihat ukurannya, dan dengan **Tampilkan di Finder** membukanya. Jangan hapus atau pindahkan isinya sendiri. Untuk memindahkan pakai **Pindahkan ke SSD eksternal…**, untuk mengosongkan ruang pakai **Pembersihan**.

## Instalasi dan unduhan

### 10. Bagaimana memasang semuanya dari awal sampai akhir?

- Unduh `SilverPalaceLauncher.dmg` dari [halaman rilis](https://github.com/SELCORE/silver-palace-launcher/releases/latest), buka, lalu seret aplikasinya ke folder **Aplikasi**.
- Buka dari folder Aplikasi. Kalau diblokir macOS, lihat pertanyaan berikutnya.
- Tekan **Instal** sekali. Pengaturan yang disarankan untuk Mac ini langsung dipakai dan semuanya diunduh, termasuk gimnya. Dengan menekannya, kamu juga menyetujui lisensi D3DMetal dari Apple, yang bisa dibaca tepat di bawah tombol.
- Setujui sendiri ketentuan perusahaan gim dan login saat jendelanya muncul. Kalau tombolnya sudah jadi **Main**, kamu bisa main.

Panduan bergambar ada di [Mulai di sini](START.id.md).

### 11. macOS tidak mengizinkan aplikasi dibuka pertama kali

Aplikasi ini tidak dinotarisasi, jadi macOS memblokirnya sekali. Itu normal.

- Buka launcher dari folder Aplikasi, dan saat peringatan muncul tekan **Selesai**. Jangan tekan **Pindahkan ke Tong Sampah**.
- Buka **Pengaturan Sistem > Privasi & Keamanan**, gulir ke paling bawah, lalu tekan **Tetap Buka**.
- Tekan **Tetap Buka** sekali lagi, lalu masukkan kata sandi Mac atau pakai Touch ID kalau diminta.

Kalau tertulis aplikasinya rusak, hapus lalu unduh ulang dmg dari halaman rilis.

### 12. Perlu pengaturan kustom?

Tidak. **Instal** sudah memakai pengaturan yang disarankan untuk Mac ini. **Pengaturan kustom** tepat di bawahnya untuk yang ingin memilih sendiri mesin grafis, DirectX, perilaku saat main, dan input sejak awal. Yang mana pun, semuanya bisa diubah nanti di pengaturan.

### 13. Persiapan (lingkungan Windows) macet atau muncul kesalahan kernel32.dll

Ini terjadi kalau disk penuh atau persiapan terputus di tengah. Dalam uji kami, kedua kasus menampilkan `could not load kernel32.dll (c0000135)` yang sama persis. ([#17](https://github.com/SELCORE/silver-palace-launcher/issues/17))

- Perbarui launcher ke 0.4.6 atau lebih baru. Ia mengenali lingkungan yang setengah jadi dan membuatnya ulang.
- Sediakan ruang kosong minimal 2,5 GB.
- Tekan lagi tombol besarnya, atau tekan **Pemecahan masalah > Perbaiki otomatis**.
- Pembuatannya 1 sampai 2 menit. Jangan tutup apa pun selama itu.

Setelah itu kamu mungkin perlu login lagi.

### 14. Unduhan berhenti di "Memeriksa file instalasi resmi"

Di beberapa jaringan, server file instalasi penerbit tidak menjawab. Launcher menunggu paling lama 45 detik tiap percobaan, lalu mengunduh langsung dari CDN resmi.

- Perbarui launcher lalu tunggu satu dua menit.
- Coba jaringan lain, misalnya hotspot HP.
- Masih macet? Unduh sendiri file instalasi PC dari [situs resmi](https://silverpalace.elementagames.com) dan pilih dengan **Game > Pasang dari file instalasi…**.

### 15. Jendela instalasi muncul. Apa yang harus ditekan?

Itu program instalasi resmi dari penerbit. Baca dan setujui ketentuannya, lalu tekan Instal. Kamu sendiri yang harus menyetujui, jadi launcher tidak menekannya untukmu.

Biarkan lokasinya di bawaan, `C:\Program Files\SilverPalaceLauncherGlobal`. Drive C: ini drive virtual di dalam folder data launcher. Kalau folder data sudah kamu pindahkan ke disk eksternal, game-nya juga tersimpan di sana.

### 16. Saat instalasi pertama, apa yang terjadi setelah launcher resmi terbuka?

Launcher menekan tombol unduh di launcher resmi untukmu. Kalau jendela kecil muncul lebih dulu dan tombolnya tidak tertekan, launcher resmi dibiarkan terbuka: periksa lokasinya lalu lanjutkan sendiri. Dalam kedua kasus, kemajuannya terlihat di layar utama launcher ini.

### 17. Unduhan gagal dengan "Failed to fetch settings (- 4 )"

Launcher resmi mengirim info perangkatmu ke server penerbit, dan servernya menolak. Server berhasil dihubungi, jadi internetmu tidak putus. Alasan penolakannya belum diketahui. Yang bisa dicoba (belum ada yang terbukti jadi solusi):

- Periksa di **Pengaturan Sistem > Umum > Tanggal & Waktu** apakah waktu diatur otomatis
- Matikan VPN kalau memakainya. Kalau tidak, coba jaringan lain
- Coba lagi beberapa saat kemudian

Kalau terus begitu, laporkan masalahnya dengan negaramu dan apakah kamu memakai VPN.

### 18. Launcher resmi bilang spesifikasi PC saya kurang

Ia membandingkan komponen Mac dengan komponen PC Windows, jadi pesan ini bisa muncul. Tekan Konfirmasi lalu lanjutkan. Unduhan dan game tidak terhalang. Untuk tahu benar-benar bisa dimainkan atau tidak, lebih baik lihat [tabel kompatibilitas](README.id.md#kompatibilitas-mac-laporan-yang-masuk-sejauh-ini).

### 19. Unduhannya lambat sekali

Yang mengunduh adalah launcher resmi, jadi kecepatannya tergantung server penerbit dan koneksimu.

- Pakai kabel atau mendekat ke router. Kalau memakai VPN, bandingkan dengan dan tanpa VPN.
- Kalau Mac tidur, unduhan juga berhenti. Colokkan daya dan matikan tidur otomatis.
- Kalau angkanya lama tidak bergerak, lihat "Unduhan macet" di bawah.

### 20. Boleh menutup launcher atau mematikan Mac saat mengunduh?

Boleh. Yang sudah terunduh tersimpan dan dilanjutkan lain kali. Kalau hanya menutup jendela, launcher tetap ada di bar menu dan terus mengunduh. Setelah Mac dimatikan atau tidur, buka launcher dan tekan **Lanjutkan**.

Jangan menutup apa pun saat file sedang diekstrak atau folder data sedang dipindahkan.

### 21. Tertulis unduhan macet

Tekan **Lanjutkan**, dan launcher resmi akan melanjutkan. Kalau tidak berhasil, buka jendelanya dengan **Tampilkan launcher** dan tekan Lanjutkan di sana. Kalau ada kesalahan di jendela itu, itulah penyebabnya. Unduhan tidak bisa dilanjutkan selama game berjalan.

### 22. Launcher resmi menulis "Installing", tapi di sini tertulis macet (misalnya di 44,1 GB)

Unduhannya selesai dan launcher resmi sedang mengekstrak file. Ukuran folder tidak bertambah selama itu, jadi versi lama mengira macet. Sekarang launcher menulis bahwa file game sedang diekstrak. Jangan tekan **Lanjutkan**, tunggu saja. Tergantung Mac dan disk, ini bisa lama, dan ruang kosong tetap dibutuhkan.

### 23. Bisa dipasang di SSD eksternal?

Bisa. Cara tercepat adalah memakai **Ruang > Pindahkan ke SSD eksternal…** sebelum mengunduh game.

- Disk harus **APFS** atau **Mac OS Extended**. exFAT dan NTFS tidak bisa. Memformat dengan Utilitas Disk menghapus semua isinya, jadi cadangkan dulu.
- Biarkan terhubung selama main. Kalau tidak ada, launcher memberi tahu disk mana yang dibutuhkan.
- Hard disk dan flashdisk lambat lama memuat dan tersendat, tidak kami sarankan.

### 24. Ingin memindahkan game yang sudah terpasang ke disk lain

Tekan **Ruang > Pindahkan ke SSD eksternal…** dan pilih tempatnya. Wine, lingkungan Windows, dan game pindah bersama, dan di tempat lama hanya tersisa tautan. Ruang kosong diperiksa dulu, file disalin, dibandingkan dengan aslinya, baru tempat lama dikosongkan. Kalau penyalinan gagal, datamu tetap seperti semula.

Tutup dulu game dan launcher resmi. Jangan menutup launcher atau mencabut disk sampai selesai. Untuk mengembalikan, tekan **Pindahkan kembali ke Mac ini** di tempat yang sama.

### 25. Program instalasi menampilkan `Storage available: -1B`

Ruang kosong salah dibaca untuk lokasi di disk eksternal. Sudah diperbaiki di Silver Wine sp12. Periksa di **Lanjutan** > Wine apakah kamu memakai sp12 atau lebih baru, dan biarkan folder instalasi di bawaan.

### 26. Game sudah terpasang, tapi launcher ingin mengunduh lagi

Launcher kehilangan lokasi game. Sebelum mengunduh ulang, coba berurutan. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

- Kalau memakai disk eksternal, pastikan sudah terhubung
- Tekan **Game > Mencari game > Cari lagi** (selama launcher terbuka, ia juga mencari sendiri tiap 30 detik)
- Di tempat yang sama, pilih program game dengan **Pilih file eksekusi secara manual**
- Kalau folder game ada di tempat lain, pakai **Game > Impor folder game…**

### 27. Bagaimana memeriksa atau memperbaiki file game?

File game diurus launcher resmi. Buka jendelanya dengan **Tampilkan launcher** di layar utama dan lakukan di sana. **Perbaiki otomatis** dan **Periksa saja** di launcher ini hanya melihat Wine dan lingkungannya, bukan apakah isi file game rusak.

## Pembaruan

### 28. Bagaimana launcher diperbarui?

Otomatis, selama **Umum > Perbarui launcher otomatis** menyala (bawaan). Ia memeriksa saat dibuka dan tiap 30 menit, mengunduh di latar belakang, lalu mengganti diri saat kamu menutup jendela atau keluar. Saat kamu main, ia menunggu. Pembaruan kecil masuk tanpa pemberitahuan.

Kalau mau sekarang juga, tekan **Umum > Periksa sekarang**. Isi perubahannya ada di [halaman rilis](https://github.com/SELCORE/silver-palace-launcher/releases).

### 29. Launcher tidak bisa diperbarui

- Launcher harus ada di folder **Aplikasi**. Kalau dibuka dari Unduhan atau langsung dari dmg, pindahkan lalu buka lagi.
- Selama game atau launcher resmi berjalan, tidak ada yang diganti. Tutup lalu coba lagi.
- Di jaringan yang memblokir GitHub, versi baru tidak ditemukan.

Kalau tetap gagal, unduh dmg sendiri dan ganti aplikasi di folder Aplikasi. Game dan pengaturan ada di folder lain, jadi tetap aman.

### 30. Versi baru bermasalah. Bisa kembali?

Bisa, versi sebelum pembaruan disimpan. Tekan tombol dengan nomor versinya di **Pemecahan masalah > Kembali ke versi sebelumnya**. Kalau belum pernah memperbarui lewat aplikasi, tombolnya tidak ada. Setelah itu, laporkan apa yang salah supaya bisa diperbaiki.

### 31. Bagaimana patch game dipasang?

Tekan **Main**. Launcher resmi mencari patch dan mengunduhnya. Setelah selesai, tekan **Main** lagi. Untuk memeriksa lebih dulu, tekan **Periksa pembaruan game** di layar utama.

Kalau **Lanjutan > Mulai game dan launcher resmi > Periksa patch game otomatis** menyala (bawaan), ia juga memeriksa dan mengunduh tiap 6 jam selama jendela tertutup, launcher ada di bar menu, dan Mac tersambung ke daya.

### 32. Pembaruan mulai dari awal tiap kali menekan Main

Versi lama bisa menjeda atau menutup launcher resmi padahal ia masih memasang patch. Sejak 0.4.6, launcher menunggu sampai file game berhenti berubah. Perbarui launcher dan biarkan patch selesai sekali.

Kalau masih terjadi, biarkan launcher resmi terbuka dengan **Tampilkan launcher** sampai pembaruan selesai, lalu laporkan masalahnya.

### 33. Game mengunduh pembaruan kecil, tertutup, dan tidak kembali

Game mengunduh perbaikan kecil sendiri, lalu tertutup dan menunggu launcher resmi membukanya lagi. Versi lama kadang menutup launcher resmi sebelum itu. Sejak 0.4.7, launcher resmi dibiarkan sampai pemeriksaan selesai, dan kalau game tetap tidak kembali, launcher membukanya sekali lagi. Kalau masih terjadi setelah diperbarui, tekan saja **Main** lagi.

### 34. Bisa pra-unduh versi berikutnya?

Belum. Sejauh ini kami belum melihat launcher resmi Silver Palace menyediakan pra-unduh. Kalau sudah ada, launcher ini juga akan mendukungnya.

### 35. Wine juga harus diperbarui?

Tidak, launcher yang mengurus. Kalau ada Silver Wine baru, ia menggantinya saat game dan launcher resmi tertutup. Kalau mau sekarang, tekan **Ganti sekarang** di **Lanjutan** > Wine. Game dan login tetap ada. Wine yang kamu pasang sendiri tidak disentuh.

## Membuka dan menutup

### 36. Game tidak mau terbuka. Apa dulu yang dilakukan?

- Baca pesan di dekat tombol besar, biasanya alasannya ada di sana.
- Tekan **Pemecahan masalah > Perbaiki otomatis**. File game tidak berubah.
- Tekan **Pemecahan masalah > Periksa saja**. Kalau muncul tombol di samping sebuah baris, tekan tombol itu
- Kalau macOS kamu 26.2 atau lebih lama, perbarui macOS
- Buka launcher resmi dengan **Tampilkan launcher** dan lihat apakah ada jendela lain atau kesalahan
- Mulai ulang Mac lalu coba lagi
- Masih gagal? Pakai **Pemecahan masalah > Laporkan masalah…**

### 37. Berapa lama sampai jendela game muncul?

Di Mac pengembang, sekitar 16 sampai 26 detik dari nol, dan 9 sampai 13 detik kalau launcher resmi sudah menunggu di latar belakang. Bisa lebih lama tergantung Mac, disk, dan patch. Yang paling pertama bisa beberapa menit karena shader. Kalau memori atau CPU di log langsung masih bergerak, tunggu dulu.

### 38. Kadang gagal terbuka

Kalau **Lanjutan > Mulai game dan launcher resmi > Coba lagi jika Main gagal** menyala (bawaan), ia mencoba lagi sampai tiga kali, setelah 5, 10, dan 20 detik. Kalau ketiganya gagal, lihat launcher resmi dengan **Tampilkan launcher**. Sering ada pembaruan atau dialog yang menunggu di sana.

### 39. Muncul "no Qt platform plugin could be initialized"

Setelah mesin grafis diganti, file yang dibutuhkan launcher resmi (d3d9.dll) hilang. Versi sekarang mengembalikannya saat kamu menekan **Main**. Kalau masih muncul, tekan **Pemecahan masalah > Perbaiki otomatis**.

### 40. Jendela game tidak pernah muncul, tapi memori terus naik

Ini masalah yang dilaporkan di macOS 26.2 dan 15.5. Mengganti mesin tidak membantu, tapi Mac yang sama bisa membuka game setelah naik ke macOS 27. Perbarui di **Pengaturan Sistem > Umum > Pembaruan Perangkat Lunak**. ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)) ([#9](https://github.com/SELCORE/silver-palace-launcher/issues/9))

Supaya Mac tidak membeku, launcher menutup game kalau memakai lebih dari 70% memori sebelum jendela muncul (40% kalau tekanan memori kritis). Setelah jendela pernah muncul, game tidak akan ditutup karena memori.

### 41. Game berjalan, tapi jendelanya tidak ketemu

Mungkin ada di desktop lain, di layar penuh, atau tersimpan di Dock. Cari dengan Mission Control (F3 atau ⌃↑) atau ikon game di Dock, dan lihat juga monitor eksternal. Log langsung di layar utama menunjukkan di mana jendelanya.

### 42. Jendela game hitam semua atau seperti membeku

Klik jendela game supaya ada di depan. Kalau tertutup penuh oleh jendela lain, game berhenti menggambar. Kalau diklik tidak berubah dan hanya terdengar suara, lihat pertanyaan berikutnya.

### 43. Berhenti di peringatan epilepsi (suara tetap ada)

macOS berhenti menerima perintah grafis dari game, jadi menunggu tidak membantu. ([#18](https://github.com/SELCORE/silver-palace-launcher/issues/18))

- Sejak 0.4.6, launcher memberi tahu dalam 10 sampai 40 detik dan membuka ulang game sekali kalau terjadi dalam 5 menit pertama.
- Kalau mau sendiri, tekan **Paksa keluar** lalu buka lagi. Ada yang berhasil lewat setelah membuka ulang.
- Kalau sering terjadi, matikan **Grafis > Engine grafis > Upscaler MetalFX (DLSS)**, dan juga **Render dengan Metal 4** serta **Pembuatan frame FSR lewat MetalFX (eksperimental)** di **Eksperimental > Grafis** kalau pernah kamu nyalakan.

Penyebab pastinya masih kami cari.

### 44. Game tertutup tak lama setelah dibuka

- Perbarui launcher ke 0.4.6 atau lebih baru. Dulu ray tracing bisa tetap menyala di pengaturan game walau sudah dimatikan di launcher, dan game mati dalam satu menit. Itu sudah diperbaiki.
- Pilih **Spesifikasi rendah** di **Grafis > Mode performa** dan coba lagi. Kalau berhasil, penyebabnya pengaturan grafis.
- Kalau pernah mengisi sesuatu di **Lanjutan > Variabel lingkungan**, kosongkan.
- Kalau masih tertutup, laporkan segera setelahnya. Data sesi terakhir akan ikut di laporan.

### 45. Game membeku. Bagaimana menutupnya?

Tekan **Paksa keluar** merah di layar utama atau ⌃⌥⌘G. Ini menutup game, launcher resmi yang tersembunyi, dan semua proses Wine milik launcher ini yang tersisa, walau Wine-nya sendiri macet. Aplikasi lain tidak terpengaruh. Kemajuan yang belum tersimpan bisa hilang.

Supaya otomatis, nyalakan **Pemecahan masalah > Tutup otomatis game yang macet**. Kalau game di depan tidak merespons lebih dari 30 detik, launcher menunggu 1 menit lagi lalu menutupnya.

### 46. Proses Wine masih ada setelah game ditutup

Mungkin itu hanya launcher resmi yang beristirahat di latar belakang untuk pembukaan berikutnya. Saat itu ia hampir tidak memakai CPU. Untuk menutup semuanya, tekan **Paksa keluar**, atau **Lanjutan** > Wine > **Alat** > **Tutup semua Wine**. Menutup proses satu per satu di Monitor Aktivitas, atau menutup paksa launcher, justru sering menyisakan proses.

### 47. Bisa melewati launcher resmi?

Tidak bisa. Game hanya jalan kalau dibuka oleh launcher resmi, jadi launcher ini membukanya tersembunyi dan menekan tombolnya untukmu. Dengan **Lanjutan > Mulai game dan launcher resmi > Buka launcher resmi lebih dulu saat launcher ini dibuka**, ia memeriksa pembaruan lebih dulu dan menunggu, sehingga game terbuka lebih cepat.

### 48. Bisa langsung main begitu launcher dibuka?

Nyalakan **Umum > Mulai game saat launcher dibuka**. Tepat di atasnya, **Saat game selesai** menentukan apakah launcher muncul lagi, keluar, atau dibiarkan setelah kamu selesai main.

### 49. Membuka pusat pengguna membuat game mati dengan "fatal error"

Halaman web di dalam game tidak bisa memakai GPU di Wine. Versi sekarang mematikan GPU untuk halaman itu tiap kali dibuka, lewat file pengaturan game (Engine.ini). Perbarui launcher dan selalu buka game dari launcher. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

## Login dan akun

### 50. Saat login muncul "Authentication failed"

Login dibuka di browser bawaanmu. Ada yang gagal saat bawaannya Safari dan berhasil setelah menggantinya ke Chrome. Apa yang menghalangi di Safari belum diketahui. ([#7](https://github.com/SELCORE/silver-palace-launcher/issues/7))

- Pilih Chrome atau browser lain di **Pengaturan Sistem > Desktop & Dock > Browser web default**
- Mulai login lagi dari game

### 51. Jendela login hitam

Ini terjadi dengan DX11. Tutup game, atur DirectX ke **Otomatis** atau DX12 di **Grafis > Engine grafis**, lalu buka lagi. Mesin DXMT hanya mendukung DX11, jadi ganti juga mesinnya ke D3DMetal.

### 52. Login gagal dengan -21001 atau memuat terus

Game tidak bisa menghubungi server konfigurasi atau server login. Ini juga terjadi di Windows dan merupakan masalah jaringan.

- Lihat apakah `login.elementagames.com` bisa dibuka di browser
- Coba jaringan lain. Ada yang berhasil dengan hotspot HP
- Coba VPN Singapura atau Jepang
- Kalau sudah memakai VPN, matikan

### 53. Saya ingin memakai proxy

Isi `host:port` atau `socks5://host:port` di **Lanjutan > Variabel lingkungan > Proksi** lalu tekan Return (contoh: `127.0.0.1:7890`). Proxy diteruskan ke launcher resmi, game, dan halaman login, tapi kami belum memastikan mana yang benar-benar memakainya. Kalau tidak berhasil, VPN untuk seluruh Mac lebih bisa diandalkan. Kosongkan untuk mematikannya.

### 54. Harus login setiap kali

Sekali setelah pembaruan atau setelah lingkungan Windows dibuat ulang itu normal. Setelah menyalakan atau mematikan Wine arm64 juga bisa diminta lagi. Kalau setiap kali, keluarlah lewat menu di dalam game, bukan **Paksa keluar**, dan kalau tetap begitu, laporkan masalahnya.

### 55. Bisa cepat berganti antara beberapa akun?

Ada fitur eksperimental. Nyalakan **Eksperimental > Akun > Ganti akun**, lalu:

- Login di game, tutup game, dan tekan **Simpan login sekarang**.
- Nanti pilih akun dan tekan **Pakai ini**. Keadaan sebelum diganti disimpan sebagai **Sebelum ganti terakhir**.

**Baca ini sebelum menyalakannya.** Fitur ini menyalin file login dan nilai registry game. Kalau penerbit mempermasalahkannya, akunmu bisa diban. Akun yang disimpan tidak pernah keluar dari Mac ini dan tidak pernah masuk laporan masalah. Kamu hanya bisa berganti antara akun yang disimpan dengan jenis Wine yang sama.

### 56. Bisa memakai akun dari Windows atau HP?

Kamu login dengan akun penerbit. Launcher ini menjalankan versi Windows biasa, jadi pakai akun dan server yang sama seperti di Windows. Cara berbagi kemajuan antar perangkat ditentukan penerbit, lihat pengumuman game. Launcher tidak pernah meminta atau mengirim kata sandimu. Kalau ada launcher yang memintanya, itu palsu.

## Layar dan grafis

### 57. D3DMetal atau DXMT?

Pilih di **Grafis > Engine grafis > Engine**.

- **D3DMetal (bawaan, disarankan)**: buatan Apple, mendukung DX11 dan DX12, dan bisa memakai MetalFX.
- **DXMT**: hanya DX11. Berguna untuk membandingkan kalau D3DMetal bermasalah. Ada masalah titik hitam dan jendela login hitam.

Mesin baru dipakai mulai pembukaan berikutnya.

### 58. Bagaimana memasang D3DMetal?

Tekan **Grafis > Dapatkan D3DMetal…**, baca dan setujui lisensi Apple, lalu launcher mengunduh dan memasangnya: 4.0 beta di macOS 27, dan 3.0 di versi yang lebih lama. Checksum dan tanda tangan Apple juga diperiksa.

Kamu juga bisa mengunduh sendiri "Evaluation environment for Windows games" dari Apple dan menambahkan image disknya dengan **Impor…**. Tanpa D3DMetal, game dibuka dengan DXMT.

### 59. D3DMetal 4.0 beta atau 3.0?

Di macOS 27 bawaannya 4.0 beta. Kalau layar membeku atau game tidak mau terbuka, ganti ke 3.0 di **Grafis > Versi D3DMetal**. Versi itu diunduh lalu dipasang. Setelah diganti, shader dibuat ulang, jadi beberapa kali pertama bisa tersendat. **Render dengan Metal 4** dan fitur eksperimental frame generation hanya jalan di 4.0. Kalau garis biru berkedip, perbarui macOS dulu, lalu coba 3.0 kalau masih muncul.

### 60. DirectX: Otomatis, DX11, atau DX12?

Biarkan di **Otomatis**. DX11 bisa membuat jendela login di game hitam, jadi pilih hanya kalau ada alasannya. Dengan mesin DXMT harus DX11.

### 61. Apa itu MetalFX (DLSS) dan bagaimana menyalakannya?

Game menggambar di resolusi lebih rendah, lalu teknologi Apple memperbesar gambarnya, sehingga FPS naik.

- Nyalakan **Grafis > Engine grafis > Upscaler MetalFX (DLSS)** lalu buka ulang game. Di instalasi baru, ini mati.
- Di pengaturan grafis game, pilih DLSS pada anti-aliasing.

Ada laporan game membeku setelah sekitar 15 menit dengan pengaturan sangat berat (4K Ultra). Kalau terjadi, matikan MetalFX dan pilih TSR atau FSR di game.

### 62. FPS rendah. Bagaimana menaikkannya?

Coba satu per satu, mulai dari yang paling berpengaruh.

- Main beberapa kali lagi. Awalnya lambat karena shader sedang dibuat.
- Matikan **Grafis > Layar > Resolusi Retina (lebih tajam tetapi lebih berat)**
- Pakai upscaler di game (DLSS, TSR, FSR) dengan kualitas Seimbang atau Performa
- Tekan **Seimbang** atau **Senyap** di **Grafis > Mode performa**
- Turunkan kabut volumetrik, pencahayaan, dan bayangan di game
- Colokkan daya, matikan mode daya rendah, dan tutup aplikasi berat seperti browser

### 63. Apa yang diubah tombol Senyap, Seimbang, dan Performa?

Tiga yang pertama hanya mengubah batas FPS dan tingkat kualitas di file pengaturan game. Resolusi, anti-aliasing, dan frame generation tidak berubah. **Spesifikasi rendah** juga mematikan fitur berat seperti MetalFX dan ray tracing.

- **Senyap**: 60 FPS, kualitas rendah. Bagus untuk kipas dan baterai.
- **Seimbang**: 60 FPS, kualitas sedang. Pindah ke ‘Senyap’ saat dibuka dengan baterai.
- **Performa**: 120 FPS, kualitas tinggi. Pindah ke ‘Senyap’ saat dibuka dengan baterai.
- **Spesifikasi rendah**: 60 FPS, kualitas rendah. Fitur berat dimatikan dan memakai Wine spek rendah.

Kalau tombolnya abu-abu, game sedang berjalan. Tutup dulu lalu tekan lagi. Kalau game belum pernah dibuka, grafisnya berlaku mulai pembukaan kedua. Pengaturan game yang lama dicadangkan, dan **Kembalikan** di bawahnya mengembalikannya. Kalau kamu mengubah satu per satu dan tidak cocok dengan keempatnya, tidak ada tombol yang menyala dan baris di bawahnya menyebutkan apa yang berbeda.

### 64. Bagaimana melihat FPS?

Nyalakan **Grafis > Layar > Metal HUD (menampilkan FPS dan waktu GPU)** lalu buka ulang game. FPS dan waktu GPU muncul di sudut layar. Walau dimatikan, layar utama launcher tetap menampilkan rata-rata FPS sesi terakhir.

### 65. FPS mentok di 48 atau 60

- Periksa batas FPS dan V-Sync di game. **Senyap** dan **Seimbang** membatasi ke 60.
- Di layar 60 Hz, tidak lebih dari 60 itu normal.
- Kalau DXMT mentok di 48 FPS pada monitor 144 Hz, pilih nilai sebenarnya di **Grafis > Layar > Refresh rate monitor**.

### 66. Bisa membatasi FPS di DX11?

Pilih 30, 40, 60, 90, 120, atau **Sesuai layar** di **Grafis > Layar > Batas frame DX11**. "Sesuai layar" membagi refresh rate secara rata: 60 di 120 Hz dan 72 di 144 Hz. Hanya muncul dengan DXMT (dan Wine arm64). Dengan D3DMetal, pakai batas FPS di dalam game.

### 67. Beberapa kali pertama sangat tersendat

Mesin grafis sedang membuat cache shader. Paling terasa saat pertama kali melihat area atau musuh baru, dan membaik setelah beberapa kali main. Cache tetap ada walau launcher atau Wine dipasang ulang, tapi bisa dibuat ulang kalau macOS atau D3DMetal berubah.

### 68. Bisa mencadangkan atau memindahkan cache shader?

Bisa, di **Ruang > Cache shader**.

- **Cadangkan**: menyimpan 2 cadangan terakhir di launcher. Kembalikan dengan **Pulihkan cadangan**.
- **Ekspor…** / **Impor…**: pindahkan ke Mac lain. Hanya dipakai kalau generasi GPU dan versi D3DMetal sama.
- **Hapus…**: coba kalau gambarnya rusak. Beberapa kali berikutnya akan tersendat lagi.

Hanya bisa saat game tertutup. Jangan mengimpor file cache dari orang tak dikenal.

### 69. Gambar pucat (terlalu terang dan keabu-abuan)

Keluaran HDR di game menyala. Launcher mematikan HDR tiap kali membuka game, jadi tutup game dan buka lewat launcher. Jangan nyalakan HDR di game. Kalau masih begitu, ganti mesin ke D3DMetal.

### 70. Ada titik hitam atau lubang di pohon, rambut, atau pilar

Ini masalah DXMT yang sudah diketahui. Atur **Grafis > Engine grafis > Engine** ke D3DMetal dan DirectX ke **Otomatis**. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 71. Game membeku total (GPU hang)

Semua GPU hang yang kami tangkap di Mac pengembang terjadi saat Metal 4 menyala. Sekarang bawaannya mati.

- Matikan **Eksperimental > Grafis > Render dengan Metal 4**
- Matikan **Upscaler MetalFX (DLSS)** dan pilih TSR atau FSR di game
- Atur kualitas kabut volumetrik dan pencahayaan ke sedang
- Kalau memakai D3DMetal 4.0 beta, coba 3.0

Setelah membeku, menunggu tidak membantu. Pakai **Paksa keluar**.

### 72. Cutscene macet atau gambarnya rusak

Pilih dulu **Spesifikasi rendah** di **Grafis > Mode performa**. Sekali tekan, Metal 4, MetalFX, ray tracing, dan frame generation FSR dimatikan, memori grafis dikurangi, grafis game diatur seperti **Senyap**, dan Wine ringan dipakai. **Kembali ke pengaturan sebelum ‘Spesifikasi rendah’** mengembalikan pengaturan lamamu.

Kalau membaik, nyalakan lagi satu per satu untuk menemukan penyebabnya.

Ada garis biru terang yang berkedip di gambar? Perbarui macOS dulu (**Pengaturan Sistem > Umum > Pembaruan Perangkat Lunak**). Kalau masih ada, ganti ke 3.0 di **Grafis > Versi D3DMetal**. Laporannya datang dari Mac M6 dengan 4.0 beta: di 3.0 garisnya hilang, dan setelah macOS diperbarui juga hilang di 4.0.

### 73. Teks sangat kecil atau gambar buram

Nyalakan **Grafis > Layar > Resolusi Retina (lebih tajam tetapi lebih berat)** lalu buka ulang game. Pikselnya jauh lebih banyak dan jauh lebih berat, jadi pakai juga upscaler di game. Kualitas upscaler yang terlalu rendah juga membuat buram.

### 74. Di monitor 4K game digambar dalam 8K

Matikan **Resolusi Retina (lebih tajam tetapi lebih berat)**. Kalau skala layar macOS 1x (4K dipakai langsung di 3840x2160), ini mati sendiri. ([#8](https://github.com/SELCORE/silver-palace-launcher/issues/8))

### 75. Notch MacBook menutupi bagian atas game

Layar penuh juga memakai area di samping notch. Nyalakan **Grafis > Layar > Tampilkan game di bawah notch** di pengaturan lalu buka ulang game. Bagian di samping notch tetap hitam selama bermain, dan layar kembali seperti semula saat game ditutup. Tombol ini hanya muncul di Mac yang punya notch.

### 76. Bisa memakai ray tracing?

Ada **Eksperimental > Grafis > Ray tracing** sebagai eksperimen, tapi tidak kami sarankan. Game hanya menampilkan pilihan ini di kartu NVIDIA kelas atas, jadi launcher memberi tahu game bahwa Mac kamu RTX 5090. FPS turun banyak, dan kalau anti-cheat mempermasalahkannya, akunmu bisa diban. Hanya jalan dengan D3DMetal.

### 77. Bisa memakai frame generation?

Ada **Eksperimental > Grafis > Pembuatan frame FSR lewat MetalFX (eksperimental)** sebagai eksperimen. Perlu D3DMetal 4 dan upscaler MetalFX menyala. Di M5 Pro pengembang, di area terbuka, frame yang tampil naik dari 79 ke sekitar 97, tapi frame yang benar-benar digambar turun ke sekitar 49. Terlihat lebih halus, tapi responsnya tidak lebih cepat.

Di game dipakai file dari launcher sebagai pengganti file bertanda tangan AMD, jadi ada risiko ban. Selama menyala, batas FPS di game terkunci, jadi batasi dengan **Batas frame untuk pembuatan frame**.

## Kontroler, input, dan suara

### 78. Kontroler apa yang bisa dipakai?

DualSense sudah dipastikan jalan di game. Game menganggap semua kontroler sebagai kontroler Xbox. Sambungkan dulu ke Mac lewat Bluetooth atau USB, baru buka game. Kontroler lain mungkin juga bisa, hanya saja belum semuanya kami uji. Beri tahu mana yang bisa dan mana yang tidak.

### 79. Kontroler tidak terdeteksi atau tombolnya tertukar

- Periksa sambungan di **Pengaturan Sistem > Bluetooth**, putuskan lalu sambungkan lagi
- Tutup game dan buka lagi dengan kontroler tersambung
- Periksa di **Lanjutan** > Wine apakah Silver Wine sp17 atau lebih baru
- Nyalakan **Game > Kontroler > Kompatibilitas kontroler (baca lewat SDL)** lalu buka ulang game
- Tutup aplikasi pemetaan tombol dan Steam

### 80. Saya pakai DualSense, tapi yang muncul tombol Xbox (Y A X)

Pilih PlayStation di **Game > Kontroler > Ikon tombol**, dan yang muncul ✕ ○ □ △. Perubahannya terjadi saat game tertutup, dan fungsi tombolnya tetap sama.

### 81. Petunjuk tombol terus berganti antara keyboard dan kontroler

Di Silver Wine lama, gerakan kecil pada stik menyebabkan ini. Sudah diperbaiki di sp11. Lihat versimu di **Lanjutan** > Wine. Kalau masih terjadi di versi terbaru, pastikan mouse atau trackpad tidak tersentuh dan stiknya tidak drift.

### 82. Teks Korea, Jepang, atau Tionghoa rusak atau tidak terlihat di chat

Biarkan **Game > Input > Perbaiki input teks di dalam game (Korea, Jepang, Tionghoa)** menyala. Teks yang sedang diketik bisa tidak terlihat sampai kamu menekan spasi. Ini masalah yang sudah diketahui. Supaya huruf terakhir tidak hilang, tekan spasi sekali sebelum Enter.

Di Wine arm64, mengetik bahasa Korea di chat belum berjalan dengan benar.

### 83. WASD tidak jalan kalau sumber input bukan bahasa Inggris

Silver Wine standar dan Wine arm64 (0.4.4 atau lebih baru) dibuat supaya WASD tetap terkirim dengan sumber input apa pun. Kalau tidak jalan, pastikan launcher dan Wine sudah terbaru, dan untuk sementara pakai sumber input bahasa Inggris di Mac. Kalau terjadi di versi terbaru, beri tahu sumber input yang kamu pakai.

### 84. Ingin memakai Command sebagai Ctrl

**Game > Input > Gunakan tombol Command kiri sebagai Ctrl** menjadikan ⌘ kiri sebagai Ctrl Windows di dalam game. Bawaannya menyala, matikan kalau tidak suka.

### 85. Kursor Mac tetap terlihat saat main

Kadang kursor yang muncul di menu tidak hilang. Kami masih memperbaikinya. Biasanya tertinggal setelah mouse atau trackpad tersentuh saat main dengan kontroler, dan hilang setelah mouse digerakkan sedikit lagi. Kursor juga bisa muncul karena Dock saat menyentuh tepi bawah layar.

### 86. Hot corner aktif saat layar penuh

Sudah diperbaiki di Silver Wine sp14. Lihat versimu di **Lanjutan** > Wine. Kalau masih terjadi, matikan sementara di **Pengaturan Sistem > Desktop & Dock > Hot Corner**. ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14))

### 87. Suara pecah atau putus-putus

Suara pecah saat dibuka dan sekitar menit ke-3 sudah diperbaiki di Silver Wine sp14. Kalau masih ada:

- Lihat apakah hanya terjadi saat FPS turun jauh. Kalau ya, turunkan grafis
- Kalau memakai earphone Bluetooth, bandingkan dengan speaker Mac atau kabel
- Tutup software audio lain (perangkat audio virtual, aplikasi perekam)

### 88. Tidak ada suara sama sekali

- Periksa volume Mac dan perangkat di **Pengaturan Sistem > Suara > Output**
- Kalau earphone baru disambungkan setelah game dibuka, buka ulang game
- Periksa volume utama dan volume suara karakter di game

Kalau aplikasi lain bersuara dan hanya game yang tidak, laporkan masalahnya.

### 89. Bagaimana mengambil tangkapan layar?

Tekan ⌘⇧9 saat game ada di depan. Hanya jendela game yang diambil, dan disimpan di **Gambar > Silver Palace** di folder rumahmu. Pertama kali akan diminta izin merekam layar. Kalau pernah kamu tolak, nyalakan launcher di **Pengaturan Sistem > Privasi & Keamanan > Perekaman Layar & Audio Sistem** lalu buka lagi. ⌘⇧4 dari macOS juga bisa.

### 90. Ingin mematikan pintasan

Mematikan **Umum > Gunakan pintasan keyboard** menonaktifkan ⌘⇧9 (tangkapan layar) dan ⌃⌥⌘G (tutup paksa) sekaligus. Berguna kalau bentrok dengan aplikasi lain. Keduanya tetap ada di ikon bar menu.

## Bahasa

### 91. Bagaimana mengganti bahasa launcher?

Pilih dari 12 bahasa di **Umum > Bahasa launcher**. Launcher dibuka ulang untuk menerapkannya. Kalau ada terjemahan yang aneh, beri tahu di Discord atau GitHub.

### 92. Bagaimana mengganti bahasa teks game?

Kalau **Umum > Ubah juga bahasa game** menyala, teks game mengikuti bahasa launcher. Kalau ingin berbeda, matikan lalu ganti di pengaturan game. Kalau dibiarkan menyala, pembukaan berikutnya kembali ke bahasa launcher. Bahasa suara tidak berubah.

### 93. Game tampil dalam bahasa yang salah

Dulu bahasa Rusia, Prancis, Jerman, Thai, Spanyol, Portugis, dan Indonesia saling tertukar. Sudah diperbaiki di 0.4.7, jadi perbarui lalu tekan **Main** lagi. Kalau masih salah, beri tahu bahasa yang kamu pilih dan yang muncul. Untuk sementara, matikan **Ubah juga bahasa game** dan pilih di dalam game.

### 94. Bagaimana mengganti bahasa suara?

Di pengaturan game. Launcher tidak mengubah suara. Kalau memilih suara baru, game mungkin mengunduh file suara tambahan.

## Performa, panas, dan memori

### 95. Kipas berisik dan Mac panas

Itu normal saat game memakai seluruh GPU, tapi bisa dikurangi banyak. Di Mac pengembang, kipas menjadi tenang setelah FPS dibatasi 60, frame generation dimatikan, dan mode energi diatur ke Otomatis.

- Tekan **Senyap** di **Grafis > Mode performa**, atau atur batas FPS game ke 60
- Di **Pengaturan Sistem > Baterai**, ganti mode energi dari daya tinggi ke Otomatis
- Biarkan **Lanjutan > Mulai game dan launcher resmi > Tutup launcher resmi setelah jendela game muncul** menyala. Kalau tidak, launcher resmi terus memakai satu inti CPU

### 96. Ingin main lebih lama dengan baterai

Nyalakan **Grafis > Mode performa > Pakai ‘Senyap’ saat memakai baterai**. Kalau dibuka dengan baterai, ia memakai 60 FPS dan kualitas rendah, dan kalau dibuka saat dicolok, pengaturanmu kembali. Mencabut daya di tengah permainan tidak langsung mengubah apa pun. Meredupkan layar juga membantu.

### 97. Memori 16 GB atau kurang, dan tersendat atau tertutup

- Tutup browser, Discord, dan aplikasi lain
- Nyalakan **Grafis > Kurangi memori grafis di Mac 16 GB**. Game diberi tahu bahwa memori grafis hanya setengah memori Mac. Hanya muncul di Mac 16 GB atau kurang, dan hanya berlaku untuk D3DMetal
- Turunkan kualitas tekstur di game
- Matikan **Resolusi Retina (lebih tajam tetapi lebih berat)**

Untuk melakukan semuanya sekaligus, pilih **Spesifikasi rendah** di **Grafis > Mode performa**.

### 98. Makin lama main makin lambat

- Mac mungkin menurunkan kecepatan karena panas, terutama MacBook Air tanpa kipas. Ganti ke **Senyap** dan bandingkan.
- Memori mungkin kurang sehingga memakai disk. Kalau tekanan memori di Monitor Aktivitas kuning atau merah, tutup aplikasi lain.
- Lihat apakah membuka ulang game membantu

Laporan berisi memori, CPU, dan FPS per menit dari sesi terakhir, jadi laporan yang dikirim tepat setelah melambat sangat membantu.

### 99. Apa bedanya Wine ringan?

Bagian yang hampir tidak dipakai game dihilangkan. Pilih di **Grafis > Mode performa > Pilih sendiri-sendiri > Jenis Wine**. Unduhannya sekitar 56 MB (yang standar sekitar 295 MB) dan menghemat sekitar 1 GB disk. FPS tidak naik. Kalau bermasalah, kembali ke **Standar** kapan saja. Game dan login tetap ada.

### 100. Perlukah Mode Game macOS dinyalakan?

Mode Game mengutamakan game di CPU dan GPU serta mengurangi jeda kontroler dan AirPods. macOS sering tidak mengenali game Wine, jadi **Lanjutan > Mulai game dan launcher resmi > Aktifkan Mode Game macOS saat bermain** menyalakannya hanya selama kamu main. Tombolnya hanya muncul kalau Xcode terpasang. Ini tidak wajib.

### 101. Seluruh Mac tetap lambat setelah game ditutup

Kalau kamu memakai tombol Mode Game, mode itu mungkin masih menyala, dan aplikasi yang tidak di depan jadi lambat. Sejak 0.4.8, launcher memeriksa apakah sudah benar-benar kembali, dan kalau belum, mencoba lagi tiap menit selama launcher terbuka. Perbarui lalu biarkan launcher terbuka sebentar. Kalau tidak pernah memakai tombol itu, tutup proses yang tersisa dengan **Paksa keluar**.

### 102. Ingin mengosongkan ruang disk

Di **Ruang > Pembersihan** kamu bisa memilih menghapus log, file sementara, dan Wine lama. Game dan pengaturan tidak dihapus. Tutup dulu game dan launcher resmi.

Supaya log tidak menumpuk, pilih lama simpan dan ukuran maksimumnya di **Ruang > Hapus otomatis log dan laporan masalah**. Bawaannya mati.

## Wine dan pengaturan lanjutan

### 103. Apa yang dilakukan "Perbaiki otomatis"? Game saya terhapus?

Game tidak terhapus. **Pemecahan masalah > Perbaiki otomatis** menutup proses Wine yang tersisa, memasang ulang Wine kalau rusak, dan mengembalikan pengaturan Windows serta file grafis. Tidak bisa dipakai saat game berjalan atau mengunduh. Kalau ada yang aneh, tombol ini aman ditekan pertama.

### 104. Apa itu "Periksa saja"?

**Pemecahan masalah > Periksa saja** melihat Wine, lingkungan Windows, Rosetta, macOS, memori, mesin grafis, lokasi game, ruang kosong, dan internet. Hanya melihat, tidak mengubah apa pun. Yang bisa diperbaiki akan punya tombol di sampingnya.

### 105. Bagaimana memasang ulang Wine?

Tutup game dan launcher resmi, lalu tekan **Lanjutan** > Wine > **Pasang ulang Silver Wine**. Game, login, dan cache shader tetap ada. **Perbaiki otomatis** lebih cepat, jadi coba itu dulu.

### 106. Bisa memakai Wine lain atau CrossOver?

Tidak ada pengaturannya. Hanya Silver Wine yang dipakai, yang dibuat khusus untuk Silver Palace. Di dalamnya ada perbaikan input, suara, disk eksternal, dan anti-cheat, jadi dengan Wine lain masalah di halaman ini bisa muncul lagi.

### 107. Apa itu Wine arm64? Lebih cepat?

**Eksperimental > Wine > Wine arm64 (tanpa Rosetta)** adalah versi uji yang menjalankan Wine dan grafis tanpa Rosetta. Untuk sekarang kami menyarankan Wine standar.

- Perlu macOS 27 atau lebih baru.
- Menggambar dengan cara lain, bukan D3DMetal. MetalFX hanya jalan kalau memilih DX11.
- Pertama kali, persiapan shader bisa sangat lama dan sangat tersendat.
- Ada risiko ban, karena kami tidak tahu bagaimana anti-cheat memandangnya.

Kalau dimatikan, Wine standar kembali.

### 108. Apa itu penanganan tpshell? Apakah saya perlu?

Ini memberi pengganti untuk dua fungsi Windows yang dicari pelindung game (**Eksperimental > Anti-cheat**). Kalau game terbuka dengan baik, jangan disentuh. Kalau anti-cheat menganggapnya manipulasi, akunmu bisa diban. Di instalasi baru ini mati, tapi bisa saja menyala kalau kamu sudah lama memakainya.

### 109. Ingin mengatur variabel lingkungan

Isi `NAME=value` di **Lanjutan > Variabel lingkungan**, dipisah spasi, lalu tekan Return (contoh: `MTL_HUD_ENABLED=1`). Mulai pembukaan berikutnya, Wine, launcher resmi, dan game menerimanya. Di **Tambah nilai saran** ada nilai yang siap pakai.

Nama yang dibutuhkan Wine untuk mulai, seperti DYLD_*, WINEPREFIX, dan PATH, tidak bisa diisi. Kalau game tidak mau terbuka lagi, kosongkan dulu kolom ini. Jangan isi nilai dari internet yang tidak kamu pahami.

### 110. Bagaimana menghapus launcher?

Kalau hanya membuang aplikasinya, game dan Wine tetap ada di disk. Pakai **Lanjutan > Copot launcher…**.

- **Hapus tapi simpan game**: kalau dipasang lagi, kamu tinggal lanjut main. Akun tersimpan, pengaturan launcher, dan cadangan shader dihapus.
- **Hapus semuanya termasuk game**: menghapus seluruh folder data. Tidak bisa dibatalkan.

Tangkapan layar tetap ada di folder Gambar. Kemajuan game ada di server game.

## Memakai launcher

### 111. Jendela sudah ditutup, tapi launcher masih berjalan

Ia ada di bar menu. Dari sana kamu bisa melihat status dan waktu main, membuka game, mengambil tangkapan layar, menutup paksa, dan melapor. Untuk keluar sepenuhnya, klik ikonnya dan pilih **Keluar dari launcher**. Kalau ingin keluar saat jendela ditutup, matikan **Umum > Tampilkan ikon di bar menu**.

### 112. Jendela launcher hilang saat game mulai

Jendelanya masuk ke Dock supaya tidak mengganggu, dan kembali setelah game ditutup. Di **Umum > Saat game selesai** bisa diganti ke **Tutup launcher** atau **Biarkan saja**. Dengan pilihan terakhir, jendela juga tetap ada saat game mulai.

### 113. Bagaimana waktu main dan rata-rata FPS dihitung?

Waktu main adalah lama kamu main lewat launcher ini. Hanya disimpan di Mac ini, tidak termasuk Windows atau Mac lain. Rata-rata FPS dihitung hanya saat jendela game ada di depan, tanpa layar judul dan login. Untuk melihat FPS langsung, nyalakan **Grafis > Layar > Metal HUD (menampilkan FPS dan waktu GPU)**.

### 114. Latar belakangnya bisa video?

Nyalakan **Umum > Gunakan video situs resmi sebagai latar**. Videonya diunduh sekali dari situs resmi, disimpan di Mac ini, dan dijeda selama kamu main. Kalau dimatikan, gambar yang sama seperti di launcher resmi kembali.

## Laporan dan bantuan

### 115. Bagaimana melaporkan masalah?

- Tekan **Pemecahan masalah > Laporkan masalah…** segera setelah masalahnya terjadi.
- Pilih jenis masalah dan tulis apa yang terjadi, dalam bahasa apa pun.
- Tekan **Buka issue di GitHub**, dan halaman yang sudah terisi akan terbuka. Periksa lalu kirim.
- Kalau laporannya terlalu panjang, sebuah file muncul di Finder. Seret ke kolom laporan launcher di paling bawah halaman.

Jangan hanya menulis "tidak bisa". Menulis kapan, di mana, dan apa yang kamu lakukan, misalnya "kemarin bisa, sejak diperbarui berhenti di peringatan", membuat semuanya jauh lebih cepat.

### 116. Saya tidak punya akun GitHub

Tanya di [Discord](https://discord.gg/y9mxJv2ctT). Tulis model Mac, versi macOS, versi launcher, teks persis di layar, dan apa yang sudah kamu coba. Kamu juga bisa menyalin laporan dengan **Salin** di jendela laporan. Baca dulu sebelum mengirimnya.

### 117. Apakah laporan berisi data pribadi?

Email, nama pengguna, lokasi folder rumah, dan token pembuka disamarkan, dan akun tersimpan tidak pernah ikut. Isinya model Mac, macOS, pengaturan, log terbaru, dan catatan performa. Issue GitHub bisa dilihat semua orang, jadi baca sebelum mengirim dan jangan pernah menulis kata sandi atau info akun. Tidak ada yang diunggah sebelum kamu mengirimnya.

### 118. Kapan memakai log diagnosis?

Hanya kalau game tidak mau terbuka tanpa alasan yang jelas, atau kalau kami minta. Nyalakan **Pemecahan masalah > Log diagnostik (game jadi lebih lambat)**, buka game sekali supaya masalahnya terulang, lalu kirim laporan. Ini membuat game lebih lambat dan log lebih besar, jadi matikan setelahnya.

### 119. Log ada di mana?

Buka **Log** di layar utama untuk melihat yang terbaru, dan tekan **Folder log** di dalamnya untuk melihat filenya. Jangan memasang file log mentah di tempat umum. **Laporkan masalah…** menyamarkan data pribadi, jadi lebih aman.

### 120. Apakah berbayar? Bagaimana membantu?

Gratis. Kalau ada yang menjualnya, itu penipuan. Yang paling membantu adalah membagikan hasilmu dengan **Berjalan: bagikan hasil Mac saya**, mengirim laporan yang rinci, atau memperbaiki terjemahan. Caranya ada di [CONTRIBUTING](../CONTRIBUTING.md).

### 121. Saya tidak paham, pokoknya perbaiki saja

Jujur saja, kalau begitu main di PC Windows. Ini launcher Mac tidak resmi tanpa dukungan resmi, yang menjalankan game Windows dengan Wine, jadi masalah pasti ada. Untuk memperbaikinya, kami perlu tahu apa yang terjadi dan kamu perlu mengirim **Pemecahan masalah > Laporkan masalah…**. Kalau itu pun terlalu merepotkan, Windows jauh lebih mudah dan itu pilihan yang tepat.

## Masih belum beres?

- Kirim laporan lewat **Pemecahan masalah > Laporkan masalah…** (bahasa apa pun boleh).
- Tanya di [komunitas Discord](https://discord.gg/y9mxJv2ctT).
- Masalah yang diketahui dan laporan lain: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
