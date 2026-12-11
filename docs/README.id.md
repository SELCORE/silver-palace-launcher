# Silver Palace Launcher untuk Mac (tidak resmi, eksperimental)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · **Bahasa Indonesia**

Launcher untuk menjalankan Silver Palace versi PC di Mac dengan chip Apple menggunakan Wine dan D3DMetal (Apple GPTK).
Proyek tidak resmi dan tidak berafiliasi dengan Elementa Games, Apple, atau CodeWeavers. Segala risiko terhadap akun game Anda menjadi tanggung jawab Anda sendiri.

## Yang dibutuhkan

| | |
|---|---|
| Chip | Chip Apple (M1 atau lebih baru). Mac Intel tidak didukung |
| macOS | 14 Sonoma atau lebih baru |
| Rosetta 2 | Wajib. Di Terminal: `softwareupdate --install-rosetta --agree-to-license` |
| Ruang disk | 115 GB untuk game (persyaratan resmi PC, sekitar 124 GB menurut hitungan macOS) dan sekitar 1 GB untuk Wine. Launcher memeriksa ruang kosong sebelum mengunduh game |
| Apple GPTK | Disarankan (lihat [D3DMetal](#d3dmetal-apple-gptk) di bawah) |

## Instalasi

1. Unduh `SilverPalaceLauncher.dmg` dari [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest).
2. Buka image disk, lalu seret **Silver Palace Launcher** ke folder **Aplikasi**.
3. Buka dari folder Aplikasi. Aplikasi ini belum dinotarisasi, jadi macOS memblokir pembukaan pertama: buka **Pengaturan Sistem > Privasi & Keamanan**, lalu klik **Tetap Buka** sekali.

## Memulai

Saat pertama kali dibuka, launcher akan menanyakan bahasa. Anda bisa memilih dari 12 bahasa yang didukung game dan menggantinya nanti di **Pengaturan > Launcher**.

Tombol besar di kanan bawah menunjukkan langkah berikutnya. Cukup tekan sesuai urutan.

1. **Siapkan**: mengunduh Wine yang dibuat untuk Silver Palace (Silver Wine) dan membuat lingkungan Windows.
2. **Unduh**: mengunduh penginstal PC dari [situs resmi](https://silverpalace.elementagames.com), menjalankannya di Wine untuk memasang launcher resmi, lalu langsung lanjut ke langkah 3. Jika sudah ada penginstal di folder Unduhan, file itu yang dipakai dan tombolnya bertuliskan **Pasang game**. Ikuti sendiri langkah-langkah di jendela penginstal, termasuk menyetujui ketentuan.
3. **Unduh game**: launcher resmi mengunduh game (sekitar 42 GB) di latar belakang dengan jendela tersembunyi. Progresnya tampil di kartu sebelah kiri.
4. **Main**: launcher resmi yang tersembunyi menjalankan game. Game hanya bisa berjalan jika dijalankan oleh launcher resmi, jadi launcher ini menekan tombol mulai milik launcher resmi untuk Anda. Login akun dilakukan di dalam game.

Pembaruan game juga dilakukan oleh launcher resmi di latar belakang. Untuk melihat layarnya, tekan **Tampilkan launcher**.

## D3DMetal (Apple GPTK)

Silver Palace adalah game Unreal Engine 5, jadi mesin grafis bawaannya adalah D3DMetal yang mendukung DirectX 12. D3DMetal tidak boleh didistribusikan ulang, jadi Anda perlu mengunduhnya sendiri: di [developer.apple.com](https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games), unduh "Evaluation environment for Windows games" dengan akun Apple Anda dan taruh di folder Unduhan; launcher akan menemukan dan mengimpornya. Jika Anda mengunduhnya belakangan, impor di **Pengaturan > Grafis**. Tanpa itu, game berjalan dalam mode DirectX 11 dengan DXMT.

## Pengaturan (⌘,)

- **Game**: game dan launcher resmi yang terpasang, pemeriksaan folder game, DirectX (otomatis/DX11/DX12), argumen game
- **Wine**: Wine yang sedang dipakai, winecfg, terminal Wine, drive C
- **Grafis**: D3DMetal/DXMT, MetalFX, impor D3DMetal, Retina, Metal HUD, Mode Game macOS
- **Launcher**: bahasa, tindakan setelah game selesai, ikon di bar menu dan pintasan, waktu bermain, latar belakang, pembaruan
- **Lanjutan**: input, pemecahan masalah, anti-cheat, folder data, pembersihan, pencopotan

**Kompatibilitas tpshell** di **Lanjutan > Anti-cheat** aktif secara bawaan. Fitur ini memberi shell pelindung Tencent pengganti untuk dua fungsi ntdll; jika anti-cheat menganggapnya sebagai perusakan, akun bisa diblokir.

## Fitur praktis

- **Ikon di bar menu**: status dan waktu bermain hari ini, Main, tangkapan layar, paksa keluar, laporkan masalah
- **Pintasan**: ⌘⇧9 menangkap jendela game (disimpan di Gambar > Silver Palace), ⌃⌥⌘G memaksa keluar game, launcher resmi, dan Wine
- **Saat bermain**: jendela launcher turun ke Dock dan muncul lagi saat game selesai (bisa diubah)
- **Waktu bermain**: hari ini, 7 hari terakhir, dan total. Hanya disimpan di Mac ini
- **Deteksi macet**: memberi tahu jika jendela game tidak merespons lebih dari 30 detik, dan jika Anda mau, menutup game setelah satu menit lagi
- **Laporkan masalah**: membuat laporan berbahasa Inggris dengan data pribadi disembunyikan untuk dikirim sebagai issue GitHub
- **Perbaikan input teks**: mencegah teks Korea, Jepang, dan Tionghoa yang diketik di game terpecah
- **Penyimpanan**: memindahkan folder data (Wine, lingkungan Windows, game) ke SSD eksternal, membersihkan, atau mencopot pemasangan

## Pembaruan launcher

Saat dibuka, launcher memeriksa versi baru; jika ada, launcher menampilkan perubahannya lalu memperbarui diri. File yang diunduh diperiksa checksum dan tanda tangannya, dan versi sebelumnya disimpan sehingga bisa dikembalikan di **Pengaturan > Launcher**.

## Jika ada masalah

- Jika layar game hitam atau tampak macet, klik jendela game untuk membawanya ke depan. Saat tertutup jendela lain, game berhenti menggambar.
- Jika masih bermasalah, kirim laporan lewat **Pengaturan > Lanjutan > Laporkan masalah…**
- Detail teknis (baris perintah, build, runtime Wine) ada di [README bahasa Inggris](../README.md).
