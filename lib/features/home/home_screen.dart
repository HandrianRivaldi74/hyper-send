import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/discovery/device_model.dart';
import '../pairing/pairing_screen.dart';
import '../pairing/trusted_devices_provider.dart';
import '../settings/settings_screen.dart';
import '../transfer/receive_queue_provider.dart';
import '../transfer/transfer_queue_provider.dart';
import '../transfer/transfer_queue_screen.dart';
import '../transfer/transfer_server_provider.dart';
import 'nearby_devices_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(nearbyDevicesProvider);
    final queueLength =
        ref.watch(transferQueueProvider).length + ref.watch(receiveQueueProvider).length;

    // Nyalakan server penerima file di background begitu HomeScreen pertama
    // kali dibuka. Cukup di-watch sekali di sini; providernya sendiri hidup
    // selama app berjalan (bukan cuma selama HomeScreen di layar).
    ref.watch(transferServerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perangkat di Jaringan Ini'),
        actions: [
          IconButton(
            icon: Badge(
              isLabelVisible: queueLength > 0,
              label: Text('$queueLength'),
              child: const Icon(Icons.swap_vert_outlined),
            ),
            tooltip: 'Antrian Transfer',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const TransferQueueScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_outlined),
            tooltip: 'Pasangkan Perangkat',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PairingScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Pengaturan',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: devices.isEmpty
          ? const _EmptyState()
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: devices.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) =>
                  _DeviceTile(device: devices[index]),
            ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_find_outlined,
                size: 64, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              'Belum ada perangkat ditemukan.\nPastikan perangkat lain terhubung ke WiFi yang sama.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceTile extends ConsumerWidget {
  final DiscoveredDevice device;

  const _DeviceTile({required this.device});

  IconData get _platformIcon {
    switch (device.platform) {
      case 'windows':
      case 'macos':
      case 'linux':
        return Icons.computer_outlined;
      case 'android':
      case 'ios':
        return Icons.smartphone_outlined;
      default:
        return Icons.devices_other_outlined;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trustedDevices = ref.watch(trustedDevicesProvider);
    final isTrusted = trustedDevices.containsKey(device.id);

    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Icon(_platformIcon)),
        title: Text(device.name),
        subtitle: Text('${device.ip} · ${device.platform}'),
        trailing: isTrusted
            ? const Chip(
                avatar: Icon(Icons.verified_user_outlined, size: 16),
                label: Text('Terpasang'),
              )
            : const Chip(label: Text('Belum dipasangkan')),
        onTap: () async {
          if (!isTrusted) {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PairingScreen()),
            );
            return;
          }

          // allowMultiple: true -> user bisa pilih satu, beberapa, atau
          // ribuan file sekaligus (mis. select-all di folder foto).
          final picked = await FilePicker.platform.pickFiles(
            allowMultiple: true,
          );
          if (picked == null || picked.files.isEmpty) return;
          if (!context.mounted) return;

          final files = picked.files
              .where((f) => f.path != null)
              .map((f) => File(f.path!))
              .toList();

          await ref.read(transferQueueProvider.notifier).enqueueFiles(
                files: files,
                target: device,
              );

          if (!context.mounted) return;
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const TransferQueueScreen()),
          );
        },
      ),
    );
  }
}
