import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pengaturan aplikasi yang perlu diingat antar sesi. Semua tersimpan lokal
/// lewat SharedPreferences — konsisten dengan prinsip "tanpa server" di
/// seluruh aplikasi ini.
class AppSettings {
  /// true = begitu perangkat tujuan terdeteksi online lagi setelah putus,
  ///        transfer yang gagal otomatis dicoba lagi tanpa aksi user.
  /// false = user harus tap "Coba Lagi" secara manual di layar antrian.
  final bool autoRetryEnabled;

  const AppSettings({required this.autoRetryEnabled});

  AppSettings copyWith({bool? autoRetryEnabled}) => AppSettings(
        autoRetryEnabled: autoRetryEnabled ?? this.autoRetryEnabled,
      );
}

class SettingsNotifier extends StateNotifier<AppSettings> {
  static const _autoRetryKey = 'auto_retry_enabled';

  SettingsNotifier() : super(const AppSettings(autoRetryEnabled: true)) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    // Default true kalau belum pernah diatur — auto-retry aktif dari awal
    // supaya pengalaman default-nya "tinggal jalan sendiri".
    final autoRetry = prefs.getBool(_autoRetryKey) ?? true;
    state = state.copyWith(autoRetryEnabled: autoRetry);
  }

  Future<void> setAutoRetry(bool enabled) async {
    state = state.copyWith(autoRetryEnabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoRetryKey, enabled);
  }
}

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, AppSettings>(
        (ref) => SettingsNotifier());
