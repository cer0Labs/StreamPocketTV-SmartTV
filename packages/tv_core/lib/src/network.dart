import 'dart:async';
import 'dart:io';
import 'dart:math';

/// Cuántas puertas se prueban a la vez: más, y un móvil se queda sin conexiones.
const _atOnce = 64;

/// Hay teles que tardan más de un segundo en contestar.
const _patience = Duration(seconds: 2);

/// Lo más grande que se recorre: 1022 aparatos, que es una red /22. Hay routers de malla que las hacen así.
const _widestPrefix = 22;

/// Una red a la que está conectado este aparato.
class LocalNetwork {
  const LocalNetwork(this.address, {this.prefix = 24});

  /// La dirección de este aparato en ella.
  final String address;

  /// Cuántos bits son de la red: 24 en casi todas las casas.
  final int prefix;

  /// Si [host] está en esta red.
  bool contains(String host) {
    final mask = 0xffffffff << (32 - prefix) & 0xffffffff;
    return InternetAddress.tryParse(host)?.type == InternetAddressType.IPv4 && _toNumber(host) & mask == _toNumber(address) & mask;
  }

  /// Las demás direcciones de la red, empezando por las más cercanas a la de este aparato: los de casa suelen estar juntos.
  Iterable<String> get neighbours sync* {
    final own = _toNumber(address);
    final hosts = 1 << (32 - max(prefix, _widestPrefix));
    final first = own & ~(hosts - 1);
    for (var distance = 1; distance < hosts; distance++) {
      for (final other in [own + distance, own - distance]) {
        // La primera y la última no son de nadie.
        if (other > first && other < first + hosts - 1) yield _toAddress(other);
      }
    }
  }
}

/// Pregunta a todos los aparatos de [networks] y da lo que se saque de cada uno en cuanto conteste. En [ports] va cada puerto en el que hay
/// que mirar y qué hacer con quien escuche en él; con nulo, no era lo que se buscaba. Termina al haber preguntado a todos.
Stream<T> findOnNetwork<T extends Object>(Iterable<LocalNetwork> networks, {required Map<int, Future<T?> Function(String host)> ports}) {
  final doors = [
    for (final host in networks.expand((network) => network.neighbours).toSet())
      for (final MapEntry(key: port, value: read) in ports.entries) (host: host, port: port, read: read),
  ].iterator;
  final found = StreamController<T>();
  var isCancelled = false;

  Future<void> search() async {
    while (!isCancelled && doors.moveNext()) {
      final (:host, :port, :read) = doors.current;
      if (!await _isListening(host, port) || isCancelled) continue;
      final tv = await read(host);
      if (tv != null && !isCancelled) found.add(tv);
    }
  }

  found
    ..onListen = () {
      unawaited(Future.wait([for (var i = 0; i < _atOnce; i++) search()]).whenComplete(found.close));
    }
    ..onCancel = () {
      isCancelled = true;
    };
  return found.stream;
}

Future<bool> _isListening(String host, int port) async {
  try {
    (await Socket.connect(host, port, timeout: _patience)).destroy();
    return true;
  } on Exception {
    return false;
  }
}

int _toNumber(String address) => address.split('.').fold(0, (number, part) => number << 8 | int.parse(part));

String _toAddress(int number) => [24, 16, 8, 0].map((shift) => number >> shift & 0xff).join('.');
