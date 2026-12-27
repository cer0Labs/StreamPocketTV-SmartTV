import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:tv_core/tv_core.dart';

/// Los puertos por los que una LG contesta a los móviles, con o sin modo desarrollador. Los modelos nuevos solo atienden al seguro.
typedef LgPorts = ({int secure, int plain});

/// Lo que una tele LG dice de sí misma en la red de casa, sin haberla preparado ni pedirle permiso.
class LgInfo implements HomeTv {
  const LgInfo({required this.host, required this.id, this.name = '', this.model = '', this.version = ''});

  static const ports = (secure: 3001, plain: 3000);

  /// Le pregunta a la tele de [host]. Nulo si no contesta o no es una LG.
  static Future<LgInfo?> read(String host, {LgPorts ports = LgInfo.ports, Duration timeout = const Duration(seconds: 4)}) async =>
      await _ask('wss://$host:${ports.secure}', host, timeout) ?? await _ask('ws://$host:${ports.plain}', host, timeout);

  /// Lee las contestaciones de la tele de [host]: [hello], la del saludo, y [system], la del modelo, que no todas dan sin permiso. Nulo si
  /// no es una LG.
  static LgInfo? parse(String host, Object? hello, [Object? system]) {
    if (hello case {'type': 'hello', 'payload': final Map<String, Object?> payload}) {
      String text(Object? value) => value is String ? value.trim() : '';
      final id = text(payload['deviceUUID']);
      if (id.isEmpty) return null;
      return LgInfo(
        host: host,
        id: id,
        name: text(payload['deviceName']),
        model: system is Map<String, Object?> && system['payload'] is Map<String, Object?>
            ? text((system['payload']! as Map<String, Object?>)['modelName'])
            : '',
        version: text(payload['deviceOSReleaseVersion']),
      );
    }
    return null;
  }

  static Future<LgInfo?> _ask(String address, String host, Duration timeout) async {
    // Su certificado lo firma ella misma. No importa: aquí solo se le pregunta quién es, y no se le dice nada.
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..badCertificateCallback = (_, _, _) => true;
    WebSocket? socket;
    try {
      socket = await WebSocket.connect(address, customClient: client).timeout(timeout);
      final answers = StreamIterator(socket);
      Future<Object?> ask(Map<String, Object?> question) async {
        socket!.add(jsonEncode(question));
        if (!await answers.moveNext().timeout(timeout)) return null;
        final answer = answers.current;
        return answer is String ? jsonDecode(answer) as Object? : null;
      }

      final hello = await ask({'id': 'hello', 'type': 'hello', 'payload': <String, Object?>{}});
      if (parse(host, hello) == null) return null;
      Object? system;
      try {
        system = await ask({'id': 'system', 'type': 'request', 'uri': 'ssap://system/getSystemInfo', 'payload': <String, Object?>{}});
      } on Exception {
        // Sin el modelo también se puede seguir.
      }
      return parse(host, hello, system);
    } on Exception {
      // En esos puertos contestan también otros aparatos, y una tele que se está apagando corta de cualquier manera.
      return null;
    } finally {
      socket?.close().ignore();
      client.close(force: true);
    }
  }

  @override
  final String host;

  /// Su identificador en la red. No se enseña ni se registra.
  @override
  final String id;
  @override
  final String name;
  @override
  final String model;

  /// Estas no dicen en qué idioma están.
  @override
  String get language => '';

  /// La versión del sistema por dentro, como `7.3.0`. Vacía si no la dice.
  final String version;

  int? get _major => int.tryParse(version.split('.').first);

  /// El año del sistema, que es el nombre que le da LG: webOS 22 es la 7, webOS 23 la 8, y así. Nulo si no se sabe o si es anterior, que
  /// iban con otra cuenta.
  int? get webOs => switch (_major) {
    final major? when major >= 7 => major + 15,
    _ => null,
  };

  /// Si le va el paquete de las teles de 2018 a 2021, que son webOS 4, 5 y 6. A la que no dice su versión, también: ese funciona en todas.
  bool get isOld => (_major ?? 0) < 7;

  /// Si es demasiado antigua para la app, que llega hasta webOS 4. Si no dice su versión, se le da un voto de confianza.
  bool get isTooOld => (_major ?? 4) < 4;
}
