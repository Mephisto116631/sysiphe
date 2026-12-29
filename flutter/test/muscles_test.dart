import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sysiphe/models/muscles.dart';
import 'package:sysiphe/services/muscle_store.dart';
import 'package:sysiphe/widgets/body_figure.dart';

void main() {
  group('musclesOf', () {
    test('exercices pré-enregistrés, casse et pluriel ignorés', () {
      expect(musclesOf('pompes diamant'),
          containsAll([Muscle.triceps, Muscle.pectoraux]));
      expect(musclesOf('Dips'), {Muscle.pectoraux, Muscle.triceps});
      expect(musclesOf('Abdos'), contains(Muscle.abdos));
    });

    test('mots reconnus dans le nom', () {
      expect(musclesOf('Pompe sur poings'), contains(Muscle.pectoraux));
      expect(musclesOf('Planche'), contains(Muscle.epaules));
      expect(musclesOf('Leg curl assis'), {Muscle.ischios});
    });

    test('inconnu : aucun groupe', () {
      expect(musclesOf('Tabata'), isEmpty);
    });

    test('le choix de l\'utilisateur passe avant', () {
      expect(
          musclesOf('Tabata', overrides: {
            'Tabata': {Muscle.quadriceps}
          }),
          {Muscle.quadriceps});
    });

    test('unité proposée : tenues en secondes, le reste en reps', () {
      expect(presetUnit('Gainage'), 'Sec');
      expect(presetUnit('L-sit'), 'Sec');
      expect(presetUnit('Pompes diamant'), 'Reps');
      expect(presetUnit('Squats'), 'Reps');
    });

    test('chaque groupe a des exercices proposés', () {
      for (final m in Muscle.values) {
        expect(kMusclePresets[m], isNotEmpty, reason: m.name);
      }
    });
  });

  group('MuscleStore', () {
    test('encode / decode', () {
      final m = {
        'Tabata': {Muscle.mollets, Muscle.quadriceps}
      };
      expect(MuscleStore.decode(MuscleStore.encode(m)), m);
      expect(MuscleStore.decode('pas du json'), isEmpty);
      expect(MuscleStore.decode({'X': ['inconnu']}), isEmpty);
    });
  });

  group('bonhomme', () {
    test('chaque groupe dessiné est touchable', () {
      for (final back in [false, true]) {
        for (final m in bodyRegions(back: back).keys) {
          var hit = false;
          for (var x = 0.0; x < kBodyW && !hit; x += 2) {
            for (var y = 0.0; y < kBodyH && !hit; y += 2) {
              hit = muscleAt(Offset(x, y), back: back) == m;
            }
          }
          expect(hit, isTrue, reason: '${m.name} ${back ? 'dos' : 'face'}');
        }
      }
    });

    test('symétrie gauche / droite', () {
      expect(muscleAt(const Offset(80, 95), back: false), Muscle.pectoraux);
      expect(muscleAt(const Offset(120, 95), back: false), Muscle.pectoraux);
      expect(muscleAt(const Offset(100, 150), back: false), Muscle.abdos);
      expect(muscleAt(const Offset(100, 90), back: true), Muscle.trapezes);
    });

    test('hors du corps : rien', () {
      expect(muscleAt(const Offset(5, 5), back: false), isNull);
    });

    testWidgets('un appui sur un groupe est remonté', (t) async {
      Muscle? got;
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              child: BodyFigure(back: false, onTap: (m) => got = m),
            ),
          ),
        ),
      ));
      final box = t.getTopLeft(find.byType(BodyFigure));
      await t.tapAt(box + const Offset(100, 150)); // k = 1 (200 px de large)
      expect(got, Muscle.abdos);
    });
  });
}
