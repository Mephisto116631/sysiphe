import 'package:flutter/material.dart';
import '../models/muscles.dart';

/// Repère des zones : pixels des illustrations (864 × 1152).
const kBodyW = 864.0;
const kBodyH = 1152.0;

Path _poly(List<double> xy) {
  final p = Path()..moveTo(xy[0], xy[1]);
  for (var i = 2; i < xy.length; i += 2) {
    p.lineTo(xy[i], xy[i + 1]);
  }
  return p..close();
}

/// Zone dessinée côté gauche de l'image, reprise en miroir à droite
/// (x → 864 − x).
Path _pair(List<double> xy) {
  final mirrored = [
    for (var i = 0; i < xy.length; i += 2) ...[kBodyW - xy[i], xy[i + 1]],
  ];
  return Path()
    ..addPath(_poly(xy), Offset.zero)
    ..addPath(_poly(mirrored), Offset.zero);
}

/// Zones tactiles de chaque groupe, dans l'ordre de dessin (la dernière est
/// au-dessus). [back] : vue de dos.
Map<Muscle, Path> bodyRegions({required bool back}) {
  if (!back) {
    return {
      Muscle.quadriceps: _pair([340, 545, 425, 560, 418, 700, 405, 790, 370, 800, 340, 720, 330, 620]),
      Muscle.mollets: _pair([342, 860, 398, 850, 410, 930, 395, 1030, 365, 1040, 345, 960]),
      Muscle.obliques: _pair([345, 385, 385, 395, 380, 500, 372, 540, 345, 520, 338, 450]),
      Muscle.abdos: _poly([395, 385, 432, 380, 469, 385, 480, 470, 470, 545, 432, 572, 394, 545, 384, 470]),
      Muscle.pectoraux: _pair([352, 282, 432, 290, 432, 372, 395, 385, 358, 368, 345, 330]),
      Muscle.epaules: _pair([300, 262, 335, 255, 350, 285, 345, 335, 318, 350, 290, 330, 283, 290]),
      Muscle.biceps: _pair([290, 345, 325, 345, 318, 420, 302, 462, 272, 455, 268, 400]),
      Muscle.avantBras: _pair([262, 468, 300, 470, 285, 540, 262, 598, 232, 590, 240, 540]),
    };
  }
  return {
      Muscle.mollets: _pair([345, 845, 412, 845, 418, 920, 400, 1000, 365, 1000, 345, 920]),
      Muscle.ischios: _pair([345, 655, 420, 660, 415, 780, 400, 830, 365, 830, 342, 740]),
      Muscle.fessiers: _pair([340, 515, 428, 520, 428, 630, 380, 645, 340, 600]),
      Muscle.dorsaux: _pair([348, 320, 425, 420, 425, 500, 380, 505, 345, 470, 338, 390]),
      Muscle.lombaires: _poly([395, 435, 469, 435, 480, 500, 432, 520, 384, 500]),
      Muscle.trapezes: _poly([432, 150, 405, 175, 350, 235, 380, 300, 432, 420, 484, 300, 514, 235, 459, 175]),
      Muscle.epaules: _pair([300, 262, 335, 255, 350, 285, 345, 335, 318, 350, 290, 330, 283, 290]),
      Muscle.triceps: _pair([290, 345, 325, 345, 318, 420, 302, 462, 272, 455, 268, 400]),
      Muscle.avantBras: _pair([255, 468, 292, 470, 280, 540, 255, 590, 228, 585, 235, 535]),
  };
}

/// Couleur de la carte de chaleur : 0 = froid (bleu pâle), puis du jaune
/// (peu) au rouge (beaucoup).
Color heatColor(double h) {
  final x = h.clamp(0.0, 1.0);
  if (x <= 0) return const Color(0xFF90A4AE).withOpacity(0.18);
  return HSVColor.fromAHSV(0.4 + 0.4 * x, 55.0 * (1 - x), 0.95, 0.95)
      .toColor();
}

/// Groupe touché au point [p] (repère 864 × 1152), ou null.
Muscle? muscleAt(Offset p, {required bool back}) {
  final regions = bodyRegions(back: back).entries.toList();
  for (final e in regions.reversed) {
    if (e.value.contains(p)) return e.key;
  }
  return null;
}

/// Illustration anatomique de face ou de dos ; un appui sur un groupe appelle
/// [onTap]. Les zones sont à peine visibles, le groupe choisi est coloré.
class BodyFigure extends StatelessWidget {
  final bool back;
  final Muscle? selected;
  final ValueChanged<Muscle> onTap;

  /// Carte de chaleur : intensité de 0 (froid) à 1 (très travaillé) par
  /// groupe ; null = affichage normal.
  final Map<Muscle, double>? heat;

  const BodyFigure({
    super.key,
    required this.back,
    required this.onTap,
    this.selected,
    this.heat,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AspectRatio(
      aspectRatio: kBodyW / kBodyH,
      child: LayoutBuilder(
        builder: (context, box) {
          final k = box.maxWidth / kBodyW;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final m = muscleAt(d.localPosition / k, back: back);
              if (m != null) onTap(m);
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: Colors.white,
                    child: Image.asset(
                      back ? 'assets/body_dos.jpg' : 'assets/body_face.jpg',
                      fit: BoxFit.fill,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                  CustomPaint(
                    painter: _ZonesPainter(
                        back: back,
                        selected: selected,
                        color: color,
                        heat: heat),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ZonesPainter extends CustomPainter {
  final bool back;
  final Muscle? selected;
  final Color color;
  final Map<Muscle, double>? heat;

  _ZonesPainter(
      {required this.back,
      required this.selected,
      required this.color,
      this.heat});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / kBodyW);
    for (final e in bodyRegions(back: back).entries) {
      final on = e.key == selected;
      final h = heat?[e.key];
      final fill = heat == null
          ? color.withOpacity(on ? 0.55 : 0.08)
          : heatColor(h ?? 0);
      canvas.drawPath(e.value, Paint()..color = fill);
      canvas.drawPath(
          e.value,
          Paint()
            ..color = color.withOpacity(on ? 1 : (heat == null ? 0.35 : 0.2))
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = on ? 5 : 2);
    }
  }

  @override
  bool shouldRepaint(_ZonesPainter o) =>
      o.back != back ||
      o.selected != selected ||
      o.color != color ||
      o.heat != heat;
}
