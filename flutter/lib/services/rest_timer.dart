import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../widgets/rest_bar.dart';
import 'chrono_fx.dart';
import 'timer_alerts.dart';
import 'ui_prefs.dart';

/// Repos réellement pris avant une série : [actual] secondes sur
/// [planned] prévues (avec les ±15 s). Plus court = repos passé ou raccourci.
class RestTaken {
  final int actual;
  final int planned;
  const RestTaken(this.actual, this.planned);

  bool get skipped => planned - actual > 10;

  @override
  bool operator ==(Object other) =>
      other is RestTaken &&
      other.actual == actual &&
      other.planned == planned;
  @override
  int get hashCode => Object.hash(actual, planned);
  @override
  String toString() => 'RestTaken($actual/$planned)';
}

/// Repos entre les séries de la Saisie : durée réglée (mémorisée sur
/// l'appareil), décompte, vibrations et bips sur les 3 dernières secondes,
/// bip long + « Repos terminé » à la fin (réglage son du chrono : voix, bips
/// ou muet), notification si l'app passe en arrière-plan.
///
/// Garde la durée réellement prise ([takeLastRest]) pour l'enregistrer avec
/// la série suivante.
///
/// [left] vaut le temps restant pendant un repos, null sinon (lu par
/// [RestBar]). Les changements de [seconds] sont notifiés (ChangeNotifier).
class RestTimer extends ChangeNotifier {
  RestTimer({DateTime Function()? now, ChronoFx? fx})
      : _nowFn = now ?? DateTime.now,
        _fxOverride = fx;

  static const prefKey = 'rest_seconds';

  /// Réglage « Auto » : repos conseillé d'après l'intensité de la série.
  static const auto = -1;

  final DateTime Function() _nowFn;
  final ChronoFx? _fxOverride;
  ChronoFx get _fx => _fxOverride ?? DeviceChronoFx.instance;
  final left = ValueNotifier<Duration?>(null);

  int _seconds = 90; // 0 = sans repos automatique, [auto] = conseillé
  bool _cutHint = false; // série coupée avant l'objectif (chrono)

  /// Pourquoi ce repos (mode Auto) : « série à 92 % de ton record (table) ».
  final reason = ValueNotifier<String?>(null);

  bool get isAuto => _seconds == auto;

  /// Le chrono signale une série coupée avant l'objectif (intensité haute).
  void markCut() => _cutHint = true;

  bool takeCutHint() {
    final c = _cutHint;
    _cutHint = false;
    return c;
  }
  DateTime? _end;
  DateTime? _startedAt;
  int _planned = 0; // durée prévue du repos en cours (± ajustements)
  RestTaken? _last; // dernier repos terminé, pas encore enregistré
  Completer<void>? _done;
  Timer? _tick;
  int _beep = -1;
  int _soundMode = 2; // 0 muet, 1 bips, 2 bips + voix

  DateTime? _pausedAt; // repos en pause

  int get seconds => _seconds;
  bool get running => _end != null;
  bool get paused => _pausedAt != null;

  /// Pause / reprise du repos en cours : le temps de pause ne compte pas.
  void togglePause() {
    if (_end == null) return;
    final now = _nowFn();
    if (_pausedAt == null) {
      _pausedAt = now;
      TimerAlerts.cancelAll();
    } else {
      final d = now.difference(_pausedAt!);
      _end = _end!.add(d);
      _startedAt = _startedAt?.add(d);
      _pausedAt = null;
      tick();
    }
    notifyListeners();
  }

  /// Se termine à la fin du repos (écoulé ou passé) ; tout de suite s'il n'y
  /// en a pas. Sert à enchaîner la série suivante du chrono.
  Future<void> waitDone() => _done?.future ?? Future.value();

  /// Repos pris avant la série qu'on enregistre, puis oublié (il ne sert
  /// qu'une fois). Repos encore en cours : la durée écoulée jusqu'ici.
  RestTaken? takeLastRest() {
    if (running) _last = _measure();
    final r = _last;
    _last = null;
    return r;
  }

  RestTaken _measure() {
    final started = _startedAt ?? _nowFn();
    final s = (_pausedAt ?? _nowFn())
        .difference(started)
        .inSeconds
        .clamp(0, _planned);
    return RestTaken(s, _planned);
  }

  /// Reprend la durée choisie la dernière fois.
  Future<void> load() async {
    final v = await UiPrefs.getInt(prefKey);
    if (v != null && (RestBar.choices.contains(v) || v == auto)) {
      _seconds = v;
      notifyListeners();
    }
  }

  void setSeconds(int v) {
    _seconds = v;
    notifyListeners();
    UiPrefs.setInt(prefKey, v);
    if (v != 0) TimerAlerts.requestPermission(); // notifications (Android 13+)
  }

  /// Lance un repos (après une série enregistrée). En mode Auto : durée
  /// [advised] (repos conseillé) et sa raison ; 90 s sans conseil.
  void start({int? advised, String? why}) {
    if (_seconds == 0) return;
    final secs = isAuto ? (advised ?? 90) : _seconds;
    if (secs <= 0) return;
    reason.value = isAuto ? why : null;
    chronoSoundMode().then((m) => _soundMode = m);
    _startedAt = _nowFn();
    _planned = secs;
    _end = _startedAt!.add(Duration(seconds: secs));
    _beep = -1;
    _last = null;
    _pausedAt = null;
    if (_done == null || _done!.isCompleted) _done = Completer<void>();
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) => tick());
    tick();
  }

  @visibleForTesting
  void tick() {
    final end = _end;
    if (end == null || _pausedAt != null) return;
    final l = end.difference(_nowFn());
    if (l <= Duration.zero) {
      _finish(RestTaken(_planned, _planned), natural: true);
      HapticFeedback.heavyImpact();
      Future.delayed(
          const Duration(milliseconds: 250), HapticFeedback.heavyImpact);
      if (_soundMode >= 1) _fx.bip(Bip.depart);
      if (_soundMode == 2) _fx.say('Repos terminé');
      return;
    }
    final sec = (l.inMilliseconds / 1000).ceil();
    if (sec <= 3 && sec != _beep) {
      _beep = sec;
      HapticFeedback.selectionClick();
      if (_soundMode >= 1) _fx.bip(Bip.court);
    }
    left.value = l;
  }

  /// « Passer » : arrête le repos ; la durée réellement prise est gardée.
  void stop() {
    if (running) {
      _finish(_measure());
    } else {
      _finish(null);
    }
  }

  void _finish(RestTaken? taken, {bool natural = false}) {
    _tick?.cancel();
    if (taken != null) _last = taken;
    _end = null;
    _pausedAt = null;
    left.value = null;
    reason.value = null;
    // Fin du repos écran éteint : la notification « Repos terminé » reste
    // affichée jusqu'au retour dans l'app.
    natural ? TimerAlerts.cancelIfForeground() : TimerAlerts.cancelAll();
    if (_done != null && !_done!.isCompleted) _done!.complete();
  }

  /// +15 s / −15 s pendant un repos.
  void adjust(int seconds) {
    final end = _end;
    if (end == null) return;
    _end = end.add(Duration(seconds: seconds));
    _planned = (_planned + seconds).clamp(0, 3600);
    if (paused) {
      final l = _end!.difference(_pausedAt!);
      if (l <= Duration.zero) return stop();
      left.value = l;
      return;
    }
    tick();
  }

  /// Écran éteint ou autre appli : notification de fin de repos.
  void onLifecycle(AppLifecycleState state) {
    final end = _end;
    if (state == AppLifecycleState.paused && end != null && !paused) {
      final l = end.difference(_nowFn());
      if (l > Duration.zero) {
        TimerAlerts.schedule(
            [TimerAlert(l, 'Repos terminé', 'Prochaine série !')]);
      }
    } else if (state == AppLifecycleState.resumed) {
      TimerAlerts.cancelAll();
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    left.dispose();
    reason.dispose();
    super.dispose();
  }
}
