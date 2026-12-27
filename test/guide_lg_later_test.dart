import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lg_tv/fake_lg_tv.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'lg_person.dart';

void main() {
  group('otro día', () {
    test('cuando se acaba el plazo, la tele borra la app: se vuelve a poner sin hacer otra cuenta', () async {
      final house = await finishedLgHouse();
      await house.tv.expire();
      final person = LgPerson(house, await house.openGuide());
      await person.follow();
      expect(person.seen.take(4), ['looking', 'appGone', 'looking', 'lgSignIn']);
      expect(person.seen, isNot(contains('lgAccount')));
      // La clave de la otra vez sigue valiendo.
      expect(person.seen, isNot(contains('lgCode')));
      expect(house.tv.apps[TvAppSource.lgAppId], '0.1.0');
    });

    test('si la clave guardada ya no vale, se pide otra', () async {
      final house = await finishedLgHouse();
      house.tv.forgetKey();
      final person = LgPerson(
        house,
        await house.openGuide(bundled: '0.2.0'),
        instead: {
          Screen.lgCode: (person) {
            person.tv.rememberKey();
            person.type(FakeLgTv.code);
          },
        },
      );
      await person.follow();
      expect(person.seen, containsAllInOrder(['newVersion', 'preparing', 'lgKeyServer', 'lgCode', 'installing', 'done']));
    });

    test('lo que se quedó a medias se retoma, sin olvidar qué tele era', () async {
      final house = await LgHouse.build();
      await LgPerson(house, await house.openGuide()).follow(end: {Screen.lgKeyServer});
      final person = LgPerson(house, await house.openGuide());
      await person.follow();
      expect(person.seen.take(3), ['resume', 'looking', 'lgKeyServer']);
    });

    test('con la tele apagada, pide encenderla y sigue sola', () async {
      final house = await finishedLgHouse();
      house.tv.isOnline = false;
      await house.tv.closeDoors();
      final person = LgPerson(
        house,
        await house.openGuide(bundled: '0.2.0'),
        instead: {Screen.turnOnTv: (person) => unawaited(person.tv.flipDeveloperMode())},
      );
      await person.follow();
      expect(person.seen, containsAllInOrder(['newVersion', 'looking', 'turnOnTv', 'preparing', 'done']));
    });
  });

  group('al instalar', () {
    test('si la tele no la quiere, se dice, y otra vez sale', () async {
      final house = await LgHouse.build();
      house.tv.refusal = 'sin sitio';
      final person = LgPerson(
        house,
        await house.openGuide(),
        instead: {
          Screen.trouble: (person) {
            person.tv.refusal = '';
            person.act();
          },
        },
      );
      await person.follow();
      expect(person.seen, containsAllInOrder(['installing', 'trouble', 'looking', 'preparing', 'installing', 'done']));
      expect(person.guide.diary, contains('install: install failed'));
    });

    test('si se corta, espera a la tele y sigue', () async {
      final house = await LgHouse.build();
      house.tv.cuts = 3;
      final person = LgPerson(house, await house.openGuide(), instead: {Screen.lostTv: (_) {}});
      await person.follow();
      expect(person.seen, containsAllInOrder(['installing', 'lostTv', 'looking', 'preparing', 'installing', 'done']));
    });

    test('si se corta siempre, no se queda dando vueltas', () async {
      final house = await LgHouse.build();
      house.tv.cuts = 99;
      final person = LgPerson(house, await house.openGuide(), instead: {Screen.lostTv: (_) {}});
      await person.follow(end: {Screen.trouble});
      expect(person.seen.where((name) => name == 'installing').length, lessThanOrEqualTo(3));
    });

    test('un instalador que no lleva la app de LG lo dice, y no se queda parado', () async {
      final house = await LgHouse.build();
      final person = LgPerson(house, await house.openGuide(bundled: null));
      await person.follow(end: {Screen.trouble});
      expect(person.guide.lastProblem, contains('no lleva la app'));
    });
  });
}
