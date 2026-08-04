import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'trusted_devices_provider.dart';

class QrScannerScreen extends ConsumerStatefulWidget {
  const QrScannerScreen({super.key});

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen> {
  bool _handled = false; // cegah satu QR terbaca berkali-kali dalam sedetik

  void _onDetect(BarcodeCapture capture) async {
    if (_handled) return;
    final raw = capture.barcodes.first.rawValue;
    if (raw == null) return;

    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return; // bukan QR pairing HyperSend, abaikan
    }

    if (!payload.containsKey('id') || !payload.containsKey('pubKey')) {
      return;
    }

    setState(() => _handled = true);

    final deviceId = payload['id'] as String;
    final deviceName = payload['name'] as String? ?? 'Perangkat';
    final publicKey = payload['pubKey'] as String;

    await ref
        .read(trustedDevicesProvider.notifier)
        .trustDevice(deviceId, publicKey);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$deviceName berhasil dipasangkan')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pindai Kode QR')),
      body: MobileScanner(onDetect: _onDetect),
    );
  }
}
