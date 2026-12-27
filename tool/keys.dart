import 'dart:io';

import 'package:samsung_tv/samsung_tv.dart';
import 'package:samsung_tv/src/der.dart';

/// La carpeta con las claves de quien hace la app de la tele: la que se dé con `--keys` o, si no, `tizen`, junto a la clave de Android que dice
/// `android/key.properties`. No están en el repositorio.
Directory keysFolder(List<String> arguments) {
  final at = arguments.indexOf('--keys');
  if (at >= 0) return Directory(arguments[at + 1]);
  final properties = File('android/key.properties');
  if (!properties.existsSync()) return Directory('');
  final store = RegExp(r'^storeFile=(.+)$', multiLine: true).firstMatch(properties.readAsStringSync())?.group(1)?.trim();
  return Directory(store == null ? '' : '${File(store).parent.path}/tizen');
}

/// Lo que se le ha dicho a la herramienta, sin `--keys` ni su carpeta.
List<String> pathsIn(List<String> arguments) {
  final at = arguments.indexOf('--keys');
  return [
    for (final (index, argument) in arguments.indexed)
      if (at < 0 || index != at && index != at + 1) argument,
  ];
}

/// La clave [name], de las que hay en [keys].
RsaKey readKey(Directory keys, String name) => RsaKey.fromDer(
  decodePem(File('${keys.path}/$name.key.pem').readAsStringSync(), 'RSA PRIVATE KEY') ?? stop('$name.key.pem no es una clave RSA'),
);

/// Se para, diciendo por qué.
Never stop(String message) {
  stderr.writeln(message);
  exit(1);
}
