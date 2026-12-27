import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
// El número primo que fija la norma (RFC 2409). Solo lo usa la tele de mentira.
// ignore: implementation_imports
import 'package:dartssh2/src/kex/kex_dh.dart';
import 'package:pointycastle/asn1.dart';
import 'package:pointycastle/export.dart';

/// Una orden que ha llegado a la tele de mentira.
class FakeOrder {
  FakeOrder._(this.command, this._write);

  final String command;
  final void Function(String text) _write;
  final _input = BytesBuilder(copy: true);
  final _inputEnd = Completer<Uint8List>();

  /// Lo que se le ha enviado, cuando se acaba.
  Future<Uint8List> get input => _inputEnd.future;

  /// Contesta [text].
  void write(String text) => _write(text);
}

/// Hace una orden y da con qué código acaba. Si no acaba nunca, quien la pidió tendrá que colgar.
typedef FakeShell = Future<int> Function(FakeOrder order);

/// El servidor SSH de la tele de mentira: lo justo para que una app entre con su clave y dé órdenes. Comprueba de verdad la clave y la
/// firma. Si es [isOld], solo sabe lo que sabía uno de hace años: SHA-1 y nada más.
class FakeSsh {
  FakeSsh(this._socket, {required this.isOld, required this.hostKey, required this.allowed, required this.shell}) {
    _socket.add(ascii.encode('$_ident\r\n'));
    _sendKexInit();
    // Si quien llama cuelga antes de leer la contestación, no pasa nada.
    _socket.done.ignore();
    _socket.listen(_onBytes, onDone: _end, onError: (_) => _end(), cancelOnError: true);
  }

  static const _ident = 'SSH-2.0-tele_de_mentira';
  static const _window = 1 << 20;

  final Socket _socket;
  final bool isOld;

  /// Su clave, en PEM.
  final String hostKey;

  /// La clave pública que deja entrar.
  final Uint8List allowed;
  final FakeShell shell;

  late final _private = _readPrivate(hostKey);
  late final _publicBlob = SSHKeyPair.fromPem(hostKey).first.toPublicKey().encode();
  late final String _kex = isOld ? 'diffie-hellman-group1-sha1' : 'ecdh-sha2-nistp256';
  late final String _hostAlgorithm = isOld ? 'ssh-rsa' : 'rsa-sha2-256';

  final _orders = <int, FakeOrder>{};
  final _theirs = <int, int>{};
  var _pending = Uint8List(0);
  String? _clientIdent;
  late Uint8List _ownInit;
  late Uint8List _clientInit;
  Uint8List? _session;
  _Seal? _nextIn;
  _Seal? _in;
  _Seal? _out;
  Uint8List? _head;
  int _received = 0;
  int _sent = 0;
  bool _isIn = false;
  bool _isOver = false;

  void _onBytes(Uint8List bytes) {
    _pending = Uint8List.fromList([..._pending, ...bytes]);
    try {
      while (!_isOver && _step()) {}
    } on Object {
      // Le han dicho algo que no entiende: cuelga, como haría una de verdad.
      close();
    }
  }

  /// Cuelga.
  void close() {
    _end();
    _socket.destroy();
  }

  void _end() {
    _isOver = true;
    for (final order in _orders.values) {
      if (!order._inputEnd.isCompleted) order._inputEnd.complete(order._input.takeBytes());
    }
    _orders.clear();
  }

  bool _step() {
    if (_clientIdent == null) {
      final end = _pending.indexOf(10);
      if (end < 0) return false;
      _clientIdent = ascii.decode(_take(end + 1)).trimRight();
      return true;
    }
    final seal = _in;
    final block = seal == null ? 8 : 16;
    if (_head == null) {
      if (_pending.length < block) return false;
      final head = _take(block);
      _head = seal == null ? head : seal.cipher.process(head);
    }
    final head = _head!;
    final length = ByteData.sublistView(head).getUint32(0);
    if (length > 1 << 20) throw const FormatException('paquete enorme');
    final rest = 4 + length - block;
    if (_pending.length < rest + (seal == null ? 0 : seal.macBytes)) return false;
    final tail = _take(rest);
    final packet = Uint8List.fromList([...head, ...seal == null ? tail : seal.cipher.process(tail)]);
    if (seal != null && !_same(seal.mac(_received, packet), _take(seal.macBytes))) throw const FormatException('mal sellado');
    _received++;
    _head = null;
    _onMessage(Uint8List.sublistView(packet, 5, 4 + length - packet[4]));
    return true;
  }

  Uint8List _take(int length) {
    final taken = _pending.sublist(0, length);
    _pending = _pending.sublist(length);
    return taken;
  }

  void _onMessage(Uint8List message) {
    final reader = _Reader(message);
    switch (reader.byte()) {
      case 20:
        _clientInit = message;
        reader.skip(16);
        final lists = [for (var i = 0; i < 6; i++) reader.text().split(',')];
        final wanted = [_kex, _hostAlgorithm, 'aes128-ctr', 'aes128-ctr', 'hmac-sha1', 'hmac-sha1'];
        for (var i = 0; i < 6; i++) {
          if (!lists[i].contains(wanted[i])) throw FormatException('no se entienden: ${wanted[i]}');
        }
      case 30:
        _exchange(reader.bytes());
      case 21:
        _in = _nextIn;
      case 5:
        _send((_Writer(6)..bytes(reader.bytes())).done());
      case 50:
        _authenticate(message, reader);
      case 80:
        reader.text();
        if (reader.byte() != 0) _send((_Writer(82)).done());
      case >= 90 when !_isIn:
        throw const FormatException('aún no ha entrado');
      case 90:
        reader.text();
        final theirs = reader.uint();
        final own = _theirs.length;
        _theirs[own] = theirs;
        _send(
          (_Writer(91)
                ..uint(theirs)
                ..uint(own)
                ..uint(_window)
                ..uint(32 << 10))
              .done(),
        );
      case 94:
        final own = reader.uint();
        final data = reader.bytes();
        _orders[own]?._input.add(data);
        _send(
          (_Writer(93)
                ..uint(_theirs[own]!)
                ..uint(data.length))
              .done(),
        );
      case 96:
        final order = _orders[reader.uint()];
        if (order != null && !order._inputEnd.isCompleted) order._inputEnd.complete(order._input.takeBytes());
      case 97:
        final own = reader.uint();
        if (_orders.remove(own) != null) _send((_Writer(97)..uint(_theirs[own]!)).done());
      case 98:
        _request(reader);
    }
  }

  void _request(_Reader reader) {
    final own = reader.uint();
    final theirs = _theirs[own]!;
    final kind = reader.text();
    final wantsReply = reader.byte() != 0;
    final isOrder = kind == 'exec' || kind == 'subsystem';
    if (wantsReply) _send((_Writer(isOrder ? 99 : 100)..uint(theirs)).done());
    if (!isOrder) return;
    final order = FakeOrder._(reader.text(), (text) {
      if (_orders.containsKey(own)) {
        _send(
          (_Writer(94)
                ..uint(theirs)
                ..bytes(utf8.encode(text)))
              .done(),
        );
      }
    });
    _orders[own] = order;
    shell(order).then((code) {
      if (_orders.remove(own) == null || _isOver) return;
      _send(
        (_Writer(98)
              ..uint(theirs)
              ..text('exit-status')
              ..flag(false)
              ..uint(code))
            .done(),
      );
      _send((_Writer(96)..uint(theirs)).done());
      _send((_Writer(97)..uint(theirs)).done());
    }).ignore();
  }

  void _authenticate(Uint8List message, _Reader reader) {
    final user = reader.text();
    reader.text();
    final refusal =
        (_Writer(51)
              ..text('publickey')
              ..flag(false))
            .done();
    if (reader.text() != 'publickey' || user != 'prisoner') return _send(refusal);
    final isSigned = reader.byte() != 0;
    final algorithm = reader.text();
    final blob = reader.bytes();
    final known = isOld ? const {'ssh-rsa'} : const {'ssh-rsa', 'rsa-sha2-256', 'rsa-sha2-512'};
    if (!known.contains(algorithm) || !_same(blob, allowed)) return _send(refusal);
    if (!isSigned) {
      return _send(
        (_Writer(60)
              ..text(algorithm)
              ..bytes(blob))
            .done(),
      );
    }
    final signed = Uint8List.sublistView(message, 0, reader.position);
    final signature = _Reader(reader.bytes());
    if (signature.text() != algorithm) return _send(refusal);
    final key = _Reader(blob)..text();
    final exponent = key.number();
    final verifier = _signer(algorithm)..init(false, PublicKeyParameter<RSAPublicKey>(RSAPublicKey(key.number(), exponent)));
    var isGood = false;
    try {
      isGood = verifier.verifySignature(
        (_Writer()
              ..bytes(_session!)
              ..raw(signed))
            .done(),
        RSASignature(signature.bytes()),
      );
    } on Object {
      // Una firma que no se puede ni leer tampoco vale.
    }
    if (!isGood) return _send(refusal);
    _isIn = true;
    _send(_Writer(52).done());
  }

  /// Acuerda con la app un secreto a partir de [theirs], su mitad: con curvas o, si es antigua, con un número primo.
  void _exchange(Uint8List theirs) {
    final Uint8List own;
    final BigInt shared;
    if (isOld) {
      final p = SSHKexDH.group1().p;
      final secret = _randomNumber(20);
      own = (_Writer()..number(BigInt.two.modPow(secret, p))).done().sublist(4);
      shared = _numberOf(theirs).modPow(secret, p);
    } else {
      final domain = ECCurve_secp256r1();
      final secret = _randomNumber(31);
      own = (domain.G * secret)!.getEncoded(false);
      shared = (domain.curve.decodePoint(theirs)! * secret)!.x!.toBigInteger()!;
    }
    final proof = _hash(
      (_Writer()
            ..text(_clientIdent!)
            ..text(_ident)
            ..bytes(_clientInit)
            ..bytes(_ownInit)
            ..bytes(_publicBlob)
            ..bytes(theirs)
            ..bytes(own)
            ..number(shared))
          .done(),
    );
    final session = _session ??= proof;
    final signer = _signer(_hostAlgorithm)..init(true, PrivateKeyParameter<RSAPrivateKey>(_private));
    final signature =
        (_Writer()
              ..text(_hostAlgorithm)
              ..bytes(signer.generateSignature(proof).bytes))
            .done();
    _send(
      (_Writer(31)
            ..bytes(_publicBlob)
            ..bytes(own)
            ..bytes(signature))
          .done(),
    );
    _send(_Writer(21).done());

    Uint8List derive(String letter, int length) {
      var key = _hash(
        (_Writer()
              ..number(shared)
              ..raw(proof)
              ..raw(ascii.encode(letter))
              ..raw(session))
            .done(),
      );
      while (key.length < length) {
        key = Uint8List.fromList([
          ...key,
          ..._hash(
            (_Writer()
                  ..number(shared)
                  ..raw(proof)
                  ..raw(key))
                .done(),
          ),
        ]);
      }
      return key.sublist(0, length);
    }

    _nextIn = _Seal(derive('C', 16), derive('A', 16), derive('E', 20));
    _out = _Seal(derive('D', 16), derive('B', 16), derive('F', 20));
  }

  void _sendKexInit() {
    final writer = _Writer(20)..raw(_randomBytes(16));
    for (final list in [_kex, _hostAlgorithm, 'aes128-ctr', 'aes128-ctr', 'hmac-sha1', 'hmac-sha1', 'none', 'none', '', '']) {
      writer.text(list);
    }
    _ownInit =
        (writer
              ..flag(false)
              ..uint(0))
            .done();
    _send(_ownInit);
  }

  void _send(Uint8List message) {
    if (_isOver) return;
    final seal = _out;
    final block = seal == null ? 8 : 16;
    var padding = block - (5 + message.length) % block;
    if (padding < 4) padding += block;
    final packet =
        (_Writer()
              ..uint(1 + message.length + padding)
              ..flagByte(padding)
              ..raw(message)
              ..raw(_randomBytes(padding)))
            .done();
    if (seal == null) {
      _socket.add(packet);
    } else {
      final mac = seal.mac(_sent, packet);
      _socket.add(seal.cipher.process(packet));
      _socket.add(mac);
    }
    _sent++;
  }

  Uint8List _hash(Uint8List data) => (isOld ? SHA1Digest() : SHA256Digest()).process(data);

  /// El que firma y comprueba firmas con cada nombre. Lo que va detrás es cómo se llama cada resumen dentro de la firma.
  static RSASigner _signer(String algorithm) => switch (algorithm) {
    'rsa-sha2-256' => RSASigner(SHA256Digest(), '0609608648016503040201'),
    'rsa-sha2-512' => RSASigner(SHA512Digest(), '0609608648016503040203'),
    _ => RSASigner(SHA1Digest(), '06052b0e03021a'),
  };

  static RSAPrivateKey _readPrivate(String pem) {
    final der = base64.decode(pem.split('\n').where((line) => line.isNotEmpty && !line.startsWith('-----')).join());
    final parts = (ASN1Parser(der).nextObject() as ASN1Sequence).elements!.map((part) => (part as ASN1Integer).integer!).toList();
    return RSAPrivateKey(parts[1], parts[3], parts[4], parts[5]);
  }
}

/// Con qué se cifra y se sella lo que va en un sentido.
class _Seal {
  _Seal(Uint8List key, Uint8List start, this._macKey)
    : cipher = CTRStreamCipher(AESEngine())..init(true, ParametersWithIV(KeyParameter(key), start));

  final StreamCipher cipher;
  final Uint8List _macKey;
  final macBytes = 20;

  Uint8List mac(int number, Uint8List packet) => (HMac(SHA1Digest(), 64)..init(KeyParameter(_macKey))).process(
    (_Writer()
          ..uint(number)
          ..raw(packet))
        .done(),
  );
}

class _Reader {
  _Reader(this._bytes);

  final Uint8List _bytes;
  int position = 0;

  int byte() => _bytes[position++];
  void skip(int length) => position += length;
  int uint() => ByteData.sublistView(_bytes, (position += 4) - 4).getUint32(0);
  Uint8List bytes() {
    final length = uint();
    return Uint8List.sublistView(_bytes, position, position += length);
  }

  String text() => utf8.decode(bytes());
  BigInt number() => _numberOf(bytes());
}

class _Writer {
  _Writer([int? kind]) {
    if (kind != null) _bytes.addByte(kind);
  }

  final _bytes = BytesBuilder();

  void raw(List<int> bytes) => _bytes.add(bytes);
  void flag(bool value) => _bytes.addByte(value ? 1 : 0);
  void flagByte(int value) => _bytes.addByte(value);
  void uint(int value) => _bytes.add((ByteData(4)..setUint32(0, value)).buffer.asUint8List());
  void bytes(List<int> value) {
    uint(value.length);
    raw(value);
  }

  void text(String value) => bytes(utf8.encode(value));
  void number(BigInt value) {
    final hex = value.toRadixString(16);
    final even = hex.length.isOdd ? '0$hex' : hex;
    final digits = [for (var i = 0; i < even.length; i += 2) int.parse(even.substring(i, i + 2), radix: 16)];
    // Sin un cero delante, se leería como negativo.
    bytes([if (digits.first >= 0x80) 0, ...digits]);
  }

  Uint8List done() => _bytes.toBytes();
}

BigInt _numberOf(Uint8List bytes) => bytes.fold(BigInt.zero, (number, byte) => number << 8 | BigInt.from(byte));

final _random = Random.secure();
Uint8List _randomBytes(int length) => Uint8List.fromList(List.generate(length, (_) => _random.nextInt(256)));
BigInt _randomNumber(int length) => _randomBytes(length).fold(BigInt.one, (number, byte) => number << 8 | BigInt.from(byte));

bool _same(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
