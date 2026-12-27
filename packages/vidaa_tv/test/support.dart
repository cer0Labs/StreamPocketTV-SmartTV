import 'dart:io';

import 'package:test/test.dart';
import 'package:vidaa_tv/fake_vidaa_tv.dart';
import 'package:vidaa_tv/vidaa_tv.dart';

/// La app que se pone.
const app = VidaaApp(
  id: 'streampockettv',
  name: 'StreamPocketTV',
  address: 'http://app.ejemplo/tele/',
  icon: 'http://app.ejemplo/icono.png',
  version: '1',
);

/// Una tele de mentira. Se apaga al acabar el test.
Future<FakeVidaaTv> startTv({
  String brand = 'his',
  int? protocol = 3290,
  VidaaProfile profile = VidaaProfile.modern,
  InternetAddress? address,
}) async {
  final tv = await FakeVidaaTv.start(brand: brand, protocol: protocol, profile: profile, address: address);
  addTearDown(tv.stop);
  return tv;
}

/// Quien habla con [tv], con lo que ella cuenta de sí misma.
Future<VidaaRemote> remoteFor(FakeVidaaTv tv, {VidaaIdentity? identity, Duration patience = const Duration(milliseconds: 700)}) async =>
    VidaaRemote(
      await VidaaInfo.read(tv.host, ports: tv.ports),
      identity: identity,
      port: tv.ports.control,
      patience: patience,
      pause: const Duration(milliseconds: 20),
    );

/// Se empareja con [tv], mirando el número en su pantalla.
Future<VidaaPass> pairWith(FakeVidaaTv tv, VidaaRemote remote, {VidaaPass? known}) async {
  final pairing = await remote.askPin(known: known);
  addTearDown(pairing.close);
  return (await pairing.confirm(tv.pin))!;
}

/// Que [work] falle hablando con la tele, por [problem].
Matcher failsWith(TvProblem problem) => throwsA(isA<TvException>().having((error) => error.problem, 'problem', problem));
