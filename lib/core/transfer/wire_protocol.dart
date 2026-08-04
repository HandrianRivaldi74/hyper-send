import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

/// TCP itu byte stream mentah — tidak tahu di mana satu "pesan" berakhir dan
/// mulai lagi. File ini yang membuat "amplop" di sekeliling tiap pesan
/// supaya sisi penerima tahu persis kapan satu pesan lengkap sudah datang,
/// walau data-nya kepotong-potong di tengah jalan oleh jaringan.
///
/// Format tiap frame di kabel:
///   [4 byte panjang payload][1 byte tipe pesan][payload...]
class FrameType {
  static const int hello = 0x01; // sender kirim info file yang mau dikirim
  static const int helloAck = 0x02; // receiver balas: mulai dari chunk ke berapa
  static const int chunk = 0x03; // satu potongan file (sudah terenkripsi)
  static const int done = 0x04; // sender: tidak ada chunk lagi
  static const int verifyResult = 0x05; // receiver: file lolos verifikasi atau tidak
}

class Frame {
  final int type;
  final Uint8List payload;
  const Frame(this.type, this.payload);
}

Uint8List encodeFrame(int type, List<int> payload) {
  final buffer = BytesBuilder();
  final lengthBytes = ByteData(4)..setUint32(0, payload.length, Endian.big);
  buffer.add(lengthBytes.buffer.asUint8List());
  buffer.addByte(type);
  buffer.add(payload);
  return buffer.toBytes();
}

Uint8List encodeJsonFrame(int type, Map<String, dynamic> json) {
  return encodeFrame(type, utf8.encode(jsonEncode(json)));
}

Map<String, dynamic> decodeJsonPayload(Uint8List payload) {
  return jsonDecode(utf8.decode(payload)) as Map<String, dynamic>;
}

/// Menerima aliran byte mentah dari socket (yang datang dalam potongan
/// sembarang ukuran) dan menyusunnya kembali jadi [Frame] yang utuh satu
/// per satu. Ini yang bikin sisi penerima tidak perlu pusing soal
/// bagaimana TCP membagi-bagi data secara internal.
class FrameReader {
  final BytesBuilder _buffer = BytesBuilder();

  final _framesController = StreamController<Frame>();
  Stream<Frame> get frames => _framesController.stream;

  void addBytes(Uint8List data) {
    _buffer.add(data);
    _tryExtractFrames();
  }

  void _tryExtractFrames() {
    while (true) {
      final current = _buffer.toBytes();
      if (current.length < 5) return; // belum cukup untuk baca header

      final payloadLength =
          ByteData.sublistView(current, 0, 4).getUint32(0, Endian.big);
      final totalFrameLength = 5 + payloadLength;
      if (current.length < totalFrameLength) return; // frame belum lengkap

      final type = current[4];
      final payload = current.sublist(5, totalFrameLength);
      _framesController.add(Frame(type, Uint8List.fromList(payload)));

      // Sisa data setelah frame ini diambil, jadi buffer baru.
      final remaining = current.sublist(totalFrameLength);
      _buffer.clear();
      _buffer.add(remaining);
    }
  }

  void close() => _framesController.close();
}
