import 'package:tv_core/tv_core.dart';

import 'vidaa_info.dart';

/// Busca teles con VIDAA en [networks] y da cada una en cuanto contesta. Termina al haber preguntado a todos.
///
/// Su app las encuentra de otra manera, con un aviso a toda la red. Hay teles que no lo contestan, y todas escuchan en el mismo puerto.
Stream<VidaaInfo> findVidaaTvs(Iterable<LocalNetwork> networks, {VidaaPorts ports = VidaaInfo.ports}) =>
    findOnNetwork(networks, ports: {ports.control: (host) => VidaaInfo.read(host, ports: ports)});
