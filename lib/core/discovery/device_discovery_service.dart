import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'device_model.dart';

/// Menemukan perangkat lain di jaringan WiFi lokal yang sama tanpa server
/// eksternal, memakai UDP broadcast periodik (mirip cara kerja LocalSend).
///
/// Setiap instance app:
/// 1. Mendengarkan port UDP tertentu untuk pesan "announce" dari perangkat lain.
/// 2. Secara berkala mem-broadcast identitas dirinya sendiri ke subnet lokal.
///
/// Catatan platform:
/// - Android: butuh izin ACCESS_WIFI_STATE + CHANGE_WIFI_MULTICAST_STATE.
/// - iOS: butuh entitlement "Multicast Networking" dari Apple (harus diajukan
///   khusus) agar UDP broadcast antar-app diizinkan di background.
class DeviceDiscoveryService {
  static const int discoveryPort = 53317; // port sama dgn LocalSend agar mirip
  static const Duration announceInterval = Duration(seconds: 3);

  final _foundController = StreamController<DiscoveredDevice>.broadcast();
  Stream<DiscoveredDevice> get onDeviceFound => _foundController.stream;

  RawDatagramSocket? _socket;
  Timer? _announceTimer;
  final DiscoveredDevice selfInfo;

  DeviceDiscoveryService({required this.selfInfo});

  Future<void> start() async {
    _socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      discoveryPort,
      reuseAddress: true,
      reusePort: true,
    );
    _socket!.broadcastEnabled = true;

    _socket!.listen((event) {
      if (event == RawSocketEvent.read) {
        final datagram = _socket!.receive();
        if (datagram == null) return;
        _handleIncoming(datagram);
      }
    });

    _announceTimer = Timer.periodic(announceInterval, (_) => _broadcastSelf());
    _broadcastSelf(); // kirim segera saat start, jangan tunggu interval pertama
  }

  void _handleIncoming(Datagram datagram) {
    try {
      final message = jsonDecode(utf8.decode(datagram.data));
      if (message['id'] == selfInfo.id) return; // abaikan pesan dari diri sendiri

      final device = DiscoveredDevice.fromAnnouncePayload(
        message as Map<String, dynamic>,
        datagram.address.address,
      );
      _foundController.add(device);
    } catch (_) {
      // Paket bukan format announce kita, abaikan.
    }
  }

  void _broadcastSelf() {
    final payload = utf8.encode(jsonEncode(selfInfo.toAnnouncePayload()));
    _socket?.send(payload, InternetAddress('255.255.255.255'), discoveryPort);
  }

  void dispose() {
    _announceTimer?.cancel();
    _socket?.close();
    _foundController.close();
  }
}
