import 'package:tv_core/tv_core.dart';

import 'lg_info.dart';

/// Busca teles LG en [networks] y da cada una en cuanto contesta. Termina al haber preguntado a todos.
///
/// Solo mira en el puerto seguro: es el que tienen todas las que admiten la app.
Stream<LgInfo> findLgTvs(Iterable<LocalNetwork> networks, {LgPorts ports = LgInfo.ports}) => findOnNetwork(
  networks,
  port: ports.secure,
  read: (host) => LgInfo.read(host, ports: ports),
);
