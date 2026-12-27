import 'package:flutter/material.dart';

import 'tv.dart';

/// Lo que enseña una tele con VIDAA para dejar entrar al móvil: una ventana con cuatro cifras. No se ha visto ninguna de verdad: es solo lo justo
/// para saber qué buscar.
class VidaaPinScreen extends StatelessWidget {
  const VidaaPinScreen({super.key, this.glow = 0});

  final double glow;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xFF1E5C63), Color(0xFF10151C)], begin: Alignment.topLeft, end: Alignment.bottomRight),
    ),
    child: Center(
      child: Container(
        padding: const EdgeInsets.fromLTRB(26, 16, 26, 24),
        decoration: BoxDecoration(color: const Color(0xFF262A34), borderRadius: BorderRadius.circular(16)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.smartphone_rounded, size: 44, color: Colors.white),
            const SizedBox(height: 12),
            Spotlight(
              glow: glow,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                // Cuatro huecos, y no un número de ejemplo: alguien copiaría el del dibujo en vez del de su tele.
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 4; i++)
                      Container(
                        width: 36,
                        height: 50,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
