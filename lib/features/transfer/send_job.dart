import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/discovery/device_model.dart';

enum SendJobStatus { queued, sending, success, failedVerification, connectionLost }

class SendJob {
  final String jobId;
  final File file;
  final DiscoveredDevice target;
  final int totalChunks;
  final int sentChunks;
  final SendJobStatus status;
  final int autoRetryAttempts;

  const SendJob({
    required this.jobId,
    required this.file,
    required this.target,
    required this.totalChunks,
    required this.sentChunks,
    required this.status,
    this.autoRetryAttempts = 0,
  });

  SendJob copyWith({
    int? sentChunks,
    SendJobStatus? status,
    int? autoRetryAttempts,
  }) =>
      SendJob(
        jobId: jobId,
        file: file,
        target: target,
        totalChunks: totalChunks,
        sentChunks: sentChunks ?? this.sentChunks,
        status: status ?? this.status,
        autoRetryAttempts: autoRetryAttempts ?? this.autoRetryAttempts,
      );

  double get progress => totalChunks == 0 ? 0 : sentChunks / totalChunks;
  String get fileName => file.uri.pathSegments.last;
}

/// Setiap job punya [SendJobController] sendiri (bukan disatukan dalam satu
/// state map besar). Ini KUNCI supaya UI tetap ringan walau antrian berisi
/// ribuan file: progress bar milik file A yang update tiap chunk HANYA
/// memicu rebuild widget baris A (lewat ValueListenableBuilder), tidak
/// pernah memicu rebuild seluruh daftar ribuan item lainnya.
class SendJobController extends ValueNotifier<SendJob> {
  SendJobController(super.initial);

  void updateSentChunks(int sent) {
    value = value.copyWith(sentChunks: sent);
  }

  void updateStatus(SendJobStatus status) {
    value = value.copyWith(status: status);
  }

  void incrementAutoRetryAttempts() {
    value = value.copyWith(autoRetryAttempts: value.autoRetryAttempts + 1);
  }
}
