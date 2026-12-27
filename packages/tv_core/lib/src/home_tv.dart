/// Una tele que ha contestado en la red de casa, sea de la marca que sea: lo que hace falta para enseñarla y para volver a encontrarla.
abstract interface class HomeTv {
  /// Su dirección ahora.
  String get host;

  /// Su identificador en la red: no cambia aunque cambie su dirección.
  String get id;

  /// Como la ha llamado su dueño. Vacío si no lo dice.
  String get name;

  /// El modelo de la etiqueta. Vacío si no lo dice.
  String get model;

  /// El idioma en el que está, como «es_ES». Vacío si no lo dice.
  String get language;
}
