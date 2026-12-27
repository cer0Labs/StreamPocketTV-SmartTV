import 'package:lg_tv/fake_lg_tv.dart';
import 'package:lg_tv/lg_tv.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  Future<FakeLgAccount> startLg() async {
    final lg = await FakeLgAccount.start();
    addTearDown(lg.stop);
    return lg;
  }

  test('se lee el identificador del plazo, se alarga y se le pasa a la app al abrirla', () async {
    final (tv, lg) = (await readyTv(), await startLg());
    lg.left = const Duration(hours: 12);
    final installer = await installerFor(tv);
    await installer.install(LgPackage.read(fakeIpk()));
    final token = (await installer.termToken())!;
    expect(token, tv.termToken);
    expect(await renewTerm(token, server: lg.address), const Duration(hours: 1000));
    await installer.launch('com.ejemplo.app', termToken: token);
    expect(tv.launchParams, {'devModeToken': token});
    // Sin él, se abre igual.
    await installer.launch('com.ejemplo.app');
    expect(tv.launchParams, isEmpty);
  });

  test('si la tele no lo tiene o no lo parece, no hay nada que alargar', () async {
    final tv = await readyTv();
    final installer = await installerFor(tv);
    for (final odd in ['', 'cat: no existe', 'x&y=1', "a'b"]) {
      tv.termToken = odd;
      expect(await installer.termToken(), isNull, reason: odd);
    }
  });

  test('no se da por alargado si LG dice que no, contesta otra cosa o no está', () async {
    final lg = await startLg();
    expect(await renewTerm('otro12345', server: lg.address), isNull);
    lg.answer = '<html>Mantenimiento</html>';
    expect(await renewTerm(lg.token, server: lg.address), isNull);
    lg.answer = '{"result":"success"}';
    expect(await renewTerm(lg.token, server: lg.address), isNull, reason: 'sin decir cuánto queda');
    final address = lg.address;
    await lg.stop();
    expect(await renewTerm(lg.token, server: address), isNull);
  });
}
