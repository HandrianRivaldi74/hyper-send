import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/discovery/device_model.dart';
import '../../core/identity/self_identity_provider.dart';
import '../../core/transfer/transfer_socket_client.dart';
import '../home/nearby_devices_provider.dart';
import '../pairing/trusted_devices_provider.dart';
import '../settings/settings_provider.dart';
import 'send_job.dart';
import 'transfer_server_provider.dart';

const int _chunkSizeForEstimate = 1024 * 1024;

/// Mengelola SELURUH antrian kirim file, dirancang supaya tetap ringan dan
/// benar walau isinya sampai ribuan file:
///
/// - Daftar urutan job (`_jobIds`) cuma berubah saat file DITAMBAHKAN ke
///   antrian (jarang) — bukan tiap progress berubah (sering). Progress per
///   file hidup di [SendJobController] masing-masing (lihat send_job.dart).
/// - File dikirim SATU PER SATU secara berurutan (worker sekuensial), bukan
///   dibuka semua sekaligus jadi ribuan koneksi TCP paralel — itu akan
///   membanjiri perangkat penerima dan jaringan lokal.
/// - Auto-retry (kalau setting-nya ON) memanfaatkan `nearbyDevicesProvider`
///   yang sudah tahu kapan sebuah perangkat online lagi setelah putus.
class TransferQueueNotifier extends StateNotifier<List<String>> {
  final Ref ref;
  final Map<String, SendJobController> _controllers = {};
  final _queue = <String>[];
  bool _workerRunning = false;

  TransferQueueNotifier(this.ref) : super([]);

  SendJobController? controllerFor(String jobId) => _controllers[jobId];

  /// Menambah satu atau banyak file sekaligus (dari file picker mode
  /// `allowMultiple: true`) ke antrian, lalu langsung memicu worker kalau
  /// belum jalan. Aman dipanggil berkali-kali (mis. user tambah file lagi
  /// saat antrian sebelumnya masih jalan) — file baru cuma ditambahkan di
  /// belakang antrian yang ada, tidak mengganggu yang sedang dikirim.
  Future<void> enqueueFiles({
    required List<File> files,
    required DiscoveredDevice target,
  }) async {
    final newIds = <String>[];

    for (final file in files) {
      final jobId = const Uuid().v4();
      int totalSize;
      try {
        totalSize = await file.length();
      } catch (_) {
        continue; // file tidak terbaca (mis. terhapus setelah dipilih), lewati
      }
      final totalChunks = (totalSize / _chunkSizeForEstimate).ceil();

      _controllers[jobId] = SendJobController(SendJob(
        jobId: jobId,
        file: file,
        target: target,
        totalChunks: totalChunks == 0 ? 1 : totalChunks,
        sentChunks: 0,
        status: SendJobStatus.queued,
      ));
      _queue.add(jobId);
      newIds.add(jobId);
    }

    state = [...state, ...newIds];
    _runWorkerIfIdle();
  }

  void _runWorkerIfIdle() {
    if (_workerRunning) return;
    _workerRunning = true;
    unawaited(_processQueue());
  }

  Future<void> _processQueue() async {
    while (_queue.isNotEmpty) {
      final jobId = _queue.removeAt(0);
      final controller = _controllers[jobId];
      if (controller == null) continue;
      await _sendOne(controller);
    }
    _workerRunning = false;
  }

  Future<void> _sendOne(SendJobController controller) async {
    final job = controller.value;
    controller.updateStatus(SendJobStatus.sending);

    final self = await ref.read(selfIdentityProvider.future);
    final encryption = ref.read(encryptionServiceProvider);
    final trusted = ref.read(trustedDevicesProvider);
    final peerPublicKey = trusted[job.target.id];

    if (peerPublicKey == null) {
      controller.updateStatus(SendJobStatus.failedVerification);
      return;
    }

    final sessionKey = await encryption.deriveSessionKey(peerPublicKey);
    final client = TransferSocketClient(
      selfDeviceId: self.id,
      selfDeviceName: self.name,
      encryption: encryption,
    );

    final result = await client.send(
      peerIp: job.target.ip,
      peerPort: transferPort,
      sourceFile: job.file,
      fileId: job.jobId,
      sessionKey: sessionKey,
      onProgress: (sent, total) => controller.updateSentChunks(sent),
    );

    final finalStatus = switch (result) {
      SendResult.success => SendJobStatus.success,
      SendResult.failedVerification => SendJobStatus.failedVerification,
      SendResult.connectionLost => SendJobStatus.connectionLost,
    };
    controller.updateStatus(finalStatus);
  }

  /// Dipanggil manual dari tombol "Coba Lagi" di UI, ATAU otomatis oleh
  /// listener auto-retry di bawah. Job yang di-retry dimasukkan lagi ke
  /// DEPAN antrian (bukan belakang) supaya file yang sempat gagal tidak
  /// harus menunggu ribuan file lain yang baru ditambahkan setelahnya.
  void retry(String jobId) {
    final controller = _controllers[jobId];
    if (controller == null) return;
    controller.updateStatus(SendJobStatus.queued);
    _queue.insert(0, jobId);
    _runWorkerIfIdle();
  }

  void retryAllConnectionLost() {
    for (final id in state) {
      if (_controllers[id]?.value.status == SendJobStatus.connectionLost) {
        retry(id);
      }
    }
  }
}

final transferQueueProvider =
    StateNotifierProvider<TransferQueueNotifier, List<String>>((ref) {
  final notifier = TransferQueueNotifier(ref);

  // Auto-retry: dengarkan perubahan daftar perangkat sekitar. Begitu sebuah
  // perangkat muncul lagi (kembali online) DAN setting auto-retry menyala,
  // semua job ke perangkat itu yang berstatus connectionLost dicoba ulang
  // otomatis tanpa aksi user.
  ref.listen<List<DiscoveredDevice>>(nearbyDevicesProvider, (previous, next) {
    final autoRetryOn = ref.read(autoRetryEnabledProvider);
    if (!autoRetryOn) return;

    final previousIds = previous?.map((d) => d.id).toSet() ?? {};
    final newlyOnline =
        next.where((d) => !previousIds.contains(d.id)).map((d) => d.id).toSet();
    if (newlyOnline.isEmpty) return;

    for (final id in notifier.state) {
      final controller = notifier.controllerFor(id);
      final job = controller?.value;
      if (job == null) continue;
      if (job.status != SendJobStatus.connectionLost) continue;
      if (!newlyOnline.contains(job.target.id)) continue;
      if (job.autoRetryAttempts >= maxAutoRetryAttempts) continue;

      controller!.incrementAutoRetryAttempts();
      notifier.retry(id);
    }
  });

  return notifier;
});
