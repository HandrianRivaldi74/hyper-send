import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kalau ON: transfer yang gagal karena koneksi terputus (`connectionLost`)
/// otomatis dicoba lagi begitu perangkat tujuan terdeteksi online kembali
/// oleh discovery service — user tidak perlu tap apa pun.
///
/// Kalau OFF: user harus tap tombol "Coba Lagi" sendiri di layar antrian.
/// Berguna kalau user ingin kontrol penuh, mis. supaya tidak otomatis
/// mengirim ulang file besar lewat jaringan yang mahal/terbatas.
class AutoRetrySettingNotifier extends StateNotifier<bool> {
  static const _prefsKey = 'auto_retry_enabled';
  static const defaultValue = true;

  AutoRetrySettingNotifier() : super(defaultValue) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(_prefsKey) ?? defaultValue;
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, enabled);
  }
}

final autoRetryEnabledProvider =
    StateNotifierProvider<AutoRetrySettingNotifier, bool>(
        (ref) => AutoRetrySettingNotifier());

/// Berapa kali maksimal auto-retry dicoba per job sebelum menyerah dan
/// menunggu tap manual — mencegah retry tanpa henti kalau perangkat tujuan
/// terus-menerus putus-nyambung (mis. sinyal WiFi lemah).
const int maxAutoRetryAttempts = 5;
