import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:tv_core/tv_core.dart';

import 'key.dart';

/// El puerto por el que una LG con el modo desarrollador admite órdenes.
const shellPort = 9922;

/// El usuario del modo desarrollador. Es el mismo en todas, y puede muy poco.
const _user = 'prisoner';

/// Lo de fábrica y, detrás, lo antiguo, que la librería ya no ofrece si no se le pide: la herramienta de LG aún cuenta con que haya teles
/// que no saben otra cosa.
final _algorithms = SSHAlgorithms(
  kex: [...const SSHAlgorithms().kex, SSHKexType.dh14Sha1, SSHKexType.dh1Sha1],
  hostkey: [...const SSHAlgorithms().hostkey, SSHHostkeyType.rsaSha1],
);

/// De cuánto en cuánto se envía un fichero.
const _pieceBytes = 32 << 10;

/// Una conexión con la tele, por la que se le dan órdenes. Todo lo que falla lo hace con una [TvException].
class LgShell {
  LgShell._(this._client);

  /// Se conecta a la tele de [host] con su clave.
  static Future<LgShell> open(String host, LgKey key, {int port = shellPort, Duration timeout = const Duration(seconds: 10)}) async {
    final SSHSocket socket;
    try {
      socket = await SSHSocket.connect(host, port, timeout: timeout);
    } on SocketException catch (error) {
      throw TvException(isRefusal(error) ? TvProblem.notListening : TvProblem.unreachable, 'ssh');
    }
    final client = SSHClient(
      socket,
      username: _user,
      identities: key.identities,
      algorithms: _algorithms,
      // La tele se hace la suya y no hay con qué compararla. No se le envía nada secreto: la clave de entrada nunca sale del móvil.
      onVerifyHostKey: (_, _) => true,
    );
    // Si nadie lo mira, que se corte sería un fallo sin dueño.
    client.done.ignore();
    try {
      await client.authenticated.timeout(timeout);
      return LgShell._(client);
    } on Object catch (error) {
      unawaited(client.close());
      throw _translated(error);
    }
  }

  final SSHClient _client;

  bool get isOver => _client.isClosed;

  /// Hace [command] y da lo que escribe. Falla si acaba mal.
  Future<String> run(String command, {Duration patience = const Duration(seconds: 15)}) => _guarded(patience, () async {
    final session = await _client.execute(command);
    final text = await _textOf(session.stdout).join();
    await session.done;
    if ((session.exitCode ?? 0) != 0) throw TvException(TvProblem.refused, '${command.split(' ').first}: ${session.exitCode}');
    return text;
  });

  /// Copia [bytes] en [path], que no lleva comillas. [onProgress] va de 0 a 1. [patience] es lo que se espera sin que avance.
  Future<void> upload(
    Uint8List bytes,
    String path, {
    void Function(double progress)? onProgress,
    Duration patience = const Duration(seconds: 20),
  }) async {
    var sent = 0;
    Stream<Uint8List> pieces() async* {
      while (sent < bytes.length) {
        final next = sent + _pieceBytes < bytes.length ? sent + _pieceBytes : bytes.length;
        yield Uint8List.sublistView(bytes, sent, next);
        sent = next;
        onProgress?.call(sent / bytes.length);
      }
    }

    final session = await _guarded(patience, () => _client.execute('/bin/cat > "$path"'));
    session.stdout.drain<void>().ignore();
    final work = () async {
      await session.stdin.addStream(pieces());
      await session.stdin.close();
      await session.done;
      if ((session.exitCode ?? 0) != 0) throw TvException(TvProblem.refused, 'copiar: ${session.exitCode}');
    }();
    // Copiar puede tardar lo que haga falta, mientras avance.
    await _orLost(_whileMoving(work, () => sent, patience));
  }

  /// Le pide algo a un servicio de la tele y da su primera contestación.
  Future<Map<String, Object?>> ask(String service, Map<String, Object?> question, {Duration patience = const Duration(seconds: 15)}) =>
      _answer('-n 1', service, question, isLast: (_) => true, patience: patience);

  /// Le pide algo a un servicio de la tele que contesta varias veces, y da la contestación para la que [isLast] dice que sí. [patience] es
  /// lo que puede estar callada.
  Future<Map<String, Object?>> follow(
    String service,
    Map<String, Object?> question, {
    required bool Function(Map<String, Object?> answer) isLast,
    required Duration patience,
  }) => _answer('-i', service, question, isLast: isLast, patience: patience);

  Future<Map<String, Object?>> _answer(
    String mode,
    String service,
    Map<String, Object?> question, {
    required bool Function(Map<String, Object?> answer) isLast,
    required Duration patience,
  }) async {
    final text = jsonEncode(question);
    if (text.contains("'")) throw ArgumentError.value(question, 'question');
    final session = await _guarded(patience, () => _client.execute("/usr/bin/luna-send-pub $mode luna://$service '$text'"));
    try {
      return await _orLost(() async {
        // Una contestación puede venir en varias líneas.
        var pending = '';
        await for (final line in _textOf(session.stdout).transform(const LineSplitter()).timeout(patience)) {
          pending += line;
          final Object? answer;
          try {
            answer = jsonDecode(pending);
          } on FormatException {
            continue;
          }
          pending = '';
          if (answer is Map<String, Object?> && isLast(answer)) return answer;
        }
        throw TvException(TvProblem.lost, service);
      }());
    } finally {
      // Con «-i» no acaba nunca por su cuenta.
      session.close();
    }
  }

  /// Suelta la tele.
  void close() => _client.close();

  static Stream<String> _textOf(Stream<Uint8List> bytes) => bytes.cast<List<int>>().transform(const Utf8Decoder(allowMalformed: true));

  Future<T> _guarded<T>(Duration patience, Future<T> Function() work) => _orLost(work().timeout(patience));

  /// Lo que dé [work], salvo que se corte antes la conexión.
  Future<T> _orLost<T>(Future<T> work) async {
    final cut = Completer<T>();
    void lose([Object? _]) {
      if (!cut.isCompleted) cut.completeError(const TvException(TvProblem.lost, 'ssh'));
    }

    _client.done.then(lose, onError: lose).ignore();
    try {
      return await Future.any([work, cut.future]);
    } on Object catch (error) {
      throw _translated(error);
    }
  }

  static Future<void> _whileMoving(Future<void> work, int Function() position, Duration patience) async {
    final end = Completer<void>();
    var last = -1;
    final watch = Timer.periodic(patience, (_) {
      if (position() == last && !end.isCompleted) end.completeError(const TvException(TvProblem.silent, 'copiar'));
      last = position();
    });
    try {
      await Future.any([work, end.future]);
    } finally {
      watch.cancel();
    }
  }

  static TvException _translated(Object error) => switch (error) {
    TvException() => error,
    TimeoutException() => const TvException(TvProblem.silent, 'ssh'),
    // Es la única que dice que la clave no vale. Las demás son que se ha cortado, en un sitio u otro.
    SSHAuthFailError() => const TvException(TvProblem.rejected, 'ssh'),
    _ => TvException(TvProblem.lost, '${error.runtimeType}'),
  };
}
