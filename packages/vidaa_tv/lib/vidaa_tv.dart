/// Busca teles con VIDAA en la red de casa, se empareja con ellas y les pone el icono de una app.
///
/// En VIDAA una app es una página web: no se copia nada en la tele, solo se le dice qué dirección abre el icono. El camino es el de su app para
/// el móvil, que no es una vía oficial para esto: MQTT cifrado, y un número de cuatro cifras que enseña la tele. Cómo funciona se sabe por Sidee,
/// pyvidaa y alvidaa, los tres con licencia MIT.
library;

export 'package:tv_core/tv_core.dart' show HomeTv, LocalNetwork, TvException, TvProblem, compareVersions;

export 'src/app.dart' show VidaaApp;
export 'src/link.dart' show VidaaIdentity;
export 'src/pass.dart' show VidaaPass;
export 'src/remote.dart' show VidaaInstaller, VidaaPairing, VidaaRemote;
export 'src/scanner.dart' show findVidaaTvs;
export 'src/vidaa_info.dart' show VidaaInfo, VidaaPorts;
