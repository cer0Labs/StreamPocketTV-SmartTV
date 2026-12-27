/// Enciende en este PC una tele LG de mentira, para probar la app sin una de verdad:
///
///     dart run lg_tv:fake_lg_tv [--version 7.3.0] [--name "Tele del salón"] [--old] [--address 0.0.0.0]
///
/// Con `--old`, su acceso solo sabe el cifrado de hace años. Con `--address 0.0.0.0` la ve toda la red de casa; si no, solo este PC. Ya tiene
/// encendidos el modo desarrollador y «Key Server».
///
/// También vale con la herramienta de LG: así se ve si la tele de mentira se parece a lo que ella espera.
library;

import 'dart:io';

import 'package:lg_tv/fake_lg_tv.dart';
import 'package:lg_tv/lg_tv.dart';

Future<void> main(List<String> arguments) async {
  String option(String name, String other) {
    final at = arguments.indexOf('--$name');
    return at < 0 || at + 1 >= arguments.length ? other : arguments[at + 1];
  }

  final tv = await FakeLgTv.start(
    name: option('name', 'Tele del salón'),
    version: option('version', '7.3.0'),
    isOld: arguments.contains('--old'),
    address: InternetAddress(option('address', InternetAddress.loopbackIPv4.address)),
    ports: LgInfo.ports,
    keyPort: keyPort,
    shellPort: shellPort,
  );
  await tv.turnDeveloperOn();
  await tv.turnKeyServerOn();
  stdout.writeln('Tele LG de mentira en ${tv.host}. Su código es ${FakeLgTv.code}. Para apagarla, Ctrl+C.');
  tv.onOrder = stdout.writeln;
}
