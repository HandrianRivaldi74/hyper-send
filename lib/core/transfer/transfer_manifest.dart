import 'dart:convert';
import 'dart:io';

/// Manifest transfer: "buku catatan" progres satu file yang sedang dikirim,
/// disimpan sebagai file .json kecil di samping file tujuan (mis. "foto.jpg.part.json").
///
/// Ini yang membuat fitur "jeda saat koneksi terputus, sambung lagi tanpa
/// mengulang dari awal" bisa jalan: begitu koneksi putus, manifest ini masih
/// ada di disk. Saat reconnect, kedua sisi baca manifest, bandingkan chunk mana
/// yang sudah sukses (dan lolos verifikasi hash), lalu lanjut dari chunk
/// berikutnya. File tujuan tidak pernah ditulis ulang dari nol, sehingga
/// tidak ada risiko korup akibat penulisan ganda pada bagian yang sama.
class TransferManifest {
  final String fileId;
  final String fileName;
  final int totalSize;
  final int chunkSize;
  final String fullFileSha256; // dicek di akhir sebagai verifikasi integritas
  final Set<int> completedChunkIndexes;

  TransferManifest({
    required this.fileId,
    required this.fileName,
    required this.totalSize,
    required this.chunkSize,
    required this.fullFileSha256,
    Set<int>? completedChunkIndexes,
  }) : completedChunkIndexes = completedChunkIndexes ?? {};

  int get totalChunks => (totalSize / chunkSize).ceil();

  bool get isComplete => completedChunkIndexes.length == totalChunks;

  /// Chunk pertama yang belum ditandai selesai -> titik lanjut setelah resume.
  int get nextChunkIndex {
    for (var i = 0; i < totalChunks; i++) {
      if (!completedChunkIndexes.contains(i)) return i;
    }
    return totalChunks;
  }

  void markChunkDone(int index) => completedChunkIndexes.add(index);

  Map<String, dynamic> toJson() => {
        'fileId': fileId,
        'fileName': fileName,
        'totalSize': totalSize,
        'chunkSize': chunkSize,
        'fullFileSha256': fullFileSha256,
        'completedChunkIndexes': completedChunkIndexes.toList(),
      };

  factory TransferManifest.fromJson(Map<String, dynamic> json) {
    return TransferManifest(
      fileId: json['fileId'] as String,
      fileName: json['fileName'] as String,
      totalSize: json['totalSize'] as int,
      chunkSize: json['chunkSize'] as int,
      fullFileSha256: json['fullFileSha256'] as String,
      completedChunkIndexes:
          (json['completedChunkIndexes'] as List).cast<int>().toSet(),
    );
  }

  static File manifestFileFor(File destination) =>
      File('${destination.path}.part.json');

  Future<void> save(File destination) async {
    await manifestFileFor(destination).writeAsString(jsonEncode(toJson()));
  }

  static Future<TransferManifest?> loadIfExists(File destination) async {
    final manifestFile = manifestFileFor(destination);
    if (!await manifestFile.exists()) return null;
    final content = await manifestFile.readAsString();
    return TransferManifest.fromJson(jsonDecode(content) as Map<String, dynamic>);
  }

  Future<void> deleteManifest(File destination) async {
    final manifestFile = manifestFileFor(destination);
    if (await manifestFile.exists()) await manifestFile.delete();
  }
}
