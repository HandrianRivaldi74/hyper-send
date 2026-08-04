import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Menangani seluruh kriptografi end-to-end antar dua perangkat, tanpa
/// server/CA pihak ketiga:
///
/// 1. Tiap perangkat punya keypair X25519 permanen (dibuat sekali, disimpan lokal).
/// 2. Saat pairing, kedua perangkat tukar kunci publik (lewat QR/kode PIN).
/// 3. ECDH menghasilkan shared secret -> HKDF -> session key AES-256-GCM.
/// 4. Semua chunk file dienkripsi dengan session key itu sebelum dikirim.
///
/// Karena kunci publik dikonfirmasi manual oleh user (scan QR / cocokkan PIN),
/// ini tahan terhadap man-in-the-middle tanpa perlu certificate authority.
class EncryptionService {
  final _algorithm = X25519();
  final _aead = AesGcm.with256bits();

  SimpleKeyPair? _keyPair;

  Future<String> initOrLoadKeyPair() async {
    _keyPair ??= await _algorithm.newKeyPair();
    final publicKey = await _keyPair!.extractPublicKey();
    return base64Encode(publicKey.bytes);
  }

  /// Menghasilkan session key bersama dengan perangkat lawan, dari kunci
  /// publik mereka (didapat saat proses pairing/discovery).
  Future<SecretKey> deriveSessionKey(String peerPublicKeyBase64) async {
    if (_keyPair == null) {
      throw StateError('Panggil initOrLoadKeyPair() terlebih dahulu');
    }
    final peerPublicKey = SimplePublicKey(
      base64Decode(peerPublicKeyBase64),
      type: KeyPairType.x25519,
    );

    final sharedSecret = await _algorithm.sharedSecretKey(
      keyPair: _keyPair!,
      remotePublicKey: peerPublicKey,
    );

    // HKDF supaya session key tidak langsung dipakai dari raw ECDH output.
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    return hkdf.deriveKey(
      secretKey: sharedSecret,
      info: utf8.encode('localsend-clone-session'),
    );
  }

  /// Mengenkripsi satu chunk file. Nonce baru dibuat setiap panggilan
  /// (WAJIB, agar tidak pernah reuse nonce dengan key yang sama).
  Future<EncryptedChunk> encryptChunk(
    Uint8List plainBytes,
    SecretKey sessionKey,
  ) async {
    final box = await _aead.encrypt(plainBytes, secretKey: sessionKey);
    return EncryptedChunk(
      cipherBytes: Uint8List.fromList(box.cipherText),
      nonce: Uint8List.fromList(box.nonce),
      mac: Uint8List.fromList(box.mac.bytes),
    );
  }

  Future<Uint8List> decryptChunk(
    EncryptedChunk chunk,
    SecretKey sessionKey,
  ) async {
    final box = SecretBox(
      chunk.cipherBytes,
      nonce: chunk.nonce,
      mac: Mac(chunk.mac),
    );
    final plain = await _aead.decrypt(box, secretKey: sessionKey);
    return Uint8List.fromList(plain);
  }
}

class EncryptedChunk {
  final Uint8List cipherBytes;
  final Uint8List nonce;
  final Uint8List mac;

  EncryptedChunk({
    required this.cipherBytes,
    required this.nonce,
    required this.mac,
  });
}
