import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'send_jobs_provider.dart';

void showSendProgressSheet(BuildContext context, String jobId) {
  showModalBottomSheet(
    context: context,
    isDismissible: true,
    builder: (_) => SendProgressSheet(jobId: jobId),
  );
}

class SendProgressSheet extends ConsumerWidget {
  final String jobId;
  const SendProgressSheet({super.key, required this.jobId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(sendJobsProvider);
    final job = jobs[jobId];

    if (job == null) {
      return const SizedBox(
        height: 120,
        child: Center(child: Text('Transfer tidak ditemukan')),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            job.file.uri.pathSegments.last,
            style: Theme.of(context).textTheme.titleMedium,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text('Ke ${job.target.name}',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          LinearProgressIndicator(value: job.progress),
          const SizedBox(height: 8),
          Text('${(job.progress * 100).toStringAsFixed(0)}% '
              '(${job.sentChunks}/${job.totalChunks} bagian)'),
          const SizedBox(height: 16),
          _StatusRow(job: job),
        ],
      ),
    );
  }
}

class _StatusRow extends ConsumerWidget {
  final SendJob job;
  const _StatusRow({required this.job});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    switch (job.status) {
      case SendJobStatus.sending:
        return const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 8),
            Text('Mengirim...'),
          ],
        );
      case SendJobStatus.success:
        return const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            SizedBox(width: 8),
            Text('Berhasil terkirim & terverifikasi'),
          ],
        );
      case SendJobStatus.failedVerification:
        return const Row(
          children: [
            Icon(Icons.error, color: Colors.red),
            SizedBox(width: 8),
            Expanded(
                child: Text('Gagal — file di sisi penerima tidak valid')),
          ],
        );
      case SendJobStatus.connectionLost:
        return Row(
          children: [
            const Icon(Icons.wifi_off, color: Colors.orange),
            const SizedBox(width: 8),
            const Expanded(child: Text('Koneksi terputus, belum selesai')),
            TextButton(
              onPressed: () =>
                  ref.read(sendJobsProvider.notifier).retry(job.jobId),
              child: const Text('Coba Lagi'),
            ),
          ],
        );
    }
  }
}
