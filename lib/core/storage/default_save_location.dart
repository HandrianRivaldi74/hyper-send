import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Menentukan ke folder mana file yang DITERIMA harus disimpan, sekaligus
/// membuat folder "HyperSend" kalau belum ada. Beda platform, beda folder
/// yang masuk akal secara default:
/// - Desktop (Windows/macOS/Linux): folder Downloads pengguna.
/// - Android/iOS: folder dokumen milik app sendiri (paling aman & tidak
///   perlu izin storage tambahan untuk versi awal ini — nanti di roadmap
///   storage abstraction, ini bisa diganti agar user bisa pilih folder lain).
class DefaultSaveLocation {
  static Future<Directory> resolve() async {
    Directory base;
    try {
      if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
        base = await getDownloadsDirectory() ??
            await getApplicationDocumentsDirectory();
      } else {
        base = await getApplicationDocumentsDirectory();
      }
    } catch (_) {
      base = await getApplicationDocumentsDirectory();
    }

    final hyperSendDir = Directory('${base.path}/HyperSend');
    if (!await hyperSendDir.exists()) {
      await hyperSendDir.create(recursive: true);
    }
    return hyperSendDir;
  }

  /// PENTING untuk resume: kalau transfer dengan [fileId] yang sama sempat
  /// terputus di tengah jalan, file setengah-jadi + manifest-nya (`*.part.json`)
  /// masih ada di disk. Function ini WAJIB dipanggil dulu sebelum
  /// [resolveUniqueDestination] — supaya percobaan kirim ulang menulis ke
  /// file YANG SAMA (lanjut), bukan malah membuat "foto (1).jpg" baru yang
  /// artinya transfer dianggap mulai dari nol lagi.
  static Future<File?> findExistingIncompleteTransfer(String fileId) async {
    final dir = await resolve();
    if (!await dir.exists()) return null;

    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.part.json')) continue;
      try {
        final content = await entity.readAsString();
        if (content.contains('"fileId":"$fileId"') ||
            content.contains('"fileId": "$fileId"')) {
          final destinationPath =
              entity.path.substring(0, entity.path.length - '.part.json'.length);
          return File(destinationPath);
        }
      } catch (_) {
        continue; // manifest korup/tidak terbaca, lewati saja
      }
    }
    return null;
  }

  /// Dipanggil oleh TransferSocketServer untuk tiap file masuk: cek dulu
  /// apakah ini lanjutan transfer yang terputus (pakai destinasi lama kalau
  /// ada), baru kalau benar-benar baru, cari nama unik yang belum dipakai.
  static Future<File> resolveDestinationForIncomingFile({
    required String fileId,
    required String fileName,
  }) async {
    final existing = await findExistingIncompleteTransfer(fileId);
    if (existing != null) return existing;
    return resolveUniqueDestination(fileName);
  }

  /// Menghindari file lama tertimpa: kalau "foto.jpg" sudah ada, hasilnya
  /// "foto (1).jpg", dst. Cek ini dilakukan HANYA saat transfer baru dimulai
  /// (bukan saat resume — resume harus menulis ke file yang SAMA yang sudah
  /// setengah jalan, makanya logic ini ada di sini, bukan di TransferReceiver).
  static Future<File> resolveUniqueDestination(String fileName) async {
    final dir = await resolve();
    var candidate = File('${dir.path}/$fileName');
    if (!await candidate.exists()) return candidate;

    final dotIndex = fileName.lastIndexOf('.');
    final baseName = dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
    final ext = dotIndex > 0 ? fileName.substring(dotIndex) : '';

    var counter = 1;
    while (await candidate.exists()) {
      candidate = File('${dir.path}/$baseName ($counter)$ext');
      counter++;
    }
    return candidate;
  }
}
