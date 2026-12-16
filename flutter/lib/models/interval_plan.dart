/// Minuteur façon HIIT : Préparation → (Exercice → Repos) × cycles.
/// Logique pure (aucune dépendance Flutter) : facile à tester.
enum IntervalKind { prep, work, rest }

/// Durée réservée à un exercice libre : il se termine quand on appuie sur
/// « Fini » (la phase est alors sautée), jamais tout seul en pratique.
const kOpenWork = Duration(hours: 6);

class IntervalConfig {
  final int prep; // secondes de préparation (0 = aucune)
  final int work; // secondes d'exercice (0 = libre : « Fini » le termine)
  final int rest; // secondes de repos entre deux exercices (0 = aucun)
  final int cycles; // nombre d'exercices (cycles)

  const IntervalConfig(
      {this.prep = 5, this.work = 30, this.rest = 30, this.cycles = 4});

  /// Exercice libre : pas de durée, on le termine soi-même.
  bool get freeWork => work == 0;

  /// « prep,work,rest,cycles » : forme gardée sur le téléphone.
  String encode() => '$prep,$work,$rest,$cycles';

  /// Inverse de [encode] ; null si absent ou illisible.
  static IntervalConfig? decode(String? s) {
    final v = (s ?? '').split(',').map(int.tryParse).toList();
    if (v.length != 4 || v.contains(null)) return null;
    return IntervalConfig(prep: v[0]!, work: v[1]!, rest: v[2]!, cycles: v[3]!);
  }

  /// « 20 s · repos 10 s · prép. 10 s », « Libre · repos 1:00 ».
  String get summary => [
        freeWork ? 'Libre' : formatSeconds(work),
        rest == 0 ? 'sans repos' : 'repos ${formatSeconds(rest)}',
        if (prep > 0) 'prép. ${formatSeconds(prep)}',
      ].join(' · ');

  IntervalConfig copyWith({int? prep, int? work, int? rest, int? cycles}) =>
      IntervalConfig(
        prep: prep ?? this.prep,
        work: work ?? this.work,
        rest: rest ?? this.rest,
        cycles: cycles ?? this.cycles,
      );

  @override
  bool operator ==(Object other) =>
      other is IntervalConfig &&
      other.prep == prep &&
      other.work == work &&
      other.rest == rest &&
      other.cycles == cycles;

  @override
  int get hashCode => Object.hash(prep, work, rest, cycles);
}

class IntervalPhase {
  final IntervalKind kind;
  final Duration duration;
  final int cycle; // 1-based ; 0 pour la préparation
  const IntervalPhase(this.kind, this.duration, this.cycle,
      {this.open = false});

  /// Exercice libre : se termine avec « Fini », le temps monte.
  final bool open;

  /// Titre court, ex. « Exercice 3/8 ».
  String title(int cycles) => switch (kind) {
        IntervalKind.prep => 'Préparation',
        IntervalKind.work => 'Exercice $cycle/$cycles',
        IntervalKind.rest => 'Repos',
      };

  String get body => open ? 'libre' : formatSeconds(duration.inSeconds);
}

/// Préréglages du minuteur : nom (sans le nombre de cycles) et réglages.
const kIntervalPresets = <(String, IntervalConfig)>[
  ('Tabata 20/10', IntervalConfig(prep: 10, work: 20, rest: 10, cycles: 8)),
  ('HIIT 40/20', IntervalConfig(prep: 10, work: 40, rest: 20, cycles: 10)),
  ('Gainage 45/30', IntervalConfig(prep: 5, work: 45, rest: 30, cycles: 4)),
  ('Libre, repos 1:00', IntervalConfig(prep: 5, work: 0, rest: 60, cycles: 5)),
];

/// Position dans le plan à un instant donné.
class PlanPosition {
  final IntervalPhase? phase; // null = terminé
  final int index;
  final Duration left; // temps restant dans la phase
  const PlanPosition(this.phase, this.index, this.left);
  bool get finished => phase == null;
}

class IntervalPlan {
  final IntervalConfig config;
  final List<IntervalPhase> phases;

  IntervalPlan(this.config) : phases = _build(config);

  static List<IntervalPhase> _build(IntervalConfig c) {
    final out = <IntervalPhase>[];
    if (c.prep > 0) {
      out.add(IntervalPhase(IntervalKind.prep, Duration(seconds: c.prep), 0));
    }
    for (var i = 1; i <= c.cycles; i++) {
      out.add(c.freeWork
          ? IntervalPhase(IntervalKind.work, kOpenWork, i, open: true)
          : IntervalPhase(IntervalKind.work, Duration(seconds: c.work), i));
      if (c.rest > 0 && i < c.cycles) {
        out.add(IntervalPhase(IntervalKind.rest, Duration(seconds: c.rest), i));
      }
    }
    return out;
  }

  Duration get total =>
      phases.fold(Duration.zero, (a, p) => a + p.duration);

  /// Exercices libres : durée totale inconnue d'avance.
  bool get open => config.freeWork;

  /// Décalage de début de la phase [i].
  Duration startOf(int i) {
    var t = Duration.zero;
    for (var k = 0; k < i; k++) {
      t += phases[k].duration;
    }
    return t;
  }

  PlanPosition at(Duration elapsed) {
    var start = Duration.zero;
    for (var i = 0; i < phases.length; i++) {
      final end = start + phases[i].duration;
      if (elapsed < end) {
        return PlanPosition(phases[i], i, end - (elapsed < start ? start : elapsed));
      }
      start = end;
    }
    return const PlanPosition(null, -1, Duration.zero);
  }

  IntervalPhase? next(int index) =>
      index >= 0 && index + 1 < phases.length ? phases[index + 1] : null;
}

/// « 30 s », « 1:30 », « 12:05 ».
String formatSeconds(int s) {
  if (s < 60) return '$s s';
  final m = s ~/ 60;
  final r = s % 60;
  return '$m:${r.toString().padLeft(2, '0')}';
}

/// Chrono « m:ss » (toujours deux chiffres pour les secondes).
String clock(Duration d) {
  final s = (d.inMilliseconds / 1000).ceil();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Un cycle fait au minuteur : temps d'effort réel, repos pris juste avant
/// (null pour le premier) et repos choisi.
class IntervalRound {
  final int workS;
  final int? restBeforeS;
  final int restPlannedS;
  const IntervalRound(this.workS, this.restBeforeS, this.restPlannedS);

  @override
  bool operator ==(Object other) =>
      other is IntervalRound &&
      other.workS == workS &&
      other.restBeforeS == restBeforeS &&
      other.restPlannedS == restPlannedS;
  @override
  int get hashCode => Object.hash(workS, restBeforeS, restPlannedS);
  @override
  String toString() => 'Round($workS s, repos $restBeforeS/$restPlannedS)';
}

/// Journal d'une séance au minuteur : chaque phase terminée (ou passée) avec
/// son temps réel. Donne les cycles à enregistrer comme séries.
class IntervalLog {
  IntervalLog(this.config);
  final IntervalConfig config;
  final List<IntervalRound> rounds = [];
  int? _pendingRest; // repos pris après le dernier cycle

  /// Une phase vient de se terminer après [seconds] réelles.
  void phaseEnded(IntervalPhase phase, int seconds) {
    switch (phase.kind) {
      case IntervalKind.prep:
        break;
      case IntervalKind.rest:
        _pendingRest = seconds;
      case IntervalKind.work:
        if (seconds >= 1) {
          rounds.add(IntervalRound(
              seconds, rounds.isEmpty ? null : _pendingRest, config.rest));
        }
        _pendingRest = null;
    }
  }

  int get totalWorkS => rounds.fold(0, (a, r) => a + r.workS);
}

/// Nom proposé pour enregistrer la séance : « Tabata », « HIIT »,
/// « Séries libres » ou « Intervalles ».
String intervalExerciseName(IntervalConfig c) {
  if (c.freeWork) return 'Séries libres';
  if (c.work == 20 && c.rest == 10) return 'Tabata';
  if (c.work >= 30 && c.rest > 0 && c.rest <= c.work) return 'HIIT';
  return 'Intervalles';
}
