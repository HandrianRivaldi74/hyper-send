import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/identity/self_identity_provider.dart';

/// Menyimpan daftar perangkat yang sudah pernah dipasangkan (paired) secara
/// lokal — tanpa server. Sekali dipasangkan, kunci publik perangkat itu
/// disimpan selamanya sampai user hapus manual, jadi tidak perlu
/// scan QR ulang tiap kali mau kirim file ke perangkat yang sama.
///
/// Kenapa pairing tetap perlu walau kunci publik sudah kelihatan lewat
/// broadcast discovery? Karena broadcast UDP itu sendiri tidak terverifikasi
/// — siapa pun di jaringan yang sama bisa berpura-pura jadi perangkat lain
/// (spoofing). Proses scan QR memastikan secara FISIK bahwa kunci publik itu
/// benar berasal dari perangkat yang orangnya pegang di depan Anda.
class TrustedDevicesNotifier extends StateNotifier<Map<String, String>> {
  // deviceId -> publicKeyBase64
  static const _prefsKey = 'trusted_devices_v1';

  TrustedDevicesNotifier() : super({}) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      state = decoded.map((k, v) => MapEntry(k, v as String));
    }
  }

  Future<void> trustDevice(String deviceId, String publicKeyBase64) async {
    state = {...state, deviceId: publicKeyBase64};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(state));
  }

  Future<void> revokeTrust(String deviceId) async {
    final updated = {...state}..remove(deviceId);
    state = updated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(state));
  }

  bool isTrusted(String deviceId) => state.containsKey(deviceId);
}

final trustedDevicesProvider =
    StateNotifierProvider<TrustedDevicesNotifier, Map<String, String>>(
        (ref) => TrustedDevicesNotifier());

/// Menghitung session key AES untuk perangkat yang sudah trusted. Dipakai
/// sebagai `sessionKeyResolver` oleh TransferSocketServer/Client — kalau
/// perangkat belum trusted, return null (koneksi otomatis ditolak).
final sessionKeyResolverProvider =
    Provider<Future<SecretKey?> Function(String peerDeviceId)>((ref) {
  return (String peerDeviceId) async {
    final trusted = ref.read(trustedDevicesProvider);
    final peerPublicKey = trusted[peerDeviceId];
    if (peerPublicKey == null) return null;

    final encryption = ref.read(encryptionServiceProvider);
    return encryption.deriveSessionKey(peerPublicKey);
  };
});
