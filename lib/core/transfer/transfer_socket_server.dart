import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../crypto/encryption_service.dart';
import 'transfer_engine.dart';
import 'wire_protocol.dart';

/// Berjalan terus-menerus di background (menyalakan "kuping" di port
/// transfer) menunggu ada perangkat lain yang mengirim file ke perangkat ini.
///
/// Untuk tiap koneksi masuk, urutannya:
/// 1. Baca frame `hello` -> tahu fileId/fileName/totalSize/hash yang dijanjikan.
/// 2. `TransferReceiver.prepare()` -> cek apakah ini transfer baru atau lanjutan
///    (kalau manifest lama masih ada, otomatis resume dari situ).
/// 3. Balas frame `helloAck` berisi chunk mana yang harus mulai dikirim sender.
/// 4. Terima frame `chunk` berulang-ulang, decode+decrypt+tulis ke disk.
/// 5. Setelah frame `done`, verifikasi checksum penuh, balas `verifyResult`.
class TransferSocketServer {
  final int port;
  final EncryptionService encryption;

  /// Diberi tahu dari luar: kunci sesi untuk tiap peer yang sudah pairing
  /// (id perangkat -> session key). Kalau peer belum pernah pairing,
  /// koneksinya ditolak.
  final Future<SecretKey?> Function(String peerDeviceId) sessionKeyResolver;

  /// Ke mana file yang diterima harus disimpan. Diberi tahu fileId JUGA
  /// (bukan cuma nama file) supaya pemanggil bisa cek dulu apakah ini
  /// lanjutan transfer yang sempat terputus (lihat
  /// `DefaultSaveLocation.resolveDestinationForIncomingFile`).
  final Future<File> Function(String fileId, String fileName)
      destinationResolver;

  /// Dipanggil SEKALI di awal tiap transfer masuk (setelah handshake
  /// berhasil) — inilah titik UI tahu "ada file baru masuk", termasuk kalau
  /// [alreadyReceivedChunks] > 0 artinya ini lanjutan transfer yang sempat
  /// terputus sebelumnya.
  final void Function(
    String fileId,
    String fileName,
    String senderName,
    int totalChunks,
    int alreadyReceivedChunks,
  )? onTransferStart;

  /// Dipanggil tiap satu chunk berhasil diterima & ditulis ke disk.
  final void Function(String fileId, int receivedChunks)? onProgress;

  /// Dipanggil sekali di akhir: [success] hasil verifikasi checksum penuh.
  final void Function(String fileId, bool success)? onTransferComplete;

  ServerSocket? _serverSocket;

  TransferSocketServer({
    required this.port,
    required this.encryption,
    required this.sessionKeyResolver,
    required this.destinationResolver,
    this.onTransferStart,
    this.onProgress,
    this.onTransferComplete,
  });

  Future<void> start() async {
    _serverSocket = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _serverSocket!.listen(_handleConnection);
  }

  Future<void> _handleConnection(Socket socket) async {
    final reader = FrameReader();
    socket.listen(
      reader.addBytes,
      onDone: reader.close,
      onError: (_) => reader.close(),
    );

    TransferReceiver? receiver;
    SecretKey? sessionKey;
    int totalChunks = 0;
    int receivedCount = 0;
    String fileId = '';

    await for (final frame in reader.frames) {
      switch (frame.type) {
        case FrameType.hello:
          final json = decodeJsonPayload(frame.payload);
          final peerDeviceId = json['senderId'] as String;
          final senderName = json['senderName'] as String? ?? 'Perangkat lain';
          sessionKey = await sessionKeyResolver(peerDeviceId);

          if (sessionKey == null) {
            socket.destroy(); // peer belum pernah pairing, tolak koneksi
            return;
          }

          fileId = json['fileId'] as String;
          final fileName = json['fileName'] as String;
          final destination =
              await destinationResolver(fileId, fileName);

          receiver = TransferReceiver(
            destination: destination,
            encryption: encryption,
            sessionKey: sessionKey,
          );

          final nextChunkIndex = await receiver.prepare(
            fileId: fileId,
            fileName: fileName,
            totalSize: json['totalSize'] as int,
            fullFileSha256: json['fullFileSha256'] as String,
          );

          totalChunks = ((json['totalSize'] as int) / (1024 * 1024)).ceil();
          receivedCount = nextChunkIndex; // sudah pernah terima segini sebelumnya

          onTransferStart?.call(
            fileId,
            fileName,
            senderName,
            totalChunks == 0 ? 1 : totalChunks,
            receivedCount,
          );

          socket.add(encodeJsonFrame(FrameType.helloAck, {
            'nextChunkIndex': nextChunkIndex,
          }));
          break;

        case FrameType.chunk:
          if (receiver == null) break; // belum handshake, abaikan
          final data = ByteData.sublistView(frame.payload);
          final chunkIndex = data.getUint32(0, Endian.big);
          final nonce = frame.payload.sublist(4, 16); // 12 byte nonce
          final mac = frame.payload.sublist(16, 32); // 16 byte mac
          final cipherBytes = frame.payload.sublist(32);

          await receiver.receiveChunk(
            chunkIndex,
            EncryptedChunk(
              cipherBytes: Uint8List.fromList(cipherBytes),
              nonce: Uint8List.fromList(nonce),
              mac: Uint8List.fromList(mac),
            ),
          );
          receivedCount++;
          onProgress?.call(fileId, receivedCount);
          break;

        case FrameType.done:
          if (receiver == null) break;
          final isValid = await receiver.finalizeAndVerify();
          socket.add(encodeJsonFrame(FrameType.verifyResult, {
            'success': isValid,
          }));
          await socket.flush();
          onTransferComplete?.call(fileId, isValid);
          socket.destroy();
          return;
      }
    }
  }

  void dispose() {
    _serverSocket?.close();
  }
}
