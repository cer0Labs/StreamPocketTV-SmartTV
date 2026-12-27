/// Enciende en este PC una tele con VIDAA de mentira, para probar la app sin una de verdad:
///
///     dart run vidaa_tv:fake_vidaa_tv [--name "Tele del salón"] [--old] [--address 0.0.0.0]
///
/// Con `--old`, es de las que no dan claves. Con `--address 0.0.0.0` la ve toda la red de casa; si no, solo este PC.
library;

import 'dart:io';

import 'package:vidaa_tv/fake_vidaa_tv.dart';
import 'package:vidaa_tv/vidaa_tv.dart';

Future<void> main(List<String> arguments) async {
  String option(String name, String other) {
    final at = arguments.indexOf('--$name');
    return at < 0 || at + 1 >= arguments.length ? other : arguments[at + 1];
  }

  final isOld = arguments.contains('--old');
  final tv = await FakeVidaaTv.start(
    name: option('name', 'Tele del salón'),
    protocol: isOld ? null : 3290,
    profile: isOld ? VidaaProfile.static : VidaaProfile.modern,
    address: InternetAddress(option('address', InternetAddress.loopbackIPv4.address)),
    infoPort: VidaaInfo.ports.info.first,
    controlPort: VidaaInfo.ports.control,
  );
  tv.givesTokens = !isOld;
  stdout.writeln('Tele de mentira con VIDAA en ${tv.host}. Para apagarla, Ctrl+C.');
  tv.onOrder = (order) {
    // El número sale en su pantalla, que aquí es esta.
    stdout.writeln(order);
    if (RegExp('^(vidaa_app_connect|gettvstate)').hasMatch(order)) {
      Future<void>.delayed(Duration.zero, () => stdout.writeln('EN LA TELE: ${tv.pin}'));
    }
  };
  tv.onAnswer = (answer) => stdout.writeln('  contesta: $answer');
}
