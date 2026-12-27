/// Le dice al instalador dónde está la app para las teles con VIDAA (Hisense y otras), para compilarlo con ese dato dentro:
///
///     dart run tool/bring_vidaa.dart <dirección de la app> [--icon dirección] [--version 1] [--identity fichero.pem]
///
/// En esas teles no se instala un paquete: se pone un icono que abre una página web. La página tiene que estar publicada, y no en `localhost`,
/// que para la tele es ella misma. Para probar en casa vale la dirección de este PC.
///
/// Se pone al día sola. Solo hay que subir `--version` si cambia la dirección o el icono: así los móviles que ya la pusieron lo vuelven a poner.
///
/// Con `--identity`, un certificado y su clave, en PEM, con los que el móvil se identifica ante la tele. Las modernas solo hacen caso al de la app
/// de VIDAA, que es suyo: por eso ni está aquí ni se explica cómo conseguirlo (docs/teles-vidaa.md). Sin él, el instalador solo entra en las
/// antiguas. Cualquiera que tenga el APK podría sacarlo.
library;

import 'dart:convert';
import 'dart:io';

import 'package:vidaa_tv/vidaa_tv.dart';

import 'keys.dart';

/// El logotipo que ya está publicado en este repositorio.
const _icon = 'https://raw.githubusercontent.com/cer0Labs/StreamPocketTV-SmartTV/main/assets/images/logo.png';

void main(List<String> arguments) {
  String? option(String name) {
    final at = arguments.indexOf('--$name');
    if (at < 0) return null;
    if (at + 1 >= arguments.length) stop('Falta lo que va detrás de --$name');
    return arguments[at + 1];
  }

  final address = arguments.firstOrNull;
  if (address == null || address.startsWith('--')) stop('Di dónde está la app: dart run tool/bring_vidaa.dart http://…');
  final json = {
    'id': 'streampockettv',
    'name': 'StreamPocketTV',
    'address': address,
    'icon': option('icon') ?? _icon,
    'version': option('version') ?? '1',
  };
  if (VidaaApp.parse(json) == null) {
    stop('La tele no podría abrir esas direcciones: tienen que empezar por http:// o https:// y no ser de este mismo PC');
  }
  final identity = option('identity');
  if (identity != null) {
    final bytes = File(identity).readAsBytesSync();
    try {
      SecurityContext(withTrustedRoots: false)
        ..useCertificateChainBytes(bytes)
        ..usePrivateKeyBytes(bytes);
    } on TlsException {
      stop('$identity tiene que llevar un certificado y su clave, sin contraseña y en PEM');
    }
    File('assets/tv/vidaa.pem').writeAsBytesSync(bytes);
  }
  File('assets/tv/vidaa.json').writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(json)}\n');
  stdout
    ..writeln('El icono abrirá $address')
    ..writeln(
      File('assets/tv/vidaa.pem').existsSync()
          ? 'Lleva con qué identificarse ante las teles modernas.'
          : 'SIN IDENTIFICACIÓN: solo entrará en las teles antiguas.',
    );
}
