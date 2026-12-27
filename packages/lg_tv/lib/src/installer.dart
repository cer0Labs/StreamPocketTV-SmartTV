import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' show MD5Digest;
import 'package:tv_core/tv_core.dart';

import 'key.dart';
import 'package.dart';
import 'shell.dart';

/// Dónde deja copiar paquetes la tele.
const _folder = '/media/developer/temp';

/// De cuánto del final se mira que haya llegado bien. Es lo que mira la herramienta de LG.
const _checkedBytes = 200;

/// Cuánto puede estar la tele sin decir nada mientras instala.
const _installPatience = Duration(minutes: 3);
const _retries = 3;

/// Lo que ha contestado la tele al instalar.
class LgInstallReport {
  const LgInstallReport({required this.state, this.reason = ''});

  /// Lee [answer], si es la definitiva. Nulo si aún está en ello.
  static LgInstallReport? parse(Map<String, Object?> answer) {
    if (answer['returnValue'] == false) {
      return LgInstallReport(state: 'FAILED', reason: '${answer['errorText'] ?? answer['errorMessage'] ?? ''}');
    }
    // La primera contestación solo dice que ha entendido la pregunta.
    if (answer['details'] case {'state': final String state} && final Map<String, Object?> details) {
      final report = LgInstallReport(state: state, reason: '${details['reason'] ?? ''}');
      if (report.isDone || state.toLowerCase().contains('failed')) return report;
    }
    return null;
  }

  /// En qué ha quedado, con las palabras de la tele.
  final String state;

  /// Por qué ha fallado, con las palabras de la tele. Es para el registro, no para enseñarlo.
  final String reason;

  /// Si ha hecho lo que se le pedía.
  bool get isDone => RegExp(r'installed|removed|^success', caseSensitive: false).hasMatch(state) && !state.toLowerCase().contains('failed');

  @override
  String toString() => reason.isEmpty ? state : '$state: $reason';
}

/// Una LG con el modo desarrollador, de la que se tiene la clave.
///
/// Solo le da órdenes que le da también la herramienta de LG: ese usuario puede muy poco, y con otras no se sabe qué pasaría.
class LgInstaller {
  LgInstaller(this.host, this.key, {this.port = shellPort, this.patience = const Duration(seconds: 10)});

  final String host;
  final LgKey key;
  final int port;

  /// Cuánto se espera a que la tele conteste a algo sencillo.
  final Duration patience;
  LgShell? _shell;

  /// Comprueba que la tele nos deja entrar. Falla con el motivo.
  Future<void> check() => _connected();

  /// La versión instalada de [appId], o nulo si no está.
  Future<String?> installedVersion(String appId) => _retrying((shell) async {
    final answer = await shell.ask('com.webos.applicationManager/dev/listApps', const {'subscribe': false}, patience: patience);
    final apps = answer['apps'];
    if (apps is! List<Object?>) throw TvException(TvProblem.refused, 'listApps: ${answer['errorText'] ?? ''}');
    for (final app in apps) {
      if (app case {'id': final String id} when id == appId) return '${(app as Map<String, Object?>)['version'] ?? ''}';
    }
    return null;
  });

  /// Copia [package] y lo instala, o lo actualiza si ya estaba. [onProgress] va de 0 a 1.
  Future<LgInstallReport> install(LgPackage package, {void Function(double progress)? onProgress}) async {
    final path = '$_folder/${package.appId}.ipk';
    await _retrying((shell) async {
      await shell.run('/usr/bin/test -d $_folder || /bin/mkdir -p $_folder', patience: patience);
      // La tele no dice por dónde va al instalar: copiar es casi todo lo que se puede contar.
      await shell.upload(package.bytes, path, onProgress: (progress) => onProgress?.call(progress * 0.8));
      // Que el final sea el mismo es que ha llegado entero.
      final end = Uint8List.sublistView(package.bytes, max(0, package.bytes.length - _checkedBytes));
      final print = await shell.run('/usr/bin/tail -c ${end.length} "$path" | /usr/bin/md5sum', patience: patience);
      if (print.split(' ').first.trim() != _md5Of(end)) throw const TvException(TvProblem.lost, 'ha llegado a medias');
    });
    // Instalar no se repite: si se corta a medias, no se sabe qué ha hecho.
    final shell = await _connected();
    final answer = await _dropping(
      shell.follow(
        'com.webos.appInstallService/dev/install',
        // El identificador es el que pone la herramienta de LG: la tele mira el de dentro del paquete.
        {'id': 'com.ares.defaultName', 'ipkUrl': path, 'subscribe': true},
        isLast: (answer) => LgInstallReport.parse(answer) != null,
        patience: _installPatience,
      ),
    );
    final report = LgInstallReport.parse(answer)!;
    // Lo copiado se queda en ella y acaba llenándola. Si no se puede borrar, no pasa nada.
    await _retrying((shell) => shell.run('/bin/rm -f "$path"', patience: patience)).then((_) {}, onError: (_) {});
    if (report.isDone) onProgress?.call(1);
    return report;
  }

  /// Quita la app, con sus datos. Falso si sigue ahí.
  Future<bool> remove(String appId) async {
    _mustBeAppId(appId);
    await _retrying(
      (shell) => shell.follow(
        'com.webos.appInstallService/dev/remove',
        {'id': appId, 'subscribe': true},
        isLast: (answer) => LgInstallReport.parse(answer) != null,
        patience: const Duration(seconds: 60),
      ),
    );
    return await installedVersion(appId) == null;
  }

  /// El identificador del plazo del modo desarrollador, con el que se alarga ([renewTerm]). Nulo si no se puede leer. Quien lo tenga puede
  /// alargarlo, y nada más; aun así, ni se enseña ni se registra.
  ///
  /// Esta orden no la da la herramienta de LG, sino Dev Manager y otros.
  Future<String?> termToken() async {
    try {
      final text = (await _dropping(
        _connected().then((shell) => shell.run('cat /var/luna/preferences/devmode_enabled', patience: patience)),
      )).trim();
      return RegExp(r'^[0-9a-zA-Z]{8,128}$').hasMatch(text) ? text : null;
    } on TvException {
      return null;
    }
  }

  /// Abre la app en la tele. Con [termToken], le pasa el identificador del plazo para que lo alargue ella sola. Si no lo consigue no pasa nada:
  /// ya está instalada.
  Future<void> launch(String appId, {String? termToken}) {
    _mustBeAppId(appId);
    return _retrying(
      (shell) => shell.ask('com.webos.applicationManager/launch', {
        'id': appId,
        'subscribe': false,
        'params': {'devModeToken': ?termToken},
      }, patience: patience),
    ).then((_) {}, onError: (_) {});
  }

  /// Suelta la tele.
  void close() {
    _shell?.close();
    _shell = null;
  }

  static String _md5Of(Uint8List bytes) => MD5Digest().process(bytes).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  static void _mustBeAppId(String appId) {
    if (!LgPackage.isAppId(appId)) throw ArgumentError.value(appId, 'appId');
  }

  Future<LgShell> _connected() async {
    final open = _shell;
    if (open != null && !open.isOver) return open;
    return _shell = await LgShell.open(host, key, port: port, timeout: patience);
  }

  Future<T> _dropping<T>(Future<T> work) async {
    try {
      return await work;
    } on TvException {
      close();
      rethrow;
    }
  }

  /// Hace [work] con una conexión, y lo repite con otra si se corta.
  Future<T> _retrying<T>(Future<T> Function(LgShell shell) work) async {
    for (var attempt = 1; ; attempt++) {
      try {
        return await _dropping(_connected().then(work));
      } on TvException catch (error) {
        const passing = {TvProblem.lost, TvProblem.silent};
        if (attempt == _retries || !passing.contains(error.problem)) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
      }
    }
  }
}
