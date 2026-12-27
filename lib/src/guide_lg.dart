part of 'guide.dart';

/// Los puertos de una LG. Solo cambian en los tests.
typedef LgTvPorts = ({LgPorts info, int key, int shell});

/// Dónde se hace la cuenta que pide LG.
final _lgPage = Uri.https('webostv.developer.lge.com');

/// Lo que se lleva hecho con una tele LG desde que se ha elegido.
class _LgVisit {
  _LgVisit(this.tv);

  LgInfo tv;

  /// El paquete que le va.
  TvApp get app => tv.isOld ? TvApp.lgOld : TvApp.lg;

  /// La clave que abre la tele. Nula hasta que se escriba bien su código.
  LgKey? key;

  /// Esa clave, tal como la da la tele: cifrada.
  String locked = '';
  LgInstaller? installer;

  /// Las pantallas en las que ya ha dicho que no: la segunda vez se le explica de otra manera.
  final refused = <Screen>{};

  /// Si el código que ha escrito no era.
  bool isCodeWrong = false;
  String code = '';
  int lostTries = 0;

  /// El identificador del plazo del modo desarrollador. Nulo si no se puede leer.
  String? token;

  /// Lo que contesta LG al pedirle que lo alargue: ya apuntado, cuando acabe.
  Future<void>? renewal;

  /// Lo último que ha contestado la tele, para apuntar solo los cambios.
  LgSetup? told;
}

/// Los pasos de una LG. Al contrario que en una Samsung, el móvil no puede hacer de mando: lo que hay que encender en la tele lo enciende la
/// persona, y el móvil lo nota y sigue solo.
extension _LgSteps on Guide {
  /// Lo que hace cada botón de las pantallas de LG. Los demás los hace la pantalla: cerrar la app, compartir…
  void _answerLg(int button) {
    final lg = _lg;
    if (lg == null) return;
    switch ((_screen, button)) {
      case (Screen.lgAccount || Screen.lgNoEntry, 0):
        _start(phone.openPage(_lgPage));
      case (Screen.lgAccount, _):
        _go(Screen.lgStore);
      case (Screen.lgStore, 0) || (Screen.lgNoEntry, _):
        _go(Screen.lgSignIn);
      case (Screen.lgSignIn, 0):
        _go(Screen.lgModeOn);
      case (Screen.lgSignIn, _):
        _go(Screen.lgNoEntry);
      case (Screen.lgModeOn, 0):
        _go(Screen.lgSignIn);
      case (Screen.lgCode, 0):
        _start(_tryLgCode());
      case (Screen.lgStore || Screen.lgModeOn || Screen.lgKeyServer || Screen.lgCode, _):
        lg.refused.add(_screen);
        lg.isCodeWrong = false;
        _redraw();
      case (Screen.lgRestarting, _):
        _start(_decideLg());
      case (Screen.done, 0) || (Screen.anotherDay, _):
        _go(Screen.lgKeep);
      default:
        break;
    }
  }

  Future<void> _chooseLg(LgInfo tv) async {
    await _closeTv();
    final lg = _lg = _LgVisit(tv);
    _tv = null;
    _vidaa = null;
    if (tv.isTooOld) return _go(Screen.tooOld);
    final known = store.tv(tv.id) ?? KnownTv(id: tv.id, host: tv.host, name: tv.name);
    await store.rememberTv(known.copyWith(host: tv.host, name: tv.name, app: lg.app));
    if (known.key.isNotEmpty) lg.key = LgKey.open(known.key, known.code);
    // Mirar si hay una más nueva tarda: se va haciendo mientras la persona prepara la tele.
    _latestLgFor(lg.app).ignore();
    await _decideLg();
  }

  /// Mira cómo está la tele y va a lo que le falte.
  Future<void> _decideLg() async {
    final lg = _lg!;
    if (_screen != Screen.looking) _go(Screen.looking);
    final isHere = _stay();
    await phone.useWifi(true);
    if ((await phone.connection()).networks.isEmpty) return isHere() ? _go(Screen.noWifi) : null;
    final setup = await _readLg();
    if (!isHere()) return;
    switch (setup) {
      case LgSetup.away:
        _go(Screen.turnOnTv);
      case LgSetup.developerOff:
        // Si ya se le puso la app, la cuenta está hecha y Developer Mode sigue en la tele: solo hay que volver a encenderlo.
        _go(store.tv(lg.tv.id)?.version.isNotEmpty ?? false ? Screen.lgSignIn : Screen.lgAccount);
      case LgSetup.keyServerOff:
        _go(Screen.lgKeyServer);
      case LgSetup.ready:
        lg.key == null ? await _fetchLgKey() : await _installLg();
    }
  }

  Future<LgSetup> _readLg() async {
    final lg = _lg!;
    final setup = await readLgSetup(
      lg.tv.host,
      hasKey: lg.key != null,
      ports: lgPorts.info,
      shell: lgPorts.shell,
      key: lgPorts.key,
      timeout: pace.knock,
    );
    if (setup != lg.told) _note('lg: ${(lg.told = setup).name}');
    return setup;
  }

  /// Mientras la persona prepara la tele, mira si ya lo ha hecho. Al encenderlo, la tele se reinicia: deja de contestar.
  Future<void> _watchLgMode() async {
    final isHere = _stay();
    while (isHere()) {
      await Guide._pause(pace.look);
      if (!isHere()) return;
      final setup = await _readLg();
      if (!isHere()) return;
      switch (setup) {
        case LgSetup.keyServerOff || LgSetup.ready:
          return _decideLg();
        case LgSetup.away when _screen == Screen.lgModeOn:
          return _go(Screen.lgRestarting);
        case LgSetup.away || LgSetup.developerOff:
          break;
      }
    }
  }

  /// Espera a que la tele acabe de encenderse. Contesta antes de dejar entrar: hay que darle un rato.
  Future<void> _watchLgRestart() async {
    final isHere = _stay();
    final start = DateTime.now();
    DateTime? closedSince;
    while (isHere()) {
      await Guide._pause(pace.look);
      if (!isHere()) return;
      final setup = await _readLg();
      if (!isHere()) return;
      switch (setup) {
        case LgSetup.keyServerOff || LgSetup.ready:
          return _decideLg();
        case LgSetup.developerOff:
          closedSince ??= DateTime.now();
          if (DateTime.now().difference(closedSince) < pace.black) continue;
          // Se ha encendido, pero sin lo que hacía falta.
          _lg!.refused.add(Screen.lgModeOn);
          return _go(Screen.lgModeOn);
        case LgSetup.away:
          closedSince = null;
          if (DateTime.now().difference(start) > pace.closed) return _go(Screen.turnOnTv);
      }
    }
  }

  /// Espera a que la persona encienda «Key Server».
  Future<void> _watchLgKey() async {
    final isHere = _stay();
    var (away, off) = (0, 0);
    while (isHere()) {
      final setup = await _readLg();
      if (!isHere()) return;
      if (setup == LgSetup.ready) return _fetchLgKey();
      away = setup == LgSetup.away ? away + 1 : 0;
      off = setup == LgSetup.developerOff ? off + 1 : 0;
      if (away >= 2) return _go(Screen.lgRestarting);
      if (off >= 3) return _go(Screen.lgModeOn);
      await Guide._pause(pace.look);
    }
  }

  /// Le pide su clave a la tele. Está cifrada: el código lo tiene que leer la persona.
  Future<void> _fetchLgKey() async {
    final isHere = _stay();
    try {
      final locked = await LgKey.fetch(_lg!.tv.host, port: lgPorts.key);
      if (!isHere()) return;
      _lg!.locked = locked;
      _go(Screen.lgCode);
    } on TvException catch (error) {
      _lastProblem = '$error';
      if (!isHere()) return;
      // Acababa de encenderlo: se vuelve a mirar.
      if (_screen != Screen.lgKeyServer) return _go(Screen.lgKeyServer);
      await Guide._pause(pace.look);
      if (isHere()) await _watchLgKey();
    }
  }

  Future<void> _tryLgCode() async {
    final lg = _lg!;
    final isHere = _stay();
    var key = LgKey.open(lg.locked, lg.code);
    if (key == null && lg.code.length == lgCodeLength) {
      // Al apagar y encender «Key Server» puede haber cambiado de clave, y con ella de código.
      try {
        lg.locked = await LgKey.fetch(lg.tv.host, port: lgPorts.key);
        key = LgKey.open(lg.locked, lg.code);
      } on TvException {
        // Ya no la da: vale la que se tenía.
      }
      if (!isHere()) return;
    }
    _note('lg code: ${key == null ? 'wrong' : 'ok'}');
    lg.isCodeWrong = key == null;
    if (key == null) return _redraw();
    lg.key = key;
    await _remember((known) => known.copyWith(key: key!.pem, code: key.code));
    if (isHere()) await _installLg();
  }

  Future<void> _installLg() async {
    final lg = _lg!;
    if (_screen != Screen.preparing) _go(Screen.preparing);
    var isHere = _stay();
    try {
      final package = await _latestLgFor(lg.app);
      if (!isHere()) return;
      if (package == null) return _fail('El instalador no lleva la app para esta tele');
      _version = package.version;
      final installer = lg.installer ??= LgInstaller(lg.tv.host, lg.key!, port: lgPorts.shell, patience: pace.call * 2);
      final installed = await installer.installedVersion(package.appId);
      if (!isHere()) return;
      if (lg.renewal == null) {
        lg.token = await installer.termToken();
        if (!isHere()) return;
        // LG puede tardar en contestar: se le pregunta ya, y mientras se copia la app.
        lg.renewal = _renewLg(lg.tv.id, lg.token)..ignore();
      }
      // Otro móvil puede haber puesto ya una más nueva.
      if (installed != null && compareVersions(installed, package.version) >= 0) return await _finishLg(package.appId, installed);
      _progress = 0;
      _go(Screen.installing);
      isHere = _stay();
      final report = await installer.install(
        package,
        onProgress: (progress) {
          if (!isHere() || progress <= _progress) return;
          _progress = progress;
          _redraw();
        },
      );
      // Que lo diga ella no basta: se mira si está.
      final isThere = report.isDone && await installer.installedVersion(package.appId) == package.version;
      _note('install: ${isThere ? 'ok' : report.state}');
      if (!isHere()) return;
      if (isThere) return await _finishLg(package.appId, package.version);
      _fail('$report');
    } on TvException catch (error) {
      _lastProblem = '$error';
      _note('lg: ${error.problem.name}');
      if (!isHere()) return;
      switch (error.problem) {
        case TvProblem.rejected:
          // Ya no le vale la clave que teníamos: que dé otra.
          lg.key = null;
          await _closeTv();
          await _remember((known) => known.copyWith(key: '', code: ''));
          if (isHere()) _go(Screen.lgKeyServer);
        case TvProblem.refused:
          _go(Screen.trouble);
        default:
          // Si se corta una y otra vez sin que se haya ido, insistir no sirve de nada.
          _go(++lg.lostTries > 2 ? Screen.trouble : Screen.lostTv);
      }
    }
  }

  Future<void> _finishLg(String appId, String installed) async {
    final lg = _lg!;
    _version = installed;
    await _remember((known) => known.copyWith(version: installed));
    // Se le pasa aunque LG no haya contestado todavía: la app lo intentará por su cuenta.
    await lg.installer!.launch(appId, termToken: lg.token);
    await _closeTv();
    lg.lostTries = 0;
    // De su respuesta depende lo que se le dice al acabar. Pero la app ya está puesta: no se le hace esperar mucho a nadie.
    await lg.renewal?.timeout(pace.knock, onTimeout: () {});
    _go(Screen.done);
    _past.clear();
  }

  /// Alarga el plazo de la tele [id] una vez desde aquí, para saber si se puede, y lo apunta. Después lo hace la app cada vez que se abra.
  Future<void> _renewLg(String id, String? token) async {
    final left = token == null ? null : await renewTerm(token, server: lgServer);
    _note('lg term: ${left == null ? 'by hand' : '${left.inHours} h'}');
    if (store.tv(id) case final known?) await store.rememberTv(known.copyWith(renews: left != null));
  }

  /// Espera a que vuelva la tele, y sigue.
  Future<void> _watchLgBack() async {
    final lg = _lg!;
    final isHere = _stay();
    await _closeTv();
    // Se pudo cortar a medias: se pregunta otra vez.
    lg.renewal = null;
    for (var tries = 1; isHere(); tries++) {
      await Guide._pause(pace.look);
      if (!isHere()) return;
      final setup = await _readLg();
      if (!isHere()) return;
      if (setup != LgSetup.away) return _decideLg();
      if ((await phone.connection()).networks.isEmpty && isHere()) return _go(Screen.noWifi);
      // Se había ido de verdad.
      lg.lostTries = 0;
      if (tries % 6 != 0) continue;
      final moved = await _locate(lg.tv.id);
      if (!isHere()) return;
      if (moved is! LgInfo) continue;
      lg.tv = moved;
      await _remember((known) => known.copyWith(host: moved.host));
    }
  }

  /// Si [known] ya no tiene la app: la tele la borra cuando se acaba el plazo del modo desarrollador. Si no contesta, se supone que sí está. Y si
  /// está, ya que se ha llamado, se le alarga el plazo.
  Future<bool> _isGoneFromLg(KnownTv known) async {
    if ((await LgInfo.read(known.host, ports: lgPorts.info, timeout: pace.knock))?.id != known.id) return false;
    final key = LgKey.open(known.key, known.code);
    final setup = await readLgSetup(
      known.host,
      hasKey: true,
      ports: lgPorts.info,
      shell: lgPorts.shell,
      key: lgPorts.key,
      timeout: pace.knock,
    );
    if (setup == LgSetup.developerOff) return true;
    if (setup != LgSetup.ready || key == null) return false;
    final installer = LgInstaller(known.host, key, port: lgPorts.shell, patience: pace.call);
    try {
      if (await installer.installedVersion(TvAppSource.lgAppId) == null) return true;
      // Preguntar a LG puede tardar, y no hay nada que esperar.
      if (await installer.termToken() case final token?) renewTerm(token, server: lgServer).ignore();
      return false;
    } on TvException {
      return false;
    } finally {
      installer.close();
    }
  }
}
