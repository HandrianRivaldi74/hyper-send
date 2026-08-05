import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../crypto/encryption_service.dart';
import '../discovery/device_model.dart';

/// Menyimpan identitas perangkat ini secara lokal (bukan di server mana pun):
/// UUID unik, nama yang bisa diganti user, dan kunci publik X25519 permanen.
/// Dibuat sekali saat app pertama kali dijalankan, lalu dipakai terus-menerus
/// supaya perangkat yang sama selalu dikenali sama oleh perangkat lain.
class SelfIdentity {
  final String id;
  final String name;
  final String platform;
  final String publicKeyBase64;

  const SelfIdentity({
    required this.id,
    required this.name,
    required this.platform,
    required this.publicKeyBase64,
  });

  SelfIdentity copyWith({String? name}) => SelfIdentity(
        id: id,
        name: name ?? this.name,
        platform: platform,
        publicKeyBase64: publicKeyBase64,
      );

  DiscoveredDevice toDiscoveredDevice({required String ip, required int port}) {
    return DiscoveredDevice(
      id: id,
      name: name,
      platform: platform,
      ip: ip,
      port: port,
      publicKeyBase64: publicKeyBase64,
    );
  }
}

final encryptionServiceProvider = Provider<EncryptionService>((ref) {
  return EncryptionService();
});

/// Memuat identitas dari penyimpanan lokal, atau membuat yang baru kalau
/// belum pernah ada (baru pertama kali install).
final selfIdentityProvider = FutureProvider<SelfIdentity>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  final encryption = ref.watch(encryptionServiceProvider);

  final publicKeyBase64 = await encryption.initOrLoadKeyPair();

  final existingId = prefs.getString('device_id');
  final id = existingId ?? const Uuid().v4();
  if (existingId == null) {
    await prefs.setString('device_id', id);
  }

  final name = prefs.getString('device_name') ?? _defaultDeviceName();

  return SelfIdentity(
    id: id,
    name: name,
    platform: _currentPlatform(),
    publicKeyBase64: publicKeyBase64,
  );
});

/// Controller sederhana untuk mengganti nama perangkat: simpan ke local
/// storage, lalu invalidate [selfIdentityProvider] supaya seluruh UI yang
/// menampilkan nama perangkat otomatis ter-refresh dengan nilai baru.
class SelfIdentityController {
  final Ref ref;
  SelfIdentityController(this.ref);

  Future<void> updateName(String newName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('device_name', newName);
    ref.invalidate(selfIdentityProvider);
  }
}

final selfIdentityControllerProvider = Provider<SelfIdentityController>((ref) {
  return SelfIdentityController(ref);
});

String _defaultDeviceName() {
  final hostname = Platform.localHostname;
  return hostname.isNotEmpty ? hostname : 'Perangkat Saya';
}

String _currentPlatform() {
  if (Platform.isWindows) return 'windows';
  if (Platform.isMacOS) return 'macos';
  if (Platform.isLinux) return 'linux';
  if (Platform.isAndroid) return 'android';
  if (Platform.isIOS) return 'ios';
  return 'unknown';
}
