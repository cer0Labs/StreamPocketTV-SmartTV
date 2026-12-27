import 'dart:convert';
import 'dart:typed_data';

/// Los mensajes de MQTT 3.1.1 que hacen falta para hablar con la tele. Los números son los de la norma.
abstract final class Packet {
  static const connect = 1;
  static const connected = 2;
  static const publish = 3;
  static const subscribe = 8;
  static const subscribed = 9;
  static const ping = 12;
  static const pong = 13;
  static const disconnect = 14;
}

/// Más grande que esto, no es de una tele: su lista de apps son unos pocos KB.
const _mostBytes = 4 << 20;

/// Un mensaje entero: de qué clase es, sus opciones y lo que lleva.
typedef PacketData = ({int kind, int flags, Uint8List body});

/// Escribe un mensaje de la clase [kind] que lleva [body].
Uint8List packet(int kind, List<int> body, {int flags = 0}) {
  final size = <int>[];
  var left = body.length;
  do {
    size.add(left % 128 | (left >= 128 ? 128 : 0));
    left ~/= 128;
  } while (left > 0);
  return Uint8List.fromList([kind << 4 | flags, ...size, ...body]);
}

/// Un texto con su medida delante.
List<int> field(String text) {
  final bytes = utf8.encode(text);
  return [bytes.length >> 8, bytes.length & 0xff, ...bytes];
}

/// Junta los trozos que llegan y da los mensajes enteros.
class PacketReader {
  final _held = BytesBuilder();

  /// Los que se completan con [piece]. Falla con un [FormatException] si lo que llega no es MQTT.
  Iterable<PacketData> add(List<int> piece) {
    _held.add(piece);
    final bytes = _held.takeBytes();
    final packets = <PacketData>[];
    var at = 0;
    while (true) {
      final next = _read(bytes, at);
      if (next == null) break;
      packets.add(next.packet);
      at = next.end;
    }
    _held.add(Uint8List.sublistView(bytes, at));
    return packets;
  }

  static ({PacketData packet, int end})? _read(Uint8List bytes, int start) {
    var (size, at, shift) = (0, start + 1, 0);
    while (true) {
      if (at >= bytes.length) return null;
      final byte = bytes[at++];
      size |= (byte & 127) << shift;
      if (byte < 128) break;
      if ((shift += 7) > 21) throw const FormatException('Medida demasiado larga');
    }
    if (size > _mostBytes) throw const FormatException('Mensaje demasiado grande');
    if (at + size > bytes.length) return null;
    return (packet: (kind: bytes[start] >> 4, flags: bytes[start] & 15, body: Uint8List.sublistView(bytes, at, at + size)), end: at + size);
  }
}

/// Va leyendo lo que lleva un mensaje.
class BodyReader {
  BodyReader(this._bytes);

  final Uint8List _bytes;
  int _at = 0;

  bool get isEmpty => _at >= _bytes.length;

  int byte() {
    if (isEmpty) throw const FormatException('Mensaje cortado');
    return _bytes[_at++];
  }

  int number() => byte() << 8 | byte();

  String text() {
    final size = number();
    if (_at + size > _bytes.length) throw const FormatException('Mensaje cortado');
    return utf8.decode(Uint8List.sublistView(_bytes, _at, _at += size), allowMalformed: true);
  }

  /// Lo que queda.
  String rest() => utf8.decode(Uint8List.sublistView(_bytes, _at, _at = _bytes.length), allowMalformed: true);
}
