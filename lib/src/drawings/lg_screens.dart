import 'package:flutter/material.dart';

import '../theme.dart';
import 'tv.dart';
import 'tv_screens.dart' show AppIcon;

// Las pantallas de una tele LG, dibujadas a partir de lo que cuenta su documentación. No se ha visto ninguna de verdad: son solo lo justo para
// saber qué buscar. Lo que LG escribe en inglés en todos los idiomas va aquí en inglés.

const _night = Color(0xFF14161C);
const _panel = Color(0xFF262A34);
const _apps = [Color(0xFFE50914), Color(0xFF12A0B5), Color(0xFFF4F4F5), Color(0xFF7C6CF6), Color(0xFF1DB954)];

/// Lo que se puede señalar en la app Developer Mode.
enum LgPart { mode, extend, keyServer, code }

/// La app Developer Mode, con sus dos interruptores y, abajo a la izquierda, el código.
class LgDeveloperScreen extends StatelessWidget {
  const LgDeveloperScreen({super.key, this.lit, this.isModeOn = true, this.isKeyOn = false, this.glow = 0});

  /// Lo que hay que mirar o pulsar.
  final LgPart? lit;
  final bool isModeOn;

  /// Si «Key Server» está encendido. Solo entonces sale el código.
  final bool isKeyOn;
  final double glow;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _night,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Developer Mode', style: tvText(26)),
          const SizedBox(height: 8),
          _row('Dev Mode Status', LgPart.mode, _switch(isOn: isModeOn)),
          const SizedBox(height: 7),
          _row('Remain Session', LgPart.extend, _pill('EXTEND')),
          const SizedBox(height: 7),
          _row('Key Server', LgPart.keyServer, _switch(isOn: isKeyOn)),
          const Spacer(),
          if (isKeyOn)
            Align(
              alignment: Alignment.centerLeft,
              child: Spotlight(
                glow: glow,
                isOn: lit == LgPart.code,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Passphrase : ', style: tvText(25)),
                      // Seis huecos, y no un código de ejemplo: alguien copiaría el del dibujo en vez del de su tele.
                      for (var i = 0; i < 6; i++)
                        Container(
                          width: 15,
                          height: 23,
                          margin: const EdgeInsets.only(left: 5),
                          decoration: BoxDecoration(color: Palette.mint, borderRadius: BorderRadius.circular(4)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _row(String name, LgPart part, Widget control) => Container(
    height: 45,
    padding: const EdgeInsets.only(left: 14, right: 8),
    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(8)),
    child: Row(
      children: [
        Expanded(
          child: Text(name, style: tvText(22, weight: FontWeight.w400)),
        ),
        Spotlight(glow: glow, radius: 18, isOn: lit == part, child: control),
      ],
    ),
  );

  Widget _switch({required bool isOn}) => Container(
    width: 74,
    height: 34,
    padding: const EdgeInsets.all(4),
    alignment: isOn ? Alignment.centerRight : Alignment.centerLeft,
    decoration: BoxDecoration(color: isOn ? const Color(0xFFC4204F) : const Color(0xFF555B69), borderRadius: BorderRadius.circular(18)),
    child: const SizedBox.square(
      dimension: 26,
      child: DecoratedBox(
        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      ),
    ),
  );

  Widget _pill(String text) => Container(
    height: 34,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
    child: Text(text, style: tvText(19, color: Palette.navy)),
  );
}

/// La tienda de LG, con lo que hay que buscar ya escrito y su app debajo.
class LgStoreScreen extends StatelessWidget {
  const LgStoreScreen({super.key, this.glow = 0});

  final double glow;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _night,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(27)),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 34, color: Palette.navy),
                const SizedBox(width: 10),
                Text('Developer Mode', style: tvText(26, color: Palette.navy)),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Row(
            children: [
              Spotlight(glow: glow, radius: 20, child: const LgDeveloperIcon(size: 104)),
              const SizedBox(width: 20),
              Expanded(child: Text('Developer\nMode', style: tvText(30))),
              Container(
                width: 74,
                height: 60,
                decoration: BoxDecoration(color: const Color(0xFFC4204F), borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.download_rounded, size: 40, color: Colors.white),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// La entrada con la cuenta de LG.
class LgSignInScreen extends StatelessWidget {
  const LgSignInScreen({super.key, this.glow = 0});

  final double glow;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _night,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 70, vertical: 18),
      child: Column(
        children: [
          Text('Developer Mode', style: tvText(26)),
          const SizedBox(height: 16),
          _field(Icons.mail_rounded, '@'),
          const SizedBox(height: 10),
          _field(Icons.lock_rounded, '••••••••'),
          const Spacer(),
          Spotlight(
            glow: glow,
            radius: 24,
            child: Container(
              width: 150,
              height: 48,
              decoration: BoxDecoration(color: const Color(0xFFC4204F), borderRadius: BorderRadius.circular(24)),
              child: const Icon(Icons.arrow_forward_rounded, size: 34, color: Colors.white),
            ),
          ),
        ],
      ),
    ),
  );

  static Widget _field(IconData icon, String text) => Container(
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(10)),
    child: Row(
      children: [
        Icon(icon, size: 28, color: Colors.white),
        const SizedBox(width: 12),
        Text(text, style: tvText(24)),
      ],
    ),
  );
}

/// La pantalla de inicio, con la fila de apps abajo y la nuestra marcada. La de VIDAA se le parece lo bastante.
class LgHomeScreen extends StatelessWidget {
  const LgHomeScreen({super.key, required this.name, this.glow = 0});

  final String name;
  final double glow;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xFF4A2B57), _night], begin: Alignment.topRight, end: Alignment(-0.2, 0.6)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final color in _apps.take(4)) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 30),
              child: SizedBox.square(
                dimension: 62,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            const SizedBox(width: 9),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Spotlight(glow: glow, radius: 26, child: const AppIcon(size: 96)),
                const SizedBox(height: 5),
                FittedBox(child: Text(name, style: tvText(20))),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// El icono de Developer Mode. No es el de LG: solo un dibujo que se le parece en la idea.
class LgDeveloperIcon extends StatelessWidget {
  const LgDeveloperIcon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * 0.19)),
    child: Icon(Icons.code_rounded, size: size * 0.7, color: const Color(0xFFC4204F)),
  );
}

/// Lo que se ve mientras la tele se enciende.
class LgStartingScreen extends StatelessWidget {
  const LgStartingScreen({super.key, this.opacity = 1});

  final double opacity;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Center(
      child: Opacity(
        opacity: opacity.clamp(0, 1),
        child: Text('LG', style: tvText(80)),
      ),
    ),
  );
}
