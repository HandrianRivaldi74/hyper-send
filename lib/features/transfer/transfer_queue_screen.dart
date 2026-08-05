import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'send_job.dart';
import 'transfer_queue_provider.dart';

class TransferQueueScreen extends ConsumerWidget {
  const TransferQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobIds = ref.watch(transferQueueProvider);
    final notifier = ref.read(transferQueueProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text('Antrian Transfer (${jobIds.length})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.replay_outlined),
            tooltip: 'Coba lagi semua yang terputus',
            onPressed: notifier.retryAllConnectionLost,
          ),
        ],
      ),
      body: jobIds.isEmpty
          ? const Center(child: Text('Belum ada file dalam antrian'))
          // ListView.builder HANYA membangun widget untuk item yang terlihat
          // di layar — ini yang membuat daftar ribuan file tetap ringan,
          // beda dengan ListView biasa yang langsung membangun semuanya.
          : ListView.builder(
              itemCount: jobIds.length,
              itemBuilder: (context, index) {
                final jobId = jobIds[index];
                final controller = notifier.controllerFor(jobId);
                if (controller == null) return const SizedBox.shrink();
                return _JobTile(controller: controller);
              },
            ),
    );
  }
}

/// Mendengarkan HANYA [SendJobController] miliknya sendiri lewat
/// ValueListenableBuilder. Progress file lain yang sedang berjalan di
/// baris lain TIDAK memicu rebuild widget ini — itu kuncinya supaya UI
/// tetap responsif walau ada ribuan baris lain di atas/bawahnya.
class _JobTile extends StatelessWidget {
  final SendJobController controller;
  const _JobTile({required this.controller});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SendJob>(
      valueListenable: controller,
      builder: (context, job, _) {
        return ListTile(
          leading: _StatusIcon(status: job.status),
          title: Text(job.fileName, overflow: TextOverflow.ellipsis),
          subtitle: job.status == SendJobStatus.sending ||
                  job.status == SendJobStatus.queued
              ? LinearProgressIndicator(
                  value: job.status == SendJobStatus.queued ? 0 : job.progress,
                )
              : Text(_statusLabel(job.status)),
          trailing: job.status == SendJobStatus.connectionLost
              ? TextButton(
                  onPressed: () => _retryJob(context, job.jobId),
                  child: const Text('Coba Lagi'),
                )
              : null,
        );
      },
    );
  }

  void _retryJob(BuildContext context, String jobId) {
    ProviderScope.containerOf(context, listen: false)
        .read(transferQueueProvider.notifier)
        .retry(jobId);
  }

  String _statusLabel(SendJobStatus status) => switch (status) {
        SendJobStatus.queued => 'Menunggu giliran',
        SendJobStatus.sending => 'Mengirim...',
        SendJobStatus.success => 'Berhasil & terverifikasi',
        SendJobStatus.failedVerification => 'Gagal — file tidak valid',
        SendJobStatus.connectionLost => 'Koneksi terputus',
      };
}

class _StatusIcon extends StatelessWidget {
  final SendJobStatus status;
  const _StatusIcon({required this.status});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case SendJobStatus.queued:
        return const Icon(Icons.schedule_outlined);
      case SendJobStatus.sending:
        return const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case SendJobStatus.success:
        return const Icon(Icons.check_circle, color: Colors.green);
      case SendJobStatus.failedVerification:
        return const Icon(Icons.error, color: Colors.red);
      case SendJobStatus.connectionLost:
        return const Icon(Icons.wifi_off, color: Colors.orange);
    }
  }
}
