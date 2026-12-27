import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lg_tv/lg_tv.dart';
import 'package:samsung_tv/samsung_tv.dart';
import 'package:vidaa_tv/vidaa_tv.dart';

/// De qué marca es una tele. VIDAA va en las Hisense, y también en teles de otras marcas.
enum TvBrand { samsung, lg, vidaa }

/// Las clases de app de la tele. De Samsung y de LG hay dos paquetes. Los dos son la misma app: el de las antiguas va traducido para su navegador. Van siempre a
/// la vez y con la misma versión.
enum TvApp {
  /// Para las teles de 2022 en adelante, que son de Tizen 6.5 o más.
  current(TvBrand.samsung),

  /// Para las de 2017 a 2021.
  old(TvBrand.samsung, '-2017'),

  /// Para las LG de 2022 en adelante, que son webOS 22 o más. Los de LG son de otra clase: se piden con [TvAppSource.lg].
  lg(TvBrand.lg),

  /// Para las LG de 2018 a 2021.
  lgOld(TvBrand.lg, '-2018'),

  /// Para las que llevan VIDAA. No es un paquete, sino una página: se pide con [TvAppSource.vidaa].
  vidaa(TvBrand.vidaa);

  const TvApp(this.brand, [this.suffix = '']);

  final TvBrand brand;

  /// Lo que lleva detrás su nombre de fichero.
  final String suffix;

  /// El que le va a una Samsung de [year] o, si ya se sabe, de esa versión de Tizen, que es lo que cuenta.
  static TvApp forTv({required int? year, String tizen = ''}) =>
      (tizen.isEmpty ? (year ?? 2022) < 2022 : compareVersions(tizen, '6.5') < 0) ? old : current;
}

/// De dónde sale la app que se pone en la tele: la que trae el instalador o, si hay una más nueva publicada, esa. Una descarga solo vale
/// si la firmó la misma clave que la de Samsung que trae, también la de LG: aunque alguien se hiciera con la cuenta de GitHub, no podría poner otra cosa en las teles.
class TvAppSource {
  TvAppSource({required this.folder, Uri? releases, AssetBundle? bundle})
    : _releases = releases ?? Uri.parse('https://api.github.com/repos/cer0Labs/StreamPocketTV-SmartTV/releases/latest'),
      _bundle = bundle ?? rootBundle;

  /// El identificador de StreamPocketTV en la tele. No se instala ninguna otra cosa.
  static const appId = 'StrmPocket.StreamPocketTV';

  /// Y en una LG.
  static const lgAppId = 'com.lab0126.streampockettv';

  final Directory folder;
  final Uri _releases;
  final AssetBundle _bundle;

  File _downloaded(TvApp app) => File('${folder.path}/StreamPocketTV${app.suffix}.wgt');

  /// La más nueva de [app] que se pueda conseguir. Nula si el instalador no la trae.
  Future<TvPackage?> latest(TvApp app) async {
    final bundled = await _bundled(app);
    final author = bundled == null ? null : await _authorOf(bundled.bytes);
    if (author == null) return bundled;

    /// [bytes], si es la app, es más nueva que [other] y es de quien tiene que ser.
    Future<TvPackage?> newer(Uint8List bytes, TvPackage other) async {
      final package = _read(bytes);
      if (package == null || compareVersions(package.version, other.version) <= 0) return null;
      final itsAuthor = await _authorOf(bytes);
      return itsAuthor != null && sha256Of(itsAuthor) == sha256Of(author) ? package : null;
    }

    final downloaded = _downloaded(app);
    var best = bundled!;
    try {
      if (downloaded.existsSync()) best = await newer(await downloaded.readAsBytes(), best) ?? best;
      if (await _published(app) case (:final version, :final address, :final size) when compareVersions(version, best.version) > 0) {
        if (await newer(await _download(address, size), best) case final package?) {
          best = package;
          await downloaded.writeAsBytes(package.bytes, flush: true);
        }
      }
    } on Exception {
      // Sin internet, sin nada publicado o sin sitio en el móvil: se instala la que haya.
    }
    return best;
  }

  /// La más nueva de [app], que es una de las de LG, que se pueda conseguir. Nula si el instalador no la trae.
  ///
  /// Su paquete no va firmado por dentro: la firma está en otro fichero, con el mismo nombre y `.sig` detrás. En GitHub se llaman
  /// `StreamPocketTV-1.2.3.ipk` y, para las antiguas, `StreamPocketTV-2018-1.2.3.ipk`.
  Future<LgPackage?> lg(TvApp app) async {
    final bundled = await _bundledLg(app);
    final samsung = bundled == null ? null : await _bundled(TvApp.current);
    final author = samsung == null ? null : await _authorOf(samsung.bytes);
    if (author == null) return bundled;

    /// [bytes], si es la app, es más nueva que [other] y [signature] es su firma.
    Future<LgPackage?> newer(Uint8List bytes, Uint8List signature, LgPackage other) async {
      final package = _readLg(bytes);
      if (package == null || compareVersions(package.version, other.version) <= 0) return null;
      return await Isolate.run(() => RsaKey.verifySha512(author, bytes, signature)) ? package : null;
    }

    final file = File('${folder.path}/StreamPocketTV${app.suffix}.ipk');
    final proof = File('${file.path}.sig');
    var best = bundled!;
    try {
      if (file.existsSync() && proof.existsSync()) {
        best = await newer(await file.readAsBytes(), await proof.readAsBytes(), best) ?? best;
      }
      final files = await _releaseFiles();
      for (final (:name, :address, :size) in files) {
        final version = _versionIn(name, app, 'ipk');
        final signature = files.where((each) => each.name == '$name.sig').firstOrNull;
        if (version == null || signature == null || compareVersions(version, best.version) <= 0) continue;
        final proven = await _download(signature.address, _signatureBytes);
        if (await newer(await _download(address, size), proven, best) case final package?) {
          best = package;
          await file.writeAsBytes(package.bytes, flush: true);
          await proof.writeAsBytes(proven, flush: true);
        }
      }
    } on Exception {
      // Sin internet, sin nada publicado o sin sitio en el móvil: se instala la que haya.
    }
    return best;
  }

  /// La de las teles con VIDAA: qué dirección abre su icono. Nula si el instalador no la trae. Esas teles ni se buscan entonces.
  Future<VidaaApp?> vidaa() async {
    try {
      return VidaaApp.parse(jsonDecode(await _bundle.loadString('assets/tv/vidaa.json', cache: false)));
    } on FlutterError {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Con qué se identifica el móvil ante una tele con VIDAA. Nulo si el instalador no lo trae: entonces solo le hacen caso las antiguas.
  Future<VidaaIdentity?> vidaaIdentity() async {
    try {
      return VidaaIdentity(Uint8List.sublistView(await _bundle.load('assets/tv/vidaa.pem')));
    } on FlutterError {
      return null;
    }
  }

  /// Lo que ocupa una firma, con margen.
  static const _signatureBytes = 1024;

  Future<LgPackage?> _bundledLg(TvApp app) async {
    try {
      return _readLg(Uint8List.sublistView(await _bundle.load('assets/tv/StreamPocketTV${app.suffix}.ipk')));
    } on FlutterError {
      return null;
    }
  }

  static LgPackage? _readLg(Uint8List bytes) {
    try {
      final package = LgPackage.read(bytes);
      return package.appId == lgAppId ? package : null;
    } catch (_) {
      // Lo mismo que en [_read].
      return null;
    }
  }

  /// Comprobar la firma cuesta varios segundos en un móvil lento: en otro isolate, para que la pantalla no se pare.
  static Future<Uint8List?> _authorOf(Uint8List package) => Isolate.run(() => authorOf(package));

  Future<TvPackage?> _bundled(TvApp app) async {
    try {
      final data = await _bundle.load('assets/tv/StreamPocketTV${app.suffix}.wgt');
      return _read(Uint8List.sublistView(data));
    } on FlutterError {
      return null;
    }
  }

  static TvPackage? _read(Uint8List bytes) {
    try {
      final package = TvPackage.read(bytes);
      return package.appId == appId ? package : null;
    } catch (_) {
      // Un fichero a medias puede fallar de cualquier manera, y no tiene que impedir abrir el instalador.
      return null;
    }
  }

  /// La última publicada en GitHub: un fichero llamado `StreamPocketTV-1.2.3.wgt` o, para las antiguas, `StreamPocketTV-2017-1.2.3.wgt`.
  Future<({String version, Uri address, int size})?> _published(TvApp app) async {
    for (final (:name, :address, :size) in await _releaseFiles()) {
      final version = _versionIn(name, app, 'wgt');
      if (version != null) return (version: version, address: address, size: size);
    }
    return null;
  }

  /// La versión de [app] que dice el fichero [name], o nulo si es otra cosa.
  static String? _versionIn(String name, TvApp app, String kind) =>
      RegExp('^StreamPocketTV${app.suffix}-(\\d+(?:\\.\\d+)+)\\.$kind\$').firstMatch(name)?.group(1);

  /// Los ficheros de la última publicación de GitHub.
  Future<List<({String name, Uri address, int size})>> _releaseFiles() async {
    final json = jsonDecode(utf8.decode(await _download(_releases, 1 << 20, patience: const Duration(seconds: 6))));
    return [
      if (json case {'assets': final List<Object?> assets})
        for (final asset in assets)
          if (asset case {'name': final String name, 'browser_download_url': final String address, 'size': final int size})
            (name: name, address: Uri.parse(address), size: size),
    ];
  }

  static Future<Uint8List> _download(Uri address, int most, {Duration patience = const Duration(seconds: 60)}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      return await () async {
        final request = await client.getUrl(address);
        // GitHub rechaza las peticiones que no dicen quiénes son.
        request.headers.set(HttpHeaders.userAgentHeader, 'StreamPocketTV-SmartTV');
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) throw HttpException('${response.statusCode}');
        final bytes = BytesBuilder(copy: false);
        await for (final piece in response) {
          bytes.add(piece);
          if (bytes.length > most) throw const HttpException('más grande de lo que decía');
        }
        return bytes.takeBytes();
      }().timeout(patience);
    } finally {
      client.close(force: true);
    }
  }
}
