import 'dart:io';

import 'package:test/test.dart';
import 'package:vidaa_tv/vidaa_tv.dart';

import 'support.dart';

void main() {
  test('dice cómo se llama, su modelo, su marca y qué hora tiene', () async {
    final tv = await startTv(brand: 'tos')
      ..clock = const Duration(hours: 3);
    final info = await VidaaInfo.read(tv.host, ports: tv.ports);
    expect((info.name, info.model, info.brand, info.protocol), ('Tele del salón', '55U7KQ', 'tos', 3290));
    expect(info.id, startsWith('uuid:'));
    expect(info.clock.inMinutes, closeTo(180, 1));
  });

  test('de la que no cuenta nada se sabe al menos dónde está', () async {
    final tv = await startTv()
      ..isTalkative = false;
    final info = await VidaaInfo.read(tv.host, ports: tv.ports);
    expect((info.host, info.name, info.brand, info.protocol), (tv.host, '', 'his', null));
    expect(info.id, isNotEmpty);
  });

  test('la ficha de otro aparato no vale, y una rara no confunde', () {
    expect(VidaaInfo.parse('h', '<root><friendlyName>Altavoz</friendlyName><UDN>uuid:1</UDN></root>'), isNull);
    expect(VidaaInfo.parse('h', ''), isNull);
    final odd = VidaaInfo.parse(
      'h',
      '<friendlyName>Salón &amp; cocina</friendlyName><modelName>Renderer</modelName>'
          '<modelDescription>vidaa_support=1\r\nbrand=HIS \$; rm\ntransport_protocol=nuevo</modelDescription>',
    )!;
    expect((odd.name, odd.model, odd.brand, odd.protocol, odd.id), ('Salón & cocina', '', 'his', null, 'vidaa:h'));
  });

  test('la encuentra en la red de casa y no se confunde con lo demás', () async {
    final tv = await startTv(address: InternetAddress('127.0.0.9'));
    final found = await findVidaaTvs([const LocalNetwork('127.0.0.1', prefix: 28)], ports: tv.ports).toList();
    expect(found.map((tv) => tv.host), ['127.0.0.9']);
  });

  test('una dirección que la tele no podría abrir no vale', () {
    for (final good in ['http://192.0.2.7:8080/', 'https://app.ejemplo/tele/?a=1']) {
      expect(VidaaApp.canOpen(good), isTrue, reason: good);
    }
    for (final bad in [
      '',
      'app.ejemplo',
      'ftp://app.ejemplo',
      'http://localhost:8080',
      'http://127.0.0.1/',
      'https://u:clave@app.ejemplo/',
      'http://',
    ]) {
      expect(VidaaApp.canOpen(bad), isFalse, reason: bad);
    }
    expect(
      VidaaApp.parse({'id': 'a', 'name': 'b', 'address': 'http://x.ejemplo', 'icon': 'http://x.ejemplo/i.png', 'version': '1'})?.id,
      'a',
    );
    expect(
      VidaaApp.parse({'id': 'a', 'name': 'b', 'address': 'http://localhost', 'icon': 'http://x.ejemplo/i.png', 'version': '1'}),
      isNull,
    );
    expect(VidaaApp.parse(null), isNull);
  });
}
