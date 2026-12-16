import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../models/effort_settings.dart';
import '../models/interval_plan.dart';
import '../models/interval_save.dart';
import '../models/perf.dart';
import '../services/data_events.dart';
import '../services/supabase_service.dart';
import '../services/timer_alerts.dart';
import '../theme.dart';
import '../services/error_log.dart';

/// Minuteur d'intervalles façon HIIT : Préparation → Exercice → Repos → … ×
/// cycles. Couleur par phase, gros décompte, vibrations sur les 3 dernières
/// secondes et à chaque changement, écran maintenu allumé, notifications si
/// l'app passe en arrière-plan.
class MinuteurScreen extends StatefulWidget {
  /// Profil : la séance est proposée à l'enregistrement à la fin (null :
  /// pas d'enregistrement).
  final String? userId;

  /// Tests : enregistrement, numéro de la première série, historique (noms
  /// d'exercices) et réglages d'effort fournis.
  final Future<bool> Function(List<Perf>)? save;
  final Future<int> Function(String exercice)? firstSerie;
  final Future<List<Perf>> Function()? loadHistory;
  final Future<EffortSettings> Function()? loadEffort;

  /// Ouvert depuis une carte de la Saisie : exercice déjà choisi, avec les
  /// réglages du minuteur utilisés la dernière fois pour lui.
  final String? exercise;

  const MinuteurScreen(
      {super.key,
      this.userId,
      this.exercise,
      this.save,
      this.firstSerie,
      this.loadHistory,
      this.loadEffort});

  @override
  State<MinuteurScreen> createState() => _MinuteurScreenState();
}

class _MinuteurScreenState extends State<MinuteurScreen>
    with WidgetsBindingObserver {
  static const _prefKey = 'minuteur_config'; // « prep,work,rest,cycles »
  static const _prefName = 'minuteur_exercice';

  /// Réglages utilisés la dernière fois pour un exercice (« Planche » →
  /// Tabata…), repris quand on le choisit.
  static String _exerciseKey(String name) =>
      '$_prefKey:${name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ')}';

  /// Séance en cours lancée par « Série supplémentaire » : enregistrée
  /// directement à la suite de l'exercice, sans redemander son nom.
  bool _extra = false;

  /// Exercice fait au minuteur (facultatif) : repris à l'enregistrement.
  final _name = TextEditingController();
  List<Perf> _history = const []; // pour reconnaître les exercices connus

  IntervalConfig _cfg = const IntervalConfig();
  IntervalPlan? _plan;
  bool _running = false;
  bool _paused = false;
  bool _done = false;
  DateTime? _startAt;
  DateTime? _pausedAt;
  Duration _pausedTotal = Duration.zero;
  Duration _skipped = Duration.zero;
  Timer? _tick;
  int _lastIndex = -1;
  int _lastSec = -1;
  IntervalLog? _log; // cycles faits, pour l'enregistrement
  Duration _phaseStart = Duration.zero; // temps réel au début de la phase
  bool _offered = false; // enregistrement déjà proposé pour cette séance

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadConfig();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final uid = widget.userId;
    if (uid == null && widget.loadHistory == null) return;
    try {
      final h = await (widget.loadHistory ??
          () => SupabaseService.instance.perfs.getAllPerfs(uid!))();
      if (mounted) setState(() => _history = h);
    } catch (e, s) {
      // Non bloquant : pas de suggestions de noms.
      logError(e, s, 'minuteur.historique');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _name.dispose();
    _tick?.cancel();
    WakelockPlus.disable();
    TimerAlerts.cancelAll();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    try {
      final p = await SharedPreferences.getInstance();
      final name = widget.exercise ?? p.getString(_prefName);
      final cfg = (name == null || name.trim().isEmpty
              ? null
              : IntervalConfig.decode(p.getString(_exerciseKey(name)))) ??
          IntervalConfig.decode(p.getString(_prefKey));
      if (!mounted) return;
      setState(() {
        if (cfg != null) _cfg = cfg;
        if (name != null) _name.text = name;
      });
    } catch (e, s) {
      logError(e, s, 'minuteur.lire_reglages');
    }
  }

  /// Exercice choisi dans les suggestions : ses réglages de la dernière fois.
  Future<void> _exerciseChosen(String name) async {
    try {
      final p = await SharedPreferences.getInstance();
      final cfg = IntervalConfig.decode(p.getString(_exerciseKey(name)));
      if (cfg != null && mounted) setState(() => _cfg = cfg);
    } catch (e, s) {
      logError(e, s, 'minuteur.reglages_exercice');
    }
  }

  Future<void> _saveConfig() async {
    try {
      final p = await SharedPreferences.getInstance();
      final name = _name.text.trim();
      await p.setString(_prefKey, _cfg.encode());
      await p.setString(_prefName, name);
      if (name.isNotEmpty) await p.setString(_exerciseKey(name), _cfg.encode());
    } catch (e, s) {
      logError(e, s, 'minuteur.enregistrer_reglages');
    }
  }

  Duration get _elapsed => _real + _skipped;

  /// Temps réellement passé (sans pauses ni phases sautées).
  Duration get _real {
    final ref = _pausedAt ?? DateTime.now();
    return ref.difference(_startAt!) - _pausedTotal;
  }

  /// La phase en cours se termine (fin, passée, ou séance arrêtée) : son
  /// temps réel est noté dans le journal.
  void _endPhase() {
    final plan = _plan, log = _log;
    if (plan == null || log == null || _lastIndex < 0) return;
    final s = ((_real - _phaseStart).inMilliseconds / 1000).round();
    log.phaseEnded(plan.phases[_lastIndex], s);
    _phaseStart = _real;
  }

  // ---------------------------------------------------------------- contrôle

  /// Démarre avec les réglages de l'écran, ou avec [extra] (« Série
  /// supplémentaire » : préréglage choisi, réglages de l'écran inchangés).
  void _start({IntervalConfig? extra}) {
    final cfg = extra ?? _cfg;
    final plan = IntervalPlan(cfg);
    if (plan.phases.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (extra == null) _saveConfig();
    TimerAlerts.requestPermission();
    WakelockPlus.enable();
    setState(() {
      _plan = plan;
      _extra = extra != null;
      _running = true;
      _paused = false;
      _done = false;
      _startAt = DateTime.now();
      _pausedAt = null;
      _pausedTotal = Duration.zero;
      _skipped = Duration.zero;
      _lastIndex = -1;
      _lastSec = -1;
      _log = IntervalLog(cfg);
      _phaseStart = Duration.zero;
      _offered = false;
    });
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 100), (_) => _onTick());
    _onTick();
  }

  void _onTick() {
    if (!mounted || _plan == null || _paused || !_running) return;
    final pos = _plan!.at(_elapsed);
    if (pos.finished) {
      _endPhase();
      _lastIndex = -1;
      _finish();
      return;
    }
    if (pos.index != _lastIndex) {
      _endPhase();
      _lastIndex = pos.index;
      _lastSec = -1;
      HapticFeedback.heavyImpact(); // changement de phase
    }
    final left = (pos.left.inMilliseconds / 1000).ceil();
    if (left != _lastSec) {
      _lastSec = left;
      if (left <= 3 && left > 0) HapticFeedback.selectionClick();
    }
    setState(() {});
  }

  Future<void> _finish() async {
    _tick?.cancel();
    unawaited(WakelockPlus.disable());
    // Écran éteint : la notification « Terminé » reste jusqu'au retour.
    unawaited(TimerAlerts.cancelIfForeground());
    setState(() {
      _running = false;
      _done = true;
    });
    for (var i = 0; i < 3; i++) {
      unawaited(HapticFeedback.heavyImpact());
      await Future.delayed(const Duration(milliseconds: 250));
    }
    await _offerSave();
  }

  /// Propose d'enregistrer la séance : un cycle = une série en secondes,
  /// avec le repos choisi et le repos réellement pris avant elle. Sous le
  /// nom d'un exercice existant (ex. Planche), les séries s'ajoutent aux
  /// siennes : même nom, même catégorie, options et effort de la planche.
  Future<void> _offerSave() async {
    final log = _log;
    final uid = widget.userId;
    if (_offered || log == null || log.rounds.isEmpty || uid == null) return;
    _offered = true;
    if (!mounted) return;
    final typed = _name.text.trim();
    final typedKnown = findExercise(_history, typed);
    // Série supplémentaire d'un exercice nommé : enregistrée directement.
    final direct = _extra &&
        typed.isNotEmpty &&
        (typedKnown == null || typedKnown.countsSeconds);
    final name = direct
        ? typed
        : await showDialog<String>(
            context: context,
            builder: (_) => IntervalSaveDialog(
                log: log,
                initialName:
                    typed.isNotEmpty ? typed : intervalExerciseName(log.config),
                history: _history),
          );
    if (name == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final known = findExercise(_history, name);
      final exercice = known?.name ?? name;
      final first =
          await (widget.firstSerie ?? (ex) => _firstSerie(uid, ex))(exercice);
      final effort = Perf.isPlancheName(exercice)
          ? await (widget.loadEffort ?? () => _effortOf(uid))()
          : const EffortSettings();
      final perfs = intervalPerfs(
        log: log,
        name: name,
        userId: uid,
        day: DateTime.now(),
        firstSerie: first,
        known: known,
        effort: effort,
      );
      final sent =
          await (widget.save ?? SupabaseService.instance.perfs.savePerfs)(perfs);
      notifyDataChanged(); // Saisie, Stats, Calendrier
      final series = perfs.length == 1
          ? 'série ${perfs.first.serie}'
          : 'séries ${perfs.first.serie} à ${perfs.last.serie}';
      messenger.showSnackBar(SnackBar(
        content: Text(sent
            ? '« $exercice » enregistré ✓ ($series)'
            : '« $exercice » enregistré hors ligne ✓ (envoi automatique)'),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('Enregistrement impossible : $e'),
          behavior: SnackBarBehavior.floating));
    }
  }

  /// Réglages d'effort du profil (poids, calibration de la planche).
  static Future<EffortSettings> _effortOf(String uid) async {
    try {
      return EffortSettings.fromSettings(
          await SupabaseService.instance.settings.getSettings(uid));
    } catch (e, s) {
      logError(e, s, 'minuteur.reglages_effort');
      return const EffortSettings();
    }
  }

  /// Numéro de la première série : après celles déjà faites aujourd'hui.
  static Future<int> _firstSerie(String uid, String ex) async {
    try {
      final today =
          await SupabaseService.instance.perfs.getPerfsForDate(uid, DateTime.now());
      final done = [
        for (final p in today)
          if (p.exercice.trim().toLowerCase() == ex.trim().toLowerCase())
            p.serie
      ];
      return done.isEmpty ? 1 : done.reduce((a, b) => a > b ? a : b) + 1;
    } catch (_) {
      return 1;
    }
  }

  /// « Série supplémentaire » : choix du préréglage et du nombre de séries,
  /// puis le minuteur démarre ; les séries s'ajoutent à la suite.
  Future<void> _extraSets() async {
    final name = _name.text.trim();
    final cfg = await showModalBottomSheet<IntervalConfig>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ExtraSetSheet(
          current: _cfg, exercise: name.isEmpty ? null : name),
    );
    if (cfg != null && mounted) _start(extra: cfg);
  }

  void _pauseResume() {
    if (_paused) {
      _pausedTotal += DateTime.now().difference(_pausedAt!);
      setState(() {
        _pausedAt = null;
        _paused = false;
      });
    } else {
      setState(() {
        _pausedAt = DateTime.now();
        _paused = true;
      });
      TimerAlerts.cancelAll();
    }
  }

  void _skip() {
    final plan = _plan;
    if (plan == null) return;
    final pos = plan.at(_elapsed);
    if (pos.finished) return;
    _skipped += pos.left; // saute à la phase suivante
    _onTick();
  }

  Future<void> _stop() async {
    _tick?.cancel();
    unawaited(WakelockPlus.disable());
    unawaited(TimerAlerts.cancelAll());
    // Arrêt en cours de séance : la phase en cours compte (cycle entamé).
    if (_running) {
      _endPhase();
      _lastIndex = -1;
    }
    setState(() {
      _running = false;
      _paused = false;
      _done = false;
    });
    await _offerSave();
  }

  Future<bool> _confirmStop() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Arrêter le minuteur ?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Continuer')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Arrêter')),
        ],
      ),
    );
    return ok ?? false;
  }

  // Au premier plan, le minuteur vibre ; en arrière-plan, on programme les
  // notifications des changements de phase restants.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _running && !_paused) {
      _scheduleBackground();
    } else if (state == AppLifecycleState.resumed) {
      TimerAlerts.cancelAll();
    }
  }

  void _scheduleBackground() {
    final plan = _plan;
    if (plan == null) return;
    final el = _elapsed;
    final cur = plan.at(el);
    // Exercice libre en cours : il ne finit qu'avec « Fini », rien à prévoir.
    if (cur.finished || cur.phase!.open) return;
    final alerts = <TimerAlert>[];
    var open = false;
    for (var i = cur.index + 1; i < plan.phases.length && !open; i++) {
      final p = plan.phases[i];
      alerts.add(
          TimerAlert(plan.startOf(i) - el, p.title(plan.config.cycles), p.body));
      open = p.open; // la suite dépend du moment où tu appuieras sur « Fini »
    }
    if (!open) alerts.add(TimerAlert(plan.total - el, 'Terminé 🎉', 'Bravo !'));
    TimerAlerts.schedule(alerts);
  }

  // ---------------------------------------------------------------------- UI

  Color _colorOf(IntervalKind k) => switch (k) {
        IntervalKind.prep => Colors.orange.shade800,
        IntervalKind.work => Colors.green.shade700,
        IntervalKind.rest => Colors.blue.shade700,
      };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_running,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmStop() && mounted) {
          await _stop();
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: _running || _done ? _runningView() : _configView(),
    );
  }

  // ----- configuration

  Widget _configView() {
    final plan = IntervalPlan(_cfg);
    return Scaffold(
      appBar: AppBar(title: const Text('Minuteur')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ExerciseNameField(
            key: const ValueKey('minuteur-exercice'),
            controller: _name,
            suggestions: secondsExercises(_history),
            label: 'Exercice (facultatif)',
            onChanged: () => setState(() {}),
            onSelected: _exerciseChosen,
          ),
          KnownExerciseHint(known: findExercise(_history, _name.text)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final p in kIntervalPresets)
                ActionChip(
                  label: Text('${p.$1} ×${p.$2.cycles}'),
                  onPressed: () => setState(() => _cfg = p.$2),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _StepperRow(
            label: 'Préparation',
            value: _cfg.prep == 0 ? 'Aucune' : formatSeconds(_cfg.prep),
            onMinus: _cfg.prep > 0
                ? () =>
                    setState(() => _cfg = _cfg.copyWith(prep: _cfg.prep - 5))
                : null,
            onPlus: _cfg.prep < 120
                ? () =>
                    setState(() => _cfg = _cfg.copyWith(prep: _cfg.prep + 5))
                : null,
          ),
          _StepperRow(
            label: 'Exercice',
            // Sous 5 s : « Libre » (tu termines chaque série avec « Fini »).
            value: _cfg.freeWork ? 'Libre' : formatSeconds(_cfg.work),
            onMinus: _cfg.work > 0
                ? () =>
                    setState(() => _cfg = _cfg.copyWith(work: _cfg.work - 5))
                : null,
            onPlus: _cfg.work < 900
                ? () =>
                    setState(() => _cfg = _cfg.copyWith(work: _cfg.work + 5))
                : null,
          ),
          _StepperRow(
            label: 'Repos',
            value: _cfg.rest == 0 ? 'Aucun' : formatSeconds(_cfg.rest),
            onMinus: _cfg.rest > 0
                ? () =>
                    setState(() => _cfg = _cfg.copyWith(rest: _cfg.rest - 5))
                : null,
            onPlus: _cfg.rest < 900
                ? () =>
                    setState(() => _cfg = _cfg.copyWith(rest: _cfg.rest + 5))
                : null,
          ),
          _StepperRow(
            label: 'Cycles',
            value: '${_cfg.cycles}',
            onMinus: _cfg.cycles > 1
                ? () => setState(
                    () => _cfg = _cfg.copyWith(cycles: _cfg.cycles - 1))
                : null,
            onPlus: _cfg.cycles < 99
                ? () => setState(
                    () => _cfg = _cfg.copyWith(cycles: _cfg.cycles + 1))
                : null,
          ),
          const SizedBox(height: 16),
          if (_cfg.freeWork)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Exercice libre : le temps monte, appuie sur « Fini » à la '
                'fin de chaque série. Le repos, lui, est minuté.',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: AppTheme.textSecondary),
              ),
            ),
          Center(
            child: Text(
                plan.open
                    ? 'Durée totale : libre'
                    : 'Durée totale : ${clock(plan.total)}',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(color: AppTheme.textSecondary)),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 56,
            child: FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Démarrer', style: TextStyle(fontSize: 18)),
            ),
          ),
          if (widget.userId != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                key: const ValueKey('minuteur-extra'),
                onPressed: _extraSets,
                icon: const Icon(Icons.add),
                label: const Text('Série supplémentaire'),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Le téléphone vibre à chaque changement et sur les 3 dernières '
            'secondes ; l\'écran reste allumé. Si tu quittes l\'app, des '
            'notifications t\'avertissent à chaque phase.',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }


  // ----- en cours / terminé

  Widget _runningView() {
    final plan = _plan!;
    final pos = _done ? null : plan.at(_elapsed);
    final phase = pos?.phase;
    final bg =
        _done || phase == null ? Colors.grey.shade800 : _colorOf(phase.kind);
    final label = _done || phase == null
        ? 'TERMINÉ'
        : switch (phase.kind) {
            IntervalKind.prep => 'PRÉPARATION',
            IntervalKind.work => 'EXERCICE',
            IntervalKind.rest => 'REPOS',
          };
    final next = pos == null ? null : plan.next(pos.index);
    final totalLeft = _done ? Duration.zero : plan.total - _elapsed;
    final open = !_done && (phase?.open ?? false); // exercice libre en cours
    final name = _name.text.trim();
    const white = Colors.white;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: white,
        elevation: 0,
        title: Text(_done
            ? (name.isEmpty ? 'Minuteur' : name)
            : '${name.isEmpty ? '' : '$name · '}'
                'Cycle ${phase!.cycle == 0 ? 0 : phase.cycle}/${plan.config.cycles}'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              Text(label,
                  style: const TextStyle(
                      color: white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2)),
              const SizedBox(height: 8),
              // Petit écran : le chiffre rétrécit plutôt que de cacher les
              // boutons.
              Expanded(
                flex: 4,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _done || pos == null
                        ? '🎉'
                        : open
                            // Exercice libre : le temps monte.
                            ? clock(Duration(
                                seconds: (pos.phase!.duration - pos.left)
                                    .inSeconds))
                            : '${(pos.left.inMilliseconds / 1000).ceil()}',
                    style: const TextStyle(
                        color: white,
                        fontSize: 168,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                ),
              ),
              if (_paused)
                const Text('EN PAUSE',
                    style: TextStyle(
                        color: white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700)),
              if (open)
                const Text('Appuie sur « Fini » à la fin de la série',
                    style: TextStyle(color: white, fontSize: 16)),
              const Spacer(),
              if (next != null)
                Text(
                    'Ensuite : ${next.title(plan.config.cycles)} · ${next.body}',
                    style: const TextStyle(color: white, fontSize: 16)),
              const SizedBox(height: 8),
              Text(
                  plan.open
                      ? 'Effort ${clock(Duration(seconds: _log?.totalWorkS ?? 0))}'
                      : 'Temps restant ${clock(totalLeft)}',
                  style: const TextStyle(color: white, fontSize: 16)),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  minHeight: 8,
                  value: _done
                      ? 1
                      : plan.open
                          // Durée inconnue : avancement en phases.
                          ? (pos?.index ?? 0) / plan.phases.length
                          : (_elapsed.inMilliseconds /
                                  plan.total.inMilliseconds)
                              .clamp(0.0, 1.0),
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation(white),
                ),
              ),
              const SizedBox(height: 24),
              if (_done)
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: white,
                        foregroundColor: Colors.black87),
                    onPressed: _stop,
                    child:
                        const Text('Terminer', style: TextStyle(fontSize: 18)),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: white,
                              foregroundColor: Colors.black87),
                          onPressed: _pauseResume,
                          icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                          label: Text(_paused ? 'Reprendre' : 'Pause',
                              style: const TextStyle(fontSize: 18)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      height: 56,
                      child: OutlinedButton.icon(
                        // Le thème donne aux boutons toute la largeur : dans
                        // une ligne, la largeur doit rester celle du contenu.
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 56),
                            foregroundColor: white,
                            side: const BorderSide(color: Colors.white70)),
                        onPressed: _paused ? null : _skip,
                        icon: Icon(open ? Icons.check : Icons.skip_next),
                        label: Text(open ? 'Fini' : 'Passer'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Arrêter : avec les autres boutons, en bas.
                    SizedBox(
                      height: 56,
                      width: 56,
                      child: OutlinedButton(
                        key: const ValueKey('minuteur-stop'),
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(56, 56),
                            padding: EdgeInsets.zero,
                            foregroundColor: white,
                            side: const BorderSide(color: Colors.white70)),
                        onPressed: () async {
                          if (await _confirmStop()) await _stop();
                        },
                        child: const Icon(Icons.stop, semanticLabel: 'Arrêter'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  const _StepperRow(
      {required this.label,
      required this.value,
      required this.onMinus,
      required this.onPlus});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ),
            IconButton.filledTonal(
                onPressed: onMinus, icon: const Icon(Icons.remove)),
            SizedBox(
              width: 92,
              child: Text(value,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700)),
            ),
            IconButton.filledTonal(
                onPressed: onPlus, icon: const Icon(Icons.add)),
          ],
        ),
      ),
    );
  }
}

/// « Enregistrer la séance ? » : résumé des cycles, nom de l'exercice.
/// Renvoie le nom choisi, ou null (ignorer). Un nom d'exercice existant
/// est signalé (les séries s'y ajoutent) ; s'il ne se compte pas en
/// secondes, l'enregistrement est bloqué.
class IntervalSaveDialog extends StatefulWidget {
  final IntervalLog log;
  final String initialName;

  /// Historique du profil : suggestions et exercices reconnus.
  final List<Perf> history;
  const IntervalSaveDialog(
      {super.key,
      required this.log,
      required this.initialName,
      this.history = const []});

  @override
  State<IntervalSaveDialog> createState() => _IntervalSaveDialogState();
}

class _IntervalSaveDialogState extends State<IntervalSaveDialog> {
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final log = widget.log;
    final n = log.rounds.length;
    final known = findExercise(widget.history, _name.text);
    final blocked = known != null && !known.countsSeconds;
    return AlertDialog(
      title: const Text('Enregistrer la séance ?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$n cycle${n > 1 ? 's' : ''} · '
              '${formatSeconds(log.totalWorkS)} d\'effort'
              '${log.config.rest > 0 && n > 1 ? ' · repos ${formatSeconds(log.config.rest)}' : ''}'),
          const SizedBox(height: 4),
          Text(
              known == null
                  ? 'Une série par cycle, en catégorie Cardio, avec le repos '
                      'choisi et le repos réellement pris.'
                  : 'Une série par cycle, avec le repos choisi et le repos '
                      'réellement pris.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          ExerciseNameField(
            fieldKey: const ValueKey('interval-name'),
            controller: _name,
            suggestions: secondsExercises(widget.history),
            label: 'Exercice',
            onChanged: () => setState(() {}),
          ),
          KnownExerciseHint(known: known),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Ignorer')),
        FilledButton(
          key: const ValueKey('interval-save'),
          onPressed: _name.text.trim().isEmpty || blocked
              ? null
              : () => Navigator.pop(context, _name.text.trim()),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

/// Nom d'exercice avec suggestions (exercices en secondes déjà faits).
class ExerciseNameField extends StatefulWidget {
  final TextEditingController controller;
  final List<String> suggestions;
  final String label;
  final VoidCallback onChanged;

  /// Suggestion choisie (après [onChanged]).
  final ValueChanged<String>? onSelected;

  /// Clé du champ de texte lui-même (tests).
  final Key? fieldKey;

  const ExerciseNameField(
      {super.key,
      required this.controller,
      required this.suggestions,
      required this.label,
      required this.onChanged,
      this.onSelected,
      this.fieldKey});

  @override
  State<ExerciseNameField> createState() => _ExerciseNameFieldState();
}

class _ExerciseNameFieldState extends State<ExerciseNameField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (v) {
        final q = v.text.trim().toLowerCase();
        return widget.suggestions
            .where((e) =>
                e.toLowerCase().contains(q) && e.toLowerCase() != q)
            .take(6);
      },
      onSelected: (v) {
        widget.onChanged();
        widget.onSelected?.call(v);
      },
      fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextField(
        key: widget.fieldKey,
        controller: ctrl,
        focusNode: focus,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: widget.label),
        onChanged: (_) => widget.onChanged(),
        onSubmitted: (_) => onSubmit(),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 320),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in options)
                  ListTile(dense: true, title: Text(o), onTap: () => onSelected(o)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sous le nom : « les cycles s'ajoutent à tes séries de Planche », ou
/// pourquoi c'est impossible (exercice compté en Reps ou en Kg).
class KnownExerciseHint extends StatelessWidget {
  final KnownExercise? known;
  const KnownExerciseHint({super.key, required this.known});

  @override
  Widget build(BuildContext context) {
    final k = known;
    if (k == null) return const SizedBox.shrink();
    final ok = k.countsSeconds;
    final color = ok ? Colors.green.shade700 : Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ok ? Icons.check_circle : Icons.error_outline,
              size: 18, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              ok
                  ? 'Exercice connu : les cycles s\'ajoutent à tes séries de '
                      '« ${k.name} » (${k.categorie}'
                      '${Perf.isPlancheName(k.name) ? ', ${k.last.variante} · ${k.last.forme}, effort calculé' : ''}).'
                  : '« ${k.name} » se compte en ${k.unite} : le minuteur '
                      'enregistre des secondes. Choisis un autre nom.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// « Série supplémentaire » : nombre de séries, puis réglages à utiliser
/// (ceux de l'écran ou un préréglage). Renvoie les réglages choisis, avec
/// ce nombre de cycles, ou null.
class ExtraSetSheet extends StatefulWidget {
  final IntervalConfig current;
  final String? exercise;
  const ExtraSetSheet({super.key, required this.current, this.exercise});

  @override
  State<ExtraSetSheet> createState() => _ExtraSetSheetState();
}

class _ExtraSetSheetState extends State<ExtraSetSheet> {
  int _count = 1;

  @override
  Widget build(BuildContext context) {
    final ex = widget.exercise;
    final options = <(String, IntervalConfig)>[
      ('Mes réglages', widget.current),
      for (final p in kIntervalPresets)
        if (p.$2.encode() != widget.current.encode()) p,
    ];
    final small = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(color: AppTheme.textSecondary);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(ex == null ? 'Série supplémentaire' : 'Série supplémentaire · $ex',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
                ex == null
                    ? 'Le nom de l\'exercice te sera demandé à la fin.'
                    : 'Enregistrée directement à la suite de tes séries du jour.',
                style: small),
            const SizedBox(height: 8),
            _StepperRow(
              label: 'Séries',
              value: '$_count',
              onMinus: _count > 1 ? () => setState(() => _count--) : null,
              onPlus: _count < 20 ? () => setState(() => _count++) : null,
            ),
            const SizedBox(height: 4),
            for (final o in options)
              Card(
                child: ListTile(
                  key: ValueKey('extra-${o.$1}'),
                  title: Text(o.$1),
                  subtitle: Text(o.$2.summary),
                  trailing: const Icon(Icons.play_arrow),
                  onTap: () => Navigator.pop(
                      context, o.$2.copyWith(cycles: _count)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
