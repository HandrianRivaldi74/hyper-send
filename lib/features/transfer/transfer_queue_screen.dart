import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'receive_job.dart';
import 'receive_queue_provider.dart';
import 'send_job.dart';
import 'transfer_queue_provider.dart';

class TransferQueueScreen extends ConsumerWidget {
  const TransferQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sentCount = ref.watch(transferQueueProvider).length;
    final receivedCount = ref.watch(receiveQueueProvider).length;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Antrian Transfer'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Terkirim ($sentCount)'),
              Tab(text: 'Diterima ($receivedCount)'),
            ],
          ),
          actions: [
            Builder(
              builder: (tabContext) => IconButton(
                icon: const Icon(Icons.replay_outlined),
                tooltip: 'Coba lagi semua yang terputus',
                onPressed: () => ref
                    .read(transferQueueProvider.notifier)
                    .retryAllConnectionLost(),
              ),
            ),
          ],
        ),
        body: const TabBarView(
          children: [
            _SentTab(),
            _ReceivedTab(),
          ],
        ),
      ),
    );
  }
}

class _SentTab extends ConsumerWidget {
  const _SentTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobIds = ref.watch(transferQueueProvider);
    final notifier = ref.read(transferQueueProvider.notifier);

    if (jobIds.isEmpty) {
      return const Center(child: Text('Belum ada file yang dikirim'));
    }

    // ListView.builder HANYA membangun widget untuk item yang terlihat di
    // layar — ini yang membuat daftar ribuan file tetap ringan.
    return ListView.builder(
      itemCount: jobIds.length,
      itemBuilder: (context, index) {
        final controller = notifier.controllerFor(jobIds[index]);
        if (controller == null) return const SizedBox.shrink();
        return _SendJobTile(controller: controller);
      },
    );
  }
}

class _ReceivedTab extends ConsumerWidget {
  const _ReceivedTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fileIds = ref.watch(receiveQueueProvider);
    final notifier = ref.read(receiveQueueProvider.notifier);

    if (fileIds.isEmpty) {
      return const Center(child: Text('Belum ada file yang diterima'));
    }

    return ListView.builder(
      itemCount: fileIds.length,
      itemBuilder: (context, index) {
        final controller = notifier.controllerFor(fileIds[index]);
        if (controller == null) return const SizedBox.shrink();
        return _ReceiveJobTile(controller: controller);
      },
    );
  }
}

/// Mendengarkan HANYA controller job miliknya sendiri lewat
/// ValueListenableBuilder — progress file lain di baris lain TIDAK memicu
/// rebuild widget ini, supaya daftar ribuan file tetap responsif.
class _SendJobTile extends StatelessWidget {
  final SendJobController controller;
  const _SendJobTile({required this.controller});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SendJob>(
      valueListenable: controller,
      builder: (context, job, _) {
        return ListTile(
          leading: _SendStatusIcon(status: job.status),
          title: Text(job.fileName, overflow: TextOverflow.ellipsis),
          subtitle: job.status == SendJobStatus.sending ||
                  job.status == SendJobStatus.queued
              ? LinearProgressIndicator(
                  value: job.status == SendJobStatus.queued ? 0 : job.progress,
                )
              : Text('Ke ${job.target.name} · ${_sendStatusLabel(job.status)}'),
          trailing: job.status == SendJobStatus.connectionLost
              ? TextButton(
                  onPressed: () => _retrySend(context, job.jobId),
                  child: const Text('Coba Lagi'),
                )
              : null,
        );
      },
    );
  }

  String _sendStatusLabel(SendJobStatus status) => switch (status) {
        SendJobStatus.queued => 'Menunggu giliran',
        SendJobStatus.sending => 'Mengirim...',
        SendJobStatus.success => 'Berhasil & terverifikasi',
        SendJobStatus.failedVerification => 'Gagal — file tidak valid',
        SendJobStatus.connectionLost => 'Koneksi terputus',
      };

  void _retrySend(BuildContext context, String jobId) {
    ProviderScope.containerOf(context, listen: false)
        .read(transferQueueProvider.notifier)
        .retry(jobId);
  }
}

class _ReceiveJobTile extends StatelessWidget {
  final ReceiveJobController controller;
  const _ReceiveJobTile({required this.controller});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ReceiveJob>(
      valueListenable: controller,
      builder: (context, job, _) {
        return ListTile(
          leading: _ReceiveStatusIcon(status: job.status),
          title: Text(job.fileName, overflow: TextOverflow.ellipsis),
          subtitle: job.status == ReceiveJobStatus.receiving
              ? LinearProgressIndicator(value: job.progress)
              : Text(
                  'Dari ${job.senderName} · ${_receiveStatusLabel(job.status)}'),
        );
      },
    );
  }

  String _receiveStatusLabel(ReceiveJobStatus status) => switch (status) {
        ReceiveJobStatus.receiving => 'Menerima...',
        ReceiveJobStatus.success => 'Diterima & terverifikasi',
        ReceiveJobStatus.failedVerification => 'Gagal — file tidak valid',
      };
}

class _SendStatusIcon extends StatelessWidget {
  final SendJobStatus status;
  const _SendStatusIcon({required this.status});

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

class _ReceiveStatusIcon extends StatelessWidget {
  final ReceiveJobStatus status;
  const _ReceiveStatusIcon({required this.status});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case ReceiveJobStatus.receiving:
        return const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case ReceiveJobStatus.success:
        return const Icon(Icons.check_circle, color: Colors.green);
      case ReceiveJobStatus.failedVerification:
        return const Icon(Icons.error, color: Colors.red);
    }
  }
}
