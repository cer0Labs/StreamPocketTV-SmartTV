/// Busca teles LG en la red de casa, dice qué les falta para admitir una app propia y la instala.
///
/// El camino es el de la herramienta oficial de LG (`@webos-tools/cli`): el modo desarrollador abre un acceso SSH, y su clave la da la propia
/// tele, cifrada con el código de seis caracteres que enseña. Al contrario que en Samsung, no hay certificados ni se firma nada.
library;

export 'package:tv_core/tv_core.dart' show HomeTv, LocalNetwork, TvException, TvProblem, compareVersions;

export 'src/key.dart' show LgKey, keyPort;
export 'src/installer.dart' show LgInstallReport, LgInstaller;
export 'src/lg_info.dart' show LgInfo, LgPorts;
export 'src/package.dart' show LgPackage;
export 'src/scanner.dart' show findLgTvs;
export 'src/setup.dart' show LgSetup, readLgSetup;
export 'src/shell.dart' show shellPort;
export 'src/term.dart' show renewTerm;
