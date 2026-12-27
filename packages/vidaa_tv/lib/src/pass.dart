import 'dart:convert';

import 'credentials.dart';

/// Lo que da la tele al emparejarse, para volver a entrar otro día sin pedir otro número. Es una clave: no se enseña ni se registra.
class VidaaPass {
  const VidaaPass({
    required this.device,
    required this.client,
    required this.username,
    required this.profile,
    required this.brand,
    this.access = '',
    this.refresh = '',
    this.until,
  });

  /// Lee lo que da [toText]. Nulo si no se entiende.
  static VidaaPass? parse(String text) {
    try {
      if (jsonDecode(text) case {
        'device': final String device,
        'client': final String client,
        'username': final String username,
        'profile': final String profile,
        'brand': final String brand,
        'access': final String access,
        'refresh': final String refresh,
        'until': final int? until,
      }) {
        final known = VidaaProfile.values.asNameMap()[profile];
        if (known == null) return null;
        return VidaaPass(
          device: device,
          client: client,
          username: username,
          profile: known,
          brand: brand,
          access: access,
          refresh: refresh,
          until: until == null ? null : DateTime.fromMillisecondsSinceEpoch(until),
        );
      }
    } on FormatException {
      // Vacío, o de otra versión.
    }
    return null;
  }

  /// Cómo se llama este móvil ante la tele. Se inventa la primera vez y se conserva: cada nombre nuevo ocupa un sitio en ella.
  final String device;

  /// Con qué nombre y con qué usuario se emparejó.
  final String client;
  final String username;
  final VidaaProfile profile;
  final String brand;

  /// La clave para entrar y la que sirve para pedir otra. Vacías en las teles que se conforman con el nombre.
  final String access;
  final String refresh;

  /// Hasta cuándo vale [access], con el reloj de este móvil.
  final DateTime? until;

  /// Si la tele no da claves.
  bool get isNameEnough => access.isEmpty;

  /// Lo mismo con las claves de [answer], que es lo que manda la tele. Nulo si no trae ninguna.
  VidaaPass? withTokens(Object? answer) {
    if (answer case {'accesstoken': final String access} when access.isNotEmpty) {
      final days = answer['accesstoken_duration_day'];
      final refresh = answer['refreshtoken'];
      return VidaaPass(
        device: device,
        client: client,
        username: username,
        profile: profile,
        brand: brand,
        access: access,
        refresh: refresh is String && refresh.isNotEmpty ? refresh : this.refresh,
        // Sin decirlo, dura dos días.
        until: DateTime.now().add(Duration(days: days is int && days > 0 ? days : 2)),
      );
    }
    return null;
  }

  /// Para guardarlo.
  String toText() => jsonEncode({
    'device': device,
    'client': client,
    'username': username,
    'profile': profile.name,
    'brand': brand,
    'access': access,
    'refresh': refresh,
    'until': until?.millisecondsSinceEpoch,
  });
}
