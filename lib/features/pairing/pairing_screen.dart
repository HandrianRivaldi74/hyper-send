import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/identity/self_identity_provider.dart';
import 'qr_scanner_screen.dart';

/// QR ini berisi {id, name, pubKey} milik perangkat ini sendiri — sengaja
/// TIDAK berisi apa pun yang rahasia (kunci publik memang aman dibagikan).
/// Yang membuat pairing ini aman bukan kerahasiaan datanya, tapi fakta bahwa
/// kode QR-nya hanya bisa dibaca kalau kedua perangkat ada di lokasi fisik
/// yang sama — itu yang mencegah orang lain di jaringan pura-pura jadi Anda.
class PairingScreen extends ConsumerWidget {
  const PairingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selfAsync = ref.watch(selfIdentityProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pasangkan Perangkat')),
      body: selfAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Gagal memuat identitas: $err')),
        data: (self) {
          final qrPayload = jsonEncode({
            'id': self.id,
            'name': self.name,
            'pubKey': self.publicKeyBase64,
          });

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Minta perangkat lain memindai kode ini',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: QrImageView(
                    data: qrPayload,
                    size: 220,
                    version: QrVersions.auto,
                  ),
                ),
                const SizedBox(height: 8),
                Text(self.name, style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 32),
                const Divider(),
                const SizedBox(height: 16),
                Text(
                  'Atau pindai kode QR dari perangkat lain',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const QrScannerScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Buka Kamera'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
