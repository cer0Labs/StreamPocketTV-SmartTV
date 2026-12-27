import 'dart:io';

import 'key.dart';
import 'lg_info.dart';
import 'shell.dart';

/// Qué le falta a una LG para poder instalar en ella.
enum LgSetup {
  /// No contesta: está apagada, encendiéndose o en otra red.
  away,

  /// Encender el modo desarrollador, o reiniciarse después.
  developerOff,

  /// Encender «Key Server», para que dé su clave. Solo hace falta la primera vez.
  keyServerOff,

  /// Nada. Con su clave, ya se puede instalar; sin ella, ya la da.
  ready,
}

/// Mira qué le falta a la tele de [host]. [hasKey] es si ya se tiene su clave de otra vez.
///
/// Que no escuche en un puerto no dice por qué: hay aparatos que ni contestan. Por eso, para saber si está, se la saluda.
Future<LgSetup> readLgSetup(
  String host, {
  required bool hasKey,
  LgPorts ports = LgInfo.ports,
  int shell = shellPort,
  int key = keyPort,
  Duration timeout = const Duration(seconds: 3),
}) async {
  if (await _isListening(host, shell, timeout)) {
    return hasKey || await _isListening(host, key, timeout) ? LgSetup.ready : LgSetup.keyServerOff;
  }
  return await LgInfo.read(host, ports: ports, timeout: timeout) == null ? LgSetup.away : LgSetup.developerOff;
}

/// Llama a un puerto y cuelga.
Future<bool> _isListening(String host, int port, Duration timeout) async {
  try {
    (await Socket.connect(host, port, timeout: timeout)).destroy();
    return true;
  } on SocketException {
    return false;
  }
}
