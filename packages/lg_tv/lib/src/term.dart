import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// La página de LG que lleva la cuenta de los plazos.
final _lg = Uri.https('developer.lge.com', '/');

/// Alarga el plazo del modo desarrollador que tiene [token], que da [LgInstaller.termToken], y dice cuánto le queda ahora. Es lo mismo que
/// pulsar «EXTEND» en la tele. Nulo si no ha podido.
///
/// LG no documenta estas dos direcciones: las usan Dev Manager (Apache 2.0) y otros. Pueden dejar de funcionar cualquier día, y entonces hay que
/// volver al botón.
Future<Duration?> renewTerm(String token, {Uri? server, Duration timeout = const Duration(seconds: 10)}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  Future<String?> ask(String page) async {
    final request = await client.getUrl((server ?? _lg).replace(path: '/secure/$page.dev', queryParameters: {'sessionToken': token}));
    final response = await request.close();
    final text = await const Utf8Decoder(allowMalformed: true).bind(response).join();
    if (response.statusCode != HttpStatus.ok) return null;
    // Lo que queda lo dice donde otros ponen el error.
    return switch (jsonDecode(text)) {
      {'result': 'success', 'errorMsg': final String message} => message,
      {'result': 'success'} => '',
      _ => null,
    };
  }

  try {
    return await () async {
      if (await ask('ResetDevModeSession') == null) return null;
      final left = RegExp(r'^(\d+):(\d+):(\d+)$').firstMatch(await ask('CheckDevModeSession') ?? '');
      if (left == null) return null;
      final [hours, minutes, seconds] = [for (var i = 1; i <= 3; i++) int.parse(left.group(i)!)];
      final time = Duration(hours: hours, minutes: minutes, seconds: seconds);
      return time > Duration.zero ? time : null;
    }().timeout(timeout);
  } on Exception {
    // Sin internet, o con una contestación que no se entiende. El fallo lleva la dirección, y ella el identificador: ni se registra.
    return null;
  } finally {
    client.close(force: true);
  }
}
