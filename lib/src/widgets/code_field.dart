import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Donde se escribe el código que sale en la tele. La letra es enorme y separada, para compararla con la de la tele, y el móvil no cambia nada
/// de lo que se escribe: ni pone mayúsculas ni corrige.
class CodeField extends StatefulWidget {
  const CodeField({
    super.key,
    required this.label,
    required this.length,
    required this.initial,
    required this.onChanged,
    required this.onDone,
    this.isNumber = false,
  });

  /// Para qué es, para quien usa un lector de pantalla.
  final String label;
  final int length;
  final String initial;
  final ValueChanged<String> onChanged;

  /// Ha tocado «hecho» en el teclado.
  final VoidCallback onDone;

  /// Si son todo cifras: entonces sale el teclado de los números.
  final bool isNumber;

  @override
  State<CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<CodeField> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.2,
    child: Semantics(
      label: widget.label,
      child: TextField(
        controller: _text,
        onChanged: widget.onChanged,
        onSubmitted: (_) => widget.onDone(),
        textAlign: TextAlign.center,
        autocorrect: false,
        enableSuggestions: false,
        // Con el teclado de contraseñas a la vista, los móviles no ponen la primera en mayúscula ni ofrecen palabras.
        keyboardType: widget.isNumber ? TextInputType.number : TextInputType.visiblePassword,
        textInputAction: TextInputAction.done,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(widget.isNumber ? '[0-9]' : '[A-Za-z0-9]')),
          LengthLimitingTextInputFormatter(widget.length),
        ],
        style: const TextStyle(fontSize: 40, height: 1.2, letterSpacing: 10, fontWeight: FontWeight.w700, color: Palette.ink),
        decoration: InputDecoration(
          filled: true,
          fillColor: Palette.card,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          enabledBorder: _border(Palette.softInk, 2),
          focusedBorder: _border(Palette.action, 4),
        ),
      ),
    ),
  );

  static OutlineInputBorder _border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(20),
    borderSide: BorderSide(color: color, width: width),
  );
}
