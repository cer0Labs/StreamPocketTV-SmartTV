import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lg_tv/fake_lg_tv.dart';
import 'package:lg_tv/lg_tv.dart';
import 'package:samsung_tv/fake_tv.dart';
import 'package:streampockettv_installer/src/help.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/store.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'lg_person.dart';

void main() {
  group('cuando todo va bien', () {
    test('la persona prepara la tele y copia el código; lo demás lo hace el móvil', () async {
      final house = await LgHouse.build();
      final person = LgPerson(house, await house.openGuide());
      await person.follow();
      expect(person.seen, [
        'welcome',
        'searching',
        'found',
        'looking',
        'lgAccount',
        'lgStore',
        'lgSignIn',
        'lgModeOn',
        'lgRestarting',
        'looking',
        'lgKeyServer',
        'lgCode',
        'preparing',
        'installing',
        'done',
        'lgKeep',
      ]);
      expect(house.tv.apps[TvAppSource.lgAppId], '0.1.0');
      expect(house.tv.launched, [TvAppSource.lgAppId]);
    });

    test('ni la clave, ni el código, ni la dirección salen en lo que se apunta para quien ayude', () async {
      final house = await LgHouse.build();
      final guide = await house.openGuide();
      await LgPerson(house, guide).follow();
      expect(guide.diary, allOf(contains('lg code: ok'), contains('install: ok'), isNot(contains('127.0.0'))));
      final data = helpData(guide);
      final id = guide.tv!.id;
      expect(data, allOf(contains('webOS 22'), isNot(contains(FakeLgTv.code)), isNot(contains('PRIVATE KEY')), isNot(contains(id))));
    });

    test('la segunda vez no hace falta nada: está al día', () async {
      final house = await finishedLgHouse();
      final person = LgPerson(house, await house.openGuide());
      await person.follow(end: {Screen.upToDate});
      expect(person.seen, ['looking', 'upToDate']);
      // Aunque aún no se haya elegido ninguna, se habla de una LG: hay que recordarle que caduca.
      expect(person.guide.brand, TvBrand.lg);
    });

    test('una versión nueva se pone con un toque, sin volver a pedir el código ni «Key Server»', () async {
      final house = await finishedLgHouse();
      await house.tv.turnKeyServerOff();
      final person = LgPerson(house, await house.openGuide(bundled: '0.2.0'));
      await person.follow();
      expect(person.seen, ['looking', 'newVersion', 'looking', 'preparing', 'installing', 'done', 'lgKeep']);
      expect(house.tv.apps[TvAppSource.lgAppId], '0.2.0');
    });

    test('lo que ya esté hecho en la tele no se pide', () async {
      final house = await LgHouse.build();
      await house.tv.turnDeveloperOn();
      await house.tv.turnKeyServerOn();
      final person = LgPerson(house, await house.openGuide());
      await person.follow();
      expect(person.seen, ['welcome', 'searching', 'found', 'looking', 'lgCode', 'preparing', 'installing', 'done', 'lgKeep']);
    });
  });

  group('las de 2018 a 2021', () {
    test('llevan su paquete, que se actualiza con el suyo', () async {
      final house = await LgHouse.build(version: '4.4.0');
      final guide = await house.openGuide(bundled: '0.5.0', bundledOld: '0.1.0');
      await LgPerson(house, guide).follow();
      expect(house.tv.apps[TvAppSource.lgAppId], '0.1.0');
      expect(helpData(guide), contains('webOS (4.4.0)'));
      final person = LgPerson(house, await house.openGuide(bundled: '0.5.0', bundledOld: '0.2.0'));
      await person.follow();
      expect(person.seen, ['looking', 'newVersion', 'looking', 'preparing', 'installing', 'done', 'lgKeep']);
      expect(house.tv.apps[TvAppSource.lgAppId], '0.2.0');
    });

    test('las de 2022 en adelante llevan el normal', () async {
      final house = await LgHouse.build();
      await LgPerson(house, await house.openGuide(bundled: '0.5.0', bundledOld: '0.1.0')).follow();
      expect(house.tv.apps[TvAppSource.lgAppId], '0.5.0');
    });
  });

  group('el plazo de la tele', () {
    test('se alarga al instalar, y la app recibe con qué alargarlo ella sola', () async {
      final house = await LgHouse.build();
      final person = LgPerson(house, await house.openGuide());
      await person.follow();
      expect(house.lg.renewals, 1);
      expect(house.tv.launchParams, {'devModeToken': house.tv.termToken});
      expect(person.guide.isLgRenewed, isTrue);
      // Quien lo tuviera podría alargarlo: no sale en lo que se comparte.
      expect(helpData(person.guide), allOf(contains('lg term: 1000 h'), isNot(contains(house.tv.termToken))));
    });

    test('si LG no deja, se explica el botón de la tele; y la app lo intentará igual', () async {
      final house = await LgHouse.build();
      house.lg.answer = '<html>Mantenimiento</html>';
      final person = LgPerson(house, await house.openGuide());
      await person.follow();
      expect(person.guide.isLgRenewed, isFalse);
      expect(house.tv.launchParams, isNotEmpty);
      expect(person.guide.diary, contains('lg term: by hand'));
    });

    test('si LG tarda en contestar, no se hace esperar a nadie; y cuando contesta, se apunta', () async {
      final house = await LgHouse.build();
      house.lg.delay = const Duration(seconds: 2);
      final guide = await house.openGuide();
      await LgPerson(house, guide).follow(end: {Screen.done});
      expect((guide.isLgRenewed, house.tv.launched.single), (false, TvAppSource.lgAppId));
      await Future<void>.delayed(const Duration(seconds: 5));
      expect(guide.isLgRenewed, isTrue);
    });

    test('abrir el instalador otro día con la tele encendida también lo alarga', () async {
      final house = await finishedLgHouse();
      house.lg.left = const Duration(hours: 3);
      final person = LgPerson(house, await house.openGuide());
      await person.follow(end: {Screen.upToDate});
      expect(person.guide.isLgRenewed, isTrue);
      for (var i = 0; i < 100 && house.lg.renewals < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect((house.lg.renewals, house.lg.left.inHours), (2, 1000));
    });
  });

  group('el código', () {
    test('mal escrito se vuelve a pedir, diciendo qué se suele confundir', () async {
      final house = await LgHouse.build();
      final tries = [FakeLgTv.code.toLowerCase(), 'A1b2', FakeLgTv.code];
      final person = LgPerson(house, await house.openGuide(), instead: {Screen.lgCode: (person) => person.type(tries.removeAt(0))});
      // La pantalla no cambia entre un fallo y otro: el tercer intento lo hace aparte.
      person.guide.addListener(() {
        if (person.guide.variant == 'wrong' && tries.length == 1) Timer.run(() => person.type(tries.removeAt(0)));
      });
      await person.follow();
      expect(person.seen, containsAllInOrder(['lgCode', 'lgCode.wrong', 'preparing', 'done']));
      expect(tries, isEmpty);
    });

    test('con espacios por medio, vale', () async {
      final house = await LgHouse.build();
      final spaced = ' ${FakeLgTv.code.split('').join(' ')} ';
      final person = LgPerson(house, await house.openGuide(), instead: {Screen.lgCode: (person) => person.type(spaced)});
      await person.follow();
      expect(person.seen, isNot(contains('lgCode.wrong')));
    });
  });

  group('cada «no» lleva a otro sitio', () {
    test('en la tienda, con el interruptor y con el código se explica de otra manera', () async {
      final house = await LgHouse.build();
      void firstNo(LgPerson person) => person.guide.variant.isEmpty ? person.guide.answer(1) : person.act();
      final person = LgPerson(
        house,
        await house.openGuide(),
        instead: {Screen.lgStore: firstNo, Screen.lgModeOn: firstNo, Screen.lgKeyServer: firstNo, Screen.lgCode: firstNo},
      );
      await person.follow();
      expect(
        person.seen,
        containsAllInOrder([
          for (final screen in ['lgStore', 'lgModeOn', 'lgKeyServer', 'lgCode']) ...[screen, '$screen.again'],
          'done',
        ]),
      );
    });

    test('si no le deja entrar, prueba la cuenta en el móvil y vuelve', () async {
      final house = await LgHouse.build();
      var hasFailed = false;
      final person = LgPerson(
        house,
        await house.openGuide(),
        instead: {
          Screen.lgAccount: (person) => person.guide
            ..answer(0)
            ..answer(1),
          Screen.lgSignIn: (person) {
            person.guide.answer(hasFailed ? 0 : 1);
            hasFailed = true;
          },
          Screen.lgNoEntry: (person) => person.guide
            ..answer(0)
            ..answer(1),
        },
      );
      await person.follow();
      expect(person.seen, containsAllInOrder(['lgSignIn', 'lgNoEntry', 'lgSignIn', 'lgModeOn', 'done']));
      expect(house.phone.opened, List.filled(2, 'https://webostv.developer.lge.com'));
    });
  });

  test('una LG demasiado antigua se dice al elegirla', () async {
    final house = await LgHouse.build(version: '3.9.0');
    final person = LgPerson(house, await house.openGuide());
    await person.follow(end: {Screen.tooOld});
    expect(person.guide.brand, TvBrand.lg);
  });

  test('con una Samsung y una LG en casa, salen las dos y se elige la que se tiene delante', () async {
    final house = await LgHouse.build();
    final samsung = await FakeTv.start(address: house.tv.address);
    addTearDown(samsung.stop);
    final guide = await house.openGuide(ports: (info: samsung.infoPort, install: 1));
    final person = LgPerson(
      house,
      guide,
      instead: {
        Screen.searching: (_) {},
        // Sale en cuanto aparece una: la otra puede llegar un poco después.
        Screen.found: (person) => person.guide.answer(person.guide.tvs.single is LgInfo ? 0 : 1),
        Screen.several: (person) => person.guide.pick(person.guide.tvs.whereType<LgInfo>().single),
      },
    );
    await person.follow();
    expect(house.tv.apps, isNotEmpty);
    expect(samsung.apps, isEmpty);
  });

  test('lo guardado de una LG se vuelve a leer igual, y lo de una Samsung no lleva nada de ella', () {
    const lg = KnownTv(id: 'x', host: 'h', name: 'n', app: TvApp.lg, key: 'clave', code: 'A1b2C3', renews: true);
    final again = KnownTv.fromJson(lg.toJson())!;
    expect((again.brand, again.key, again.code, again.renews), (TvBrand.lg, 'clave', 'A1b2C3', true));
    final old = KnownTv.fromJson(lg.copyWith(app: TvApp.lgOld).toJson())!;
    expect((old.app, old.brand, old.key), (TvApp.lgOld, TvBrand.lg, 'clave'));
    expect(const KnownTv(id: 'x', host: 'h', name: 'n').toJson().keys, isNot(contains('key')));
    // Lo que guardó una versión anterior del instalador.
    expect(KnownTv.fromJson({'id': 'x', 'host': 'h', 'app': 'old'})!.app, TvApp.old);
    expect(KnownTv.fromJson({'id': 'x', 'host': 'h'})!.app, TvApp.current);
  });
}
