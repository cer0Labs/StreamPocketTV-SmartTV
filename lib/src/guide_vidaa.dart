part of 'guide.dart';

/// Lo que se lleva hecho con una tele con VIDAA desde que se ha elegido.
class _VidaaVisit {
  _VidaaVisit(this.tv, this.app, this.identity);

  VidaaInfo tv;

  /// El icono que se le pone.
  final VidaaApp app;
  final VidaaIdentity? identity;

  /// La tele, mientras enseña el número. Nula si no lo enseña.
  VidaaPairing? pairing;

  /// La tele, cuando ya se ha entrado.
  VidaaInstaller? installer;

  /// El número que se está escribiendo.
  String pin = '';

  /// Si el que ha escrito no era, o ha tardado demasiado.
  bool isPinWrong = false;

  /// Si ha dicho que no ve ninguno: la segunda vez se le explica de otra manera.
  bool isPinUnseen = false;
  int lostTries = 0;

  void close() {
    pairing?.close();
    pairing = null;
    installer?.close();
    installer = null;
  }
}

/// Los pasos de una tele con VIDAA (Hisense y otras). Son los más cortos: la tele enseña un número, la persona lo escribe en el móvil, y él pone el
/// icono. No hay que encender nada antes ni reiniciarla.
extension _VidaaSteps on Guide {
  /// Lo que hace cada botón de las pantallas de VIDAA.
  void _answerVidaa(int button) {
    final vidaa = _vidaa;
    if (vidaa == null || _screen != Screen.vidaaPin) return;
    if (button == 0) return _start(_tryVidaaPin());
    vidaa
      ..isPinUnseen = true
      ..isPinWrong = false
      ..pin = '';
    _start(_askVidaaPin());
  }

  Future<void> _chooseVidaa(VidaaInfo tv) async {
    await _closeTv();
    _tv = null;
    _lg = null;
    final app = await source.vidaa();
    if (app == null) return _fail('El instalador no lleva la app para esta tele');
    _vidaa = _VidaaVisit(tv, app, await source.vidaaIdentity());
    _version = app.version;
    final known = store.tv(tv.id) ?? KnownTv(id: tv.id, host: tv.host, name: tv.name);
    await store.rememberTv(known.copyWith(host: tv.host, name: tv.name, app: TvApp.vidaa));
    await _decideVidaa();
  }

  VidaaRemote _vidaaRemote(VidaaInfo tv, VidaaIdentity? identity, {Duration? patience}) =>
      VidaaRemote(tv, identity: identity, port: vidaaPorts.control, patience: patience ?? pace.call * 2, pause: pace.look * 0.7);

  /// Entra en la tele, si se acuerda del móvil, y pone la app. Si no, le pide un número.
  Future<void> _decideVidaa() async {
    final vidaa = _vidaa!;
    if (_screen != Screen.looking) _go(Screen.looking);
    final isHere = _stay();
    await phone.useWifi(true);
    if ((await phone.connection()).networks.isEmpty) return isHere() ? _go(Screen.noWifi) : null;
    final pass = VidaaPass.parse(store.tv(vidaa.tv.id)?.pass ?? '');
    if (pass == null) return isHere() ? _askVidaaPin() : null;
    try {
      final installer = await _vidaaRemote(vidaa.tv, vidaa.identity).enter(pass);
      if (!isHere()) return installer.close();
      vidaa.installer = installer;
      await _remember((known) => known.copyWith(pass: installer.pass.toText()));
      if (isHere()) await _installVidaa();
    } on TvException catch (error) {
      _noteVidaa(error);
      if (!isHere()) return;
      // Se ha olvidado de este móvil: se empieza de nuevo, con el mismo nombre.
      error.problem == TvProblem.rejected ? await _askVidaaPin() : _loseVidaa(error);
    }
  }

  /// Pide a la tele que enseñe un número, y se queda esperando a que lo escriban.
  Future<void> _askVidaaPin() async {
    final vidaa = _vidaa!..close();
    if (_screen != Screen.looking) _go(Screen.looking);
    final isHere = _stay();
    try {
      final pairing = await _vidaaRemote(vidaa.tv, vidaa.identity).askPin(known: VidaaPass.parse(store.tv(vidaa.tv.id)?.pass ?? ''));
      if (!isHere()) return pairing.close();
      vidaa
        ..pairing = pairing
        ..pin = '';
      _go(Screen.vidaaPin);
    } on TvException catch (error) {
      _noteVidaa(error);
      if (!isHere()) return;
      // Hay teles que no dejan entrar a nadie de fuera, y no hay nada que la persona pueda hacer.
      error.problem == TvProblem.rejected ? _go(Screen.tooOld) : _loseVidaa(error);
    }
  }

  Future<void> _tryVidaaPin() async {
    final vidaa = _vidaa!;
    final pin = vidaa.pin;
    // Le ha dado al botón sin acabar de escribirlo.
    if (pin.length < vidaaPinLength) return;
    _go(Screen.looking);
    final isHere = _stay();
    try {
      final pass = await vidaa.pairing?.confirm(pin);
      _note('vidaa pin: ${pass == null ? 'wrong' : 'ok'}');
      if (!isHere()) return;
      if (pass == null) {
        // La tele ya lo ha quitado: hay que pedirle otro.
        vidaa.isPinWrong = true;
        return await _askVidaaPin();
      }
      await _remember((known) => known.copyWith(pass: pass.toText()));
      vidaa
        ..close()
        ..isPinWrong = false;
      final installer = await _vidaaRemote(vidaa.tv, vidaa.identity).enter(pass);
      if (!isHere()) return installer.close();
      vidaa.installer = installer;
      await _installVidaa();
    } on TvException catch (error) {
      _noteVidaa(error);
      if (!isHere()) return;
      // Mientras lo escribía, la tele ha colgado: que enseñe otro.
      if (error.problem == TvProblem.lost && ++vidaa.lostTries <= 2) {
        vidaa.isPinWrong = true;
        return await _askVidaaPin();
      }
      _loseVidaa(error);
    }
  }

  /// Pone el icono y abre la app.
  Future<void> _installVidaa() async {
    final vidaa = _vidaa!;
    if (_screen != Screen.preparing) _go(Screen.preparing);
    final isHere = _stay();
    try {
      final installer = vidaa.installer!;
      // Si ya está, no se vuelve a poner: la página se pone al día sola.
      final isThere = await installer.has(vidaa.app) || await installer.install(vidaa.app);
      _note('install: ${isThere ? 'ok' : 'not there'}');
      if (!isHere()) return;
      if (!isThere) return _fail('La tele no ha puesto el icono');
      await _remember((known) => known.copyWith(version: vidaa.app.version));
      await installer.launch(vidaa.app);
      if (!isHere()) return;
      vidaa
        ..close()
        ..lostTries = 0;
      _go(Screen.done);
      _past.clear();
    } on TvException catch (error) {
      _noteVidaa(error);
      if (isHere()) _loseVidaa(error);
    }
  }

  void _noteVidaa(TvException error) {
    _lastProblem = '$error';
    _note('vidaa: ${error.problem.name}');
  }

  /// Si se corta una y otra vez sin que se haya ido, insistir no sirve de nada.
  void _loseVidaa(TvException error) => _go(error.problem == TvProblem.refused || ++_vidaa!.lostTries > 2 ? Screen.trouble : Screen.lostTv);

  /// Espera a que vuelva la tele, y sigue.
  Future<void> _watchVidaaBack() async {
    final vidaa = _vidaa!..close();
    final isHere = _stay();
    while (isHere()) {
      await Guide._pause(pace.look);
      if (!isHere()) return;
      if ((await phone.connection()).networks.isEmpty && isHere()) return _go(Screen.noWifi);
      final found = await _locate(vidaa.tv.id);
      if (!isHere()) return;
      if (found is! VidaaInfo) continue;
      vidaa.tv = found;
      await _remember((known) => known.copyWith(host: found.host));
      if (isHere()) return _decideVidaa();
    }
  }

  /// Si [known] dice que ya no tiene la app. Si no contesta o no deja entrar, se supone que sí está.
  Future<bool> _isGoneFromVidaa(KnownTv known) async {
    final (app, pass) = (await source.vidaa(), VidaaPass.parse(known.pass));
    if (app == null || pass == null) return false;
    final tv = VidaaInfo(host: known.host, id: known.id, brand: pass.brand);
    try {
      final installer = await _vidaaRemote(tv, await source.vidaaIdentity(), patience: pace.knock).enter(pass);
      try {
        await store.rememberTv(known.copyWith(pass: installer.pass.toText()));
        // Con otra dirección no se ha ido: hay que cambiarla, y eso ya se sabe por la versión.
        return !await installer.hasIcon(app.id);
      } finally {
        installer.close();
      }
    } on TvException {
      return false;
    }
  }
}
