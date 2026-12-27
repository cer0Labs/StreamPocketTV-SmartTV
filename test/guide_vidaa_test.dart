import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/help.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/store.dart';
import 'package:streampockettv_installer/src/tv_app.dart';
import 'package:vidaa_tv/fake_vidaa_tv.dart';
import 'package:vidaa_tv/vidaa_tv.dart';

import 'person.dart';
import 'vidaa_person.dart';

const _id = 'streampockettv';

void main() {
  group('cuando todo va bien', () {
    test('la persona copia el número, y lo demás lo hace el móvil', () async {
      final house = await VidaaHouse.build();
      final person = VidaaPerson(house, await house.openGuide());
      await person.follow();
      expect(person.seen, ['welcome', 'searching', 'found', 'looking', 'vidaaPin', 'looking', 'preparing', 'done']);
      expect(house.tv.apps, {_id: 'http://app.ejemplo/tele/'});
      expect(house.tv.launched, [_id]);
    });

    test('la segunda vez no hace falta nada: está al día', () async {
      final house = await finishedVidaaHouse();
      final person = VidaaPerson(house, await house.openGuide());
      await person.follow(end: {Screen.upToDate});
      expect(person.seen, ['looking', 'upToDate']);
      expect(person.guide.brand, TvBrand.vidaa);
      expect(house.tv.pins, 1);
    });

    test('si la app cambia de sitio, se pone el icono nuevo con un toque y sin otro número', () async {
      final house = await finishedVidaaHouse();
      house.tv.expire();
      final person = VidaaPerson(
        house,
        await house.openGuide(
          app: vidaaApp(version: '2', address: 'http://nueva.ejemplo/'),
        ),
      );
      await person.follow();
      expect(person.seen, ['looking', 'newVersion', 'looking', 'preparing', 'done']);
      expect(house.tv.apps, {_id: 'http://nueva.ejemplo/'});
      expect(house.tv.pins, 1);
    });

    test('si la tele la ha borrado, se nota y se vuelve a poner', () async {
      final house = await finishedVidaaHouse();
      house.tv.apps.clear();
      final person = VidaaPerson(house, await house.openGuide());
      await person.follow();
      expect(person.seen, ['looking', 'appGone', 'looking', 'preparing', 'done']);
      expect(house.tv.apps, isNotEmpty);
    });

    test('en una antigua, que no da claves, también', () async {
      final house = await VidaaHouse.build(profile: VidaaProfile.static, protocol: null);
      house.tv.givesTokens = false;
      final person = VidaaPerson(house, await house.openGuide());
      await person.follow();
      expect(house.tv.apps, isNotEmpty);
    });

    test('las modernas se fían si el instalador lleva con qué identificarse', () async {
      final house = await VidaaHouse.build();
      house.tv.needsIdentity = true;
      await VidaaPerson(house, await house.openGuide(identity: fakeAppIdentity.pem)).follow();
      expect(house.tv.apps, isNotEmpty);
    });
  });

  group('el número', () {
    test('si no es ese, la tele enseña otro y se le dice', () async {
      final house = await VidaaHouse.build();
      var tries = 0;
      final person = VidaaPerson(
        house,
        await house.openGuide(),
        instead: {Screen.vidaaPin: (person) => tries++ < 2 ? person.type('9999') : person.act()},
      );
      // La tercera vez dice lo mismo que la segunda: la persona no vería cambiar nada, pero el número es otro.
      person.guide.addListener(() {
        if (person.guide.screen == Screen.vidaaPin && person.guide.vidaaPin.isEmpty && tries == 2) scheduleMicrotask(person.act);
      });
      await person.follow();
      expect(person.seen, containsAllInOrder(['vidaaPin', 'looking', 'vidaaPin.wrong', 'looking', 'preparing', 'done']));
      expect(house.tv.pins, 3);
    });

    test('a medio escribir no se manda', () async {
      final house = await VidaaHouse.build();
      final person = VidaaPerson(
        house,
        await house.openGuide(),
        instead: {
          Screen.vidaaPin: (person) {
            person.type('12');
            expect(person.guide.screen, Screen.vidaaPin);
            person.act();
          },
        },
      );
      await person.follow();
      expect(house.tv.pins, 1);
    });

    test('si no lo ve, sale otra vez y se le explica de otra manera', () async {
      final house = await VidaaHouse.build();
      final person = VidaaPerson(
        house,
        await house.openGuide(),
        instead: {Screen.vidaaPin: (person) => person.guide.variant.isEmpty ? person.guide.answer(1) : person.act()},
      );
      await person.follow();
      expect(person.seen, containsAllInOrder(['vidaaPin', 'looking', 'vidaaPin.again', 'looking', 'preparing', 'done']));
      expect(house.tv.pins, 2);
    });

    test('si mientras lo escribe la tele cuelga, enseña otro', () async {
      final house = await VidaaHouse.build();
      var hasHung = false;
      final person = VidaaPerson(
        house,
        await house.openGuide(),
        instead: {
          Screen.vidaaPin: (person) {
            if (!hasHung) house.tv.hangUp();
            hasHung = true;
            Timer(const Duration(milliseconds: 60), person.act);
          },
        },
      );
      await person.follow();
      expect(person.seen, containsAllInOrder(['vidaaPin', 'looking', 'vidaaPin.wrong', 'looking', 'preparing', 'done']));
    });
  });

  group('lo que puede ir mal', () {
    test('si la tele no deja entrar a nadie, se dice sin rodeos', () async {
      final house = await VidaaHouse.build();
      house.tv.refusesAll = true;
      final person = VidaaPerson(house, await house.openGuide());
      await person.follow(end: {Screen.tooOld});
      expect(person.seen, ['welcome', 'searching', 'found', 'looking', 'tooOld']);
      expect(person.guide.brand, TvBrand.vidaa);
    });

    test('si dice que sí y no pone el icono, no se da por puesto', () async {
      final house = await VidaaHouse.build();
      house.tv.addsApps = false;
      final person = VidaaPerson(house, await house.openGuide());
      await person.follow(end: {Screen.trouble});
      expect((await Store.open(house.folder)).tvs.single.version, isEmpty);
    });

    test('si se ha olvidado del móvil, pide otro número', () async {
      final house = await finishedVidaaHouse();
      house.tv.forget();
      final person = VidaaPerson(house, await house.openGuide(app: vidaaApp(version: '2')));
      await person.follow();
      expect(person.seen, ['looking', 'newVersion', 'looking', 'vidaaPin', 'looking', 'preparing', 'done']);
      expect(house.tv.pins, 2);
    });

    test('si se apaga a medias, se espera a que vuelva', () async {
      final house = await VidaaHouse.build();
      final ports = house.tv.ports;
      final person = VidaaPerson(
        house,
        await house.openGuide(),
        instead: {
          Screen.vidaaPin: (person) async {
            if (!person.seen.contains('lostTv')) await house.tv.stop();
            person.act();
          },
          Screen.lostTv: (_) async {
            house.tv = await FakeVidaaTv.start(address: InternetAddress(tvHost), infoPort: ports.info.first, controlPort: ports.control);
          },
        },
      );
      await person.follow();
      expect(person.seen, contains('lostTv'));
      expect(house.tv.apps, isNotEmpty);
    });

    test('sin la app para ellas, esas teles ni se buscan', () async {
      final house = await VidaaHouse.build();
      final person = VidaaPerson(house, await house.openGuide(isReady: false));
      await person.follow(end: {Screen.notFoundOn});
      expect(house.tv.tries, isEmpty);
    });
  });

  test('ni el pase, ni el número, ni la dirección salen en lo que se apunta para quien ayude', () async {
    final house = await VidaaHouse.build();
    var pin = '';
    final guide = await house.openGuide();
    await VidaaPerson(
      house,
      guide,
      instead: {
        Screen.vidaaPin: (person) {
          pin = house.tv.pin;
          person.act();
        },
      },
    ).follow();
    final known = (await Store.open(house.folder)).tvs.single;
    final pass = VidaaPass.parse(known.pass)!;
    expect(known.brand, TvBrand.vidaa);
    expect(guide.diary, allOf(contains('vidaa pin: ok'), contains('install: ok'), isNot(contains('127.0.0'))));
    final data = helpData(guide);
    expect(data, contains('tv: VIDAA 55U7KQ, his 3290'));
    for (final secret in [pin, pass.access, pass.refresh, pass.device, known.id]) {
      expect(data, isNot(contains(secret)));
    }
  });

  test('un fichero que no se entiende es como si no estuviera', () async {
    Future<VidaaApp?> read(List<int> bytes) =>
        TvAppSource(folder: Directory.systemTemp, bundle: FakeBundle(null, null, null, null, utf8.encode(utf8.decode(bytes)))).vidaa();
    expect((await read(vidaaApp()))?.version, '1');
    expect(await read(utf8.encode('{')), isNull);
    expect(await read(vidaaApp(address: 'http://localhost/')), isNull);
  });
}
