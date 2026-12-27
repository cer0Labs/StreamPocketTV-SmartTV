/// Una tele con VIDAA de mentira, para probar sin una de verdad. No forma parte de la app.
///
/// Imita lo que cuentan de las reales Sidee, pyvidaa y alvidaa: lo que dicen en la red, las maneras de entrar, el número y la lista de apps. Lo
/// que haga bien aquí hay que verlo también en una tele.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'src/credentials.dart';
import 'src/fake_identity.dart';
import 'src/link.dart';
import 'src/packets.dart';
import 'src/vidaa_info.dart';

export 'src/credentials.dart' show VidaaProfile;

/// Lo que hace aquí el papel del certificado de la app oficial.
final fakeAppIdentity = VidaaIdentity(ascii.encode(fakeAppPem));

/// Uno que la tele no conoce.
final strangeIdentity = VidaaIdentity(ascii.encode(strangePem));

/// La tele de mentira. Se crea con [start].
class FakeVidaaTv {
  FakeVidaaTv._(
    this._about,
    this._control, {
    required this.name,
    required this.model,
    required this.brand,
    required this.protocol,
    required this.profile,
  });

  /// Enciende una tele en [address] que solo admite entrar con [profile]. Con un puerto 0 se elige uno libre.
  static Future<FakeVidaaTv> start({
    String name = 'Tele del salón',
    String model = '55U7KQ',
    String brand = 'his',
    int? protocol = 3290,
    VidaaProfile profile = VidaaProfile.modern,
    InternetAddress? address,
    int infoPort = 0,
    int controlPort = 0,
  }) async {
    final host = address ?? InternetAddress.loopbackIPv4;
    final context = SecurityContext(withTrustedRoots: false)
      ..useCertificateChainBytes(ascii.encode(fakeTvPem))
      ..usePrivateKeyBytes(ascii.encode(fakeTvPem))
      ..setTrustedCertificatesBytes(ascii.encode(fakeAppPem));
    final tv = FakeVidaaTv._(
      await HttpServer.bind(host, infoPort),
      await SecureServerSocket.bind(host, controlPort, context, requestClientCertificate: true),
      name: name,
      model: model,
      brand: brand,
      protocol: protocol,
      profile: profile,
    );
    tv._about.listen(tv._describe);
    tv._control.listen(tv._greet, onError: (Object _) {});
    return tv;
  }

  final HttpServer _about;
  final SecureServerSocket _control;
  final _visitors = <_Visitor>{};

  final String name;
  final String model;
  final String brand;
  final int? protocol;
  final VidaaProfile profile;

  /// Si cuenta algo de sí misma. Las hay que no.
  bool isTalkative = true;

  /// Si solo hace caso a la app oficial, como las modernas.
  bool needsIdentity = false;

  /// Si no deja entrar a nadie, como algunas Toshiba.
  bool refusesAll = false;

  /// Si da claves al emparejarse. Las antiguas, no.
  bool givesTokens = true;

  /// Si pone los iconos que se le piden. Las hay que dicen a todo que sí y no los ponen.
  bool addsApps = true;

  /// Si en la lista de apps dice qué dirección abre cada una.
  bool tellsAddresses = true;

  /// Las veces que no va a hacer caso a que le pidan un icono, como si se acabara de encender.
  int deafTimes = 0;

  /// Lo que va adelantado su reloj.
  Duration clock = Duration.zero;

  /// El número que está enseñando. Vacío si no enseña ninguno.
  String pin = '';

  /// Cuántos ha enseñado.
  int pins = 0;

  /// A cuántos móviles ha dejado entrar.
  final paired = <String>{};
  final _tokens = <String, ({String client, bool isRefresh})>{};

  /// Los iconos puestos desde fuera: su identificador y qué dirección abren.
  final apps = <String, String>{};
  final launched = <String>[];

  /// Las maneras de entrar que se han probado, y si han valido.
  final tries = <bool>[];

  /// Lo que se le dice, para verlo.
  void Function(String order)? onOrder;

  /// Y lo que contesta.
  void Function(String answer)? onAnswer;

  String get host => _control.address.address;
  VidaaPorts get ports => (info: [_about.port], control: _control.port);

  Future<void> stop() async {
    hangUp();
    await _about.close(force: true);
    await _control.close();
  }

  /// Cuelga a todos, como si se hubiera ido la luz.
  void hangUp() {
    for (final visitor in _visitors.toList()) {
      visitor.socket.destroy();
    }
  }

  /// Quita el número de la pantalla: dura un minuto.
  void hidePin() => pin = '';

  /// Se olvida de todos los móviles.
  void forget() {
    paired.clear();
    _tokens.clear();
  }

  /// Deja sin valor las claves de entrar, no las de pedir otra: pasa a los dos días.
  void expire() => _tokens.removeWhere((_, token) => !token.isRefresh);

  Future<void> _describe(HttpRequest request) async {
    final response = request.response;
    if (!isTalkative || request.uri.path != '/MediaServer/rendererdevicedesc.xml') {
      response.statusCode = HttpStatus.notFound;
    } else {
      response.headers.date = DateTime.now().add(clock);
      response.write('''
<?xml version="1.0"?>
<root xmlns="urn:schemas-upnp-org:device-1-0"><device>
<friendlyName>${name.replaceAll('&', '&amp;')}</friendlyName>
<manufacturer>Hisense</manufacturer>
<modelDescription>mac=000000000000
region=5
brand=$brand
vidaa_support=1
${protocol == null ? '' : 'transport_protocol=$protocol'}</modelDescription>
<modelName>$model</modelName>
<UDN>uuid:00000000-0000-0000-0000-00000000000${brand.length}</UDN>
</device></root>''');
    }
    response.close().ignore();
  }

  void _greet(SecureSocket socket) {
    final visitor = _Visitor(socket);
    _visitors.add(visitor);
    void leave() {
      _visitors.remove(visitor);
      socket.destroy();
    }

    socket.done.ignore();
    socket.listen(
      (piece) {
        for (final message in visitor.reader.add(piece)) {
          _hear(visitor, message);
        }
      },
      onDone: leave,
      onError: (Object _) => leave(),
    );
  }

  void _hear(_Visitor visitor, PacketData message) {
    final body = BodyReader(message.body);
    switch (message.kind) {
      case Packet.connect:
        final (name, level, flags) = (body.text(), body.byte(), body.byte());
        body.number();
        final (client, username, password) = (body.text(), body.text(), body.text());
        final isWelcome = name == 'MQTT' && level == 4 && flags == 0xc2 && _admits(visitor, client, username, password);
        tries.add(isWelcome);
        visitor.socket.add(packet(Packet.connected, [0, isWelcome ? 0 : 5]));
        if (!isWelcome) visitor.socket.close().ignore();
      case Packet.subscribe:
        final id = body.number();
        final answers = <int>[];
        while (!body.isEmpty) {
          visitor.topics.add(body.text());
          answers.add(body.byte());
        }
        visitor.socket.add(packet(Packet.subscribed, [id >> 8, id & 0xff, ...answers]));
      case Packet.publish:
        final topic = body.text();
        if (RegExp(r'^/remoteapp/tv/(\w+)/([^/]+)/(?:actions|data)/(\w+)$').firstMatch(topic) case final match?) {
          _obey(visitor, match.group(2)!, match.group(3)!, body.rest());
        }
      case Packet.ping:
        visitor.socket.add(packet(Packet.pong, const []));
    }
  }

  /// Si deja entrar a quien se presenta así.
  bool _admits(_Visitor visitor, String client, String username, String password) {
    if (refusesAll || needsIdentity && visitor.socket.peerCertificate == null) return false;
    // En las antiguas, el nombre de la conexión no es el del móvil.
    if (_tokens[password] case final token?) return token.client == client || profile == VidaaProfile.static;
    if (profile == VidaaProfile.static) return username == 'hisenseservice' && password == 'multimqttservice';
    // El usuario lleva la hora: tiene que ser la de la tele, segundo arriba o abajo.
    final now = DateTime.now().add(clock);
    return [for (var i = -5; i <= 5; i++) now.add(Duration(seconds: i))].any(
      (time) =>
          vidaaCredentials(profile, device: client.split(r'$').first, brand: brand, time: time) ==
          (client: client, username: username, password: password),
    );
  }

  void _obey(_Visitor visitor, String client, String order, String text) {
    onOrder?.call('$order ${text.length > 200 ? '${text.substring(0, 200)}…' : text}');
    void answer(String what, Object? data) {
      final topic = '/remoteapp/mobile/$client/$what';
      if (!visitor.topics.contains(topic)) return;
      onAnswer?.call(what);
      final name = utf8.encode(topic);
      visitor.socket.add(
        packet(Packet.publish, [
          name.length >> 8,
          name.length & 0xff,
          ...name,
          ...data == null ? const <int>[] : utf8.encode(jsonEncode(data)),
        ]),
      );
    }

    final isPaired = paired.contains(client);
    final data = text.isEmpty ? null : jsonDecode(text);
    switch (order) {
      case 'gettvstate' when !givesTokens && !isPaired:
      case 'vidaa_app_connect':
        // El primero empieza por cero: al mandarlo como un número, se pierde.
        pin = '${375 + 1111 * pins++ % 9000}'.padLeft(4, '0');
        answer('ui_service/data/authentication', null);
      case 'authenticationcode':
        final isRight = pin.isNotEmpty && data is Map && data['authNum'] == int.parse(pin);
        pin = '';
        if (isRight) paired.add(client);
        answer('ui_service/data/authenticationcode', {'result': isRight ? 1 : 0});
      case 'gettoken' when givesTokens:
        final refresh = data is Map ? '${data['refreshtoken'] ?? ''}' : '';
        final isKnown = refresh.isEmpty ? isPaired : _tokens[refresh]?.client == client;
        if (!isKnown) return;
        _tokens.removeWhere((_, token) => token.client == client);
        final serial = tries.length;
        final (access, next) = ('acceso-$serial-inventado', 'renueva-$serial-inventado');
        _tokens[access] = (client: client, isRefresh: false);
        _tokens[next] = (client: client, isRefresh: true);
        answer('platform_service/data/tokenissuance', {
          'accesstoken': access,
          'accesstoken_duration_day': 2,
          'refreshtoken': next,
          'refreshtoken_duration_day': 30,
        });
      case 'applist' when isPaired:
        answer('ui_service/data/applist', [
          {'appId': '1', 'name': 'Netflix', 'url': 'netflix'},
          for (final MapEntry(key: id, value: address) in apps.entries)
            // Las que no dicen la dirección tampoco le llaman igual al identificador.
            tellsAddresses ? {'appId': id, 'name': id, 'url': address} : {'Id': id, 'name': id},
        ]);
      case 'uievent' when isPaired:
        if (data case {'type': 'app_install', 'app_info': {'Id': final String id, 'URL': final String address, 'StoreType': 99}}) {
          if (deafTimes-- > 0 || !addsApps) return;
          apps[id] = address;
        }
      case 'launchapp' when isPaired:
        if (data case {'appId': final String id} when apps.containsKey(id)) launched.add(id);
    }
  }
}

/// Alguien conectado a la tele.
class _Visitor {
  _Visitor(this.socket);

  final SecureSocket socket;
  final reader = PacketReader();
  final topics = <String>{};
}
