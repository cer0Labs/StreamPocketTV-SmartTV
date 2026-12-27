import 'dart:io';

import 'package:lg_tv/fake_lg_tv.dart';
import 'package:lg_tv/lg_tv.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  test('la clave de la tele se abre con su código, y solo con él', () async {
    final tv = await readyTv();
    final pem = await LgKey.fetch(tv.host, port: tv.keyPort);
    expect(LgKey.open(pem, FakeLgTv.code)?.code, FakeLgTv.code);
    // Distingue mayúsculas: es lo primero en lo que se equivocará la gente.
    for (final wrong in [FakeLgTv.code.toLowerCase(), FakeLgTv.code.toUpperCase(), '', 'ZZZZZZ', '${FakeLgTv.code} ']) {
      expect(LgKey.open(pem, wrong), isNull, reason: '«$wrong»');
    }
  });

  test('ningún código malo pasa por bueno', () async {
    final tv = await readyTv();
    final pem = await LgKey.fetch(tv.host, port: tv.keyPort);
    // De cada 256 códigos malos, alguno deja un final que parece correcto: por eso no basta con mirar que se descifre.
    for (var i = 0; i < 2000; i++) {
      expect(LgKey.open(pem, 'X${'$i'.padLeft(5, '0')}'), isNull, reason: '$i');
    }
  });

  test('lo que no es una clave no se abre', () {
    for (final text in ['', 'hola', '-----BEGIN RSA PRIVATE KEY-----\nxx\n-----END RSA PRIVATE KEY-----']) {
      expect(LgKey.open(text, 'A1b2C3'), isNull);
    }
  });

  test('sin «Key Server» encendido, la tele está pero no la da', () async {
    final tv = await startTv();
    await expectLater(LgKey.fetch(tv.host, port: tv.keyPort), failsWith(TvProblem.notListening));
  });

  test('si contesta otra cosa, no se toma por una clave', () async {
    final other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => other.close(force: true));
    var answer = '<html>Hola</html>';
    other.listen((request) {
      request.response.write(answer);
      request.response.close().ignore();
    });
    await expectLater(LgKey.fetch('127.0.0.1', port: other.port), failsWith(TvProblem.refused));
    answer = 'x' * 100000;
    await expectLater(LgKey.fetch('127.0.0.1', port: other.port), failsWith(TvProblem.refused));
  });
}
