import 'package:flutter/foundation.dart';

enum ReceiveJobStatus { receiving, success, failedVerification }

class ReceiveJob {
  final String fileId;
  final String fileName;
  final String senderName;
  final int totalChunks;
  final int receivedChunks;
  final ReceiveJobStatus status;

  const ReceiveJob({
    required this.fileId,
    required this.fileName,
    required this.senderName,
    required this.totalChunks,
    required this.receivedChunks,
    required this.status,
  });

  ReceiveJob copyWith({int? receivedChunks, ReceiveJobStatus? status}) =>
      ReceiveJob(
        fileId: fileId,
        fileName: fileName,
        senderName: senderName,
        totalChunks: totalChunks,
        receivedChunks: receivedChunks ?? this.receivedChunks,
        status: status ?? this.status,
      );

  double get progress => totalChunks == 0 ? 0 : receivedChunks / totalChunks;
}

/// Sama seperti [SendJobController] di sisi kirim: progress tiap file yang
/// MASUK diisolasi lewat ValueNotifier sendiri-sendiri, supaya kalau ada
/// banyak file masuk sekaligus, UI tidak perlu rebuild seluruh daftar tiap
/// ada satu chunk baru diterima di salah satu file.
class ReceiveJobController extends ValueNotifier<ReceiveJob> {
  ReceiveJobController(super.initial);

  void updateReceivedChunks(int received) {
    value = value.copyWith(receivedChunks: received);
  }

  void updateStatus(ReceiveJobStatus status) {
    value = value.copyWith(status: status);
  }
}
