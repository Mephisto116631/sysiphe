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

  group('classement par lot', () {
    test('ajouter garde les groupes actuels', () {
      final r = assignGroups({}, ['Dips', 'Tabata'], {Muscle.epaules},
          add: true);
      expect(r['Dips'], {Muscle.pectoraux, Muscle.triceps, Muscle.epaules});
      expect(r['Tabata'], {Muscle.epaules});
    });

    test('remplacer écrase ; vide = retour à l\'automatique', () {
      var r = assignGroups({}, ['Dips'], {Muscle.dorsaux}, add: false);
      expect(r['Dips'], {Muscle.dorsaux});
      r = assignGroups(r, ['Dips'], {}, add: false);
      expect(r.containsKey('Dips'), isFalse);
      expect(musclesOf('Dips', overrides: r),
          {Muscle.pectoraux, Muscle.triceps});
    });

    test('resetGroups retire seulement les exercices demandés', () {
      final r = resetGroups({
        'A': {Muscle.abdos},
        'B': {Muscle.mollets}
      }, ['A']);
      expect(r.keys, ['B']);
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
          for (var x = 0.0; x < kBodyW && !hit; x += 6) {
            for (var y = 0.0; y < kBodyH && !hit; y += 6) {
              hit = muscleAt(Offset(x, y), back: back) == m;
            }
          }
          expect(hit, isTrue, reason: '${m.name} ${back ? 'dos' : 'face'}');
        }
      }
    });

    test('symétrie gauche / droite', () {
      expect(muscleAt(const Offset(390, 330), back: false), Muscle.pectoraux);
      expect(muscleAt(const Offset(474, 330), back: false), Muscle.pectoraux);
      expect(muscleAt(const Offset(432, 480), back: false), Muscle.abdos);
      expect(muscleAt(const Offset(432, 300), back: true), Muscle.trapezes);
    });

    test('hors du corps : rien', () {
      expect(muscleAt(const Offset(20, 20), back: false), isNull);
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
      // 200 px de large : échelle 200 / 864.
      await t.tapAt(box + const Offset(100, 111)); // centre des abdos
      expect(got, Muscle.abdos);
    });
  });
}
