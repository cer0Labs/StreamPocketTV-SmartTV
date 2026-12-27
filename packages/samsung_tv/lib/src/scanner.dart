import 'package:tv_core/tv_core.dart';

import 'tv_info.dart';

/// Busca teles Samsung en [networks] y da cada una en cuanto contesta. Termina al haber preguntado a todos.
Stream<TvInfo> findTvs(Iterable<LocalNetwork> networks, {int port = infoPort}) => findOnNetwork(
  networks,
  port: port,
  read: (host) => TvInfo.read(host, port: port),
);
