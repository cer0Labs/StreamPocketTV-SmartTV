import 'dart:io';

import 'package:samsung_tv/fake_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:test/test.dart';

void main() {
  test('encuentra las teles Samsung y no se confunde con lo demás', () async {
    final tv = await FakeTv.start(address: InternetAddress('127.0.0.9'));
    addTearDown(tv.stop);
    final router = await HttpServer.bind('127.0.0.5', tv.infoPort);
    addTearDown(() => router.close(force: true));
    router.listen((request) {
      request.response.write('<html>Router</html>');
      request.response.close().ignore();
    });

    final found = await findTvs([const LocalNetwork('127.0.0.1', prefix: 28)], port: tv.infoPort).toList();
    expect(found.map((tv) => tv.host), ['127.0.0.9']);
  });

  test('se puede dejar a medias', () async {
    final tv = await FakeTv.start(address: InternetAddress('127.0.0.9'));
    addTearDown(tv.stop);
    final first = await findTvs([const LocalNetwork('127.0.0.1', prefix: 28)], port: tv.infoPort).first;
    expect(first.host, '127.0.0.9');
  });
}
