import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/discovery/device_model.dart';
import '../pairing/pairing_screen.dart';
import '../pairing/trusted_devices_provider.dart';
import 'nearby_devices_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(nearbyDevicesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perangkat di Jaringan Ini'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_outlined),
            tooltip: 'Pasangkan Perangkat',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PairingScreen()),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          // TODO: buka file/folder picker, lalu tampilkan pilih perangkat tujuan
        },
        icon: const Icon(Icons.send_outlined),
        label: const Text('Kirim File'),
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
        onTap: () {
          if (!isTrusted) {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PairingScreen()),
            );
          } else {
            // TODO: kalau sudah trusted, langsung buka file picker untuk
            // kirim file ke device ini (disambungkan ke TransferSocketClient).
          }
        },
      ),
    );
  }
}
