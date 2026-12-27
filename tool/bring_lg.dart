/// Trae la app de la tele LG para compilar el instalador con ella dentro, y la firma:
///
///     dart run tool/bring_lg.dart [carpeta] [--keys carpeta]
///
/// Son dos paquetes, el normal y el de las teles de 2018 a 2021. Sin carpeta, los coge del proyecto de al lado, que los hace con `npm run package` y
/// `npm run antiguas:package`: los de la versión que diga su `package.json`.
///
/// LG no pide ninguna firma. Se hace para el instalador: así sabe que una versión que se descargue de GitHub es nuestra. Va en un fichero aparte,
/// con el mismo nombre y `.sig` detrás, y es de la misma clave que firma la de Samsung (`author.key.pem`, ver `bring_app.dart`). Hay que haber traído antes
/// esa, porque es con la que compara. Sin la clave se puede compilar igual, pero esa versión no se podrá publicar.
library;

import 'dart:convert';
import 'dart:io';

import 'package:lg_tv/lg_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';

import 'keys.dart';

const _appId = 'com.lab0126.streampockettv';
const _project = '../StreamPocketTV-webOS';

void main(List<String> arguments) {
  final from = pathsIn(arguments).firstOrNull ?? '$_project/build';
  final name = '${_appId}_${_version()}_all.ipk';
  final packages = [
    for (final (to, path, script) in [
      ('StreamPocketTV.ipk', '$from/$name', 'package'),
      ('StreamPocketTV-2018.ipk', '$from/antiguas/$name', 'antiguas:package'),
    ])
      (name: to, package: _read(File(path), script)),
  ];
  final keys = keysFolder(arguments);
  final key = keys.existsSync() ? _author(keys) : null;
  for (final (:name, :package) in packages) {
    File('assets/tv/$name').writeAsBytesSync(package.bytes);
    stdout.writeln('$name: versión ${package.version} (${package.bytes.length ~/ 1024} KB).');
    final signature = File('assets/tv/$name.sig');
    if (key != null) {
      signature.writeAsBytesSync(key.signSha512(package.bytes));
    } else if (signature.existsSync()) {
      // La de otra versión no valdría para esta.
      signature.deleteSync();
    }
  }
  stdout.writeln(key == null ? 'SIN FIRMAR: no están las claves. Vale para compilar, pero no para publicarlas.' : 'Van firmadas.');
}

LgPackage _read(File from, String script) {
  if (!from.existsSync()) stop('No está ${from.path}. Hazlo antes con «npm run $script» en StreamPocketTV-webOS.');
  final package = LgPackage.read(from.readAsBytesSync());
  if (package.appId != _appId) stop('Es otra app: ${package.appId}');
  if (package.version != _version()) stop('${from.path} es la versión ${package.version}, y tenía que ser la ${_version()}');
  return package;
}

/// La clave de autor, si es la misma que firmó la de Samsung que hay aquí: con esa compara el instalador.
RsaKey _author(Directory keys) {
  final key = readKey(keys, 'author');
  final samsung = File('assets/tv/StreamPocketTV.wgt');
  final author = samsung.existsSync() ? authorOf(samsung.readAsBytesSync()) : null;
  if (author == null || sha256Of(author) != sha256Of(key.publicKeyInfo)) {
    stop('La de Samsung que hay en assets/tv no la ha firmado esta clave: tráela antes con «dart run tool/bring_app.dart».');
  }
  return key;
}

String _version() {
  final file = File('$_project/package.json');
  if (!file.existsSync()) stop('No está $_project. Di qué fichero es.');
  return (jsonDecode(file.readAsStringSync()) as Map<String, Object?>)['version']! as String;
}
