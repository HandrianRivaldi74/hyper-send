import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/identity/self_identity_provider.dart';
import '../../core/storage/default_save_location.dart';
import '../../core/transfer/transfer_socket_server.dart';
import '../pairing/trusted_devices_provider.dart';

const int transferPort = 53318; // beda dari port discovery (53317)

/// Menyalakan TransferSocketServer sekali saat app dibuka, tetap berjalan
/// di background selama app hidup, menunggu ada perangkat trusted yang
/// mengirim file kapan saja tanpa perlu HomeScreen dalam keadaan aktif.
final transferServerProvider = FutureProvider<TransferSocketServer>((ref) async {
  final encryption = ref.watch(encryptionServiceProvider);
  final sessionKeyResolver = ref.watch(sessionKeyResolverProvider);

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
    onProgress: (fileId, received, total) {
      // TODO: teruskan ke incomingTransfersProvider supaya UI bisa
      // menampilkan progress bar transfer yang sedang MASUK.
    },
  );

  await server.start();
  ref.onDispose(server.dispose);
  return server;
});
