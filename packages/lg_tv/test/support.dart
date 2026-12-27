import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

/// Un paquete como los que hace la herramienta de LG, con [padding] bytes de más para que pese.
Uint8List ipk({String id = 'com.ejemplo.app', String version = '1.2.3', int padding = 0}) {
  final control = gzip.encode(_tar('control', utf8.encode('Package: $id\nVersion: $version\nSection: misc\n')));
  final data = List.generate(padding, (i) => i * 31 & 255);
  return Uint8List.fromList([
    ...ascii.encode('!<arch>\n'),
    ..._arFile('debian-binary', ascii.encode('2.0\n')),
    ..._arFile('control.tar.gz', control),
    ..._arFile('data.tar.gz', data),
  ]);
}

List<int> _arFile(String name, List<int> content) => [
  ...ascii.encode(
    '${name.padRight(16)}${'0'.padRight(12)}${'0'.padRight(6)}${'0'.padRight(6)}${'100644'.padRight(8)}${'${content.length}'.padRight(10)}`\n',
  ),
  ...content,
  if (content.length.isOdd) 10,
];

List<int> _tar(String name, List<int> content) {
  final head = Uint8List(512)
    ..setAll(0, ascii.encode(name))
    ..setAll(124, ascii.encode('${content.length.toRadixString(8).padLeft(11, '0')}\x00'));
  return [...head, ...content, ...Uint8List((512 - content.length % 512) % 512 + 1024)];
}

/// Que [work] falle hablando con la tele, por [problem].
Matcher failsWith(TvProblem problem) => throwsA(isA<TvException>().having((error) => error.problem, 'problem', problem));
