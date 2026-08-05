import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'receive_job.dart';

/// Menyimpan daftar file yang MASUK (diterima dari perangkat lain), dengan
/// desain yang sama seperti [TransferQueueNotifier] di sisi kirim: daftar
/// urutan (`state`, List<fileId>) cuma berubah saat ada transfer baru mulai,
/// sedangkan progress per file hidup di [ReceiveJobController] masing-masing
/// supaya tetap ringan walau ada banyak file masuk sekaligus.
///
/// Diisi oleh callback dari [TransferSocketServer] lewat
/// `transfer_server_provider.dart` — notifier ini sendiri tidak tahu
/// menahu soal socket/jaringan, murni penyimpan state untuk UI.
class ReceiveQueueNotifier extends StateNotifier<List<String>> {
  final Map<String, ReceiveJobController> _controllers = {};

  ReceiveQueueNotifier() : super([]);

  ReceiveJobController? controllerFor(String fileId) => _controllers[fileId];

  void onTransferStart({
    required String fileId,
    required String fileName,
    required String senderName,
    required int totalChunks,
    required int alreadyReceivedChunks,
  }) {
    final existing = _controllers[fileId];
    if (existing != null) {
      // Ini transfer yang sama (reconnect dari sender), cukup update progres
      // yang sudah tercapai sebelumnya, jangan duplikat entry di daftar.
      existing.updateReceivedChunks(alreadyReceivedChunks);
      existing.updateStatus(ReceiveJobStatus.receiving);
      return;
    }

    _controllers[fileId] = ReceiveJobController(ReceiveJob(
      fileId: fileId,
      fileName: fileName,
      senderName: senderName,
      totalChunks: totalChunks,
      receivedChunks: alreadyReceivedChunks,
      status: ReceiveJobStatus.receiving,
    ));
    state = [fileId, ...state]; // file terbaru tampil paling atas
  }

  void onProgress(String fileId, int receivedChunks) {
    _controllers[fileId]?.updateReceivedChunks(receivedChunks);
  }

  void onComplete(String fileId, bool success) {
    _controllers[fileId]?.updateStatus(
      success ? ReceiveJobStatus.success : ReceiveJobStatus.failedVerification,
    );
  }
}

final receiveQueueProvider =
    StateNotifierProvider<ReceiveQueueNotifier, List<String>>(
        (ref) => ReceiveQueueNotifier());
