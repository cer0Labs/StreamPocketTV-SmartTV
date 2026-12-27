import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:tv_core/tv_core.dart';

import 'packets.dart';

/// Con qué demuestra una app que la tele puede hablar con ella: un certificado y su clave, juntos en PEM.
///
/// Las teles modernas solo hacen caso al de la app oficial, que es de VIDAA. No está en este repositorio: lo pone quien compila, si puede.
class VidaaIdentity {
  const VidaaIdentity(this.pem);

  final Uint8List pem;
}

/// Lo que ha dicho la tele: por dónde y qué.
typedef VidaaMessage = ({String topic, String text});

/// Una conexión con la tele, por MQTT cifrado.
class VidaaLink {
  VidaaLink._(this._socket, this._patience);

  /// Entra en la tele de [host]. Falla con [TvProblem.rejected] si no le vale cómo se presenta.
  static Future<VidaaLink> open(
    String host, {
    required int port,
    required String client,
    required String username,
    required String password,
    required VidaaIdentity? identity,
    required Duration patience,
  }) async {
    final link = VidaaLink._(await _connect(host, port, identity, patience), patience);
    link._listen();
    try {
      link._socket.add(
        packet(Packet.connect, [
          ...field('MQTT'),
          4,
          // Con usuario, con contraseña y empezando de cero.
          0x80 | 0x40 | 0x02,
          0,
          _alive.inSeconds,
          ...field(client),
          ...field(username),
          ...field(password),
        ]),
      );
      final answer = await link._welcome.future.timeout(patience, onTimeout: () => throw const TvException(TvProblem.silent, 'connect'));
      // 4, la contraseña no vale; 5, no se le deja entrar.
      if (answer == 4 || answer == 5) throw TvException(TvProblem.rejected, 'connect: $answer');
      if (answer != 0) throw TvException(TvProblem.refused, 'connect: $answer');
      link._ping = Timer.periodic(_chat, (_) => link._send(Packet.ping, const []));
      return link;
    } catch (_) {
      link.close();
      rethrow;
    }
  }

  static Future<SecureSocket> _connect(String host, int port, VidaaIdentity? identity, Duration patience) async {
    final context = SecurityContext(withTrustedRoots: false);
    try {
      if (identity != null) {
        context
          ..useCertificateChainBytes(identity.pem)
          ..usePrivateKeyBytes(identity.pem);
      }
    } on TlsException catch (error) {
      // El fallo no lleva la clave, solo lo que le pasa.
      throw TvException(TvProblem.refused, 'identity: ${error.message}');
    }
    final Socket socket;
    try {
      socket = await Socket.connect(host, port, timeout: patience);
    } on SocketException catch (error) {
      throw TvException(TvProblem.unreachable, error.osError?.message ?? error.message);
    }
    try {
      // Su certificado lo firma VIDAA para todas las teles por igual: no dice cuál es, y comprobarlo no serviría de nada. El límite de tiempo hay
      // que ponerlo aquí: el de conectar no cuenta lo que se tarde en acordar el cifrado.
      return await SecureSocket.secure(socket, context: context, onBadCertificate: (_) => true).timeout(patience);
    } on TimeoutException {
      socket.destroy();
      throw const TvException(TvProblem.silent, 'tls');
    } on TlsException catch (error) {
      socket.destroy();
      throw TvException(TvProblem.rejected, 'tls: ${error.message}');
    } on SocketException catch (error) {
      socket.destroy();
      throw TvException(TvProblem.lost, error.osError?.message ?? error.message);
    }
  }

  /// Cada cuánto, como mucho, hay que decirle algo para que no cuelgue.
  static const _alive = Duration(seconds: 30);

  /// Cada cuánto se le dice. Mucho antes: mientras alguien busca sus gafas para copiar el número no se dice nada más, y una conexión callada puede
  /// dormirse (al emulador de Android le pasa a los tres segundos).
  static const _chat = Duration(seconds: 2);

  final SecureSocket _socket;
  final Duration _patience;
  final _welcome = Completer<int>();
  final _messages = StreamController<VidaaMessage>.broadcast(sync: true);
  final _subscriptions = <int, Completer<void>>{};
  Timer? _ping;
  int _lastSubscription = 0;
  bool _isClosed = false;

  /// Lo que hace falta para que lo que espera no espere para siempre si se corta.
  final _end = Completer<Never>();

  /// Si todavía se puede hablar con ella.
  bool get isOpen => !_isClosed;

  void _listen() {
    _end.future.ignore();
    _socket.done.ignore();
    final reader = PacketReader();
    _socket.listen(
      (piece) {
        try {
          reader.add(piece).forEach(_receive);
        } on FormatException catch (error) {
          _finish(TvException(TvProblem.lost, error.message));
        }
      },
      // Un certificado que no le gusta puede decirlo ya acabado el saludo.
      onError: (Object error) => _finish(TvException(error is TlsException ? TvProblem.rejected : TvProblem.lost, '${error.runtimeType}')),
      onDone: () => _finish(const TvException(TvProblem.lost)),
      cancelOnError: true,
    );
  }

  void _receive(PacketData message) {
    final body = BodyReader(message.body);
    switch (message.kind) {
      case Packet.connected:
        body.byte();
        if (!_welcome.isCompleted) _welcome.complete(body.byte());
      case Packet.subscribed:
        _subscriptions.remove(body.number())?.complete();
      case Packet.publish:
        final topic = body.text();
        // Los que piden que se les conteste llevan un número. No se le ha pedido ninguno así.
        if (message.flags & 6 != 0) body.number();
        _messages.add((topic: topic, text: body.rest()));
    }
  }

  void _finish(TvException reason) {
    if (_isClosed) return;
    _isClosed = true;
    _ping?.cancel();
    _socket.destroy();
    if (!_welcome.isCompleted) _welcome.completeError(reason);
    for (final waiting in _subscriptions.values) {
      waiting.completeError(reason);
    }
    _subscriptions.clear();
    _end.completeError(reason);
    unawaited(_messages.close());
  }

  void _send(int kind, List<int> body, {int flags = 0}) {
    if (_isClosed) throw const TvException(TvProblem.lost);
    _socket.add(packet(kind, body, flags: flags));
  }

  /// Pide que le llegue lo que la tele diga por [topics].
  Future<void> subscribe(List<String> topics) async {
    final id = ++_lastSubscription;
    final done = _subscriptions[id] = Completer<void>();
    _send(Packet.subscribe, [
      id >> 8,
      id & 0xff,
      for (final topic in topics) ...[...field(topic), 0],
    ], flags: 2);
    await done.future.timeout(_patience, onTimeout: () => throw const TvException(TvProblem.silent, 'subscribe'));
  }

  /// Le dice [text] por [topic].
  void say(String topic, String text) => _send(Packet.publish, [...field(topic), ...utf8.encode(text)]);

  /// Hace [work] y espera a que la tele diga algo por [topic]. Nulo si en [patience] no lo ha dicho.
  Future<String?> hear(String topic, void Function() work, {required Duration patience}) async {
    final heard = Completer<String?>();
    final listening = _messages.stream.listen((message) {
      if (message.topic == topic && !heard.isCompleted) heard.complete(message.text);
    });
    final timer = Timer(patience, () {
      if (!heard.isCompleted) heard.complete(null);
    });
    try {
      work();
      return await Future.any([heard.future, _end.future]);
    } finally {
      timer.cancel();
      listening.cancel().ignore();
    }
  }

  /// Cuelga.
  void close() {
    if (_isClosed) return;
    try {
      _send(Packet.disconnect, const []);
      // Que le dé tiempo a salir, pero sin que nadie espere.
      _socket.flush().timeout(const Duration(seconds: 1)).whenComplete(_socket.destroy).ignore();
    } on Object {
      // Ya se había ido.
    }
    _isClosed = true;
    _ping?.cancel();
    _end.completeError(const TvException(TvProblem.lost, 'closed'));
    unawaited(_messages.close());
  }
}
