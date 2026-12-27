import 'dart:io';

import 'package:lg_tv/fake_lg_tv.dart';
import 'package:lg_tv/lg_tv.dart';
import 'package:test/test.dart';

/// Una tele de mentira. Se apaga al acabar el test.
Future<FakeLgTv> startTv({bool isOld = false, String version = '7.3.0', InternetAddress? address}) async {
  final tv = await FakeLgTv.start(isOld: isOld, version: version, address: address);
  addTearDown(tv.stop);
  return tv;
}

/// Una tele con el modo desarrollador y «Key Server» encendidos.
Future<FakeLgTv> readyTv({bool isOld = false}) async {
  final tv = await startTv(isOld: isOld);
  await tv.turnDeveloperOn();
  await tv.turnKeyServerOn();
  return tv;
}

/// Quien instala en [tv], con la clave que ella misma da.
Future<LgInstaller> installerFor(FakeLgTv tv, {Duration patience = const Duration(seconds: 5)}) async {
  final key = LgKey.open(await LgKey.fetch(tv.host, port: tv.keyPort), FakeLgTv.code)!;
  final installer = LgInstaller(tv.host, key, port: tv.shellPort, patience: patience);
  addTearDown(installer.close);
  return installer;
}

/// Que [work] falle hablando con la tele, por [problem].
Matcher failsWith(TvProblem problem) => throwsA(isA<TvException>().having((error) => error.problem, 'problem', problem));
