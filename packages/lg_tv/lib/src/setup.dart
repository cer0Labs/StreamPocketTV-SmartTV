import 'dart:io';

import 'package:tv_core/tv_core.dart';

import 'key.dart';
import 'shell.dart';

/// Qué le falta a una LG para poder instalar en ella.
enum LgSetup {
  /// No contesta: está apagada o en otra red.
  away,

  /// Encender el modo desarrollador, o reiniciarse después.
  developerOff,

  /// Encender «Key Server», para que dé su clave. Solo hace falta la primera vez.
  keyServerOff,

  /// Nada. Con [hasKey], ya se puede instalar; sin ella, ya da su clave.
  ready,
}

/// Mira qué le falta a la tele de [host]. [hasKey] es si ya se tiene su clave de otra vez.
Future<LgSetup> readLgSetup(
  String host, {
  required bool hasKey,
  int shell = shellPort,
  int key = keyPort,
  Duration timeout = const Duration(seconds: 3),
}) async => switch (await _knock(host, shell, timeout)) {
  TvProblem.unreachable => LgSetup.away,
  null => hasKey || await _knock(host, key, timeout) == null ? LgSetup.ready : LgSetup.keyServerOff,
  _ => LgSetup.developerOff,
};

/// Llama a un puerto y cuelga. Nulo si atiende.
Future<TvProblem?> _knock(String host, int port, Duration timeout) async {
  try {
    (await Socket.connect(host, port, timeout: timeout)).destroy();
    return null;
  } on SocketException catch (error) {
    return isRefusal(error) ? TvProblem.notListening : TvProblem.unreachable;
  }
}
