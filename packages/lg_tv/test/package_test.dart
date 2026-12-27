import 'dart:typed_data';

import 'package:lg_tv/fake_lg_tv.dart';
import 'package:lg_tv/lg_tv.dart';
import 'package:test/test.dart';

void main() {
  test('lee el identificador y la versión', () {
    final package = LgPackage.read(fakeIpk(id: 'com.ejemplo.app-2', version: '10.0.1', padding: 501));
    expect((package.appId, package.version), ('com.ejemplo.app-2', '10.0.1'));
  });

  test('lo que no es un paquete, o está cortado, falla siempre de la misma manera', () {
    final good = fakeIpk(padding: 300);
    for (final bytes in [
      Uint8List(0),
      Uint8List(500),
      Uint8List.fromList('PK\x03\x04'.codeUnits),
      for (var i = 1; i < good.length - 1; i += 7) good.sublist(0, i),
    ]) {
      expect(() => LgPackage.read(bytes), throwsFormatException, reason: '${bytes.length}');
    }
  });

  test('un identificador que no es de una app no llega a la tele', () {
    for (final id in ["com.x'; rm -rf /", 'com.x y', r'com.$(reboot)', 'Com.Mayus', '-x', '']) {
      expect(() => LgPackage.read(fakeIpk(id: id)), throwsFormatException, reason: id);
    }
  });
}
