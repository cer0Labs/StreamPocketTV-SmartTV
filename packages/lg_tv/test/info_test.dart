import 'dart:io';

import 'package:lg_tv/fake_lg_tv.dart';
import 'package:lg_tv/lg_tv.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('lo que dice de sí misma', () {
    test('sin pedirle permiso, por el puerto seguro', () async {
      final tv = await startTv();
      final info = (await LgInfo.read(tv.host, ports: tv.ports))!;
      expect((info.name, info.model, info.version, info.webOs), ('Tele del salón', '43UQ75006LF', '7.3.0', 22));
      expect(info.id, isNotEmpty);
    });

    test('si no quiere decir el modelo, se sigue sin él', () async {
      final tv = await startTv();
      tv.tellsModel = false;
      final info = (await LgInfo.read(tv.host, ports: tv.ports))!;
      expect((info.name, info.model), ('Tele del salón', ''));
    });

    test('por el puerto de siempre, si el seguro no está', () async {
      final tv = await startTv();
      final closed = await ServerSocket.bind(tv.host, 0);
      final free = closed.port;
      await closed.close();
      expect((await LgInfo.read(tv.host, ports: (secure: free, plain: tv.ports.plain)))?.name, 'Tele del salón');
    });

    test('el año del sistema y el paquete que le va salen de su versión', () {
      LgInfo? tv(String? version) => LgInfo.parse('h', {
        'type': 'hello',
        'payload': {'deviceUUID': 'x', 'deviceOSReleaseVersion': ?version},
      });
      expect(
        [
          for (final version in ['7.0.0', '8.1', '10.0.0', '11.2.0']) tv(version)!.webOs,
        ],
        [22, 23, 25, 26],
      );
      final kinds = {
        for (final version in ['3.9.0', '4.4.0', '4.10.0', '5.5.0', '6.3.0', '7.0.0', '11.2.0', null]) version: tv(version)!,
      };
      expect(
        [
          for (final each in kinds.entries)
            if (each.value.isTooOld) each.key,
        ],
        ['3.9.0'],
      );
      // La que no lo dice lleva el de las antiguas, que funciona en todas.
      expect(
        [
          for (final each in kinds.entries)
            if (!each.value.isTooOld && each.value.isOld) each.key,
        ],
        ['4.4.0', '4.10.0', '5.5.0', '6.3.0', null],
      );
      expect((tv('6.3.0')!.webOs, tv(null)!.webOs), (null, null));
    });

    test('lo que no es una LG no lo parece', () {
      for (final answer in [
        null,
        'hola',
        <Object?>[],
        <String, Object?>{},
        {'type': 'hello'},
        {'type': 'hello', 'payload': <String, Object?>{}},
        {
          'type': 'error',
          'payload': {'deviceUUID': 'x'},
        },
      ]) {
        expect(LgInfo.parse('h', answer), isNull, reason: '$answer');
      }
    });
  });

  test('la encuentra en la red de casa y no se confunde con lo demás', () async {
    final tv = await startTv(address: InternetAddress('127.0.0.9'));
    final router = await HttpServer.bind('127.0.0.5', tv.ports.secure);
    addTearDown(() => router.close(force: true));
    router.listen((request) {
      request.response.write('<html>Router</html>');
      request.response.close().ignore();
    });
    final found = await findLgTvs([const LocalNetwork('127.0.0.1', prefix: 28)], ports: tv.ports).toList();
    expect(found.map((tv) => tv.host), ['127.0.0.9']);
  });

  group('qué le falta', () {
    Future<LgSetup> setup(FakeLgTv tv, {bool hasKey = false}) =>
        readLgSetup(tv.host, hasKey: hasKey, ports: tv.ports, shell: tv.shellPort, key: tv.keyPort);

    test('paso a paso, hasta que está lista', () async {
      final tv = await startTv();
      expect(await setup(tv), LgSetup.developerOff);
      await tv.turnDeveloperOn();
      expect(await setup(tv), LgSetup.keyServerOff);
      await tv.turnKeyServerOn();
      expect(await setup(tv), LgSetup.ready);
    });
    test('mientras se enciende no está, aunque su dirección siga ahí', () async {
      final tv = await startTv();
      tv.isOnline = false;
      expect(await setup(tv), LgSetup.away);
      await tv.flipDeveloperMode();
      expect(await setup(tv), LgSetup.keyServerOff);
    });

    test('con la clave de otra vez no hace falta «Key Server»', () async {
      final tv = await startTv();
      await tv.turnDeveloperOn();
      expect(await setup(tv, hasKey: true), LgSetup.ready);
    });

    test('cuando se acaba el plazo, vuelve al principio aunque se tenga la clave', () async {
      final tv = await readyTv();
      await tv.expire();
      expect(await setup(tv, hasKey: true), LgSetup.developerOff);
    });
  });
}
