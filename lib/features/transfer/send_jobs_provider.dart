import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/discovery/device_model.dart';
import '../../core/identity/self_identity_provider.dart';
import '../../core/transfer/transfer_socket_client.dart';
import '../pairing/trusted_devices_provider.dart';
import 'transfer_server_provider.dart';

enum SendJobStatus { sending, success, failedVerification, connectionLost }

class SendJob {
  final String jobId;
  final File file;
  final DiscoveredDevice target;
  final int totalChunks;
  final int sentChunks;
  final SendJobStatus status;

  const SendJob({
    required this.jobId,
    required this.file,
    required this.target,
    required this.totalChunks,
    required this.sentChunks,
    required this.status,
  });

  SendJob copyWith({int? sentChunks, SendJobStatus? status}) => SendJob(
        jobId: jobId,
        file: file,
        target: target,
        totalChunks: totalChunks,
        sentChunks: sentChunks ?? this.sentChunks,
        status: status ?? this.status,
      );

  double get progress => totalChunks == 0 ? 0 : sentChunks / totalChunks;
}

/// Menyimpan status semua transfer KIRIM yang sedang/sudah berjalan di sesi
/// ini, supaya UI (progress bar, dsb.) bisa dengar perubahan yang sama dari
/// mana pun user membukanya. [jobId] tetap sama walau transfer sempat putus
/// dan dicoba ulang — itu yang membuat resume bisa terlihat konsisten di UI.
class SendJobsNotifier extends StateNotifier<Map<String, SendJob>> {
  final Ref ref;
  SendJobsNotifier(this.ref) : super({});

  /// Memulai pengiriman baru. Kalau sebelumnya file yang sama ke target yang
  /// sama pernah dicoba dan gagal karena koneksi putus, panggil [retryJobId]
  /// dengan id lama supaya progress bar-nya melanjutkan, bukan mulai dari 0
  /// di layar (progres byte-nya sendiri sudah otomatis lanjut lewat manifest
  /// di sisi receiver, terlepas dari ini).
  Future<void> startSend({
    required File file,
    required DiscoveredDevice target,
    String? retryJobId,
  }) async {
    final jobId = retryJobId ?? const Uuid().v4();
    final totalSize = await file.length();
    const chunkSize = 1024 * 1024;
    final totalChunks = (totalSize / chunkSize).ceil();

    state = {
      ...state,
      jobId: SendJob(
        jobId: jobId,
        file: file,
        target: target,
        totalChunks: totalChunks,
        sentChunks: state[jobId]?.sentChunks ?? 0,
        status: SendJobStatus.sending,
      ),
    };

    final self = await ref.read(selfIdentityProvider.future);
    final encryption = ref.read(encryptionServiceProvider);
    final trusted = ref.read(trustedDevicesProvider);
    final peerPublicKey = trusted[target.id];

    if (peerPublicKey == null) {
      state = {
        ...state,
        jobId: state[jobId]!.copyWith(status: SendJobStatus.failedVerification),
      };
      return;
    }

    final sessionKey = await encryption.deriveSessionKey(peerPublicKey);
    final client = TransferSocketClient(
      selfDeviceId: self.id,
      encryption: encryption,
    );

    final result = await client.send(
      peerIp: target.ip,
      peerPort: transferPort,
      sourceFile: file,
      fileId: jobId,
      sessionKey: sessionKey,
      onProgress: (sent, total) {
        final current = state[jobId];
        if (current == null) return;
        state = {...state, jobId: current.copyWith(sentChunks: sent)};
      },
    );

    final finalStatus = switch (result) {
      SendResult.success => SendJobStatus.success,
      SendResult.failedVerification => SendJobStatus.failedVerification,
      SendResult.connectionLost => SendJobStatus.connectionLost,
    };

    final current = state[jobId];
    if (current != null) {
      state = {...state, jobId: current.copyWith(status: finalStatus)};
    }
  }

  /// Dipanggil manual dari UI ("Coba Lagi") kalau status job = connectionLost.
  /// Karena manifest di sisi receiver sudah ingat progres sebelumnya, ini
  /// otomatis lanjut dari chunk terakhir yang sukses — bukan dari 0.
  Future<void> retry(String jobId) async {
    final job = state[jobId];
    if (job == null) return;
    await startSend(file: job.file, target: job.target, retryJobId: jobId);
  }
}

final sendJobsProvider =
    StateNotifierProvider<SendJobsNotifier, Map<String, SendJob>>(
        (ref) => SendJobsNotifier(ref));
