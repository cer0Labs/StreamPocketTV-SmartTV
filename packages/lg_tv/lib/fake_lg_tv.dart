/// Una tele LG de mentira, para probar sin una de verdad. No forma parte de la app.
///
/// Imita lo que se sabe de las reales: cómo saludan en la red, según dos proyectos libres que hablan con ellas, y lo que hace con ellas la
/// herramienta de LG (`@webos-tools/cli`). Lo que haga bien aquí hay que verlo también en una tele.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' show MD5Digest;

import 'src/fake_identity.dart';
import 'src/fake_ssh.dart';
import 'src/key.dart';
import 'src/lg_info.dart';
import 'src/package.dart';

export 'src/fake_package.dart' show fakeIpk;

/// El LG de mentira que lleva la cuenta de los plazos.
class FakeLgAccount {
  FakeLgAccount._(this._server);

  static Future<FakeLgAccount> start() async {
    final lg = FakeLgAccount._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    lg._server.listen(lg._reply);
    return lg;
  }

  final HttpServer _server;
  Uri get address => Uri.parse('http://127.0.0.1:${_server.port}');

  /// El único identificador que conoce.
  final token = fakeTermToken;

  /// Lo que le queda.
  Duration left = const Duration(hours: 1000);

  /// Cuántas veces lo ha alargado.
  int renewals = 0;

  /// Lo que tarda en contestar.
  Duration delay = Duration.zero;

  /// Lo que contesta a todo, si no es lo suyo.
  String? answer;

  Future<void> stop() => _server.close(force: true);

  Future<void> _reply(HttpRequest request) async {
    await Future<void>.delayed(delay);
    final isKnown = request.uri.queryParameters['sessionToken'] == token;
    if (isKnown && request.uri.path == '/secure/ResetDevModeSession.dev') {
      left = const Duration(hours: 1000);
      renewals++;
    }
    String two(int number) => '${number % 60}'.padLeft(2, '0');
    request.response.write(
      answer ??
          jsonEncode(
            isKnown
                ? {'result': 'success', 'errorCode': '200', 'errorMsg': '${left.inHours}:${two(left.inMinutes)}:${two(left.inSeconds)}'}
                : {'result': 'fail', 'errorCode': '404', 'errorMsg': 'Not Found'},
          ),
    );
    request.response.close().ignore();
  }
}

/// El identificador de un plazo: 64 letras y números, como los de verdad.
const fakeTermToken = 'a1B2c3D4a1B2c3D4a1B2c3D4a1B2c3D4a1B2c3D4a1B2c3D4a1B2c3D4a1B2c3D4';

/// La tele LG de mentira. Se crea con [start] y se maneja como lo haría una persona: [turnDeveloperOn], [turnKeyServerOn]…
class FakeLgTv {
  FakeLgTv._(
    this._secure,
    this._plain,
    this._keyPort,
    this._shellPort, {
    required this.name,
    required this.model,
    required this.version,
    required this.isOld,
  });

  /// Enciende una tele en [address]. Con un puerto 0 se elige uno libre.
  static Future<FakeLgTv> start({
    String name = 'Tele del salón',
    String model = '43UQ75006LF',
    String version = '7.3.0',
    bool isOld = false,
    InternetAddress? address,
    LgPorts ports = (secure: 0, plain: 0),
    int keyPort = 0,
    int shellPort = 0,
  }) async {
    final host = address ?? InternetAddress.loopbackIPv4;
    final identity = SecurityContext()
      ..useCertificateChainBytes(ascii.encode(fakeCertificate))
      ..usePrivateKeyBytes(ascii.encode(fakeHostKey));
    final tv = FakeLgTv._(
      await HttpServer.bindSecure(host, ports.secure, identity),
      await HttpServer.bind(host, ports.plain),
      keyPort,
      shellPort,
      name: name,
      model: model,
      version: version,
      isOld: isOld,
    );
    tv._secure.listen(tv._greet);
    tv._plain.listen(tv._greet);
    // Se reservan los puertos: hay que saber cuáles son aunque aún no escuche nadie.
    final reserved = [
      for (final port in [keyPort, shellPort]) await ServerSocket.bind(host, port),
    ];
    tv._keyPort = reserved.first.port;
    tv._shellPort = reserved.last.port;
    for (final socket in reserved) {
      await socket.close();
    }
    return tv;
  }

  /// El código que enseña en pantalla con «Key Server» encendido.
  static const code = fakeCode;

  final HttpServer _secure;
  final HttpServer _plain;
  int _keyPort;
  int _shellPort;
  HttpServer? _keyServer;
  ServerSocket? _shellServer;
  final _connections = <FakeSsh>{};

  final String name;
  final String model;

  /// La versión del sistema por dentro: la 7 es webOS 22.
  final String version;

  /// Si su acceso SSH solo sabe lo de hace años.
  final bool isOld;

  InternetAddress get address => _secure.address;
  String get host => address.address;
  LgPorts get ports => (secure: _secure.port, plain: _plain.port);
  int get keyPort => _keyPort;
  int get shellPort => _shellPort;

  /// Las apps instaladas y su versión.
  final apps = <String, String>{};
  final launched = <String>[];

  /// Lo que se le pasó a la última app abierta.
  Map<String, Object?> launchParams = const {};

  /// El identificador del plazo.
  String termToken = fakeTermToken;

  /// Lo que se le ha copiado y no se ha borrado.
  final files = <String, Uint8List>{};

  /// Las órdenes que ha recibido.
  final orders = <String>[];

  /// Se llama con cada orden, para verlas pasar.
  void Function(String order)? onOrder;

  /// Si dice su modelo sin haberle pedido permiso. Las antiguas no.
  bool tellsModel = true;

  /// Por qué no instala, con sus palabras. Vacío si instala.
  String refusal = '';

  /// Cuántas veces va a cortar la conexión en cuanto le lleguen datos.
  int cuts = 0;

  /// Cuántas veces va a guardar solo la mitad de lo que se le copia.
  int losses = 0;

  /// Si se queda callada a mitad de instalar.
  bool hangs = false;

  /// Si tiene la red. Mientras se enciende, no.
  bool isOnline = true;

  /// La persona enciende el modo desarrollador, y la tele se reinicia, que tarda [time].
  Future<void> flipDeveloperMode({Duration time = Duration.zero}) async {
    isOnline = false;
    await _closeShell();
    await turnKeyServerOff();
    await Future<void>.delayed(time);
    isOnline = true;
    await turnDeveloperOn();
  }

  /// Enciende el modo desarrollador, ya reiniciada.
  Future<void> turnDeveloperOn() async {
    _shellServer ??= await ServerSocket.bind(_secure.address, _shellPort)
      ..listen((socket) {
        final allowed = LgKey.open(fakeKey, fakeCode)!.identities.first.toPublicKey().encode();
        _connections.add(FakeSsh(socket, isOld: isOld, hostKey: fakeHostKey, allowed: _forgetsKey ? Uint8List(0) : allowed, shell: _obey));
      });
  }

  /// Enciende «Key Server», que da la clave a quien la pida.
  Future<void> turnKeyServerOn() async {
    _keyServer ??= await HttpServer.bind(_secure.address, _keyPort)
      ..listen((request) {
        final isKey = request.uri.path == '/webos_rsa';
        request.response.statusCode = isKey ? HttpStatus.ok : HttpStatus.notFound;
        if (isKey) request.response.write(fakeKey);
        request.response.close().ignore();
      });
  }

  Future<void> turnKeyServerOff() async {
    await _keyServer?.close(force: true);
    _keyServer = null;
  }

  /// Deja de reconocer la clave que dio.
  void forgetKey() => _forgetsKey = true;

  /// La vuelve a reconocer.
  void rememberKey() => _forgetsKey = false;
  bool _forgetsKey = false;

  /// Se acaba el plazo del modo desarrollador: se apaga y se lleva las apps instaladas con él.
  Future<void> expire() async {
    apps.clear();
    await turnKeyServerOff();
    await _closeShell();
  }

  /// La apaga del todo.
  Future<void> stop() async {
    await turnKeyServerOff();
    await _closeShell();
    await _secure.close(force: true);
    await _plain.close(force: true);
  }

  /// Deja de escuchar, como cuando se apaga.
  Future<void> closeDoors() async {
    await turnKeyServerOff();
    await _closeShell();
  }

  Future<void> _closeShell() async {
    for (final connection in _connections) {
      connection.close();
    }
    _connections.clear();
    await _shellServer?.close();
    _shellServer = null;
  }

  Future<void> _greet(HttpRequest request) async {
    if (!isOnline) {
      final socket = await request.response.detachSocket(writeHeaders: false);
      return socket.destroy();
    }
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.badRequest;
      return request.response.close().ignore();
    }
    final socket = await WebSocketTransformer.upgrade(request);
    socket.listen((message) {
      final question = jsonDecode(message as String) as Map<String, Object?>;
      final isModel = question['uri'] == 'ssap://system/getSystemInfo';
      socket.add(
        jsonEncode(switch (question['type']) {
          'hello' => {
            'type': 'hello',
            'id': question['id'],
            'payload': {
              'deviceType': 'tv',
              'deviceOS': 'webOS',
              'deviceOSReleaseVersion': version,
              'deviceUUID': '00000000-0000-4000-8000-000000000000',
              'deviceName': name,
            },
          },
          'request' when isModel && tellsModel => {
            'type': 'response',
            'id': question['id'],
            'payload': {'returnValue': true, 'modelName': model},
          },
          _ => {'type': 'error', 'id': question['id'], 'error': '401 insufficient permissions', 'payload': <String, Object?>{}},
        }),
      );
    }, onError: (_) {});
  }

  Future<int> _obey(FakeOrder order) async {
    orders.add(order.command);
    onOrder?.call(order.command);
    final command = order.command;
    if (command == 'cat /var/luna/preferences/devmode_enabled') {
      order.write(termToken);
      return termToken.isEmpty ? 1 : 0;
    }
    if (command == '/usr/bin/test -d /media/developer/temp || /bin/mkdir -p /media/developer/temp') return 0;
    // Esta solo la da la herramienta de LG.
    if (command.startsWith('/bin/ls -l ')) return 0;
    if (RegExp(r'^/usr/bin/tail -c (\d+) "([^"]+)" \| /usr/bin/md5sum$').firstMatch(command) case final match?) {
      final bytes = files[match.group(2)!];
      if (bytes == null) return 1;
      final end = bytes.sublist(bytes.length - int.parse(match.group(1)!));
      order.write('${MD5Digest().process(end).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join()}  -\n');
      return 0;
    }
    if (RegExp(r'^/bin/cat > "(/media/developer/temp/[^"]+)"$').firstMatch(command)?.group(1) case final path?) {
      if (cuts > 0) {
        cuts--;
        for (final connection in _connections.toList()) {
          connection.close();
        }
        return 1;
      }
      final bytes = await order.input;
      if (losses > 0) {
        losses--;
        files[path] = bytes.sublist(0, bytes.length ~/ 2);
      } else {
        files[path] = bytes;
      }
      return 0;
    }
    if (RegExp(r'^/bin/rm -f "([^"]+)"$').firstMatch(command)?.group(1) case final path?) {
      files.remove(path);
      return 0;
    }
    if (RegExp(r"^/usr/bin/luna-send-pub (-i|-n 1) luna://(\S+) '([^']*)'$").firstMatch(command) case final match?) {
      _serve(
        match.group(2)!.replaceAll('//', '/'),
        jsonDecode(match.group(3)!) as Map<String, Object?>,
        (answer) => order.write('${jsonEncode(answer)}\n'),
      );
      // Con «-i» se queda escuchando hasta que le cuelgan.
      return match.group(1) == '-i' ? Completer<int>().future : 0;
    }
    return 127;
  }

  void _serve(String service, Map<String, Object?> question, void Function(Object answer) answer) {
    void tell(String state, [String reason = '']) => answer({
      'id': question['id'],
      'details': {'state': state, if (reason.isNotEmpty) 'reason': reason},
    });
    switch (service) {
      case 'com.webos.applicationManager/dev/listApps':
        answer({
          'returnValue': true,
          'apps': [
            for (final MapEntry(:key, :value) in apps.entries) {'id': key, 'version': value, 'title': key, 'visible': true},
          ],
        });
      case 'com.webos.applicationManager/launch':
        final id = '${question['id']}';
        if (apps.containsKey(id)) {
          launched.add(id);
          launchParams = question['params'] as Map<String, Object?>? ?? const {};
        }
        answer({'returnValue': apps.containsKey(id)});
      case 'com.webos.appInstallService/dev/install':
        answer({'returnValue': true, 'subscribed': true});
        tell('installing');
        if (hangs) return;
        if (refusal.isNotEmpty) return tell('install failed', refusal);
        final package = LgPackage.read(files['${question['ipkUrl']}']!);
        apps[package.appId] = package.version;
        tell('installed');
      case 'com.webos.appInstallService/dev/remove':
        answer({'returnValue': true, 'subscribed': true});
        if (apps.remove('${question['id']}') == null) return tell('remove failed', 'no existe');
        tell('removed');
      default:
        answer({'returnValue': false, 'errorText': 'Service does not exist'});
    }
  }
}
