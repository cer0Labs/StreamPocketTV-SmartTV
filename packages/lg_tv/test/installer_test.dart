import 'package:lg_tv/fake_lg_tv.dart';
import 'package:lg_tv/lg_tv.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final package = LgPackage.read(fakeIpk(padding: 700000));

  for (final isOld in [false, true]) {
    test('instala, abre y no deja restos en una tele ${isOld ? 'que solo sabe el cifrado de hace años' : 'de ahora'}', () async {
      final tv = await readyTv(isOld: isOld);
      final installer = await installerFor(tv);
      expect(await installer.installedVersion(package.appId), isNull);

      final progress = <double>[];
      final report = await installer.install(package, onProgress: progress.add);

      expect(report.isDone, isTrue, reason: '$report');
      expect(progress.length, greaterThan(5));
      expect(progress, orderedEquals([...progress]..sort()));
      expect(progress.last, 1);
      expect(await installer.installedVersion(package.appId), '1.2.3');
      expect(tv.files, isEmpty);
      await installer.launch(package.appId);
      expect(tv.launched, [package.appId]);
    });
  }

  test('la actualiza y la quita', () async {
    final tv = await readyTv();
    final installer = await installerFor(tv);
    await installer.install(package);
    await installer.install(LgPackage.read(fakeIpk(version: '1.3.0')));
    expect(await installer.installedVersion(package.appId), '1.3.0');
    expect(await installer.remove(package.appId), isTrue);
    expect(tv.apps, isEmpty);
  });

  test('con la clave guardada, otro día no hace falta «Key Server»', () async {
    final tv = await readyTv();
    final first = await installerFor(tv);
    await tv.turnKeyServerOff();
    final saved = LgKey.open(first.key.pem, first.key.code)!;
    final later = LgInstaller(tv.host, saved, port: tv.shellPort);
    addTearDown(later.close);
    expect((await later.install(package)).isDone, isTrue);
  });

  test('si la tele dice que no, se sabe por qué, y no se da por hecho', () async {
    final tv = await readyTv();
    tv.refusal = 'sin sitio';
    final installer = await installerFor(tv);
    final progress = <double>[];
    final report = await installer.install(package, onProgress: progress.add);
    expect((report.isDone, report.reason), (false, 'sin sitio'));
    expect(progress.last, lessThan(1));
    expect(tv.files, isEmpty);
  });

  test('si se corta al copiar, o llega a medias, lo repite', () async {
    final tv = await readyTv();
    tv.cuts = 1;
    tv.losses = 1;
    expect((await (await installerFor(tv)).install(package)).isDone, isTrue);
    expect(tv.apps[package.appId], '1.2.3');
  });

  test('si se corta siempre, acaba diciéndolo', () async {
    final tv = await readyTv();
    tv.cuts = 99;
    await expectLater((await installerFor(tv)).install(package), failsWith(TvProblem.lost));
    expect(tv.apps, isEmpty);
  });

  test('instalar no se repite nunca: a medias, no se sabe qué ha hecho', () async {
    final tv = await readyTv();
    tv.hangs = true;
    final installer = await installerFor(tv);
    final work = installer.install(package);
    final failure = expectLater(work, failsWith(TvProblem.lost));
    while (!tv.orders.any((order) => order.contains('dev/install'))) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await tv.expire();
    await failure;
    expect(tv.orders.where((order) => order.contains('dev/install')), hasLength(1));
  });

  group('cuando no deja entrar, dice por qué', () {
    test('la clave ya no vale', () async {
      final tv = await readyTv();
      final installer = await installerFor(tv);
      tv.forgetKey();
      await expectLater(installer.check(), failsWith(TvProblem.rejected));
    });

    test('se ha acabado el plazo', () async {
      final tv = await readyTv();
      final installer = await installerFor(tv);
      await installer.install(package);
      await tv.expire();
      installer.close();
      await expectLater(installer.check(), failsWith(TvProblem.notListening));
      expect(tv.apps, isEmpty);
    });
  });

  test('un identificador raro no llega a la tele', () async {
    final tv = await readyTv();
    final installer = await installerFor(tv);
    for (final id in ["x'; reboot", 'x y']) {
      expect(() => installer.launch(id), throwsArgumentError);
      await expectLater(installer.remove(id), throwsArgumentError);
    }
    expect(tv.orders, isEmpty);
  });
}
