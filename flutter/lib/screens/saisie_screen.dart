import 'dart:async';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/muscles.dart';
import '../services/muscle_store.dart';
import '../models/effort_settings.dart';
import '../models/perf.dart';
import '../models/rest_advice.dart';
import '../models/session.dart';
import '../models/stats.dart';
import '../models/streak.dart';
import '../services/data_events.dart';
import '../services/supabase_service.dart';
import '../services/reminders.dart';
import '../services/profile_prefs.dart';
import '../services/rest_timer.dart';
import '../services/settings_transfer.dart';
import '../services/sync_service.dart';
import '../services/ui_prefs.dart';
import '../theme.dart';
import '../widgets/chrono.dart';
import '../widgets/exercise_card.dart';
import '../widgets/rest_bar.dart';
import '../widgets/streak_dialog.dart';
import '../widgets/saisie/form_bits.dart';
import '../widgets/saisie/kpi.dart';
import '../widgets/saisie/date_nav_row.dart';
import '../widgets/saisie/dialogs.dart';
import '../widgets/saisie/new_exercice_dialog.dart';
import '../widgets/saisie/offline_banner.dart';
import '../widgets/saisie/options_fields.dart';
import '../widgets/saisie/recent_chips.dart';
import '../widgets/saisie/perf_tile.dart';
import '../widgets/saisie/previous_session_card.dart';
import 'minuteur_screen.dart';
import '../services/error_log.dart';

class SaisieScreen extends StatefulWidget {
  final String userId;

  const SaisieScreen({super.key, required this.userId});

  @override
  State<SaisieScreen> createState() => _SaisieScreenState();
}

class _SaisieScreenState extends State<SaisieScreen>
    with WidgetsBindingObserver {
  // ── État du formulaire ────────────────────────────────────────────────────
  final _exerciceCtrl = TextEditingController();
  final _chargeCtrl =
      TextEditingController(); // valeur de la série (performance)
  final _lestCtrl = TextEditingController(); // lest externe en kg (charge)
  /// Exemples tirés de la dernière fois, en sous-texte (jamais saisis) :
  /// la série N de l'exercice affiche la série N de la dernière séance.
  /// Suit le sélecteur de série (− / +).
  Perf? get _exemple {
    final ex = _exerciceCtrl.text.trim();
    if (ex.isEmpty) return null;
    return _lastFor(ex)?.seriesFor(_serie);
  }

  TextEditingController? _acCtrl; // contrôleur interne de l'Autocomplete
  DateTime _date = DateTime.now();
  int _serie = 1;
  // Catégorie choisie (création d'exercice ou séance précédente), valable
  // tant que l'exercice saisi reste [_categorieExo]. Sinon : déduite de l'unité.
  String? _categorie;
  String? _categorieExo;
  String _variante = 'Full';
  String _forme = 'Normal';
  String _elastique = 'Aucun';
  String _tension = 'N/A';
  String _ecartement = 'Standard';
  Set<String> _assistables = {}; // exercices assistables (user_settings)
  String _unite = 'Sec';
  bool _showOptions = false;

  // ── État UI ───────────────────────────────────────────────────────────────
  List<Perf> _todayPerfs = [];
  List<String> _exerciceNames = [];
  Map<String, (String, String)> _exerciceMeta =
      {}; // tout l'historique : unité, catégorie
  // Tout l'historique : panneau du jour, indicateurs par exercice, records.
  List<Perf> _history = [];
  int _nbDaysAvg = 5; // user_settings.nb_days_avg
  int _inactivityDays = 2; // user_settings.inactivity_days (rappels)
  bool _enableCharges = true; // user_settings.enable_charges
  // Séance précédente, pour la reprendre exercice par exercice.
  List<ExerciseTemplate> _previous = [];
  DateTime? _previousDate;
  bool _saving = false;
  bool _loadingPerfs = true;
  // Poids et calibrations (planche, assistables) de user_settings.
  EffortSettings _cfg = const EffortSettings();

  final _fb = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    dataVersion.addListener(_onDataChanged);
    pendingExercise.addListener(_onPendingExercise);
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _init();
  }

  Future<void> _init() async {
    await Future.wait([
      _loadTodayPerfs(),
      _loadPrevious(),
      _loadExerciceNames(),
      _loadWeight(),
      _loadHistory(),
      _rest.load(),
      SupabaseService.instance
          .settings.getRestAdviceConfig()
          .then((c) => _restCfg = c)
          .catchError((_) => _restCfg),
    ]);
    _preselectFirst();
  }

  /// À l'ouverture, la carte principale propose le premier exercice de la
  /// séance précédente (le premier pas encore fait aujourd'hui). Jamais de
  /// changement d'exercice automatique ensuite.
  void _preselectFirst() {
    if (!mounted || _exerciceCtrl.text.trim().isNotEmpty || _previous.isEmpty) {
      return;
    }
    _applyTemplate(nextPending(_previous, _doneToday) ?? _previous.first);
  }

  // ── Streak (désactivable par profil) ──────────────────────────────────────
  /// Pop-up du streak, une fois par jour, après la première série du jour
  /// (ou à l'ouverture si la séance du jour est déjà faite).
  Future<void> _maybeStreakPopup() async {
    if (!await StreakPrefs.enabled(widget.userId)) return;
    final now = DateTime.now();
    final st = computeStreak(_history.map((p) => p.date), now);
    final today = DateTime(now.year, now.month, now.day);
    if (st == null || st.current < 2 || st.lastDay != today) return;
    final key = 'streak_popup_${widget.userId}';
    final stamp = DateFormat('yyyy-MM-dd').format(today);
    if (await UiPrefs.getString(key) == stamp || !mounted) return;
    await UiPrefs.setString(key, stamp);
    if (!mounted) return;
    await showDialog<void>(
        context: context, builder: (_) => StreakDialog(streak: st, now: now));
  }

  // ── Repos entre les séries ────────────────────────────────────────────────
  final _rest = RestTimer();
  // Défilement : le repos passe dans la barre du haut quand le bandeau
  // bleu sort de l'écran.
  final _scroll = ScrollController();
  final _restKey = GlobalKey();
  bool _restOffscreen = false;

  void _onScroll() {
    final box = _restKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    final top = MediaQuery.of(context).padding.top + kToolbarHeight;
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    final off = bottom < top + 4;
    if (off != _restOffscreen) setState(() => _restOffscreen = off);
  }

  /// Remonte jusqu'au bandeau de repos.
  void _scrollToRest() {
    final c = _restKey.currentContext;
    if (c != null) {
      Scrollable.ensureVisible(c,
          duration: const Duration(milliseconds: 300), alignment: 0.1);
    }
  }

  RestAdviceConfig _restCfg = const RestAdviceConfig();

  /// Lance le repos après une série enregistrée (aujourd'hui seulement).
  /// Mode Auto : repos conseillé d'après l'intensité de la série [done].
  void _startRest([Perf? done]) {
    if (!_isToday || !mounted) return;
    final cut = _rest.takeCutHint();
    if (_rest.isAuto && done != null) {
      final a = adviseRest(done, _history,
          cfg: _restCfg, cut: cut);
      _rest.start(advised: a.seconds, why: a.reason);
    } else {
      _rest.start();
    }
  }

  // Écran éteint ou autre appli : notification de fin de repos.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _rest.onLifecycle(state);

  /// Exercices du plus récent au plus ancien (liste « Récents »,
  /// autocomplétion) ; ordre alphabétique tant que l'historique charge.
  // ── Petites cartes d'exercices (sous la carte principale) ──────────────
  final List<String> _addedCards = []; // ajoutés à la main pour la séance
  final Map<String, (String, String)> _newCardMeta =
      {}; // nom → (unité, catégorie)

  ExerciseTemplate? _lastFor(String ex) =>
      _templateFor(ex) ?? lastTemplateFor(_history, ex, _date);

  /// Enregistre les séries d'une carte : remplace celles du jour pour cet
  /// exercice (pas de doublon si on réenregistre), comme les blocs du web.
  /// Construit une série (effort pondéré inclus pour planche / assistables).
  Perf _makePerf({
    required String exercice,
    required int serie,
    required double valeur,
    required String unite,
    required String categorie,
    required double lest,
    required String variante,
    required String forme,
    required String elastique,
    required String tension,
    required String ecartement,
    RestTaken? repos,
  }) {
    final planche = Perf.isPlancheName(exercice);
    final assist = _isAssistable(exercice);
    return Perf(
      userId: widget.userId,
      date: _date,
      exercice: exercice,
      variante: planche ? variante : 'Full',
      forme: planche ? forme : 'Normal',
      serie: serie,
      performance: valeur,
      charge: lest,
      unite: unite,
      categorie: categorie,
      elastique: (planche || assist) ? elastique : 'Aucun',
      tension: (planche || assist) ? tension : 'N/A',
      ecartement: assist ? ecartement : 'N/A',
      reposS: repos?.actual,
      reposPrevuS: repos?.planned,
      effortPondere: assist
          ? _cfg.assiste(
              reps: valeur,
              lest: lest,
              elastique: elastique,
              tension: tension,
              ecartement: ecartement)
          : planche
              ? _cfg.planche(
                  variante: variante,
                  forme: forme,
                  elastique: elastique,
                  tension: tension,
                  temps: valeur)
              : 0,
    );
  }

  /// Numéros de série libres pour [ex] ce jour-là, à partir de [first] :
  /// relus sur le serveur juste avant l'enregistrement (l'état affiché peut
  /// être en retard), pour ne jamais enregistrer deux fois la même série.
  Future<List<int>> _freeSeries(String ex, int first, int count) async {
    Iterable<Perf> today = _todayPerfs;
    try {
      today =
          await SupabaseService.instance.perfs.getPerfsForDate(widget.userId, _date);
    } catch (_) {/* hors ligne : on se fie à la liste affichée */}
    return freeSeries(
        today.where((p) => p.exercice == ex).map((p) => p.serie), first, count);
  }

  /// Enregistre une série saisie dans une carte d'exercice.
  Future<bool> _saveEntry(String ex, CardEntry e) async {
    // Série déjà faite (choisie avec − / +) : on corrige sa valeur.
    final existing = e.existingId == null
        ? null
        : _todayPerfs.where((p) => p.id == e.existingId).firstOrNull;
    if (existing != null) {
      // Poids affiché dans la carte (charge en salle, lest) : corrigé aussi.
      final withLest = _lestShown(e.unite);
      try {
        await SupabaseService.instance.perfs.updatePerf(existing.id!, {
          'performance': e.value,
          if (withLest) 'charge': e.lest,
          if (_effortWith(existing, e.value,
                  lest: withLest ? e.lest : null)
              case final effort?)
            'effort_pondere': effort,
        });
        await _loadTodayPerfs();
        unawaited(_loadHistory());
        _snack('$ex · série ${existing.serie} corrigée ✓');
        return true;
      } catch (err) {
        _snack('Erreur : $err', error: true);
        return false;
      }
    }
    final last = _lastFor(ex)?.series.first;
    final meta = _newCardMeta[ex];
    final categorie = last?.categorie ??
        meta?.$2 ??
        _exerciceMeta[ex]?.$2 ??
        (e.unite == 'Sec' ? 'Force Iso' : 'Musculation');
    final ins = _usesPoints(ex) ? null : _insight(ex);
    // Salle : le record en série est la charge la plus lourde.
    final gym = e.unite == 'Kg';
    final top = gym ? e.lest : e.value;
    final newPr = ins != null && ins.prSerie > 0 && top > ins.prSerie;
    try {
      final serie = (await _freeSeries(ex, e.serie, 1)).single;
      final done = _makePerf(
          repos: _rest.takeLastRest(),
          exercice: ex,
          serie: serie,
          valeur: e.value,
          unite: e.unite,
          categorie: categorie,
          lest: e.lest,
          variante: e.variante,
          forme: e.forme,
          elastique: e.elastique,
          tension: e.tension,
          ecartement: e.ecartement,
      );
      final sent = await SupabaseService.instance.perfs.savePerfs([done]);
      await _loadTodayPerfs();
      unawaited(_loadHistory());
      _snack(newPr
          ? '🏆 $ex : nouveau record en série (${_num(top)}${gym ? ' kg' : ''})'
          : sent
              ? '$ex · série $serie enregistrée ✓'
              : '$ex · série $serie enregistrée hors ligne ✓ (envoi '
                  'automatique)');
      _startRest(done);
      return true;
    } catch (err) {
      _snack('Erreur : $err', error: true);
      return false;
    }
  }

  /// « + Ajouter un exercice » : exercices récents, ou nouveau.
  Future<void> _addCard(List<String> already) async {
    // Tous les exercices connus (récents d'abord), pas seulement les 90 derniers
    // jours : sinon un ancien exercice semblait « inexistant » sans être listé.
    final choices = [
      ..._recentNames,
      ..._exerciceNames.where((e) => !_recentNames.contains(e)),
    ].where((e) => !already.contains(e)).toList();
    choices.retainWhere(proposedExercises(choices).contains);
    final overrides = await MuscleStore.load(widget.userId);
    final groups = {
      for (final e in choices) e: musclesOf(e, overrides: overrides),
    };
    if (!mounted) return;
    final picked = await pickExerciseSheet(context, choices, groups: groups);
    if (picked == null || !mounted) return;
    var name = picked;
    if (name.isEmpty) {
      final created = await _newExercise();
      if (created == null) return;
      name = created;
    }
    setState(() => _addedCards.add(name));
  }

  /// Groupes choisis dans la fiche d'un nouvel exercice : gardés seulement
  /// s'ils diffèrent du classement automatique.
  Future<void> _saveGroups(String name, Set<Muscle> groups) async {
    if (groups.isEmpty || _exerciceNames.contains(name)) return;
    final overrides = await MuscleStore.load(widget.userId);
    if (setEquals(groups, musclesOf(name, overrides: overrides))) return;
    await MuscleStore.save(
        widget.userId, assignGroups(overrides, [name], groups, add: false));
  }

  /// Fiche « Nouvel exercice » (éventuellement pré-remplie) ; renvoie le nom.
  Future<String?> _newExercise(
      {String initialName = '', String initialUnite = 'Reps'}) async {
    var groups = <Muscle>{};
    final res = await showDialog<(String, String, String)>(
      context: context,
      builder: (_) => NewExerciceDialog(
          existing: _exerciceNames,
          initialName: initialName,
          initialUnite: initialUnite,
          onGroups: (g) => groups = g,
          categories: {
            for (final e in _exerciceMeta.entries) e.key: e.value.$2
          }),
    );
    if (res == null) return null;
    final name = res.$1;
    await _saveGroups(name, groups);
    // Nom déjà connu : on ouvre l'exercice existant, avec son unité d'origine.
    if (!_exerciceNames.contains(name)) _newCardMeta[name] = (res.$2, res.$3);
    return name;
  }

  /// Exercice choisi dans l'onglet Groupes musculaires : sa carte s'ouvre ; s'il n'a
  /// jamais été fait, la fiche « Nouvel exercice » s'ouvre pré-remplie.
  void _onPendingExercise() {
    final requested = pendingExercise.value;
    if (requested == null || !mounted) return;
    pendingExercise.value = null;
    unawaited(_openRequested(requested));
  }

  Future<void> _openRequested(String requested) async {
    final known = [..._exerciceNames, ..._recentNames]
        .where((e) => sameExercise(e, requested))
        .toList();
    final name = known.isNotEmpty
        ? known.first
        : await _newExercise(
            initialName: requested, initialUnite: presetUnit(requested));
    if (name == null || !mounted) return;
    setState(() {
      if (!_addedCards.contains(name)) _addedCards.add(name);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  /// Une carte par exercice (planche comprise). L'exercice ouvert dans la
  /// carte principale n'est pas répété ; les exercices terminés descendent
  /// en bas de la liste, les restants restent en haut (rotation logique).
  List<Widget> _buildCards() {
    final all = cardExercises(_previous, _todayPerfs, _addedCards,
        includePlanche: true);
    final selected = _exerciceCtrl.text.trim();
    bool finished(String ex) {
      final t = _templateFor(ex);
      final d = _doneToday(ex);
      return t != null ? d >= t.series.length : d > 0;
    }

    final shown =
        proposedExercises(all).where((e) => e != selected).toList();
    final names = [
      ...shown.where((e) => !finished(e)),
      ...shown.where(finished),
    ];
    return [
      for (final ex in names)
        // Clé sur l'élément de la liste : quand les cartes changent d'ordre
        // (exercice terminé → en bas), chacune garde son état (chrono en
        // cours, saisie en attente) au lieu d'être recréée.
        Padding(
          key: ValueKey('card-$ex'),
          padding: const EdgeInsets.only(bottom: 10),
          child: ExerciseCard(
            onTimer: () => _openMinuteur(ex),
            exercice: ex,
            unite: _uniteOf(ex),
            kind: Perf.isPlancheName(ex)
                ? CardKind.planche
                : _isAssistable(ex)
                    ? CardKind.assist
                    : CardKind.plain,
            last: _lastFor(ex),
            helper: _cardHelper(ex),
            insight: _cardInsight(ex),
            done: _doneToday(ex),
            todaySets: {
              for (final p in _todayPerfs)
                if (p.exercice == ex) p.serie: p
            },
            enableCharges: _enableCharges,
            variantes: (_cfg.variantes ?? kVariantes).keys.toList(),
            formes: (_cfg.formes ?? kFormes).keys.toList(),
            elastiques: (_cfg.elastiques ?? kElastiques).keys.toList(),
            tensions: (_cfg.tensions ?? kTensions).keys.toList(),
            ecartements: (_cfg.ecartements ?? kEcartements).keys.toList(),
            onSave: (e) => _saveEntry(ex, e),
            rest: _rest,
          ),
        ),
      OutlinedButton.icon(
        onPressed: () => _addCard(all),
        icon: const Icon(Icons.add),
        label: const Text('Ajouter un exercice'),
      ),
      const SizedBox(height: 20),
    ];
  }

  /// Ligne grise sous le champ : date de la dernière fois et record.
  String? _cardHelper(String ex) {
    final t = _lastFor(ex);
    if (t == null) return 'Nouvel exercice';
    final ins = _insight(ex);
    final date = DateFormat('d MMM', 'fr_FR').format(t.series.first.date);
    final kg = _isGym(ex) ? ' kg' : '';
    return 'Dernière fois le $date'
        '${ins == null ? '' : ' · record série ${_num(ins.prSerie)}$kg'}';
  }

  /// % vs moyenne des dernières séances, à série égale, sur chaque carte.
  Widget? _cardInsight(String ex) {
    final ins = _insight(ex);
    if (ins == null) return null;
    final sets = _todayPerfs.where((p) => p.exercice == ex);
    return InsightLine(
        insight: ins,
        todayVolume: _todayVolume(sets, ex),
        todaySets: sets.length,
        unit: _unitFor(ex),
        nbDaysAvg: _nbDaysAvg);
  }

  /// Planche désactivée pour le profil : elle n'est proposée nulle part
  /// (cartes, liste des exercices, autocomplétion).
  List<String> get _recentNames => proposedExercises(
      _history.isNotEmpty ? exercisesByRecency(_history) : _exerciceNames);

  /// Choisir un exercice : reprend ce qui a été fait la dernière fois
  /// (séance précédente, sinon dernière séance où il apparaît).
  Future<void> _pickExercise(String ex) async {
    await _flushPending();
    if (!mounted) return;
    final t = _templateFor(ex) ?? lastTemplateFor(_history, ex, _date);
    if (t != null) {
      _applyTemplate(t);
    } else {
      _acCtrl?.text = ex;
      _onExerciceChanged(ex);
      setState(() => _serie = _doneToday(ex) + 1);
    }
  }

  Future<void> _loadTodayPerfs() async {
    setState(() => _loadingPerfs = true);
    try {
      final perfs =
          await SupabaseService.instance.perfs.getPerfsForDate(widget.userId, _date);
      if (!mounted) return;
      setState(() {
        _todayPerfs = perfs;
        _loadingPerfs = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingPerfs = false);
      _snack('Chargement des séries impossible : $e', error: true);
    }
  }

  Future<void> _loadPrevious() async {
    try {
      final perfs = await SupabaseService.instance
          .perfs.getPreviousSession(widget.userId, _date);
      if (!mounted) return;
      setState(() {
        _previous = templatesFrom(perfs);
        _previousDate = perfs.isEmpty ? null : perfs.first.date;
      });
    } catch (e, s) {
      // Non bloquant : la carte « Séance précédente » n'apparaît pas.
      logError(e, s, 'saisie.seance_precedente');
    }
  }

  int _doneToday(String exercice) =>
      _todayPerfs.where((p) => p.exercice == exercice).length;

  ExerciseTemplate? _templateFor(String exercice) {
    for (final t in _previous) {
      if (t.exercice == exercice) return t;
    }
    return null;
  }

  static String _num(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toString();

  /// Pré-remplit le formulaire avec la série suivante de cet exercice, telle
  /// qu'elle a été faite à la séance précédente.
  /// Numéro de série choisi avec − / + : une série déjà faite réapparaît
  /// dans le champ (pour la corriger) au lieu de pouvoir être doublée.
  void _setSerie(int s) {
    _autoTimer?.cancel();
    final ex = _exerciceCtrl.text.trim();
    final e = _existingSet(ex, s);
    setState(() {
      _serie = s;
      if (e != null) {
        _chargeCtrl.text = _num(e.performance);
        _lestCtrl.text = e.charge > 0 ? _num(e.charge) : '';
        _showingExisting = true;
      } else if (_showingExisting) {
        _chargeCtrl.clear();
        // Salle : la charge reste pour la série suivante.
        if (_unite != 'Kg') _lestCtrl.clear();
        _showingExisting = false;
      }
    });
  }

  bool _showingExisting = false;

  void _applyTemplate(ExerciseTemplate t) {
    final serie = _doneToday(t.exercice) + 1;
    final model = t.seriesFor(serie);
    _acCtrl?.text = t.exercice; // déclenche _onExerciceChanged
    _exerciceCtrl.text = t.exercice;
    // La dernière séance sert d'exemple (sous-texte), pas de valeur saisie.
    _chargeCtrl.clear();
    _showingExisting = false;
    setState(() {
      _serie = serie;
      _categorie = model.categorie;
      _categorieExo = t.exercice;
      _unite = const ['Sec', 'Reps', 'Kg'].contains(t.unite) ? t.unite : 'Reps';
      // Salle : la charge de la dernière fois est reprise (modifiable) ;
      // les reps restent un exemple à saisir.
      if (_unite == 'Kg') {
        _lestCtrl.text = model.charge > 0 ? _num(model.charge) : '';
      }
      if (model.isPlanche) {
        _showOptions = true;
        // Une valeur absente des listes ferait planter le menu déroulant.
        if (kVariantes.containsKey(model.variante)) _variante = model.variante;
        if (kFormes.containsKey(model.forme)) _forme = model.forme;
        if (kElastiques.containsKey(model.elastique)) {
          _elastique = model.elastique;
        }
        _tension = kTensions.containsKey(model.tension) && _elastique != 'Aucun'
            ? model.tension
            : 'N/A';
      }
    });
  }

  Future<void> _loadExerciceNames() async {
    try {
      final meta =
          await SupabaseService.instance.perfs.getExerciceMeta(widget.userId);
      if (mounted) {
        setState(() {
          _exerciceMeta = meta;
          _exerciceNames = meta.keys.toList()..sort();
        });
      }
    } catch (e, s) {
      // Non bloquant : l'autocomplétion reste simplement vide.
      logError(e, s, 'saisie.autocompletion');
    }
  }

  Future<void> _loadHistory() async {
    try {
      final all = await SupabaseService.instance.perfs.getAllPerfs(widget.userId);
      if (!mounted) return;
      setState(() => _history = all);
      _rescheduleReminders();
      unawaited(_maybeStreakPopup());
    } catch (e, s) {
      // Non bloquant : indicateurs masqués.
      logError(e, s, 'saisie.indicateurs');
    }
  }

  /// Minuteur ouvert sur [ex] : ses réglages de la dernière fois, séries
  /// ajoutées à la suite (la Saisie se recharge via notifyDataChanged).
  void _openMinuteur(String ex) => Navigator.of(context).push(
      MaterialPageRoute(
          builder: (_) => MinuteurScreen(userId: widget.userId, exercise: ex)));

  /// Unité d'un exercice : dernière séance, nouvelle carte ou historique.
  String _uniteOf(String ex) =>
      _lastFor(ex)?.unite ??
      _newCardMeta[ex]?.$1 ??
      _exerciceMeta[ex]?.$1 ??
      (Perf.isPlancheName(ex) ? 'Sec' : 'Reps');

  /// Exercice de salle : reps × charge, indicateurs en kg.
  bool _isGym(String ex) => !_usesPoints(ex) && _uniteOf(ex) == 'Kg';

  bool _isAssistable(String ex) =>
      !Perf.isPlancheName(ex) && _assistables.contains(ex.trim());

  /// Planche et exercices assistables : indicateurs en points d'effort.
  bool _usesPoints(String ex) => Perf.isPlancheName(ex) || _isAssistable(ex);
  String _unitFor(String ex) => _usesPoints(ex)
      ? ' pts'
      : _isGym(ex)
          ? ' kg'
          : '';

  /// Effort d'une série, non arrondi (recalculé depuis ses paramètres pour
  /// les exercices assistables : l'historique est donc toujours cohérent).
  double _effortValue(Perf p) => Perf.isPlancheName(p.exercice)
      ? (p.effortPondere ?? 0).toDouble()
      : _cfg.assisteExact(p);

  ExerciseInsight? _insight(String exercice) =>
      insightFor(_history.where((p) => p.exercice == exercice).toList(), _date,
          nbDaysAvg: _nbDaysAvg,
          valueOf: _usesPoints(exercice) ? _effortValue : null);

  /// Volume du jour d'un exercice, dans la même unité que [_insight]
  /// (reps × kg en salle).
  double _todayVolume(Iterable<Perf> sets, String exercice) => sets.fold(0.0,
      (s, p) => s + (_usesPoints(exercice) ? _effortValue(p) : setVolume(p)));

  Future<void> _loadWeight() async {
    final settings = await SupabaseService.instance.settings.getSettings(widget.userId);
    applyProfilePrefs(settings); // planche activée, couleurs d'intensité
    if (mounted) {
      setState(() {
        _cfg = EffortSettings.fromSettings(settings);
        _nbDaysAvg = (settings['nb_days_avg'] as num?)?.toInt() ?? 5;
        _inactivityDays = (settings['inactivity_days'] as num?)?.toInt() ?? 2;
        _enableCharges = settings['enable_charges'] as bool? ?? true;
        final a = settings['assistable_exercises'];
        _assistables = a is List ? a.map((e) => '$e'.trim()).toSet() : {};
      });
      if (_history.isNotEmpty) _rescheduleReminders();
      if (settings['weight'] == null) unawaited(_askWeight());
    }
  }

  /// Poids jamais saisi : on le demande (au plus une fois par semaine si
  /// « Plus tard »), plutôt que de supposer une valeur.
  Future<void> _askWeight() async {
    final key = 'weight_asked_${widget.userId}';
    final last = DateTime.tryParse(await UiPrefs.getString(key) ?? '');
    final now = DateTime.now();
    if (last != null && now.difference(last).inDays < 7) return;
    await UiPrefs.setString(key, now.toIso8601String());
    if (!mounted) return;
    final ctrl = TextEditingController();
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ton poids'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Il sert au calcul de l\'effort et au suivi du poids.'),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('ask-weight'),
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))
            ],
            decoration: const InputDecoration(suffixText: 'kg'),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Plus tard')),
          FilledButton(
              key: const ValueKey('ask-weight-ok'),
              onPressed: () {
                final w = double.tryParse(ctrl.text.replaceAll(',', '.'));
                if (w != null && w > 20 && w < 400) Navigator.pop(ctx, w);
              },
              child: const Text('OK')),
        ],
      ),
    );
    ctrl.dispose();
    if (v == null || !mounted) return;
    try {
      await SupabaseService.instance.settings.saveSettings(widget.userId, {'weight': v});
      await recalcPlancheEfforts(widget.userId);
      notifyDataChanged();
    } catch (e) {
      _snack('Poids non enregistré', error: true);
    }
  }

  /// Rappels de séance (inactivité, prochaine séance conseillée) recalculés
  /// à chaque changement de l'historique ou des réglages.
  void _rescheduleReminders() =>
      Reminders.reschedule(_history.map((p) => p.date),
          inactivityDays: _inactivityDays,
          perfs: _history,
          userId: widget.userId);

  /// Synchronise le nom d'exercice et adapte le formulaire :
  /// « Planche » → options planche ouvertes et unité en secondes.
  void _onExerciceChanged(String text) {
    if (_showingExisting && text.trim() != _exerciceCtrl.text.trim()) {
      // Autre exercice : la valeur de la série affichée ne s'applique plus.
      _chargeCtrl.clear();
      _showingExisting = false;
    }
    _exerciceCtrl.text = text;
    final planche = Perf.isPlancheName(text);
    if (planche && (!_showOptions || _unite != 'Sec')) {
      setState(() {
        _showOptions = true;
        _unite = 'Sec';
      });
    } else if (!planche) {
      // Plus la planche : options masquées et remises à zéro, pour qu'elles
      // ne soient jamais enregistrées avec un autre exercice.
      setState(() {
        _showOptions = false;
        _variante = 'Full';
        _forme = 'Normal';
        if (!_isAssistable(text)) {
          _elastique = 'Aucun';
          _tension = 'N/A';
          _ecartement = 'Standard';
        }
      });
    }
  }

  Future<void> _setDate(DateTime d) async {
    final day = DateTime(d.year, d.month, d.day);
    if (day == DateTime(_date.year, _date.month, _date.day)) return;
    await _flushPending();
    if (!mounted) return;
    setState(() => _date = day);
    unawaited(_loadTodayPerfs());
    unawaited(_loadPrevious());
  }

  bool get _isToday {
    final n = DateTime.now();
    return _date.year == n.year && _date.month == n.month && _date.day == n.day;
  }

  /// Supprime toutes les séries du jour affiché (comme le web), après
  /// confirmation.
  Future<void> _deleteSession() async {
    final label = DateFormat('EEEE d MMMM', 'fr_FR').format(_date);
    if (!await confirmDelete(context,
        title: 'Supprimer la séance ?',
        content: 'Les ${_todayPerfs.length} séries du $label seront '
            'supprimées définitivement.')) {
      return;
    }
    try {
      await SupabaseService.instance.perfs.deleteSession(widget.userId, _date);
      await _loadTodayPerfs();
      unawaited(_loadHistory());
      _snack('Séance du $label supprimée');
    } catch (e) {
      _snack('Erreur : $e', error: true);
    }
  }

  /// « Nouvel exercice » : nom, unité et catégorie, puis formulaire prêt.
  Future<void> _newExercice() async {
    var groups = <Muscle>{};
    final res = await showDialog<(String, String, String)>(
      context: context,
      builder: (_) => NewExerciceDialog(
          existing: _exerciceNames,
          onGroups: (g) => groups = g,
          categories: {
            for (final e in _exerciceMeta.entries) e.key: e.value.$2
          }),
    );
    if (res == null) return;
    final (name, unite, categorie) = res;
    await _saveGroups(name, groups);
    if (_exerciceNames.contains(name)) {
      await _pickExercise(name); // existe déjà : on l'ouvre tel quel
      return;
    }
    _acCtrl?.text = name;
    _exerciceCtrl.text = name;
    _chargeCtrl.clear();
    _lestCtrl.clear();
    setState(() {
      if (!_exerciceNames.contains(name)) {
        _exerciceNames = [..._exerciceNames, name]..sort();
      }
      _unite = unite;
      _categorie = categorie;
      _categorieExo = name;
      _serie = _doneToday(name) + 1;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _date) {
      setState(() => _date = picked);
      unawaited(_loadTodayPerfs());
      unawaited(_loadPrevious());
    }
  }

  /// Enregistrement automatique : 1 s après la dernière frappe, ou dès
  /// qu'on change d'exercice / de jour.
  Timer? _autoTimer;

  /// Saisie complète : une valeur et, en salle, une charge.
  bool get _readyToSave =>
      _chargeCtrl.text.trim().isNotEmpty &&
      (_unite != 'Kg' || _lestCtrl.text.trim().isNotEmpty);

  /// Champ poids affiché : charge en salle, lest (optionnel) en reps.
  bool _lestShown(String unite) =>
      unite == 'Kg' || (unite == 'Reps' && _enableCharges);

  void _scheduleAutoSave(String _) {
    _autoTimer?.cancel();
    if (!_readyToSave) return;
    _autoTimer = Timer(kAutoSaveDelay, () {
      if (mounted && !_saving) _save();
    });
  }

  /// Enregistre tout de suite une saisie en attente (avant un changement).
  Future<void> _flushPending() async {
    if (_autoTimer?.isActive ?? false) {
      _autoTimer!.cancel();
      if (!_saving && _readyToSave) await _save();
    }
  }

  /// Enregistre la saisie ; true si réussi (enchaînement du chrono).
  Future<bool> _save() async {
    _autoTimer?.cancel();
    if (!_fb.currentState!.validate()) return false;
    if (_exerciceCtrl.text.trim().isEmpty) {
      _snack('Renseignez un exercice', error: true);
      return false;
    }
    // Une ou plusieurs séries : « 12 » ou « 12 10 8 » (comme le web).
    List<double> valeurs;
    try {
      valeurs = parseSeries(_chargeCtrl.text);
    } on FormatException catch (e) {
      _snack(e.message, error: true);
      return false;
    }
    if (valeurs.isEmpty || valeurs.any((v) => v <= 0)) {
      _snack('Valeur invalide', error: true);
      return false;
    }

    final exercice = _exerciceCtrl.text.trim();
    final categorie = _categorie != null && _categorieExo == exercice
        ? _categorie!
        : (_unite == 'Sec' ? 'Force Iso' : 'Musculation');
    // Champ lest désactivé dans les Réglages : jamais de lest enregistré
    // (même si la séance reprise en avait un). Salle : charge obligatoire.
    final withLest = _lestShown(_unite);
    final lest = withLest
        ? (double.tryParse(_lestCtrl.text.replaceAll(',', '.')) ?? 0)
        : 0.0;
    if (_unite == 'Kg' && lest <= 0) {
      _snack('Indique la charge (kg)', error: true);
      return false;
    }

    // Série déjà faite (choisie avec − / +) : on corrige sa valeur au lieu
    // d'en enregistrer une deuxième sous le même numéro.
    final existing =
        valeurs.length == 1 ? _existingSet(exercice, _serie) : null;
    if (existing != null) {
      final v = valeurs.single;
      final lestChanged = withLest && lest != existing.charge;
      if (v != existing.performance || lestChanged) {
        setState(() => _saving = true);
        try {
          await SupabaseService.instance.perfs.updatePerf(existing.id!, {
            'performance': v,
            if (lestChanged) 'charge': lest,
            if (_effortWith(existing, v, lest: withLest ? lest : null)
                case final effort?)
              'effort_pondere': effort,
          });
          await _loadTodayPerfs();
          unawaited(_loadHistory());
          _snack('Série ${existing.serie} corrigée ✓');
        } catch (e) {
          if (mounted) setState(() => _saving = false);
          _snack('Erreur : $e', error: true);
          return false;
        }
      }
      if (!mounted) return true;
      _chargeCtrl.clear();
      setState(() {
        _saving = false;
        _showingExisting = false;
        _serie = _doneToday(exercice) + 1; // retour à la prochaine série
      });
      return true;
    }

    setState(() => _saving = true);
    final series = await _freeSeries(exercice, _serie, valeurs.length);
    if (!mounted) return false;
    // Repos pris avant la première série saisie (les suivantes de « 12 10 8 »
    // n'ont pas de repos mesuré).
    final repos = _rest.takeLastRest();
    final perfs = [
      for (var i = 0; i < valeurs.length; i++)
        _makePerf(
          repos: i == 0 ? repos : null,
          exercice: exercice,
          serie: series[i],
          valeur: valeurs[i],
          unite: _unite,
          categorie: categorie,
          lest: lest,
          variante: _variante,
          forme: _forme,
          elastique: _elastique,
          tension: _tension,
          ecartement: _ecartement,
        ),
    ];

    // Nouveau record en une série ? (hors planche : son record est l'effort ;
    // salle : la charge la plus lourde)
    final ins = _usesPoints(exercice) ? null : _insight(exercice);
    final best =
        _unite == 'Kg' ? lest : valeurs.reduce((a, b) => a > b ? a : b);
    final kg = _unite == 'Kg' ? ' kg' : '';
    final newPr = ins != null && ins.prSerie > 0 && best > ins.prSerie;

    try {
      final sent = await SupabaseService.instance.perfs.savePerfs(perfs);
      _chargeCtrl.clear();
      _showingExisting = false;
      setState(() => _saving = false);
      await _loadTodayPerfs();
      // Série suivante du même exercice, pré-remplie si l'exercice figurait
      // à la séance précédente. Jamais de changement d'exercice automatique.
      final t = _templateFor(exercice);
      if (t != null && _doneToday(exercice) < t.series.length) {
        _applyTemplate(t);
      } else if (mounted) {
        setState(() => _serie = _doneToday(exercice) + 1);
      }
      unawaited(_loadHistory());
      _snack(newPr
          ? '🏆 Nouveau record en série : ${_num(best)}$kg (ancien : '
              '${_num(ins.prSerie)}$kg)'
          : !sent
              ? 'Enregistré hors ligne ✓ (envoi automatique)'
              : perfs.length > 1
                  ? '${perfs.length} séries enregistrées ✓'
                  : 'Enregistré ✓');
      _startRest(perfs.last);
      return true;
    } catch (e) {
      setState(() => _saving = false);
      _snack('Erreur : $e', error: true);
      return false;
    }
  }

  /// Corrige une série déjà enregistrée (ex. rajouter des reps).
  /// Effort d'une série enregistrée [p] avec la nouvelle valeur [v] (et le
  /// nouveau [lest], s'il change).
  int? _effortWith(Perf p, double v, {double? lest}) => _isAssistable(p.exercice)
      ? _cfg.assiste(
          reps: v,
          lest: lest ?? p.charge,
          elastique: p.elastique,
          tension: p.tension,
          ecartement: p.ecartement)
      : p.isPlanche
          ? _cfg.planche(
              variante: p.variante,
              forme: p.forme,
              elastique: p.elastique,
              tension: p.tension,
              temps: v)
          : null;

  /// Série déjà enregistrée aujourd'hui pour [ex] sous le numéro [serie].
  Perf? _existingSet(String ex, int serie) {
    for (final p in _todayPerfs) {
      if (p.exercice == ex && p.serie == serie) return p;
    }
    return null;
  }

  Future<void> _editPerf(Perf p) async {
    if (p.id == null) return;
    // Planche : variante, forme, élastique et tension aussi modifiables.
    final e = await askPerfEdit(context, p,
        planche: p.isPlanche
            ? PlancheChoices(
                (_cfg.variantes ?? kVariantes).keys.toList(),
                (_cfg.formes ?? kFormes).keys.toList(),
                (_cfg.elastiques ?? kElastiques).keys.toList(),
                (_cfg.tensions ?? kTensions).keys.toList())
            : null);
    if (e == null || !e.changes(p)) return;
    final patch = <String, dynamic>{
      'performance': e.value,
      if (e.charge != null && e.charge != p.charge) 'charge': e.charge,
    };
    int? effort;
    if (p.isPlanche) {
      patch.addAll({
        'variante': e.variante,
        'forme': e.forme,
        'elastique': e.elastique,
        'tension': e.tension,
      });
      effort = _cfg.planche(
          variante: e.variante,
          forme: e.forme,
          elastique: e.elastique,
          tension: e.tension,
          temps: e.value);
    } else {
      effort = _effortWith(p, e.value, lest: e.charge);
    }
    if (effort != null) patch['effort_pondere'] = effort;
    try {
      await SupabaseService.instance.perfs.updatePerf(p.id!, patch);
      await _loadTodayPerfs();
      unawaited(_loadHistory());
    } catch (e) {
      _snack('Erreur : $e', error: true);
    }
  }

  Future<void> _delete(int id) async {
    if (!await confirmDelete(context,
        title: 'Supprimer ?', content: 'Cette performance sera supprimée.')) {
      return;
    }
    try {
      await SupabaseService.instance.perfs.deletePerf(id);
      await _loadTodayPerfs();
      unawaited(_loadHistory());
    } catch (e) {
      _snack('Erreur : $e', error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? Colors.red : Colors.green,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
  }

  int get _todayEffort =>
      _todayPerfs.fold(0, (sum, p) => sum + (p.effortPondere ?? 0));

  void _onDataChanged() {
    if (mounted) {
      _loadWeight();
      _loadHistory();
      _loadTodayPerfs();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _autoTimer?.cancel();
    _rest.dispose();
    WidgetsBinding.instance.removeObserver(this);
    dataVersion.removeListener(_onDataChanged);
    pendingExercise.removeListener(_onPendingExercise);
    _exerciceCtrl.dispose();
    _chargeCtrl.dispose();
    _lestCtrl.dispose();
    super.dispose();
  }

  /// Carte de saisie principale (date, exercice, valeur, options).
  Widget _buildForm(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _fb,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DateNavRow(
                date: _date,
                isToday: _isToday,
                onPrevious: () =>
                    _setDate(_date.subtract(const Duration(days: 1))),
                onPick: _pickDate,
                onToday: () => _setDate(DateTime.now()),
              ),
              const SizedBox(height: 12),

              ..._exerciseFields(),
              // Indicateurs de l'exercice (en-tête des blocs du web)
              ListenableBuilder(
                listenable: _exerciceCtrl,
                builder: (context, _) {
                  final ex = _exerciceCtrl.text.trim();
                  if (ex.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  final ins = _insight(ex);
                  final todaySets = _todayPerfs.where((p) => p.exercice == ex);
                  final today = _todayVolume(todaySets, ex);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: InsightLine(
                        insight: ins,
                        todayVolume: today,
                        todaySets: todaySets.length,
                        unit: _unitFor(ex),
                        nbDaysAvg: _nbDaysAvg),
                  );
                },
              ),

              ..._valueFields(),
              // Bouton Enregistrer
              ElevatedButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save),
                label: Text(_saving
                    ? 'Enregistrement…'
                    : _existingSet(_exerciceCtrl.text.trim(), _serie) != null
                        ? 'Corriger la série $_serie'
                        : 'Enregistrer maintenant'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Champ exercice (autocomplétion, ⊕ nouvel exercice) et puces « Récents ».
  List<Widget> _exerciseFields() => [
        // Exercice + création d'un nouvel exercice
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Autocomplete<String>(
                // Du plus récent au plus ancien
                optionsBuilder: (val) => _recentNames
                    .where(
                        (e) => e.toLowerCase().contains(val.text.toLowerCase()))
                    .take(8),
                onSelected: _pickExercise,
                fieldViewBuilder: (ctx, ctrl, focusNode, onSubmit) {
                  // Branché une seule fois : avant, chaque rebuild
                  // ajoutait un listener et réécrivait le texte
                  // (curseur qui saute pendant la frappe).
                  if (!identical(_acCtrl, ctrl)) {
                    _acCtrl = ctrl
                      ..text = _exerciceCtrl.text
                      ..addListener(() => _onExerciceChanged(ctrl.text));
                  }
                  return TextFormField(
                    controller: ctrl,
                    focusNode: focusNode,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Exercice',
                      hintText: 'ex. Planche, Dips…',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Requis' : null,
                  );
                },
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add_circle_outline,
                  color: AppTheme.primaryBlue),
              tooltip: 'Nouvel exercice',
              onPressed: _newExercice,
            ),
          ],
        ),

        // Anciens exercices, du plus récent au plus ancien :
        // un appui reprend la dernière fois.
        if (_recentNames.isNotEmpty) ...[
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: _exerciceCtrl,
            builder: (context, _) => RecentChips(
              names: _recentNames.take(15).toList(),
              selected: _exerciceCtrl.text.trim(),
              doneToday: (e) => _doneToday(e) > 0,
              onPick: _pickExercise,
            ),
          ),
        ],
        const SizedBox(height: 12),
      ];

  /// Série, unité, valeur, chrono, lest et options planche / assistable.
  List<Widget> _valueFields() => [
        // Série + Unite + Charge
        Row(
          children: [
            SeriesStepper(
              serie: _serie,
              onChanged: _setSerie,
            ),
            const SizedBox(width: 16),

            // Unité
            Expanded(
              flex: 2,
              child: DropdownField<String>(
                label: 'Unité',
                value: _unite,
                items: const ['Sec', 'Reps', 'Kg'],
                onChanged: (v) => setState(() => _unite = v ?? 'Sec'),
              ),
            ),
            const SizedBox(width: 10),

            // Charge
            Expanded(
              flex: 3,
              child: TextFormField(
                controller: _chargeCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                // Plusieurs séries d'un coup : « 12 10 8 »,
                // « 12/10/8 » ou « 12+10+8 ».
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.,/+; ]')),
                ],
                decoration: InputDecoration(
                  labelText: _unite == 'Sec' ? 'Temps (s)' : 'Répétitions',
                  hintText: _exemple == null
                      ? 'ex. 12'
                      : 'ex. ${_num(_exemple!.performance)}',
                  helperText:
                      _existingSet(_exerciceCtrl.text.trim(), _serie) != null
                          ? 'S$_serie déjà faite · modifier la corrige'
                          : 'Enregistré après 1 s',
                  helperStyle: const TextStyle(fontSize: 10),
                ),
                onChanged: _scheduleAutoSave,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Requis';
                  }
                  try {
                    return parseSeries(v).isEmpty ? 'Requis' : null;
                  } on FormatException {
                    return 'Invalide';
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Chronomètre pour les exercices en secondes
        if (_unite == 'Sec') ...[
          Chrono(
              exercice: _exerciceCtrl.text,
              rest: _rest,
              onChainStop: (sec) async {
                _chargeCtrl.text = '$sec';
                return _save();
              },
              onStop: (sec) {
                _chargeCtrl.text = '$sec';
                _scheduleAutoSave(_chargeCtrl.text);
              }),
          if (_exerciceCtrl.text.trim().isNotEmpty)
            MinuteurLink(
                onPressed: () => _openMinuteur(_exerciceCtrl.text.trim())),
          const SizedBox(height: 12),
        ],

        // Lest (tractions / dips lestés) — conservé d'une série à l'autre,
        // vide = sans lest. Salle (Kg) : charge soulevée, obligatoire.
        if (_lestShown(_unite)) ...[
          TextFormField(
            key: const ValueKey('saisie-lest'),
            controller: _lestCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
            ],
            decoration: InputDecoration(
              labelText:
                  _unite == 'Kg' ? 'Charge (kg)' : 'Lest (kg) — optionnel',
              hintText: (_exemple?.charge ?? 0) > 0
                  ? 'ex. ${_num(_exemple!.charge)}'
                  : _unite == 'Kg'
                      ? 'ex. 60'
                      : '0',
              prefixIcon: const Icon(Icons.fitness_center, size: 18),
            ),
            onChanged: _unite == 'Kg' ? _scheduleAutoSave : null,
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return _unite == 'Kg' ? 'Requis' : null;
              }
              final x = double.tryParse(v.replaceAll(',', '.'));
              if (x == null || x < 0) return 'Invalide';
              return _unite == 'Kg' && x == 0 ? 'Requis' : null;
            },
          ),
          const SizedBox(height: 12),
        ],

        // Options planche : uniquement pour la planche
        if (Perf.isPlancheName(_exerciceCtrl.text)) ...[
          PlancheOptions(
            expanded: _showOptions,
            onToggle: () => setState(() => _showOptions = !_showOptions),
            variante: _variante,
            forme: _forme,
            elastique: _elastique,
            tension: _tension,
            variantes: kVariantes.keys.toList(),
            formes: kFormes.keys.toList(),
            elastiques: kElastiques.keys.toList(),
            tensions: kTensions.keys.toList(),
            onVariante: (v) => setState(() => _variante = v),
            onForme: (v) => setState(() => _forme = v),
            onElastique: (v) => setState(() {
              _elastique = v;
              if (v == 'Aucun') _tension = 'N/A';
            }),
            onTension: (v) => setState(() => _tension = v),
          ),
        ],
        // Exercice assistable : élastique, tension, écartement
        if (_isAssistable(_exerciceCtrl.text)) ...[
          const SizedBox(height: 10),
          AssistOptions(
            elastique: _elastique,
            tension: _tension,
            ecartement: _ecartement,
            elastiques: (_cfg.elastiques ?? kElastiques).keys.toList(),
            tensions: (_cfg.tensions ?? kTensions).keys.toList(),
            ecartements: (_cfg.ecartements ?? kEcartements).keys.toList(),
            onElastique: (v) => setState(() => _elastique = v),
            onTension: (v) => setState(() => _tension = v),
            onEcartement: (v) => setState(() => _ecartement = v),
          ),
        ],
        const SizedBox(height: 16),
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saisie'),
        actions: [
          // Repos en cours, quand son bandeau est sorti de l'écran.
          if (_restOffscreen)
            Center(
              child: RestAppBarChip(
                left: _rest.left,
                onSkip: _rest.stop,
                onTap: _scrollToRest,
              ),
            ),
          IconButton(
            icon: const Icon(Icons.timer_outlined),
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => MinuteurScreen(userId: widget.userId))),
            tooltip: 'Minuteur (préparation, exercice, repos)',
          ),
          if (_todayPerfs.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _deleteSession,
              tooltip: 'Supprimer la séance',
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadTodayPerfs,
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Résumé du jour ────────────────────────────────────────────
            if (_history.isNotEmpty || _todayPerfs.isNotEmpty) ...[
              KpiRow(
                sets: _todayPerfs.length,
                effort: _todayEffort,
                monthSessions: sessionsInMonth(_history, _date),
                week: weekVolume(_history, DateTime.now()),
              ),
              const SizedBox(height: 16),
            ],

            // ── Séance précédente ─────────────────────────────────────────
            if (_previous.isNotEmpty && _previousDate != null) ...[
              PreviousSessionCard(
                date: _previousDate!,
                templates: _previous,
                doneToday: _doneToday,
                onPick: _applyTemplate,
              ),
              const SizedBox(height: 16),
            ],

            // ── Hors ligne : séries en attente d'envoi ────────────────────
            OfflineBanner(sync: SyncService.instance),

            // ── Repos entre les séries ────────────────────────────────────
            ListenableBuilder(
              key: _restKey,
              listenable: _rest,
              builder: (_, __) => RestBar(
                seconds: _rest.seconds,
                onConfig: _rest.setSeconds,
                reason: _rest.reason,
                left: _rest.left,
                onSkip: _rest.stop,
                onAdjust: _rest.adjust,
              ),
            ),
            const SizedBox(height: 8),

            // ── Formulaire ────────────────────────────────────────────────
            _buildForm(context),
            const SizedBox(height: 16),

            // ── Petites cartes : un exercice chacune, saisie rapide ───────
            ..._buildCards(),

            // ── Perfs du jour ─────────────────────────────────────────────
            DayPerfList(
              bestEffort: _history.fold<int>(
                  0,
                  (m, p) => p.isPlanche && (p.effortPondere ?? 0) > m
                      ? p.effortPondere!
                      : m),
              date: _date,
              loading: _loadingPerfs,
              perfs: _todayPerfs,
              onEdit: _editPerf,
              onDelete: (p) => _delete(p.id!),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
