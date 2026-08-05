import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/identity/self_identity_provider.dart';
import 'settings_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final autoRetry = ref.watch(autoRetryEnabledProvider);
    final selfAsync = ref.watch(selfIdentityProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        children: [
          selfAsync.when(
            loading: () => const ListTile(title: Text('Memuat...')),
            error: (e, _) => ListTile(title: Text('Gagal memuat: $e')),
            data: (self) => ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Nama Perangkat'),
              subtitle: Text(self.name),
              trailing: const Icon(Icons.edit_outlined, size: 18),
              onTap: () => _showRenameDialog(context, ref, self.name),
            ),
          ),
          const Divider(),
          SwitchListTile(
            secondary: const Icon(Icons.sync_outlined),
            title: const Text('Coba Lagi Otomatis'),
            subtitle: Text(
              autoRetry
                  ? 'Transfer yang putus akan otomatis dilanjutkan saat '
                      'perangkat tujuan online kembali'
                  : 'Anda harus menekan "Coba Lagi" secara manual di layar '
                      'antrian saat transfer terputus',
            ),
            value: autoRetry,
            onChanged: (value) {
              ref.read(autoRetryEnabledProvider.notifier).setEnabled(value);
            },
          ),
          if (autoRetry)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                'Maksimal $maxAutoRetryAttempts kali percobaan otomatis per '
                'file, supaya tidak mencoba tanpa henti kalau sinyal WiFi '
                'tidak stabil.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                    ),
              ),
            ),
        ],
      ),
    );
  }

  void _showRenameDialog(BuildContext context, WidgetRef ref, String current) {
    final controller = TextEditingController(text: current);
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ganti Nama Perangkat'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nama perangkat'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final newName = controller.text.trim();
              if (newName.isNotEmpty) {
                ref.read(selfIdentityControllerProvider).updateName(newName);
              }
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}
