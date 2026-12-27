import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lg_tv/fake_lg_tv.dart';
import 'package:streampockettv_installer/src/guide.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/store.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'person.dart';

/// Una casa con una tele LG y un móvil.
class LgHouse {
  LgHouse._(this.tv, this.lg, this.phone, this.folder);

  /// Monta la casa. Se desmonta al acabar el test.
  static Future<LgHouse> build({String version = '7.3.0'}) async {
    final tv = await FakeLgTv.start(version: version, address: InternetAddress(tvHost));
    final lg = await FakeLgAccount.start();
    final folder = Directory.systemTemp.createTempSync('casa');
    final house = LgHouse._(tv, lg, FakePhone(folder), folder);
    addTearDown(() async {
      for (final guide in house._guides) {
        guide.dispose();
      }
      await tv.stop();
      await lg.stop();
      folder.deleteSync(recursive: true);
    });
    return house;
  }

  final FakeLgTv tv;

  /// La página de LG que alarga los plazos.
  final FakeLgAccount lg;
  final FakePhone phone;
  final Directory folder;
  final _guides = <Guide>[];

  /// Abre el instalador, que lleva dentro la versión [bundled] de la app y la [bundledOld] para las antiguas. En [ports] van los de una Samsung, si
  /// también la hay.
  Future<Guide> openGuide({String? bundled = '0.1.0', String? bundledOld, TvPorts ports = (info: 1, install: 1)}) async {
    final guide = Guide(
      phone: phone,
      store: await Store.open(folder),
      source: TvAppSource(
        folder: folder,
        releases: Uri.parse('http://127.0.0.1:1/'),
        bundle: FakeBundle(null, null, _ipk(bundled), _ipk(bundledOld)),
      ),
      // Con margen sobre lo que tarda esta tele en reiniciarse. En Linux, donde un puerto cerrado contesta al instante, se cumple justo a tiempo.
      pace: fastPace(closed: const Duration(seconds: 6)),
      ports: ports,
      lgPorts: (info: tv.ports, key: tv.keyPort, shell: tv.shellPort),
      lgServer: lg.address,
    );
    _guides.add(guide);
    return guide;
  }
}

Uint8List? _ipk(String? version) => version == null ? null : fakeIpk(id: TvAppSource.lgAppId, version: version, padding: 200000);

/// Una casa en la que ya se instaló.
Future<LgHouse> finishedLgHouse() async {
  final house = await LgHouse.build();
  await LgPerson(house, await house.openGuide()).follow();
  return house;
}

/// Alguien sentado delante de una LG, que hace lo que le pide el móvil. En [instead] se le puede decir que haga otra cosa.
class LgPerson {
  LgPerson(this.house, this.guide, {this.instead = const {}}) {
    guide.addListener(_notice);
  }

  final LgHouse house;
  final Guide guide;
  final Map<Screen, void Function(LgPerson person)> instead;

  /// Lo que ha visto, sin repetir seguido: la pantalla y, si se dice de otra manera, cómo.
  final seen = <String>[];
  final _end = Completer<void>();
  Set<Screen> _ends = const {};

  FakeLgTv get tv => house.tv;

  /// Sigue la guía hasta llegar a [end].
  Future<void> follow({Set<Screen> end = const {Screen.lgKeep}}) async {
    _ends = end;
    guide.open();
    await _end.future.timeout(const Duration(seconds: 25), onTimeout: () => fail('Se ha quedado en ${guide.screen}. Ha visto: $seen'));
  }

  void _notice() {
    final screen = guide.screen;
    final now = guide.variant.isEmpty ? screen.name : '${screen.name}.${guide.variant}';
    if (seen.lastOrNull == now) return;
    seen.add(now);
    if (_ends.contains(screen)) {
      if (!_end.isCompleted) _end.complete();
      return;
    }
    // Contesta un instante después, como una persona, y una sola vez por pantalla.
    Timer(const Duration(milliseconds: 3), () {
      if (seen.last == now && !_end.isCompleted) (instead[screen] ?? (_) => act())(this);
    });
  }

  /// Escribe [code] y toca el botón.
  void type(String code) {
    guide.lgCode = code;
    guide.answer(0);
  }

  /// Hace lo que se le pide en la pantalla en la que está.
  void act() {
    switch (guide.screen) {
      case Screen.lgAccount:
        guide.answer(1);
      case Screen.lgModeOn:
        unawaited(tv.flipDeveloperMode(time: const Duration(milliseconds: 1600)));
      case Screen.lgKeyServer:
        unawaited(tv.turnKeyServerOn());
      case Screen.lgCode:
        type(FakeLgTv.code);
      case final screen when screen.turn != Turn.wait:
        guide.answer(0);
      default:
        break;
    }
  }
}
