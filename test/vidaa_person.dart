import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/guide.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/store.dart';
import 'package:streampockettv_installer/src/tv_app.dart';
import 'package:vidaa_tv/fake_vidaa_tv.dart';

import 'person.dart';

/// Lo que lleva el instalador para estas teles: dónde está la app.
Uint8List vidaaApp({String version = '1', String address = 'http://app.ejemplo/tele/'}) => utf8.encode(
  jsonEncode({
    'id': 'streampockettv',
    'name': 'StreamPocketTV',
    'address': address,
    'icon': 'http://app.ejemplo/icono.png',
    'version': version,
  }),
);

/// Una casa con una tele con VIDAA y un móvil.
class VidaaHouse {
  VidaaHouse._(this.tv, this.phone, this.folder);

  /// Monta la casa. Se desmonta al acabar el test.
  static Future<VidaaHouse> build({VidaaProfile profile = VidaaProfile.modern, int? protocol = 3290}) async {
    final tv = await FakeVidaaTv.start(profile: profile, protocol: protocol, address: InternetAddress(tvHost));
    final folder = Directory.systemTemp.createTempSync('casa');
    final house = VidaaHouse._(tv, FakePhone(folder), folder);
    addTearDown(() async {
      for (final guide in house._guides) {
        guide.dispose();
      }
      await house.tv.stop();
      folder.deleteSync(recursive: true);
    });
    return house;
  }

  FakeVidaaTv tv;
  final FakePhone phone;
  final Directory folder;
  final _guides = <Guide>[];

  /// Abre el instalador, que lleva dentro [app]. Con [identity], también con qué identificarse ante las modernas.
  Future<Guide> openGuide({Uint8List? app, Uint8List? identity, bool isReady = true}) async {
    final guide = Guide(
      phone: phone,
      store: await Store.open(folder),
      source: TvAppSource(
        folder: folder,
        releases: Uri.parse('http://127.0.0.1:1/'),
        bundle: FakeBundle(null, null, null, null, isReady ? app ?? vidaaApp() : null, identity),
      ),
      pace: fastPace(),
      ports: (info: 1, install: 1),
      lgPorts: (info: (secure: 1, plain: 1), key: 1, shell: 1),
      vidaaPorts: tv.ports,
    );
    _guides.add(guide);
    return guide;
  }
}

/// Una casa en la que ya se instaló.
Future<VidaaHouse> finishedVidaaHouse() async {
  final house = await VidaaHouse.build();
  await VidaaPerson(house, await house.openGuide()).follow();
  return house;
}

/// Alguien sentado delante de la tele, que hace lo que le pide el móvil. En [instead] se le puede decir que haga otra cosa.
class VidaaPerson {
  VidaaPerson(this.house, this.guide, {this.instead = const {}}) {
    guide.addListener(_notice);
  }

  final VidaaHouse house;
  final Guide guide;
  final Map<Screen, void Function(VidaaPerson person)> instead;

  /// Lo que ha visto, sin repetir seguido: la pantalla y, si se dice de otra manera, cómo.
  final seen = <String>[];
  final _end = Completer<void>();
  Set<Screen> _ends = const {};

  /// Sigue la guía hasta llegar a [end].
  Future<void> follow({Set<Screen> end = const {Screen.done}}) async {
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

  /// Escribe [pin] y toca el botón.
  void type(String pin) {
    guide.vidaaPin = pin;
    guide.answer(0);
  }

  /// Hace lo que se le pide en la pantalla en la que está.
  void act() {
    if (guide.screen == Screen.vidaaPin) return type(house.tv.pin);
    if (guide.screen.turn != Turn.wait) guide.answer(0);
  }
}
