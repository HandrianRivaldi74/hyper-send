import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/discovery/device_model.dart';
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
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              // TODO: navigasi ke SettingsScreen (ganti nama perangkat, dll.)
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

class _DeviceTile extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Icon(_platformIcon)),
        title: Text(device.name),
        subtitle: Text('${device.ip} · ${device.platform}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          // TODO: mulai alur pairing (tampilkan/scan QR) dengan device ini
        },
      ),
    );
  }
}
