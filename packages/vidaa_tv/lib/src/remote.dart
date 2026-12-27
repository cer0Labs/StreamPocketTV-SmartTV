import 'dart:convert';
import 'dart:math';

import 'package:tv_core/tv_core.dart';

import 'app.dart';
import 'credentials.dart';
import 'link.dart';
import 'pass.dart';
import 'vidaa_info.dart';

/// Desde qué versión de la forma de entrar vale la nueva.
const _modernProtocol = 3290;

/// Entra en una tele con VIDAA, como lo hace su app para el móvil.
class VidaaRemote {
  const VidaaRemote(
    this.tv, {
    this.identity,
    this.port = 36669,
    this.patience = const Duration(seconds: 10),
    this.pause = const Duration(seconds: 2),
  });

  final VidaaInfo tv;

  /// Lo que piden las modernas. Sin él, puede que no dejen entrar.
  final VidaaIdentity? identity;
  final int port;

  /// Cuánto se espera a que conteste a algo sencillo.
  final Duration patience;

  /// Cada cuánto se mira si ya ha puesto el icono.
  final Duration pause;

  /// Le pide a la tele que enseñe un número en la pantalla, y deja la conexión abierta hasta que se escriba en el móvil. Con [known], el pase de
  /// otra vez, no se le presenta como si fuera otro móvil. Falla con [TvProblem.rejected] si la tele no deja entrar de ninguna manera.
  Future<VidaaPairing> askPin({VidaaPass? known}) async {
    final device = known?.device ?? _newDevice();
    final (:link, :profile, :client, :username) = await _enter(device, known?.profile);
    try {
      final pairing = VidaaPairing._(
        link,
        VidaaPass(device: device, client: client, username: username, profile: profile, brand: tv.brand),
        patience,
      );
      await pairing._start();
      return pairing;
    } catch (_) {
      link.close();
      rethrow;
    }
  }

  /// Prueba las maneras de entrar, una vez cada una, empezando por la que más probabilidades tiene. A la siguiente solo se pasa si la tele ha
  /// dicho que no: un corte no se arregla con otra contraseña.
  Future<({VidaaLink link, VidaaProfile profile, String client, String username})> _enter(String device, VidaaProfile? first) async {
    // Hay teles que, si se les entra mal, no hacen caso durante un rato: por eso importa el orden.
    final likely = first ?? ((tv.protocol ?? _modernProtocol) >= _modernProtocol ? VidaaProfile.modern : VidaaProfile.static);
    TvException? refusal;
    for (final profile in {likely, ...VidaaProfile.values}) {
      final credentials = vidaaCredentials(profile, device: device, brand: tv.brand, time: DateTime.now().add(tv.clock));
      try {
        final link = await _open(credentials, profile);
        return (link: link, profile: profile, client: credentials.client, username: credentials.username);
      } on TvException catch (error) {
        if (error.problem != TvProblem.rejected) rethrow;
        refusal = TvException(TvProblem.rejected, [?refusal?.detail, '${profile.name}: ${error.detail}'].join('; '));
      }
    }
    throw refusal!;
  }

  Future<VidaaLink> _open(VidaaCredentials credentials, VidaaProfile profile) => VidaaLink.open(
    tv.host,
    port: port,
    // En las antiguas, el nombre de la conexión es otro que el que se usa al hablar, y no se puede repetir.
    client: profile == VidaaProfile.static ? 'spt_${_newDevice().replaceAll(':', '')}' : credentials.client,
    username: credentials.username,
    password: credentials.password,
    identity: identity,
    patience: patience,
  );

  /// Entra con [pass], el pase que dio la tele. Si ha caducado, pide otro con él: hay que quedarse con [VidaaInstaller.pass]. Falla con
  /// [TvProblem.rejected] si ya no se acuerda de este móvil.
  Future<VidaaInstaller> enter(VidaaPass pass) async {
    var current = pass;
    final until = pass.until;
    // Con margen: más vale pedir otro antes de tiempo que quedarse a medias.
    if (!pass.isNameEnough && until != null && until.isBefore(DateTime.now().add(const Duration(hours: 1)))) current = await _renew(pass);
    try {
      return await _install(current);
    } on TvException catch (error) {
      if (error.problem != TvProblem.rejected || current.isNameEnough || current != pass) rethrow;
      return await _install(await _renew(pass));
    }
  }

  Future<VidaaInstaller> _install(VidaaPass pass) async {
    final link = await _openWith(pass, pass.access);
    final installer = VidaaInstaller._(link, pass, patience, pause);
    try {
      await link.subscribe([installer._mine('ui_service/data/applist')]);
      return installer;
    } catch (_) {
      link.close();
      rethrow;
    }
  }

  Future<VidaaLink> _openWith(VidaaPass pass, String token) => _open((
    client: pass.client,
    username: pass.username,
    password: pass.isNameEnough
        ? vidaaCredentials(pass.profile, device: pass.device, brand: pass.brand, time: DateTime.now()).password
        : token,
  ), pass.profile);

  Future<VidaaPass> _renew(VidaaPass pass) async {
    final link = await _openWith(pass, pass.refresh);
    try {
      final reply = '/remoteapp/mobile/${pass.client}/platform_service/data/tokenissuance';
      await link.subscribe([reply]);
      final answer = await link.hear(
        reply,
        () => link.say('/remoteapp/tv/platform_service/${pass.client}/data/gettoken', jsonEncode({'refreshtoken': pass.refresh})),
        patience: patience,
      );
      final renewed = pass.withTokens(_read(answer));
      // Sin otro pase, es como si no se acordara: hay que emparejarse de nuevo.
      if (renewed == null) throw const TvException(TvProblem.rejected, 'renew');
      return renewed;
    } finally {
      link.close();
    }
  }

  /// Un nombre inventado, con forma de dirección MAC. No es la del móvil ni la de la tele.
  static String _newDevice() {
    final random = Random.secure();
    // El segundo bit dice que es inventada, y el primero, que es de un solo aparato.
    return [
      for (var i = 0; i < 6; i++) i == 0 ? random.nextInt(256) & 0xfc | 2 : random.nextInt(256),
    ].map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(':');
  }
}

/// La tele está enseñando un número y espera a que se escriba en el móvil. Lo quita ella sola en cosa de un minuto.
class VidaaPairing {
  VidaaPairing._(this._link, this._pass, this._patience);

  final VidaaLink _link;
  final VidaaPass _pass;
  final Duration _patience;

  String _mine(String what) => '/remoteapp/mobile/${_pass.client}/$what';
  String _hers(String what) => '/remoteapp/tv/${what.replaceFirst('/', '/${_pass.client}/')}';

  Future<void> _start() async {
    await _link.subscribe([
      for (final what in ['authentication', 'authenticationcode', 'applist']) _mine('ui_service/data/$what'),
      _mine('platform_service/data/tokenissuance'),
    ]);
    // Las antiguas lo enseñan al preguntarles cualquier cosa; las demás, al presentarse.
    for (final (action, text) in [
      if (_pass.profile == VidaaProfile.static) ('gettvstate', ''),
      ('vidaa_app_connect', jsonEncode({'app_version': 2, 'connect_result': 0, 'device_type': 'Mobile App'})),
    ]) {
      final isShown = await _link.hear(
        _mine('ui_service/data/authentication'),
        () => _link.say(_hers('ui_service/actions/$action'), text),
        patience: _patience,
      );
      if (isShown != null) return;
    }
    throw const TvException(TvProblem.silent, 'no enseña el número');
  }

  /// Le da a la tele el número [pin]. Da el pase para entrar siempre, o nulo si no era ese o ha tardado demasiado: entonces hay que pedir otro.
  Future<VidaaPass?> confirm(String pin) async {
    final code = int.tryParse(pin);
    if (code == null) return null;
    final answer = await _link.hear(
      _mine('ui_service/data/authenticationcode'),
      () => _link.say(_hers('ui_service/actions/authenticationcode'), jsonEncode({'authNum': code})),
      patience: _patience,
    );
    if (_read(answer) case {'result': 1}) {
      final tokens = await _link.hear(_mine('platform_service/data/tokenissuance'), () {
        _link
          ..say(_hers('platform_service/data/gettoken'), jsonEncode({'refreshtoken': ''}))
          ..say(_hers('ui_service/actions/authenticationcodeclose'), '');
      }, patience: _patience);
      if (_pass.withTokens(_read(tokens)) case final pass?) return pass;
      // Las antiguas no dan clave: se conforman con el nombre. Pero hay que comprobar que ya le hacen caso.
      final apps = await _link.hear(
        _mine('ui_service/data/applist'),
        () => _link.say(_hers('ui_service/actions/applist'), '0'),
        patience: _patience,
      );
      if (_pass.profile == VidaaProfile.static && _read(apps) is List<Object?>) return _pass;
      throw const TvException(TvProblem.refused, 'no da el pase');
    }
    return null;
  }

  /// Si la tele sigue ahí.
  bool get isOpen => _link.isOpen;

  /// Lo deja.
  void close() => _link.close();
}

/// Una tele en la que ya se ha entrado.
class VidaaInstaller {
  VidaaInstaller._(this._link, this.pass, this._patience, this._pause);

  final VidaaLink _link;

  /// El pase con el que se ha entrado, que puede ser más nuevo que el que se tenía.
  final VidaaPass pass;
  final Duration _patience;
  final Duration _pause;

  /// Cuántas veces se mira si ha puesto el icono. Recién encendida, tarda un rato en hacer caso.
  static const _looks = 8;

  String _mine(String what) => '/remoteapp/mobile/${pass.client}/$what';
  void _tell(String action, String text) => _link.say('/remoteapp/tv/ui_service/${pass.client}/actions/$action', text);

  /// Las apps que tiene. Falla si no contesta.
  Future<List<Object?>> _apps() async {
    final answer = await _link.hear(_mine('ui_service/data/applist'), () => _tell('applist', '0'), patience: _patience);
    if (answer == null) throw const TvException(TvProblem.silent, 'applist');
    return switch (_read(answer)) {
      final List<Object?> apps => apps,
      _ => throw const TvException(TvProblem.refused, 'applist'),
    };
  }

  /// Si tiene el icono de [app] y, hasta donde dice la tele, abre la dirección que toca: las hay que no lo dicen.
  Future<bool> has(VidaaApp app) async => _iconsOf(app.id, await _apps()).any((icon) {
    final addresses = [
      for (final key in ['url', 'appUrl', 'URL']) icon[key],
    ].whereType<String>().where((address) => address.isNotEmpty);
    return addresses.every((address) => address == app.address);
  });

  /// Si tiene un icono con el identificador [id], abra lo que abra.
  Future<bool> hasIcon(String id) async => _iconsOf(id, await _apps()).isNotEmpty;

  /// Unas teles le llaman de una manera al identificador, y otras de otra.
  static Iterable<Map<String, Object?>> _iconsOf(String id, List<Object?> apps) => apps.whereType<Map<String, Object?>>().where(
    (app) => ['appId', 'Id', 'mediaId'].any((key) => '${app[key]}'.toLowerCase() == id.toLowerCase()),
  );

  /// Pone el icono de [app], o cambia el que había. Falso si la tele no dice que lo tenga.
  Future<bool> install(VidaaApp app) async {
    final request = jsonEncode({
      'type': 'app_install',
      'app_info': {
        'Title': app.name,
        // Las apps que no son de la tienda.
        'StoreType': 99,
        'mediaId': app.id,
        'Id': app.id,
        'Image': app.icon,
        'URL': app.address,
        'configUrlDownload': 0,
        'configUrl': '',
      },
    });
    _tell('uievent', request);
    // No contesta a eso: hay que mirar si está.
    for (var look = 1; look <= _looks; look++) {
      await Future<void>.delayed(_pause);
      if (await has(app)) return true;
      // Puede que la primera vez no estuviera atendiendo.
      if (look == _looks ~/ 2) _tell('uievent', request);
    }
    return false;
  }

  /// La abre en la tele. No dice si lo ha hecho.
  Future<void> launch(VidaaApp app) async {
    _tell(
      'launchapp',
      jsonEncode({'appId': app.id, 'name': app.name, 'url': app.address, 'urlType': 37, 'appName': app.name, 'appUrl': app.address}),
    );
    // Si se cuelga nada más decírselo, puede no enterarse.
    await Future<void>.delayed(_pause);
  }

  /// Cuelga.
  void close() => _link.close();
}

/// Lo que dice [text], o nulo si no se entiende.
Object? _read(String? text) {
  try {
    return text == null ? null : jsonDecode(text);
  } on FormatException {
    return null;
  }
}
