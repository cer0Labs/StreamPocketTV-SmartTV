import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'person.dart';

void main() {
  late Directory folder;
  late HttpServer github;

  /// Lo que hay publicado: el nombre del fichero y su contenido.
  (String, Uint8List)? published;

  /// Lo que se le ha pedido.
  final asked = <String>[];

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('instalador');
    published = null;
    asked.clear();
    github = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    github.listen((request) {
      asked.add(request.uri.path);
      final release = published;
      if (release == null || request.headers.value(HttpHeaders.userAgentHeader) == null) {
        request.response.statusCode = HttpStatus.notFound;
      } else if (request.uri.path == '/latest') {
        request.response.write(
          jsonEncode({
            'assets': [
              {'name': 'instalador.apk', 'browser_download_url': 'http://localhost/x', 'size': 1},
              {'name': release.$1, 'browser_download_url': 'http://127.0.0.1:${github.port}/file', 'size': release.$2.length},
            ],
          }),
        );
      } else {
        request.response.add(release.$2);
      }
      request.response.close().ignore();
    });
  });

  tearDown(() async {
    await github.close(force: true);
    folder.deleteSync(recursive: true);
  });

  TvAppSource source(Uint8List? bundled, [Uint8List? oldBundled]) =>
      TvAppSource(folder: folder, releases: Uri.parse('http://127.0.0.1:${github.port}/latest'), bundle: FakeBundle(bundled, oldBundled));

  test('sin nada publicado, usa la que trae el instalador', () async {
    expect((await source(tvPackage('0.1.0')).latest(TvApp.current))?.version, '0.1.0');
    expect(await source(null).latest(TvApp.current), isNull);
  });

  test('si hay una más nueva, la descarga y la guarda para cuando no haya internet', () async {
    published = ('StreamPocketTV-0.2.0.wgt', tvPackage('0.2.0'));
    expect((await source(tvPackage('0.1.0')).latest(TvApp.current))?.version, '0.2.0');
    published = null;
    expect((await source(tvPackage('0.1.0')).latest(TvApp.current))?.version, '0.2.0');
    // Un instalador nuevo puede traer una más nueva que la guardada.
    expect((await source(tvPackage('0.3.0')).latest(TvApp.current))?.version, '0.3.0');
  });

  test('el de las teles antiguas es otro fichero: ni se mezclan ni se pisan', () async {
    TvAppSource both() => source(tvPackage('0.1.0'), tvPackage('0.1.0', tizen: '3.0'));
    Future<(String?, String?)> found(TvApp app) async {
      final package = await both().latest(app);
      return (package?.version, package?.requiredTizen);
    }

    published = ('StreamPocketTV-0.2.0.wgt', tvPackage('0.2.0'));
    expect(await found(TvApp.current), ('0.2.0', '6.5'));
    expect(await found(TvApp.old), ('0.1.0', '3.0'));
    published = ('StreamPocketTV-2017-0.3.0.wgt', tvPackage('0.3.0', tizen: '3.0'));
    expect(await found(TvApp.old), ('0.3.0', '3.0'));
    expect(await found(TvApp.current), ('0.2.0', '6.5'));
  });

  test('a cada tele, el suyo: cuenta la versión de Tizen y, si no se sabe, el año', () {
    expect([2017, 2021, 2022, 2026, null].map((year) => TvApp.forTv(year: year)), [
      TvApp.old,
      TvApp.old,
      TvApp.current,
      TvApp.current,
      TvApp.current,
    ]);
    expect(['3.0', '5.5', '6.0', '6.5', '10.0'].map((tizen) => TvApp.forTv(year: 2020, tizen: tizen)), [
      TvApp.old,
      TvApp.old,
      TvApp.old,
      TvApp.current,
      TvApp.current,
    ]);
  });

  test('no se fía de una descarga que no ha firmado quien hace la app', () async {
    for (final wrong in [
      tvPackage('0.2.0', isSigned: false),
      tvPackage('0.2.0', key: RsaKey.generate()),
      tvPackage('0.2.0', id: 'Otra.App'),
      utf8.encode('esto no es un paquete'),
    ]) {
      published = ('StreamPocketTV-0.2.0.wgt', wrong);
      expect((await source(tvPackage('0.1.0')).latest(TvApp.current))?.version, '0.1.0');
      // Tampoco si alguien la deja en la carpeta de la app.
      published = null;
      File('${folder.path}/StreamPocketTV.wgt').writeAsBytesSync(wrong);
      expect((await source(tvPackage('0.1.0')).latest(TvApp.current))?.version, '0.1.0');
    }
    // Y si la que trae no está firmada, no hay con qué comparar: no se descarga nada.
    published = ('StreamPocketTV-0.2.0.wgt', tvPackage('0.2.0'));
    expect((await source(tvPackage('0.1.0', isSigned: false)).latest(TvApp.current))?.version, '0.1.0');
  });

  test('una más vieja ni se descarga', () async {
    published = ('StreamPocketTV-0.0.9.wgt', tvPackage('0.0.9'));
    expect((await source(tvPackage('0.1.0')).latest(TvApp.current))?.version, '0.1.0');
    expect(asked, ['/latest']);
  });
}
