import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../crypto/encryption_service.dart';
import 'transfer_engine.dart';
import 'wire_protocol.dart';

enum SendResult { success, failedVerification, connectionLost }

/// Menghubungi satu perangkat tujuan lewat TCP dan mengirim satu file,
/// otomatis melanjutkan dari chunk terakhir kalau ini percobaan ulang
/// setelah koneksi sempat putus (karena `helloAck` dari receiver akan
/// bilang chunk mana yang harus mulai dikirim, bukan selalu dari 0).
class TransferSocketClient {
  final String selfDeviceId;
  final String selfDeviceName;
  final EncryptionService encryption;

  TransferSocketClient({
    required this.selfDeviceId,
    required this.selfDeviceName,
    required this.encryption,
  });

  /// [onProgress] dipanggil tiap satu chunk berhasil terkirim, berguna untuk
  /// progress bar di UI. Kalau koneksi putus di tengah jalan, function ini
  /// return [SendResult.connectionLost] — pemanggil (mis. provider transfer)
  /// yang bertanggung jawab mencoba `send()` lagi nanti saat perangkat
  /// terdeteksi online kembali oleh discovery service, TANPA perlu mengulang
  /// dari chunk 0 karena manifest di sisi receiver sudah mengingat progres.
  Future<SendResult> send({
    required String peerIp,
    required int peerPort,
    required File sourceFile,
    required String fileId,
    required SecretKey sessionKey,
    void Function(int sentChunks, int totalChunks)? onProgress,
  }) async {
    Socket? socket;
    try {
      socket = await Socket.connect(peerIp, peerPort,
          timeout: const Duration(seconds: 8));

      final reader = FrameReader();
      socket.listen(
        reader.addBytes,
        onDone: reader.close,
        onError: (_) => reader.close(),
      );

      final sender = TransferSender(
        source: sourceFile,
        encryption: encryption,
        sessionKey: sessionKey,
      );

      final totalSize = await sourceFile.length();
      final fullHash = await sender.computeFullFileHash();
      final fileName = sourceFile.uri.pathSegments.last;
      final totalChunks = (totalSize / TransferReceiver.defaultChunkSize).ceil();

      // 1. Handshake: beri tahu receiver file apa yang mau dikirim.
      socket.add(encodeJsonFrame(FrameType.hello, {
        'senderId': selfDeviceId,
        'senderName': selfDeviceName,
        'fileId': fileId,
        'fileName': fileName,
        'totalSize': totalSize,
        'fullFileSha256': fullHash,
      }));

      final helloAckFrame = await reader.frames.first
          .timeout(const Duration(seconds: 10));
      final ackJson = decodeJsonPayload(helloAckFrame.payload);
      final startChunkIndex = ackJson['nextChunkIndex'] as int;

      // 2. Kirim chunk mulai dari titik yang diminta receiver (bisa > 0
      //    kalau ini lanjutan transfer yang sempat terputus sebelumnya).
      int sentCount = startChunkIndex;
      await for (final entry in sender.streamChunksFrom(startChunkIndex)) {
        final chunkIndex = entry.key;
        final chunk = entry.value;

        final payload = BytesBuilder();
        final indexBytes = ByteData(4)
          ..setUint32(0, chunkIndex, Endian.big);
        payload.add(indexBytes.buffer.asUint8List());
        payload.add(chunk.nonce);
        payload.add(chunk.mac);
        payload.add(chunk.cipherBytes);

        socket.add(encodeFrame(FrameType.chunk, payload.toBytes()));
        sentCount++;
        onProgress?.call(sentCount, totalChunks);
      }

      // 3. Tandai selesai, tunggu hasil verifikasi dari receiver.
      socket.add(encodeFrame(FrameType.done, const []));
      await socket.flush();

      final resultFrame =
          await reader.frames.first.timeout(const Duration(seconds: 15));
      final resultJson = decodeJsonPayload(resultFrame.payload);
      final success = resultJson['success'] as bool;

      return success ? SendResult.success : SendResult.failedVerification;
    } on SocketException {
      return SendResult.connectionLost;
    } on TimeoutException {
      return SendResult.connectionLost;
    } finally {
      socket?.destroy();
    }
  }
}
