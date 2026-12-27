import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:pointycastle/export.dart';
import 'package:tv_core/tv_core.dart';

/// El puerto por el que la tele da su clave, mientras tenga encendido «Key Server» en la app Developer Mode.
const keyPort = 9991;

/// Cómo se llama en SSH la firma antigua, con SHA-1.
const _oldSignature = 'ssh-rsa';

/// Una clave ocupa unos 2 KB. Lo que pase de aquí no lo es.
const _mostBytes = 16 << 10;

/// La clave que abre una tele LG con el modo desarrollador. Quien la tenga puede instalar en ella: se guarda, pero ni se enseña ni se
/// registra.
class LgKey {
  LgKey._(this.pem, this.code, this._pair);

  /// Abre [pem], la clave que da la tele, con [code], los seis caracteres que enseña. Nulo si el código no es ese. Distingue mayúsculas.
  static LgKey? open(String pem, String code) {
    try {
      // Una clave sin cifrar valdría con cualquier código, y la de la tele nunca lo está.
      if (!SSHKeyPair.isEncryptedPem(pem)) return null;
      // Las teles dan una RSA: es también lo que espera la herramienta de LG.
      return LgKey._(pem, code, SSHKeyPair.fromPem(pem, code).first as RsaPrivateKey);
    } on Object {
      // Con otro código sale cualquier cosa, y la librería falla de muchas maneras al leerla, no todas con una excepción.
      return null;
    }
  }

  /// Le pide su clave a la tele de [host]. Está cifrada: hace falta el código para usarla.
  static Future<String> fetch(String host, {int port = keyPort, Duration timeout = const Duration(seconds: 5)}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      return await () async {
        final request = await client.getUrl(Uri(scheme: 'http', host: host, port: port, path: '/webos_rsa'));
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) throw TvException(TvProblem.refused, 'clave: ${response.statusCode}');
        final bytes = BytesBuilder(copy: false);
        await for (final piece in response) {
          bytes.add(piece);
          if (bytes.length > _mostBytes) throw const TvException(TvProblem.refused, 'eso no es una clave');
        }
        final pem = ascii.decode(bytes.takeBytes(), allowInvalid: true).trim();
        if (!pem.contains('PRIVATE KEY-----')) throw const TvException(TvProblem.refused, 'eso no es una clave');
        return pem;
      }().timeout(timeout);
    } on SocketException catch (error) {
      // Que rechace la llamada es que está encendida, pero sin «Key Server».
      throw TvException(isRefusal(error) ? TvProblem.notListening : TvProblem.unreachable, 'clave');
    } on TimeoutException {
      throw const TvException(TvProblem.unreachable, 'clave');
    } on HttpException {
      throw const TvException(TvProblem.lost, 'clave');
    } finally {
      client.close(force: true);
    }
  }

  /// Como la da la tele: cifrada.
  final String pem;

  /// Los seis caracteres.
  final String code;

  /// La clave, ya abierta.
  final RsaPrivateKey _pair;

  /// Las maneras de demostrarle a la tele que se tiene la clave, por orden. La librería solo firma con SHA-256, y una tele que no lo entienda
  /// no lo dice: la herramienta de LG, cuando la tele no anuncia nada, firma con SHA-1. Es débil, pero es la tele quien manda.
  late final List<SSHIdentity> identities = [
    _pair,
    SSHIdentity.custom(type: _oldSignature, publicKey: _pair.toPublicKey(), signer: _signWithSha1),
  ];

  _Sha1Signature _signWithSha1(Uint8List data) {
    // Lo segundo es como se llama SHA-1 dentro de la firma.
    final signer = RSASigner(SHA1Digest(), '06052b0e03021a')
      ..init(true, PrivateKeyParameter<RSAPrivateKey>(RSAPrivateKey(_pair.n, _pair.d, _pair.p, _pair.q)));
    return _Sha1Signature(signer.generateSignature(data).bytes);
  }
}

/// Una firma RSA de las antiguas, como la espera SSH: su nombre y ella, cada uno con su tamaño delante.
class _Sha1Signature implements SSHSignature {
  const _Sha1Signature(this._bytes);

  final Uint8List _bytes;

  @override
  Uint8List encode() {
    final whole = BytesBuilder();
    for (final part in [ascii.encode(_oldSignature), _bytes]) {
      whole
        ..add((ByteData(4)..setUint32(0, part.length)).buffer.asUint8List())
        ..add(part);
    }
    return whole.takeBytes();
  }
}

/// Si [error] es que hay alguien en esa dirección, pero no escucha en ese puerto.
bool isRefusal(SocketException error) =>
    // Linux y Android, macOS y iPhone, y Windows.
    const {111, 61, 1225, 10061}.contains(error.osError?.errorCode);
