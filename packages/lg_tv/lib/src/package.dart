import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// El paquete de una app de tele LG (`.ipk`), y lo que dice de sí mismo.
///
/// Es un archivo `ar` con tres ficheros dentro. El que interesa es `control.tar.gz`, que lleva el identificador y la versión. No va firmado:
/// de dónde viene hay que comprobarlo aparte.
class LgPackage {
  LgPackage._(this.bytes, {required this.appId, required this.version});

  /// Lee el paquete. Falla con [FormatException] si no lo es.
  factory LgPackage.read(Uint8List bytes) {
    final files = _fromAr(bytes);
    final packed = files['control.tar.gz'];
    if (packed == null || !files.containsKey('data.tar.gz')) throw const FormatException('Al paquete le falta algo');
    final control =
        _fromTar(Uint8List.fromList(gzip.decode(packed)), 'control') ?? (throw const FormatException('El paquete no lleva control'));
    final text = utf8.decode(control);
    String field(String name) =>
        RegExp('^$name: *(.+?) *\$', multiLine: true).firstMatch(text)?.group(1) ?? (throw FormatException('A control le falta $name'));
    final appId = field('Package');
    // El identificador acaba en una orden de la tele: nada que no sea lo que admite LG.
    if (!isAppId(appId)) throw const FormatException('Ese identificador no es de una app');
    return LgPackage._(bytes, appId: appId, version: field('Version'));
  }

  /// Si [id] es un identificador de app como los que admite LG.
  static bool isAppId(String id) => RegExp(r'^[a-z0-9][a-z0-9.-]+$').hasMatch(id);

  final Uint8List bytes;

  /// Como la conoce la tele: `com.ejemplo.app`.
  final String appId;
  final String version;

  static String _text(Uint8List bytes, int from, int length) => latin1.decode(Uint8List.sublistView(bytes, from, from + length));

  /// Los ficheros que lleva. Se recorre entero: una descarga cortada tiene que fallar aquí, y no en la tele.
  static Map<String, Uint8List> _fromAr(Uint8List bytes) {
    if (bytes.length < 8 || _text(bytes, 0, 8) != '!<arch>\n') throw const FormatException('No es un paquete de LG');
    final files = <String, Uint8List>{};
    for (var at = 8; at < bytes.length;) {
      final size = at + 60 <= bytes.length ? int.tryParse(_text(bytes, at + 48, 10).trim()) : null;
      if (size == null || size < 0 || at + 60 + size > bytes.length) throw const FormatException('El paquete está cortado');
      // Unos programas acaban el nombre con una barra.
      final name = _text(bytes, at, 16).trim().replaceFirst(RegExp(r'/$'), '');
      files[name] = Uint8List.sublistView(bytes, at + 60, at + 60 + size);
      at += 60 + size + size % 2;
    }
    return files;
  }

  static Uint8List? _fromTar(Uint8List bytes, String wanted) {
    for (var at = 0; at + 512 <= bytes.length;) {
      final name = _text(bytes, at, 100).split('\x00').first;
      if (name.isEmpty) return null;
      final size = int.tryParse(_text(bytes, at + 124, 12).replaceAll(RegExp(r'[\x00 ]'), ''), radix: 8);
      if (size == null || at + 512 + size > bytes.length) throw const FormatException('El paquete está cortado');
      if (name.replaceFirst(RegExp(r'^\./'), '') == wanted) return Uint8List.sublistView(bytes, at + 512, at + 512 + size);
      at += 512 + (size + 511) ~/ 512 * 512;
    }
    return null;
  }
}
