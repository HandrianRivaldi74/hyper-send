/// Representasi satu perangkat lain yang ditemukan di jaringan lokal.
class DiscoveredDevice {
  final String id; // UUID unik per instalasi aplikasi
  final String name; // Nama perangkat (mis. "Laptop Andi")
  final String platform; // windows | macos | linux | android | ios
  final String ip;
  final int port;
  final String publicKeyBase64; // Kunci publik X25519 untuk pairing/enkripsi

  const DiscoveredDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.ip,
    required this.port,
    required this.publicKeyBase64,
  });

  Map<String, dynamic> toAnnouncePayload() => {
        'id': id,
        'name': name,
        'platform': platform,
        'port': port,
        'pubKey': publicKeyBase64,
      };

  factory DiscoveredDevice.fromAnnouncePayload(
    Map<String, dynamic> json,
    String ip,
  ) {
    return DiscoveredDevice(
      id: json['id'] as String,
      name: json['name'] as String,
      platform: json['platform'] as String,
      ip: ip,
      port: json['port'] as int,
      publicKeyBase64: json['pubKey'] as String,
    );
  }
}
