import 'package:flutter_test/flutter_test.dart';
import 'package:streampockettv_installer/src/guide.dart';
import 'package:streampockettv_installer/src/screens.dart';
import 'package:streampockettv_installer/src/tv_app.dart';

import 'person.dart';

void main() {
  group('una tele de 2017 a 2021', () {
    test('la persona abre las apps con su mando, y lo demás lo hace el móvil', () async {
      final house = await House.build(tizen: '3.0', year: 2017);
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen, [
        Screen.welcome,
        Screen.searching,
        Screen.found,
        Screen.looking,
        Screen.allow,
        Screen.pressHome,
        Screen.chooseApps,
        Screen.typing,
        Screen.window,
        Screen.writing,
        Screen.compare,
        Screen.checking,
        Screen.halfDone,
        Screen.turnOff,
        Screen.startingUp,
        Screen.preparing,
        Screen.installing,
        Screen.done,
      ]);
      expect(person.guide.home, HomeKind.row);
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.1.0');
    });

    test('en una de 2017, el móvil no vuelve a la primera casilla: se vaciaría', () async {
      final house = await House.build(tizen: '3.0', year: 2017);
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.times(Screen.writing), 1);
      expect(person.seen, isNot(contains(Screen.chooseOn)));
      expect(house.tv.developerHost, phoneHost);
    });

    test('si le pasa a una de 2018 a 2021, el móvil lo rellena otra vez de la otra manera', () async {
      final house = await House.build(tizen: '5.0', year: 2019);
      house.tv.menu.emptiesBoxes = true;
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.times(Screen.writing), 2);
      expect(person.seen, isNot(contains(Screen.chooseOn)));
      expect(house.tv.developerHost, phoneHost);
    });

    test('con el mando también sale bien en una de 2017', () async {
      final house = await House.build(tizen: '3.0', year: 2017);
      house.tv.allowsRemote = false;
      final person = Person(house, await house.openGuide());
      await person.follow();
      expect(person.seen, containsAllInOrder([Screen.chooseOn, Screen.boxByHand, Screen.compare, Screen.pressAccept, Screen.halfDone]));
      expect(house.tv.developerHost, phoneHost);
    });

    test('se le pone el paquete de su edad, y se la actualiza con el suyo', () async {
      final house = await House.build(tizen: '5.5', year: 2020);
      await Person(house, await house.openGuide(bundled: '0.3.0', oldBundled: '0.2.0')).follow();
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.2.0');
      // Hay una más nueva, pero no para ella.
      final person = Person(house, await house.openGuide(bundled: '0.4.0', oldBundled: '0.2.0'));
      await person.follow(end: {Screen.upToDate});
      expect(person.seen, [Screen.looking, Screen.upToDate]);
      await Person(house, await house.openGuide(bundled: '0.4.0', oldBundled: '0.4.0')).follow();
      expect(house.tv.apps[TvAppSource.appId]?.version, '0.4.0');
    });

    test('si no admite la firma que trae, no se le pide una cuenta que no serviría', () async {
      final house = await House.build(tizen: '4.0', year: 2018);
      house.tv.trustsHome = false;
      final person = Person(house, await house.openGuide());
      await person.follow(end: {Screen.trouble, Screen.account});
      expect(person.seen.last, Screen.trouble);
      expect(person.guide.lastProblem, contains('certificate'));
    });
  });
}
