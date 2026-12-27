import 'package:test/test.dart';
import 'package:vidaa_tv/src/credentials.dart';
import 'package:vidaa_tv/src/packets.dart';

void main() {
  test('salen las mismas que a otros proyectos', () {
    // Las comprueba así Sidee (MIT), que las sacó con el programa de otro.
    const expected = {
      VidaaProfile.modern: (r'his$6239759786158610217', '07722575957530939102C3C7D25AD28D'),
      VidaaProfile.middle: (r'his$6239759786158610217', '35755B74F89434975D810C3708695B47'),
      VidaaProfile.remoteNow: (r'his$1791229505', '35755B74F89434975D810C3708695B47'),
      VidaaProfile.static: ('hisenseservice', 'multimqttservice'),
    };
    for (final MapEntry(key: profile, value: (username, password)) in expected.entries) {
      final credentials = vidaaCredentials(
        profile,
        device: '16:1e:d5:d4:61:0d',
        brand: 'his',
        time: DateTime.fromMillisecondsSinceEpoch(1791229505 * 1000),
      );
      expect(credentials, (
        client: r'16:1e:d5:d4:61:0d$his$28E305_vidaacommon_001',
        username: username,
        password: password,
      ), reason: '$profile');
    }
  });

  group('los mensajes', () {
    test('se leen igual lleguen como lleguen', () {
      final long = List.filled(70000, 7);
      final bytes = [
        ...packet(Packet.pong, const []),
        ...packet(Packet.publish, long, flags: 2),
        ...packet(Packet.connected, const [0, 5]),
      ];
      for (final size in [1, 3, 1000, bytes.length]) {
        final reader = PacketReader();
        final seen = [
          for (var at = 0; at < bytes.length; at += size)
            ...reader.add(bytes.sublist(at, at + size > bytes.length ? bytes.length : at + size)),
        ];
        expect(seen.map((each) => (each.kind, each.flags, each.body.length)), [
          (Packet.pong, 0, 0),
          (Packet.publish, 2, 70000),
          (Packet.connected, 0, 2),
        ]);
      }
    });

    test('lo que no es un mensaje no se queda esperando', () {
      expect(() => PacketReader().add(const [0x30, 0xff, 0xff, 0xff, 0xff, 1]), throwsFormatException);
      expect(() => PacketReader().add(const [0x30, 0xff, 0xff, 0xff, 0x7f]), throwsFormatException);
      expect(() => BodyReader(packet(Packet.publish, const [0, 9, 65])).text(), throwsFormatException);
    });
  });
}
