import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:tv_core/tv_core.dart';

/// Los puertos de una tele con VIDAA: por los que cuenta quién es, que cambian de una a otra, y por el que se la maneja.
typedef VidaaPorts = ({List<int> info, int control});

/// Lo que una tele con VIDAA dice de sí misma en la red de casa, sin emparejarse con ella.
class VidaaInfo implements HomeTv {
  const VidaaInfo({
    required this.host,
    required this.id,
    this.name = '',
    this.model = '',
    this.brand = hisense,
    this.protocol,
    this.clock = Duration.zero,
  });

  static const ports = (info: [18400, 38400, 80], control: 36669);

  /// La marca que dicen llevar las Hisense.
  static const hisense = 'his';

  /// Más larga que esto, no es la ficha de una tele.
  static const _mostBytes = 200000;

  /// Le pregunta a la tele de [host]. Solo hay que llamarlo si escucha en el puerto de manejarla, que no lo usa nadie más: las hay que no
  /// cuentan nada de sí mismas, y de esas se da lo poco que se sabe.
  static Future<VidaaInfo> read(String host, {VidaaPorts ports = VidaaInfo.ports, Duration timeout = const Duration(seconds: 3)}) async {
    for (final port in ports.info) {
      if (await _ask(host, port, timeout) case (:final text, :final date)) {
        if (parse(host, text, date: date) case final tv?) return tv;
      }
    }
    return VidaaInfo(host: host, id: 'vidaa:$host');
  }

  /// Lee [text], la ficha de la tele de [host], y [date], la hora que tiene. Nulo si es la ficha de otra cosa.
  ///
  /// Lleva también las direcciones MAC de la tele. No se leen: no hacen falta.
  static VidaaInfo? parse(String host, String text, {DateTime? date}) {
    String tag(String name) => _plain(RegExp('<$name>([^]*?)</$name>').firstMatch(text)?.group(1) ?? '');
    final about = {
      for (final line in tag('modelDescription').split('\n'))
        if (line.split('=') case [final key, final value]) key.trim().toLowerCase(): value.trim(),
    };
    if (!about.containsKey('vidaa_support') && !about.containsKey('transport_protocol')) return null;
    final id = tag('UDN');
    final brand = (about['brand'] ?? '').toLowerCase();
    return VidaaInfo(
      host: host,
      id: id.isEmpty ? 'vidaa:$host' : id,
      name: tag('friendlyName'),
      // Casi todas ponen «Renderer»: eso no es un modelo.
      model: RegExp(r'\d{2}').hasMatch(tag('modelName')) ? tag('modelName') : '',
      brand: RegExp(r'^[a-z0-9]{1,8}$').hasMatch(brand) ? brand : hisense,
      protocol: int.tryParse(about['transport_protocol'] ?? ''),
      clock: date?.difference(DateTime.now()) ?? Duration.zero,
    );
  }

  static String _plain(String xml) => xml
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&')
      .trim();

  static Future<({String text, DateTime? date})?> _ask(String host, int port, Duration timeout) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      return await () async {
        final request = await client.getUrl(Uri(scheme: 'http', host: host, port: port, path: '/MediaServer/rendererdevicedesc.xml'));
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) return null;
        final bytes = <int>[];
        await for (final piece in response) {
          bytes.addAll(piece);
          if (bytes.length > _mostBytes) return null;
        }
        return (text: utf8.decode(bytes, allowMalformed: true), date: response.headers.date);
      }().timeout(timeout);
    } on Exception {
      // No todas usan los mismos puertos.
      return null;
    } finally {
      client.close(force: true);
    }
  }

  @override
  final String host;

  /// Su identificador en la red. No se enseña ni se registra.
  @override
  final String id;
  @override
  final String name;
  @override
  final String model;

  /// Estas no dicen en qué idioma están.
  @override
  String get language => '';

  /// La marca que lleva, en tres letras: VIDAA va también en teles Toshiba y de otras marcas. Hace falta para entrar.
  final String brand;

  /// Cómo de moderna es la forma de entrar. Desde 3290, la nueva. Nulo si no lo dice.
  final int? protocol;

  /// Cuánto va adelantado su reloj: la contraseña se hace con su hora.
  final Duration clock;
}
