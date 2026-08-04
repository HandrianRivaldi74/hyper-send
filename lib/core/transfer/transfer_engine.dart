import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart' show SecretKey;

import '../crypto/encryption_service.dart';
import 'transfer_manifest.dart';

enum TransferStatus { running, paused, completed, failed }

/// Menulis chunk yang diterima secara acak-akses (RandomAccessFile) langsung
/// ke posisi byte yang tepat di file tujuan. Ini kunci agar:
/// - Urutan chunk yang datang tidak harus berurutan sempurna.
/// - Tidak butuh buffer seluruh file di RAM -> aman untuk file berukuran besar
///   sekalipun ("tidak ada batas ukuran file").
/// - Resume aman: chunk yang sudah tercatat "done" di manifest tidak ditulis lagi.
class TransferReceiver {
  static const int defaultChunkSize = 1024 * 1024; // 1 MB per chunk

  final File destination;
  final EncryptionService encryption;
  final SecretKey sessionKey;
  TransferManifest? _manifest;

  TransferReceiver({
    required this.destination,
    required this.encryption,
    required this.sessionKey,
  });

  /// Dipanggil sekali di awal transfer (atau saat reconnect) untuk tahu
  /// harus mulai/lanjut dari chunk mana.
  Future<int> prepare({
    required String fileId,
    required String fileName,
    required int totalSize,
    required String fullFileSha256,
  }) async {
    _manifest = await TransferManifest.loadIfExists(destination);

    if (_manifest == null) {
      // Transfer baru: buat file kosong seukuran penuh (pre-allocate) supaya
      // penulisan acak-akses per chunk aman dilakukan.
      final raf = await destination.open(mode: FileMode.write);
      await raf.truncate(totalSize);
      await raf.close();

      _manifest = TransferManifest(
        fileId: fileId,
        fileName: fileName,
        totalSize: totalSize,
        chunkSize: defaultChunkSize,
        fullFileSha256: fullFileSha256,
      );
      await _manifest!.save(destination);
    }

    // fileId beda -> berarti file lama sudah tidak relevan (kemungkinan
    // pengiriman baru dengan nama sama), mulai ulang manifest.
    if (_manifest!.fileId != fileId) {
      await _manifest!.deleteManifest(destination);
      return prepare(
        fileId: fileId,
        fileName: fileName,
        totalSize: totalSize,
        fullFileSha256: fullFileSha256,
      );
    }

    return _manifest!.nextChunkIndex; // <- inilah titik "sambung lagi"
  }

  /// Menerima satu chunk terenkripsi, mendekripsinya, lalu menulis ke posisi
  /// byte yang benar. Aman dipanggil ulang untuk chunk yang sama (idempotent)
  /// karena penulisan berbasis offset, bukan append.
  Future<void> receiveChunk(int chunkIndex, EncryptedChunk encrypted) async {
    final manifest = _manifest!;
    if (manifest.completedChunkIndexes.contains(chunkIndex)) {
      return; // sudah pernah diterima sebelumnya (mis. duplikat setelah reconnect)
    }

    final plainBytes = await encryption.decryptChunk(encrypted, sessionKey);

    final raf = await destination.open(mode: FileMode.writeOnlyAppend);
    await raf.setPosition(chunkIndex * manifest.chunkSize);
    await raf.writeFrom(plainBytes);
    await raf.close();

    manifest.markChunkDone(chunkIndex);
    await manifest.save(destination); // persist progres SEBELUM lanjut chunk berikutnya
  }

  /// Dipanggil setelah semua chunk diterima: verifikasi checksum penuh file,
  /// baru hapus manifest. Kalau checksum tidak cocok, file TIDAK dianggap
  /// selesai -> mencegah file rusak dianggap valid.
  Future<bool> finalizeAndVerify() async {
    final manifest = _manifest!;
    if (!manifest.isComplete) return false;

    final digest = await _sha256OfFile(destination);
    final isValid = digest == manifest.fullFileSha256;

    if (isValid) {
      await manifest.deleteManifest(destination);
    }
    return isValid;
  }

  Future<String> _sha256OfFile(File file) async {
    final stream = file.openRead();
    final hash = await crypto.sha256.bind(stream).first;
    return hash.toString();
  }
}

/// Sisi pengirim: baca file per-chunk dari offset yang diminta penerima
/// (mendukung resume tanpa membaca ulang dari awal), enkripsi, lalu kirim.
class TransferSender {
  final File source;
  final EncryptionService encryption;
  final SecretKey sessionKey;
  final int chunkSize;

  TransferSender({
    required this.source,
    required this.encryption,
    required this.sessionKey,
    this.chunkSize = TransferReceiver.defaultChunkSize,
  });

  Future<String> computeFullFileHash() async {
    final stream = source.openRead();
    final hash = await crypto.sha256.bind(stream).first;
    return hash.toString();
  }

  /// Stream chunk terenkripsi mulai dari [startChunkIndex] — dipanggil dengan
  /// nilai dari TransferReceiver.prepare() saat pertama kali ATAU saat resume.
  Stream<MapEntry<int, EncryptedChunk>> streamChunksFrom(
    int startChunkIndex,
  ) async* {
    final totalSize = await source.length();
    final totalChunks = (totalSize / chunkSize).ceil();
    final raf = await source.open(mode: FileMode.read);

    try {
      for (var i = startChunkIndex; i < totalChunks; i++) {
        await raf.setPosition(i * chunkSize);
        final bytesToRead = (i == totalChunks - 1)
            ? totalSize - (i * chunkSize)
            : chunkSize;
        final plainBytes = await raf.read(bytesToRead);
        final encrypted = await encryption.encryptChunk(
          Uint8List.fromList(plainBytes),
          sessionKey,
        );
        yield MapEntry(i, encrypted);
      }
    } finally {
      await raf.close();
    }
  }
}
