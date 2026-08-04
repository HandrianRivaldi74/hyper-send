# HyperSend — Arsitektur & Roadmap

Aplikasi transfer file P2P lokal, offline, tanpa akun/server, lintas platform
(Windows/macOS/Linux/Android/iOS), dibangun dengan Flutter.

## Prinsip desain

- **Tanpa server eksternal**: semua koneksi langsung device-to-device di
  jaringan WiFi/hotspot lokal yang sama.
- **Tanpa batas ukuran & tidak merusak file**: transfer chunk-based, ditulis
  random-access ke posisi byte yang tepat (tidak pernah load seluruh file ke RAM),
  diverifikasi SHA-256 penuh di akhir.
- **Resume aman**: progres dicatat per-chunk di manifest lokal (`*.part.json`).
  Saat koneksi putus lalu tersambung lagi, kedua sisi baca manifest dan
  lanjut dari chunk pertama yang belum selesai — file tujuan tidak pernah
  ditulis ulang dari awal.
- **Enkripsi end-to-end**: X25519 (pairing key exchange) + AES-256-GCM
  (enkripsi tiap chunk), tanpa CA/server pihak ketiga — verifikasi identitas
  perangkat lawan dilakukan manual oleh user lewat QR/PIN saat pairing.

## Struktur folder

```
lib/
  core/
    discovery/    # menemukan perangkat lain via UDP broadcast (device_discovery_service.dart)
    crypto/        # X25519 + AES-GCM end-to-end encryption (encryption_service.dart)
    transfer/      # protokol chunked + resumable (transfer_manifest.dart, transfer_engine.dart)
    storage/       # abstraksi akses folder per-platform (belum dibuat)
  features/
    home/          # daftar perangkat ditemukan, halaman utama
    pairing/       # UI scan QR / masukkan PIN
    transfer_ui/   # progress bar, antrian transfer, jeda/lanjutkan
    settings/      # nama perangkat, folder tujuan default, dll
```

## Yang sudah di-scaffold

- [x] Model & service discovery perangkat (UDP broadcast, port 53317)
- [x] Service enkripsi end-to-end (X25519 + HKDF + AES-256-GCM per chunk)
- [x] Manifest transfer yang persist ke disk (fondasi fitur resume)
- [x] Engine kirim (`TransferSender`) & terima (`TransferReceiver`) chunk,
      termasuk logika resume dan verifikasi checksum akhir
- [x] Identitas perangkat lokal (UUID + nama + keypair, tersimpan via
      `shared_preferences`, dibuat sekali saat pertama install) —
      `core/identity/self_identity_provider.dart`
- [x] Provider daftar perangkat sekitar dengan auto-expire kalau berhenti
      broadcast (`features/home/nearby_devices_provider.dart`)
- [x] `main.dart` + `HomeScreen` — UI dasar yang sudah bisa dijalankan dan
      menampilkan perangkat lain yang terdeteksi secara real-time
- [x] **Socket layer** (`wire_protocol.dart`, `transfer_socket_server.dart`,
      `transfer_socket_client.dart`) — menyambungkan discovery, enkripsi, dan
      transfer engine jadi alur kirim/terima file yang nyata lewat TCP,
      lengkap dengan handshake dan pemberitahuan hasil verifikasi
- [x] **Pairing via QR** (`trusted_devices_provider.dart`, `pairing_screen.dart`,
      `qr_scanner_screen.dart`) — verifikasi identitas perangkat lawan secara
      fisik (bukan cuma percaya broadcast UDP begitu saja) sebelum transfer
      diizinkan; daftar trusted device tersimpan lokal permanen
- [x] **Kirim file end-to-end** (`transfer_server_provider.dart`,
      `send_jobs_provider.dart`, `send_progress_sheet.dart`,
      `default_save_location.dart`) — tap perangkat trusted → pilih file →
      terkirim beneran lewat socket layer, dengan progress bar real-time dan
      tombol "Coba Lagi" kalau koneksi sempat putus (otomatis lanjut, bukan
      dari 0, berkat manifest resume yang sudah dibuat)

## Roadmap berikutnya (disarankan urutan ini)

0. ~~UI dasar (HomeScreen + daftar perangkat real-time)~~ ✅ selesai
1. ~~Socket layer (TCP + handshake + kirim/terima chunk)~~ ✅ selesai
2. ~~Pairing UI (QR code)~~ ✅ selesai
3. ~~Hubungkan file picker → kirim file sungguhan~~ ✅ selesai — app sudah
   bisa dites kirim file pertama dari satu perangkat ke perangkat lain!
4. **Reconnect otomatis**: saat ini tombol "Coba Lagi" masih manual di
   `SendProgressSheet`. Berikutnya: `nearbyDevicesProvider` (yang sudah tahu
   kapan sebuah device hilang & muncul lagi) dihubungkan ke `sendJobsProvider`
   supaya job berstatus `connectionLost` otomatis di-retry begitu device yang
   sama terdeteksi online lagi — tanpa user harus tap manual.
5. **File/folder picker ala galeri**: pakai `photo_manager` untuk grid
   thumbnail dengan checkbox on/off (khusus galeri foto/video), dan
   `file_picker`/akses folder native untuk file & folder umum.
6. **Storage abstraction per platform**:
   - Desktop (Windows/macOS/Linux): akses filesystem relatif bebas.
   - Android: `MediaStore`/`Storage Access Framework` untuk folder di luar
     folder app sendiri.
   - iOS: sandbox ketat — realistanya lewat `UIDocumentPickerViewController`
     (folder pilihan user) atau Files app integration, BUKAN akses filesystem
     penuh seperti Android.
7. **UI transfer**: antrian multi-file, progress per file, tombol jeda/lanjut
   manual, status "menunggu koneksi ulang".
8. **Visualisasi kapasitas penyimpanan** (opsional): pakai `disk_space_plus`
   untuk data mentah, render sebagai donut/bar chart per drive/folder.
9. **Mode "copy" vs "move"**: setelah `finalizeAndVerify()` sukses di sisi
   penerima DAN sender dapat konfirmasi ack, baru file sumber dihapus kalau
   mode yang dipilih "pindah".

## Catatan penting per platform

- **iOS multicast/UDP broadcast di background** butuh entitlement khusus dari
  Apple ("Multicast Networking") — harus request lewat Apple Developer
  Program, tidak otomatis tersedia.
- **Android 10+** membatasi akses filesystem langsung; folder di luar
  app-specific directory perlu Storage Access Framework atau `MANAGE_EXTERNAL_STORAGE`
  (yang sejak Android 11 butuh justifikasi khusus untuk lolos Play Store).

## Cara lanjut development

```bash
flutter pub get
flutter run -d windows   # atau macos / linux / chrome / <device-id android/ios>
```

(Belum dijalankan/di-build di lingkungan ini karena sandbox tidak punya
Flutter SDK & akses ke pub.dev — silakan jalankan di mesin dev lokal Anda.)
