import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/muscles.dart';

/// Repère du dessin : 200 × 420.
const kBodyW = 200.0;
const kBodyH = 420.0;

Path _oval(double l, double t, double r, double b) =>
    Path()..addOval(Rect.fromLTRB(l, t, r, b));

Path _round(double l, double t, double r, double b, double rad) => Path()
  ..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(rad)));

Path _poly(List<double> xy) {
  final p = Path()..moveTo(xy[0], xy[1]);
  for (var i = 2; i < xy.length; i += 2) {
    p.lineTo(xy[i], xy[i + 1]);
  }
  return p..close();
}

/// Symétrique par rapport à l'axe vertical du corps (x → 200 − x).
Path _mirror(Path p) {
  final m = Matrix4.identity()
    ..translate(kBodyW, 0.0)
    ..scale(-1.0, 1.0);
  return p.transform(Float64List.fromList(m.storage));
}

Path _both(Path left) =>
    Path.combine(PathOperation.union, left, _mirror(left));

/// Silhouette (tête, tronc, bras, jambes).
Path bodySilhouette() {
  final half = Path()
    ..addPath(_poly([56, 68, 100, 68, 100, 210, 72, 210, 66, 120]), Offset.zero)
    ..addPath(_poly([54, 70, 36, 76, 28, 150, 44, 154, 56, 112]), Offset.zero)
    ..addPath(_poly([28, 152, 44, 156, 36, 226, 20, 222]), Offset.zero)
    ..addPath(_poly([72, 208, 100, 208, 98, 312, 74, 312]), Offset.zero)
    ..addPath(_poly([74, 314, 98, 314, 94, 402, 78, 402]), Offset.zero);
  return Path.combine(PathOperation.union, _both(half), _head());
}

Path _head() => Path()
  ..addOval(Rect.fromCenter(center: const Offset(100, 30), width: 36, height: 44))
  ..addRRect(RRect.fromLTRBR(90, 48, 110, 68, const Radius.circular(4)));

/// Zones tactiles de chaque groupe, dans l'ordre de dessin (la dernière est
/// au-dessus). [back] : vue de dos.
Map<Muscle, Path> bodyRegions({required bool back}) {
  if (!back) {
    return {
      Muscle.quadriceps: _both(_oval(73, 216, 99, 302)),
      Muscle.mollets: _both(_oval(76, 320, 94, 388)),
      Muscle.obliques: _both(_oval(68, 122, 84, 198)),
      Muscle.abdos: _round(85, 118, 115, 202, 8),
      Muscle.pectoraux: _both(_oval(61, 74, 99, 112)),
      Muscle.epaules: _both(_oval(34, 64, 60, 96)),
      Muscle.biceps: _both(_oval(31, 98, 49, 140)),
      Muscle.avantBras: _both(_oval(22, 150, 42, 216)),
    };
  }
  return {
    Muscle.mollets: _both(_oval(76, 320, 95, 390)),
    Muscle.ischios: _both(_oval(73, 252, 99, 308)),
    Muscle.fessiers: _both(_oval(72, 208, 100, 248)),
    Muscle.dorsaux:
        _both(_poly([98, 120, 72, 94, 62, 116, 76, 180, 98, 174])),
    Muscle.lombaires: _round(86, 178, 114, 212, 8),
    Muscle.trapezes: _poly([100, 58, 128, 74, 100, 114, 72, 74]),
    Muscle.epaules: _both(_oval(34, 64, 60, 96)),
    Muscle.triceps: _both(_oval(31, 98, 49, 140)),
    Muscle.avantBras: _both(_oval(22, 150, 42, 216)),
  };
}

/// Groupe touché au point [p] (repère 200 × 420), ou null.
Muscle? muscleAt(Offset p, {required bool back}) {
  final regions = bodyRegions(back: back).entries.toList();
  for (final e in regions.reversed) {
    if (e.value.contains(p)) return e.key;
  }
  return null;
}

/// Bonhomme de face ou de dos ; un appui sur un groupe appelle [onTap].
class BodyFigure extends StatelessWidget {
  final bool back;
  final Muscle? selected;
  final ValueChanged<Muscle> onTap;

  const BodyFigure({
    super.key,
    required this.back,
    required this.onTap,
    this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
            child: CustomPaint(
              size: Size(box.maxWidth, box.maxWidth * kBodyH / kBodyW),
              painter: _BodyPainter(
                back: back,
                selected: selected,
                silhouette: scheme.surfaceContainerHighest,
                outline: scheme.outlineVariant,
                muscle: scheme.primary,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BodyPainter extends CustomPainter {
  final bool back;
  final Muscle? selected;
  final Color silhouette;
  final Color outline;
  final Color muscle;

  _BodyPainter({
    required this.back,
    required this.selected,
    required this.silhouette,
    required this.outline,
    required this.muscle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / kBodyW;
    canvas.save();
    canvas.scale(k);
    canvas.drawPath(bodySilhouette(), Paint()..color = silhouette);
    canvas.drawPath(
        bodySilhouette(),
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
    for (final e in bodyRegions(back: back).entries) {
      final on = e.key == selected;
      canvas.drawPath(
          e.value, Paint()..color = muscle.withOpacity(on ? 0.85 : 0.28));
      canvas.drawPath(
          e.value,
          Paint()
            ..color = muscle.withOpacity(on ? 1 : 0.6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = on ? 2 : 1);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BodyPainter o) =>
      o.back != back || o.selected != selected || o.muscle != muscle;
}
