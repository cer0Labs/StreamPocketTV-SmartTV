import 'dart:convert';

import 'package:pointycastle/export.dart' show MD5Digest;

/// Las maneras de entrar que ha habido. Cada tele admite una, y no dice cuál.
enum VidaaProfile { modern, static, middle, remoteNow }

/// Con qué se presenta la app: su nombre ante la tele, que va también en todo lo que se le dice, el usuario y la contraseña.
typedef VidaaCredentials = ({String client, String username, String password});

// Las piezas de la cuenta, que son las mismas para todas las teles. Las han publicado, con licencia MIT, pyvidaa, alvidaa y Sidee.
const _pattern = '38D65DC30F45109A369A86FCE866A85B';
const _newSalt = r'h!i@s#$v%i^d&a*a';
const _oldSalt = r'h*i&s%e!r^v0i1c9';
const _mask = 6239759785777146216;

/// Lo que hay que decir para entrar con [profile] en una tele de la marca [brand] que tiene la hora [time]. [device] es como se llama este móvil
/// ante ella, con forma de dirección MAC: inventada, no la suya. Con [token], que da ella al emparejarse, va en vez de la contraseña.
VidaaCredentials vidaaCredentials(
  VidaaProfile profile, {
  required String device,
  required String brand,
  required DateTime time,
  String? token,
}) {
  final seconds = time.millisecondsSinceEpoch ~/ 1000;
  final client = '$device\$$brand\$${_md5('$_pattern\$$device').substring(0, 6)}_vidaacommon_001';
  if (profile == VidaaProfile.static) return (client: client, username: 'hisenseservice', password: token ?? 'multimqttservice');
  final username = '$brand\$${profile == VidaaProfile.remoteNow ? seconds : seconds ^ _mask}';
  if (token != null) return (client: client, username: username, password: token);
  final digit = '$seconds'.split('').map(int.parse).reduce((a, b) => a + b) % 10;
  final salt = _md5('$brand$digit${profile == VidaaProfile.modern ? _newSalt : _oldSalt}').substring(0, 6);
  return (client: client, username: username, password: _md5('$seconds\$$salt'));
}

String _md5(String text) =>
    MD5Digest().process(utf8.encode(text)).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
