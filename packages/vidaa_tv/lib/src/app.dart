/// Lo que hay que decirle a la tele para que tenga el icono: es lo único que se le pone.
class VidaaApp {
  const VidaaApp({required this.id, required this.name, required this.address, required this.icon, required this.version});

  /// Lee lo que escribe `tool/bring_vidaa.dart`. Nulo si no se entiende o si la tele no podría abrirlo.
  static VidaaApp? parse(Object? json) {
    if (json case {
      'id': final String id,
      'name': final String name,
      'address': final String address,
      'icon': final String icon,
      'version': final String version,
    } when id.isNotEmpty && name.isNotEmpty && version.isNotEmpty && canOpen(address) && canOpen(icon)) {
      return VidaaApp(id: id, name: name, address: address, icon: icon, version: version);
    }
    return null;
  }

  /// Si [address] es una dirección que pueda abrir la tele: `localhost` es ella misma.
  static bool canOpen(String address) {
    final uri = Uri.tryParse(address);
    if (uri == null || !const {'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
    return uri.host != 'localhost' && !uri.host.startsWith('127.');
  }

  /// Con qué nombre la guarda la tele. Si se vuelve a poner con el mismo, cambia la que había.
  final String id;

  /// Lo que pone debajo del icono.
  final String name;

  /// La página que abre.
  final String address;

  /// Dónde está el dibujo del icono: lo descarga la tele.
  final String icon;

  /// La del icono, no la de la página, que se pone al día sola: solo cambia si hay que volver a ponerlo.
  final String version;
}
