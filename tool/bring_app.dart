/// Trae la app de la tele para compilar el instalador con ella dentro, y la firma para las teles de 2017 a 2022:
///
///     dart run tool/bring_app.dart [carpeta] [--keys carpeta]
///
/// Son dos paquetes, el normal y el de las teles de 2017 a 2021. Sin carpeta, los coge del proyecto de al lado, que los hace con
/// `npm run wgt` y `npm run antiguas:wgt`. Sin la de las claves, las busca en `tizen`, junto a la
/// clave de Android que dice `android/key.properties`. Son cuatro ficheros que no están en el repositorio: `author.key.pem`,
/// `author.chain.pem`, `distributor.key.pem` y `distributor.chain.pem` (en README.md se explica de dónde salen).
///
/// Las teles de 2023 en adelante no admiten esa firma: para ellas firma el móvil, con la cuenta de Samsung del usuario. Sin las
/// claves se puede compilar igual, pero entonces harán falta esa cuenta y esa firma también en las demás.
library;

import 'dart:io';

import 'package:samsung_tv/samsung_tv.dart';
import 'package:samsung_tv/src/der.dart';
import 'package:samsung_tv/src/signature.dart';
import 'package:samsung_tv/src/x509.dart';

const _appId = 'StrmPocket.StreamPocketTV';

void main(List<String> arguments) {
  final at = arguments.indexOf('--keys');
  final keys = Directory(at >= 0 ? arguments[at + 1] : _defaultKeys());
  final paths = [
    for (final (index, argument) in arguments.indexed)
      if (index != at && index != at + 1 || at < 0) argument,
  ];
  final from = paths.firstOrNull ?? '../StreamPocketTV-tizen/build/sin-firmar';
  final packages = [
    for (final (name, script) in const [('StreamPocketTV.wgt', 'wgt'), ('StreamPocketTV-2017.wgt', 'antiguas:wgt')])
      (name: name, package: _bring(File('$from/$name'), script, keys)),
  ];
  if (packages.map((each) => each.package.version).toSet().length > 1) _stop('Los dos paquetes tienen que ser de la misma versión');
  if (compareVersions(packages.last.package.requiredTizen, '3.0') > 0) _stop('El de las teles antiguas pide una tele más nueva');
  for (final (:name, :package) in packages) {
    File('assets/tv/$name').writeAsBytesSync(package.bytes);
    stdout.writeln('$name: versión ${package.version}, desde Tizen ${package.requiredTizen} (${package.bytes.length ~/ 1024} KB).');
  }
  stdout.writeln(
    keys.existsSync()
        ? 'Van firmados para las teles de 2017 a 2022.'
        : 'SIN FIRMAR: no están las claves. Todas las teles pedirán una cuenta de Samsung.',
  );
}

TvPackage _bring(File from, String script, Directory keys) {
  if (!from.existsSync()) _stop('No está ${from.path}. Hazlo antes con «npm run $script» en StreamPocketTV-tizen.');
  final package = TvPackage.read(from.readAsBytesSync());
  if (package.appId != _appId) _stop('Es otra app: ${package.appId}');
  if (!keys.existsSync()) return package;
  return TvPackage.read(
    signPackage(package.bytes, SigningProfile(author: _signer(keys, 'author'), distributor: _signer(keys, 'distributor'))),
  );
}

String _defaultKeys() {
  final properties = File('android/key.properties');
  if (!properties.existsSync()) return '';
  final store = RegExp(r'^storeFile=(.+)$', multiLine: true).firstMatch(properties.readAsStringSync())?.group(1)?.trim();
  return store == null ? '' : '${File(store).parent.path}/tizen';
}

Signer509 _signer(Directory keys, String name) {
  final key =
      decodePem(File('${keys.path}/$name.key.pem').readAsStringSync(), 'RSA PRIVATE KEY') ?? _stop('$name.key.pem no es una clave RSA');
  final chain = Certificate.parseAll(File('${keys.path}/$name.chain.pem').readAsStringSync());
  final signer = Signer509(RsaKey.fromDer(key), chain);
  if (chain.length != 2 || !sameBytes(chain.first.publicKeyInfo, signer.key.publicKeyInfo) || !chain.first.isIssuedBy(chain.last)) {
    _stop('$name.chain.pem tiene que llevar el certificado de esa clave y el de quien lo emite, en ese orden');
  }
  // La tele comprueba la firma con la fecha de hoy si el certificado vale hoy, y si no, con la mitad de su vida. Uno que acabara
  // después que quien lo emite dejaría de valer en cuanto caducara el emisor. El público del distribuidor no importa: ya caducó.
  final [own, issuer] = chain;
  if (name == 'author' && (own.validFrom.isBefore(issuer.validFrom) || own.validUntil.isAfter(issuer.validUntil))) {
    _stop('El certificado de autor solo puede valer mientras valga el de quien lo emite (docs/teles-samsung.md, «Firmar»)');
  }
  return signer;
}

Never _stop(String message) {
  stderr.writeln(message);
  exit(1);
}
