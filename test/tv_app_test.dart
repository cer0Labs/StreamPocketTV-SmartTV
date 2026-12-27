import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lg_tv/fake_lg_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'person.dart';

void main() {
  late Directory folder;
  late HttpServer github;

  /// Lo que hay publicado: el nombre del fichero y su contenido.
  (String, Uint8List)? published;

  /// En las de LG, el fichero con su firma.
  (String, Uint8List)? proof;

  /// Lo que se le ha pedido.
  final asked = <String>[];

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('instalador');
    published = proof = null;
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
              if (proof case (final name, final bytes))
                {'name': name, 'browser_download_url': 'http://127.0.0.1:${github.port}/proof', 'size': bytes.length},
            ],
          }),
        );
      } else {
        request.response.add(request.uri.path == '/proof' ? proof!.$2 : release.$2);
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

  group('la de LG', () {
    Uint8List ipk(String version, {String id = TvAppSource.lgAppId}) => fakeIpk(id: id, version: version, padding: 3000);

    /// Un instalador que lleva [bundled], y la de Samsung, que dice de quién es la clave.
    Future<String?> found(Uint8List? bundled, {Uint8List? samsung, TvApp app = TvApp.lg}) async => (await TvAppSource(
      folder: folder,
      releases: Uri.parse('http://127.0.0.1:${github.port}/latest'),
      bundle: FakeBundle(samsung ?? tvPackage('0.1.0'), null, app == TvApp.lg ? bundled : null, app == TvApp.lgOld ? bundled : null),
    ).lg(app))?.version;

    /// Publica [bytes] como la versión [version], firmada con [key].
    void publish(String version, Uint8List bytes, {RsaKey? key, bool isSigned = true}) {
      published = ('StreamPocketTV-$version.ipk', bytes);
      proof = isSigned ? ('StreamPocketTV-$version.ipk.sig', (key ?? homeKey).signSha512(bytes)) : null;
    }

    test('una más nueva se descarga si la firmó la misma clave que la de Samsung, y se guarda', () async {
      publish('0.2.0', ipk('0.2.0'));
      expect(await found(ipk('0.1.0')), '0.2.0');
      published = proof = null;
      expect(await found(ipk('0.1.0')), '0.2.0');
      expect(await found(ipk('0.3.0')), '0.3.0');
    });

    test('la de las antiguas y la normal no se mezclan, ni al descargarlas ni al guardarlas', () async {
      publish('2018-0.2.0', ipk('0.2.0'));
      expect(await found(ipk('0.1.0')), '0.1.0');
      expect(await found(ipk('0.1.0'), app: TvApp.lgOld), '0.2.0');
      publish('0.3.0', ipk('0.3.0'));
      expect(await found(ipk('0.1.0'), app: TvApp.lgOld), '0.2.0');
      expect(await found(ipk('0.1.0')), '0.3.0');
    });

    test('no se fía de nada que no haya firmado quien hace la app', () async {
      final good = ipk('0.2.0');
      final touched = Uint8List.fromList(good)..[good.length - 5] ^= 1;
      for (final publishWrong in [
        () => publish('0.2.0', good, isSigned: false),
        () => publish('0.2.0', good, key: RsaKey.generate()),
        () => publish('0.2.0', ipk('0.2.0', id: 'com.otra.app')),
        () => publish('0.2.0', Uint8List(100)),
        // La firma es de la buena, pero alguien ha cambiado un byte.
        () {
          publish('0.2.0', good);
          published = ('StreamPocketTV-0.2.0.ipk', touched);
        },
        () {
          publish('0.2.0', good);
          proof = ('StreamPocketTV-0.2.0.ipk.sig', Uint8List(256));
        },
        // Una antigua, con su firma buena, que se hace pasar por nueva.
        () => publish('0.9.0', ipk('0.0.5')),
      ]) {
        publishWrong();
        expect(await found(ipk('0.1.0')), '0.1.0');
        expect(File('${folder.path}/StreamPocketTV.ipk').existsSync(), isFalse);
      }
      // Ni si alguien la deja en la carpeta de la app.
      File('${folder.path}/StreamPocketTV.ipk').writeAsBytesSync(touched);
      File('${folder.path}/StreamPocketTV.ipk.sig').writeAsBytesSync(homeKey.signSha512(good));
      published = proof = null;
      expect(await found(ipk('0.1.0')), '0.1.0');
    });

    test('si no hay con qué comparar la firma, usa la que trae; y si no trae ninguna, no hay', () async {
      publish('0.2.0', ipk('0.2.0'));
      expect(await found(ipk('0.1.0'), samsung: tvPackage('0.1.0', isSigned: false)), '0.1.0');
      expect(asked, isEmpty);
      expect(await found(null), isNull);
      expect(await found(Uint8List(100)), isNull);
      expect(await found(ipk('0.1.0', id: 'com.otra.app')), isNull);
    });
  });
}
