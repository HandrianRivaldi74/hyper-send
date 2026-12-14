# HyperSend — Catatan Progres

Terakhir diperbarui: 14 Desember 2026
Repo: https://github.com/HandrianRivaldi74/hyper-send

## Legenda
- ✅ Selesai dan TERBUKTI jalan (sudah dicoba nyata)
- 🟡 Selesai ditulis, tapi BELUM pernah dites nyata
- 🔧 Dalam proses / sebagian
- ⬜ Belum dikerjakan

---

## 1. Fitur yang diminta di awal

| Permintaan | Status | Keterangan |
|---|---|---|
| Tanpa internet (WiFi/LAN lokal) | 🟡 | Discovery pakai UDP broadcast. Jalan di jaringan lokal apa pun (WiFi atau kabel LAN) selama satu subnet |
| Lintas platform | 🔧 | Windows terbukti jalan. Android/iOS/macOS/Linux belum dibuild |
| Enkripsi end-to-end | 🟡 | X25519 + HKDF + AES-256-GCM per chunk |
| Tanpa akun / server eksternal | ✅ | Semua lokal, tidak ada server |
| Tanpa batas ukuran file | 🟡 | Chunk 1 MB, tulis acak-akses ke disk, tidak load file ke RAM |
| Salin atau pindah | 🟡 | Dialog Salin/Pindahkan; file asli dihapus hanya setelah checksum diverifikasi penerima |
| Sinkronisasi real-time | 🟡 | Progress bar per file, dua arah (tab Terkirim / Diterima) |
| Pindah file HP ke laptop | 🟡 | Alur sudah lengkap, belum dites antar perangkat |
| Akses semua folder HP | 🔧 | Pilih file lewat file picker sistem. Akses folder penuh (SAF Android / Files iOS) belum dibuat |
| Pilih seperti galeri (on/off) | 🟡 | Grid thumbnail + checkbox, infinite scroll. Hanya muncul di Android/iOS/macOS |
| Cepat tanpa merusak kualitas | 🟡 | File original dikirim (bukan thumbnail), verifikasi SHA-256 penuh |
| Jeda dan sambung ulang tanpa ulang dari awal | 🟡 | Manifest `.part.json` per file, lanjut dari chunk terakhir |
| Visualisasi kapasitas penyimpanan (opsional) | 🔧 | Donut chart volume utama saja. Belum multi-drive |

## 2. Fitur tambahan yang sudah dibuat

| Fitur | Status |
|---|---|
| Pairing lewat QR (tampil + scan) | 🟡 |
| Daftar perangkat tepercaya (tersimpan lokal) | 🟡 |
| Antrian kirim banyak/ribuan file (worker satu per satu, UI ringan) | 🟡 |
| Auto-retry saat perangkat online lagi (bisa ON/OFF, maks 5x per file) | 🟡 |
| Halaman Pengaturan (toggle auto-retry, ganti nama perangkat) | 🟡 |
| Window desktop otomatis di tengah, ukuran 420x720 | ✅ |
| Layar Pairing aman dari overflow di window kecil | ✅ |

## 3. Yang sudah terbukti nyata

- Build dan jalan di Windows (setelah 3 perbaikan bug)
- Window muncul di tengah layar
- Aplikasi terbuka tanpa crash
- Kode sudah dipush ke GitHub (commit `ad70cb6`)

## 4. Belum pernah dites (risiko terbesar)

Semua yang butuh dua perangkat nyala bersamaan di jaringan yang sama:
1. Dua perangkat saling muncul di daftar (discovery)
2. Pairing QR
3. Kirim satu file kecil
4. Kirim banyak file
5. Resume setelah koneksi diputus sengaja
6. Auto-retry
7. Galeri picker di HP
8. Mode Pindahkan (file asli terhapus)
9. Akurasi angka di layar kapasitas penyimpanan

Kalau langkah 1 gagal, semua yang di bawahnya tidak bisa dites.

## 5. Batasan yang diketahui

- Kapasitas penyimpanan hanya menampilkan volume utama
- iOS: sandbox ketat, UDP multicast di background butuh entitlement khusus dari Apple
- Android: izin foto/video, kamera, WiFi harus ditambahkan manual di AndroidManifest (lihat README)
- Port: discovery 53317 (UDP), transfer 53318 (TCP). Firewall Windows mungkin meminta izin
- Auto-retry hanya jalan selama app terbuka
- Server penerima tidak menolak file di luar folder tujuan secara eksplisit, nama file dari pengirim dipakai apa adanya. Perlu pengerasan (sanitasi nama file) sebelum dipakai di jaringan yang tidak tepercaya

## 6. Langkah berikutnya

1. Beresin Android SDK (`cmdline-tools`) lalu `flutter doctor --android-licenses`
2. Pasang ke HP lewat USB: `flutter run -d <device-id>`
3. Tambah izin di `android/app/src/main/AndroidManifest.xml`
4. Siapkan jaringan lokal yang sama (PC via kabel LAN ke router yang sama dengan WiFi HP, atau dua HP)
5. Jalankan daftar tes di bagian 4, mulai dari discovery
6. Catat bug yang muncul, perbaiki satu per satu

## 7. Daftar kerja sesudah tes lulus

- ⬜ Akses folder penuh di Android (Storage Access Framework) dan iOS (Files)
- ⬜ Kapasitas penyimpanan multi-drive
- ⬜ Sanitasi nama file di sisi penerima
- ⬜ Tombol pause manual per file
- ⬜ Pilih folder tujuan penerimaan di Pengaturan
- ⬜ Build rilis (APK / installer Windows)
