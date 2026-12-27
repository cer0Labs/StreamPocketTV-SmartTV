import 'package:test/test.dart';
import 'package:tv_core/tv_core.dart';

void main() {
  group('las direcciones que se prueban', () {
    test('empiezan por las de al lado y no se dejan ninguna', () {
      final neighbours = const LocalNetwork('192.168.1.34').neighbours.toList();
      expect(neighbours.take(4), ['192.168.1.35', '192.168.1.33', '192.168.1.36', '192.168.1.32']);
      expect(neighbours.length, 253);
      expect(neighbours.toSet().length, 253);
      expect(neighbours, isNot(contains('192.168.1.34')));
      expect(neighbours, isNot(contains('192.168.1.0')));
      expect(neighbours, isNot(contains('192.168.1.255')));
    });

    test('en una red de malla llegan a las cuatro partes', () {
      final neighbours = const LocalNetwork('192.168.5.10', prefix: 22).neighbours.toSet();
      expect(neighbours.length, 1021);
      expect(neighbours, containsAll(['192.168.4.1', '192.168.5.255', '192.168.6.0', '192.168.7.254']));
    });

    test('en una enorme se queda con las 1021 más cercanas', () {
      final neighbours = const LocalNetwork('10.0.5.10', prefix: 8).neighbours.toSet();
      expect(neighbours.length, 1021);
      expect(neighbours, containsAll(['10.0.4.1', '10.0.7.254']));
    });
  });

  test('sabe si una dirección es de su red', () {
    const home = LocalNetwork('192.168.5.10', prefix: 22);
    for (final host in ['192.168.4.1', '192.168.7.254']) {
      expect(home.contains(host), isTrue, reason: host);
    }
    for (final host in ['192.168.8.1', '10.0.0.1', '', 'tele', 'fe80::1']) {
      expect(home.contains(host), isFalse, reason: host);
    }
  });
}
