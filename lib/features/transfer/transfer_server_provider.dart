import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/identity/self_identity_provider.dart';
import '../../core/storage/default_save_location.dart';
import '../../core/transfer/transfer_socket_server.dart';
import '../pairing/trusted_devices_provider.dart';
import 'receive_queue_provider.dart';

const int transferPort = 53318; // beda dari port discovery (53317)

/// Menyalakan TransferSocketServer sekali saat app dibuka, tetap berjalan
/// di background selama app hidup, menunggu ada perangkat trusted yang
/// mengirim file kapan saja tanpa perlu HomeScreen dalam keadaan aktif.
///
/// Tiga callback dari server ini diteruskan langsung ke
/// [ReceiveQueueNotifier] — provider ini sendiri cuma jadi penghubung,
/// semua logika state file masuk hidup di receive_queue_provider.dart.
final transferServerProvider = FutureProvider<TransferSocketServer>((ref) async {
  final encryption = ref.watch(encryptionServiceProvider);
  final sessionKeyResolver = ref.watch(sessionKeyResolverProvider);
  final receiveQueue = ref.watch(receiveQueueProvider.notifier);

  final server = TransferSocketServer(
    port: transferPort,
    encryption: encryption,
    sessionKeyResolver: sessionKeyResolver,
    destinationResolver: (fileId, fileName) {
      return DefaultSaveLocation.resolveDestinationForIncomingFile(
        fileId: fileId,
        fileName: fileName,
      );
    },
    onTransferStart: (fileId, fileName, senderName, totalChunks, alreadyReceived) {
      receiveQueue.onTransferStart(
        fileId: fileId,
        fileName: fileName,
        senderName: senderName,
        totalChunks: totalChunks,
        alreadyReceivedChunks: alreadyReceived,
      );
    },
    onProgress: receiveQueue.onProgress,
    onTransferComplete: receiveQueue.onComplete,
  );

  await server.start();
  ref.onDispose(server.dispose);
  return server;
});
