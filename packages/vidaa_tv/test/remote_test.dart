import 'dart:async';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vidaa_tv/fake_vidaa_tv.dart';
import 'package:vidaa_tv/vidaa_tv.dart';

import 'support.dart';

void main() {
  group('emparejarse', () {
    test('la tele enseña un número, y con él da el pase', () async {
      final tv = await startTv();
      final remote = await remoteFor(tv);
      final pass = await pairWith(tv, remote);
      expect(tv.paired, hasLength(1));
      // Entra a la primera: la tele ya dice que es de las nuevas.
      expect(tv.tries, [true]);
      final installer = await remote.enter(pass);
      addTearDown(installer.close);
      expect(await installer.has(app), isFalse);
    });

    test('un número que no es no vale, y hay que pedir otro', () async {
      final tv = await startTv();
      final remote = await remoteFor(tv);
      final pairing = await remote.askPin();
      addTearDown(pairing.close);
      expect(await pairing.confirm('0000'), isNull);
      expect(await pairing.confirm('cuatro'), isNull);
      // Ya no enseña ninguno: ni el bueno valdría.
      expect(tv.pin, isEmpty);
      expect(tv.paired, isEmpty);
      expect(await pairWith(tv, remote), isNotNull);
    });

    for (final (profile, protocol, brand) in [
      (VidaaProfile.static, 3285, 'his'),
      (VidaaProfile.middle, null, 'his'),
      (VidaaProfile.remoteNow, 3000, 'his'),
      (VidaaProfile.modern, null, 'tos'),
    ]) {
      test('encuentra la manera de entrar en una $brand ${profile.name}', () async {
        final tv = await startTv(profile: profile, protocol: protocol, brand: brand)
          ..clock = const Duration(minutes: -50);
        final remote = await remoteFor(tv);
        final pass = await pairWith(tv, remote);
        expect(tv.tries.where((isWelcome) => isWelcome), hasLength(1));
        tv.tries.clear();
        (await remote.enter(pass)).close();
        expect(tv.tries, [true]);
      });
    }

    test('las antiguas no dan claves: basta con el nombre', () async {
      final tv = await startTv(profile: VidaaProfile.static, protocol: null)
        ..givesTokens = false;
      final remote = await remoteFor(tv, patience: const Duration(milliseconds: 300));
      final pass = VidaaPass.parse((await pairWith(tv, remote)).toText())!;
      expect(pass.isNameEnough, isTrue);
      final installer = await remote.enter(pass);
      addTearDown(installer.close);
      expect(await installer.install(app), isTrue);
    });

    test('si no deja entrar de ninguna manera, se dice, y no se insiste', () async {
      final tv = await startTv()
        ..refusesAll = true;
      final remote = await remoteFor(tv);
      await expectLater(remote.askPin(), failsWith(TvProblem.rejected));
      expect(tv.tries, [false, false, false, false]);
    });

    test('las modernas solo hacen caso a quien se identifica como su app', () async {
      final tv = await startTv()
        ..needsIdentity = true;
      await expectLater((await remoteFor(tv)).askPin(), failsWith(TvProblem.rejected));
      await expectLater((await remoteFor(tv, identity: strangeIdentity)).askPin(), throwsA(isA<TvException>()));
      expect(await pairWith(tv, await remoteFor(tv, identity: fakeAppIdentity)), isNotNull);
    });

    test('con un certificado que no se entiende no se intenta', () async {
      final tv = await startTv();
      await expectLater(
        (await remoteFor(tv, identity: VidaaIdentity(File('pubspec.yaml').readAsBytesSync()))).askPin(),
        failsWith(TvProblem.refused),
      );
      expect(tv.tries, isEmpty);
    });
  });

  group('volver otro día', () {
    test('con el pase guardado se entra sin otro número', () async {
      final tv = await startTv();
      final remote = await remoteFor(tv);
      final pass = await pairWith(tv, remote);
      expect(VidaaPass.parse(pass.toText())!.toText(), pass.toText());
      final installer = await remote.enter(VidaaPass.parse(pass.toText())!);
      addTearDown(installer.close);
      expect(installer.pass.access, pass.access);
      expect(tv.pins, 1);
    });

    test('si la clave ha caducado, pide otra con la que tiene para eso', () async {
      final tv = await startTv();
      final remote = await remoteFor(tv);
      final pass = await pairWith(tv, remote);
      tv.expire();
      final installer = await remote.enter(pass);
      addTearDown(installer.close);
      expect(installer.pass.access, isNot(pass.access));
      // Y la nueva vale por sí sola.
      installer.close();
      (await remote.enter(installer.pass)).close();
    });

    test('si se ha olvidado del móvil, hay que emparejarse otra vez, con el mismo nombre', () async {
      final tv = await startTv();
      final remote = await remoteFor(tv);
      final pass = await pairWith(tv, remote);
      tv.forget();
      await expectLater(remote.enter(pass), failsWith(TvProblem.rejected));
      final again = await pairWith(tv, remote, known: pass);
      expect((again.device, again.client), (pass.device, pass.client));
    });

    test('lo guardado que no se entiende es como si no hubiera nada', () {
      for (final text in ['', '{}', '[]', 'no', '{"device":"a"}']) {
        expect(VidaaPass.parse(text), isNull, reason: text);
      }
    });
  });

  group('poner el icono', () {
    Future<VidaaInstaller> entered(FakeVidaaTv tv) async {
      final remote = await remoteFor(tv);
      final installer = await remote.enter(await pairWith(tv, remote));
      addTearDown(installer.close);
      return installer;
    }

    test('lo pone, dice que está y la abre', () async {
      final tv = await startTv();
      final installer = await entered(tv);
      expect(await installer.install(app), isTrue);
      expect(tv.apps, {app.id: app.address});
      expect(await installer.has(app), isTrue);
      await installer.launch(app);
      expect(tv.launched, [app.id]);
    });

    test('si ya lo tenía con otra dirección, la cambia', () async {
      final tv = await startTv();
      final installer = await entered(tv);
      tv.apps[app.id] = 'http://antigua.ejemplo/';
      expect((await installer.has(app), await installer.hasIcon(app.id)), (false, true));
      expect(await installer.install(app), isTrue);
      expect(tv.apps[app.id], app.address);
    });

    test('las hay que no dicen la dirección: vale con que esté', () async {
      final tv = await startTv()
        ..tellsAddresses = false;
      expect(await (await entered(tv)).install(app), isTrue);
    });

    test('recién encendida puede no hacer caso a la primera: se repite', () async {
      final tv = await startTv()
        ..deafTimes = 1;
      expect(await (await entered(tv)).install(app), isTrue);
    });

    test('si no lo pone, no se da por puesto', () async {
      final tv = await startTv()
        ..addsApps = false;
      expect(await (await entered(tv)).install(app), isFalse);
    });

    test('si se corta, se nota enseguida', () async {
      final tv = await startTv()
        ..addsApps = false;
      final installer = await entered(tv);
      final work = installer.install(app);
      Timer(const Duration(milliseconds: 50), tv.hangUp);
      await expectLater(work, failsWith(TvProblem.lost));
    });
  });

  test('si no hay nadie, se dice', () async {
    final tv = await startTv();
    final remote = await remoteFor(tv);
    await tv.stop();
    await expectLater(remote.askPin(), failsWith(TvProblem.unreachable));
  });

  test('si contesta otra cosa o no contesta, no se queda esperando', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((socket) => socket.write('hola'));
    final remote = VidaaRemote(
      VidaaInfo(host: '127.0.0.1', id: 'x'),
      port: server.port,
      patience: const Duration(milliseconds: 300),
    );
    await expectLater(remote.askPin(), throwsA(isA<TvException>()));
  });
}
