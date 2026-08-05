import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:network_info_plus/network_info_plus.dart';

import '../../core/discovery/device_discovery_service.dart';
import '../../core/discovery/device_model.dart';
import '../../core/identity/self_identity_provider.dart' as identity;

/// Menjaga daftar perangkat yang saat ini terlihat di jaringan lokal.
/// Perangkat otomatis hilang dari daftar kalau tidak mengirim "announce"
/// lagi dalam [_deviceTimeout] — ini juga jadi sinyal awal kalau perangkat
/// itu terputus dari jaringan (berguna untuk logika reconnect nanti).
class NearbyDevicesNotifier extends StateNotifier<List<DiscoveredDevice>> {
  static const _deviceTimeout = Duration(seconds: 10);

  DeviceDiscoveryService? _service;
  StreamSubscription? _subscription;
  final Map<String, DateTime> _lastSeen = {};
  Timer? _cleanupTimer;

  NearbyDevicesNotifier() : super([]);

  Future<void> start(DiscoveredDevice selfInfo) async {
    _service = DeviceDiscoveryService(selfInfo: selfInfo);
    await _service!.start();

    _subscription = _service!.onDeviceFound.listen((device) {
      _lastSeen[device.id] = DateTime.now();
      final withoutOld = state.where((d) => d.id != device.id).toList();
      state = [...withoutOld, device];
    });

    _cleanupTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      final now = DateTime.now();
      final stillAlive = state.where((d) {
        final lastSeen = _lastSeen[d.id];
        return lastSeen != null && now.difference(lastSeen) < _deviceTimeout;
      }).toList();

      if (stillAlive.length != state.length) {
        state = stillAlive;
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _cleanupTimer?.cancel();
    _service?.dispose();
    super.dispose();
  }
}

final nearbyDevicesProvider =
    StateNotifierProvider<NearbyDevicesNotifier, List<DiscoveredDevice>>(
        (ref) {
  final notifier = NearbyDevicesNotifier();

  // Begitu identitas diri sendiri siap, langsung mulai broadcast+listen.
  ref.listen(identity.selfIdentityProvider, (previous, next) async {
    next.whenData((self) async {
      final wifiIP = await NetworkInfo().getWifiIP();
      final selfDevice = self.toDiscoveredDevice(
        ip: wifiIP ?? '0.0.0.0',
        port: 53318, // port transfer TCP nanti, terpisah dari port discovery
      );
      await notifier.start(selfDevice);
    });
  }, fireImmediately: true);

  return notifier;
});
