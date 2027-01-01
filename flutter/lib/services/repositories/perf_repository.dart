import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/perf.dart';
import '../offline_store.dart';
import '../sync_service.dart';
import 'common.dart';

/// Séries (table perfs) : lecture paginée, copie locale, file d'attente
/// hors ligne, corrections, recalcul des efforts.
class PerfRepository {
  PerfRepository(this._db);

  final SupabaseClient _db;
  OfflineStore get _offline => OfflineStore.instance;
  static const _timeout = kRequestTimeout;

  // ─── Performances ─────────────────────────────────────────────────────────

  // La table perfs n'a pas de colonne created_at : l'ordre d'insertion est
  // donné par `id` (bigint identity). Trier sur created_at renvoie une 400.

  /// Supabase plafonne chaque réponse à 1 000 lignes : on pagine.
  static const _pageSize = 1000;

  Future<List<Perf>> _fetchPerfs(
    String userId, {
    String? fromDate,
    String? onDate,
    bool ascending = false,
  }) async =>
      [
        for (final r in await _fetchRows(userId,
            fromDate: fromDate, onDate: onDate, ascending: ascending))
          Perf.fromJson(r)
      ];

  Future<List<Map<String, dynamic>>> _fetchRows(
    String userId, {
    String? fromDate,
    String? onDate,
    bool ascending = false,
  }) async {
    final out = <Map<String, dynamic>>[];
    for (var start = 0;; start += _pageSize) {
      var q = _db.from('perfs').select('*').eq('user_id', userId);
      if (fromDate != null) q = q.gte('date', fromDate);
      if (onDate != null) q = q.eq('date', onDate);
      final res = await q
          .order('date', ascending: ascending)
          .order('id', ascending: ascending)
          .range(start, start + _pageSize - 1)
          .timeout(_timeout);
      final rows = res as List;
      out.addAll(rows.map((j) => Map<String, dynamic>.from(j as Map)));
      if (rows.length < _pageSize) break;
    }
    return out;
  }

  /// Tout l'historique (copie locale + séries en attente si pas de réseau).
  Future<List<Perf>> getAllPerfs(String userId) async {
    try {
      _offline.setAllPerfs(userId, await _fetchRows(userId));
      SyncService.instance.markOnline();
    } catch (e) {
      if (!isNetworkError(e) || !_offline.hasCache(userId)) rethrow;
      SyncService.instance.markOffline();
    }
    return _offline.view(userId);
  }

  /// Séries d'un jour, séries en attente comprises.
  Future<List<Perf>> getPerfsForDate(String userId, DateTime date) async {
    final day = DateFormat('yyyy-MM-dd').format(date);
    bool sameDay(Perf p) => DateFormat('yyyy-MM-dd').format(p.date) == day;
    try {
      final rows = await _fetchRows(userId, onDate: day);
      SyncService.instance.markOnline();
      if (!_offline.hasCache(userId)) {
        // Pas encore de copie complète : le jour lu + ses séries en attente.
        return [
          ..._offline.view(userId).where((p) => p.pending && sameDay(p)),
          for (final r in rows) Perf.fromJson(r),
        ];
      }
      _offline.setDayPerfs(userId, date, rows);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      SyncService.instance.markOffline();
    }
    return _offline.view(userId).where(sameDay).toList();
  }

  Future<List<Perf>> getRecentPerfs(String userId, {int days = 90}) =>
      _fetchPerfs(
        userId,
        fromDate: DateFormat('yyyy-MM-dd')
            .format(DateTime.now().subtract(Duration(days: days))),
        ascending: true,
      );

  Future<Perf?> savePerf(Perf perf) async {
    final res = await _db.from('perfs').insert(perf.toJson()).select().single();
    return Perf.fromJson(res);
  }

  /// Séries de la dernière séance strictement avant [before] (vide s'il n'y
  /// en a pas) : sert à reprendre la séance précédente dans Saisie.
  Future<List<Perf>> getPreviousSession(String userId, DateTime before) async {
    try {
      return await _previousSessionOnline(userId, before);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      SyncService.instance.markOffline();
      // Hors ligne : la dernière date avant [before] dans la copie locale.
      final b = DateTime(before.year, before.month, before.day);
      final older = _offline.view(userId).where((p) => p.date.isBefore(b));
      if (older.isEmpty) return [];
      final last = older.first.date; // vue du plus récent au plus ancien
      return older.where((p) => p.date == last).toList().reversed.toList();
    }
  }

  Future<List<Perf>> _previousSessionOnline(
      String userId, DateTime before) async {
    final last = await _db
        .from('perfs')
        .select('date')
        .eq('user_id', userId)
        .lt('date', DateFormat('yyyy-MM-dd').format(before))
        .order('date', ascending: false)
        .limit(1)
        .timeout(_timeout);
    if (last.isEmpty) return [];
    final perfs = await _fetchPerfs(userId,
        onDate: last.first['date'] as String, ascending: true);
    return perfs;
  }

  /// Renomme un exercice dans tout l'historique du profil.
  Future<void> renameExercice(
      String userId, String oldName, String newName) async {
    await _db
        .from('perfs')
        .update({'exercice': newName.trim()})
        .eq('user_id', userId)
        .eq('exercice', oldName);
  }

  /// Range un exercice dans une catégorie, sur tout son historique.
  Future<void> setExerciseCategory(
      String userId, String exercice, String categorie) async {
    await _db
        .from('perfs')
        .update({'categorie': categorie.trim()})
        .eq('user_id', userId)
        .eq('exercice', exercice);
  }

  /// Renomme une catégorie sur tout l'historique ; si [to] existe déjà, les
  /// deux sont fusionnées. Une catégorie vide compte comme « Musculation ».
  Future<void> renameCategory(String userId, String from, String to) async {
    final q = _db.from('perfs').update({'categorie': to.trim()}).eq('user_id', userId);
    if (from == 'Musculation') {
      await q.or('categorie.eq.Musculation,categorie.is.null,categorie.eq.');
    } else {
      final quoted = from.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
      await q.or('categorie.eq."$quoted"');
    }
  }

  /// Insère plusieurs séries en une requête (saisie « 12 10 8 »).
  /// Renvoie true si elles sont envoyées, false si elles attendent le réseau
  /// (enregistrées sur le téléphone, envoyées automatiquement plus tard).
  Future<bool> savePerfs(List<Perf> perfs) async {
    if (perfs.isEmpty) return true;
    final userId = perfs.first.userId;
    final rows = [
      for (final p in perfs)
        {...p.toJson(), 'client_id': p.clientId ?? newClientId()}
    ];
    try {
      final res = await _db
          .from('perfs')
          .upsert(rows, onConflict: 'client_id', ignoreDuplicates: true)
          .select()
          .timeout(_timeout);
      _offline.addPerfs(userId,
          [for (final r in res as List) Map<String, dynamic>.from(r as Map)]);
      SyncService.instance.markOnline();
      return true;
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      _offline.enqueueInserts(userId, rows);
      SyncService.instance.onQueued();
      return false;
    }
  }

  /// Corrige la valeur d'une série déjà enregistrée (et son effort).
  /// Série en attente ou pas de réseau : corrigée sur le téléphone.
  Future<void> updatePerfValue(int id, double performance,
          {int? effortPondere}) =>
      updatePerf(id, {
        'performance': performance,
        if (effortPondere != null) 'effort_pondere': effortPondere,
      });

  /// Corrige une série enregistrée : valeur, et pour la planche variante,
  /// forme, élastique, tension, effort. Hors ligne : mise en file.
  Future<void> updatePerf(int id, Map<String, dynamic> patch) async {
    if (id < 0) {
      _offline.updateFields(id, patch);
      return;
    }
    try {
      await _db.from('perfs').update(patch).eq('id', id).timeout(_timeout);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      _offline.updateFields(id, patch);
      SyncService.instance.onQueued();
    }
  }

  /// Remplace les séries d'un exercice pour un jour (petites cartes de
  /// Saisie, comme les blocs du web) : réenregistrer ne crée pas de doublon.
  Future<void> replaceExerciseOnDate(
      String userId, DateTime date, String exercice, List<Perf> perfs) async {
    await _db
        .from('perfs')
        .delete()
        .eq('user_id', userId)
        .eq('date', DateFormat('yyyy-MM-dd').format(date))
        .eq('exercice', exercice);
    await savePerfs(perfs);
  }

  /// Supprime toutes les séries d'un jour (« Supprimer la séance »).
  Future<void> deleteSession(String userId, DateTime date) async {
    final day = DateFormat('yyyy-MM-dd').format(date);
    final ofDay = _offline
        .view(userId)
        .where((p) => DateFormat('yyyy-MM-dd').format(p.date) == day)
        .toList();
    // Les séries de ce jour encore en attente ne partiront pas.
    for (final p in ofDay.where((p) => p.pending)) {
      _offline.delete(p.id!);
    }
    try {
      await _db
          .from('perfs')
          .delete()
          .eq('user_id', userId)
          .eq('date', day)
          .timeout(_timeout);
      _offline.setDayPerfs(userId, date, const []);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      for (final p in ofDay.where((p) => !p.pending)) {
        _offline.delete(p.id!);
      }
      SyncService.instance.onQueued();
    }
    SyncService.instance.refresh();
  }

  /// Supprime une série (en attente : retirée de la file ; sans réseau :
  /// suppression mise en file).
  Future<void> deletePerf(int id) async {
    if (id < 0) {
      _offline.delete(id);
      SyncService.instance.refresh();
      return;
    }
    try {
      await _db.from('perfs').delete().eq('id', id).timeout(_timeout);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      _offline.delete(id);
      SyncService.instance.onQueued();
    }
  }

  Future<List<String>> getExerciceNames(String userId) async {
    final perfs = await getAllPerfs(userId);
    final set = <String>{
      for (final p in perfs)
        if (p.exercice.isNotEmpty) p.exercice,
    };
    return set.toList()..sort();
  }

  /// Tous les exercices de l'historique avec leur dernière unité et catégorie
  /// (et pas seulement ceux des 90 derniers jours).
  Future<Map<String, (String, String)>> getExerciceMeta(String userId) async {
    final perfs = await getAllPerfs(userId); // du plus récent au plus ancien
    final out = <String, (String, String)>{};
    for (final p in perfs) {
      if (p.exercice.isNotEmpty) {
        out.putIfAbsent(p.exercice, () => (p.unite, p.categorie));
      }
    }
    return out;
  }

  // ─── Calendrier : jours actifs ────────────────────────────────────────────

  /// Nombre de séries par jour ; [months] null = tout l'historique.
  Future<Map<DateTime, int>> getActiveDays(String userId, {int? months}) async {
    // Tout l'historique (copie locale sans réseau), filtré sur la période.
    final from = months == null
        ? null
        : DateTime.now().subtract(Duration(days: months * 30));
    final perfs = (await getAllPerfs(userId))
        .where((p) => from == null || !p.date.isBefore(from));
    final map = <DateTime, int>{};
    for (final p in perfs) {
      final key = DateTime(p.date.year, p.date.month, p.date.day);
      map[key] = (map[key] ?? 0) + 1;
    }
    return map;
  }

  /// Recalcule effort_pondere de toutes les séries de planche du profil avec
  /// le poids et la calibration donnés (équivalent de recalculate_all_efforts).
  /// Retourne le nombre de séries mises à jour.
  Future<int> recalculateEfforts(
    String userId, {
    required double weight,
    required Map<String, double> variantes,
    required Map<String, double> formes,
    required Map<String, double> elastiques,
    required Map<String, double> tensions,
  }) async {
    final planches =
        (await _fetchPerfs(userId)).where((p) => p.isPlanche).toList();
    // Upsert = INSERT … ON CONFLICT : les colonnes NOT NULL (user_id, date,
    // exercice) doivent être présentes, seule effort_pondere est modifiée.
    final rows = [
      for (final p in planches)
        {
          'id': p.id,
          'user_id': p.userId,
          'date': DateFormat('yyyy-MM-dd').format(p.date),
          'exercice': p.exercice,
          'effort_pondere': calculerEffort(
            variante: p.variante,
            elastique: p.elastique,
            tension: p.tension,
            forme: p.forme,
            temps: p.performance,
            weight: weight,
            variantes: variantes,
            formes: formes,
            elastiquesMap: elastiques,
            tensions: tensions,
          ),
        },
    ];
    for (var i = 0; i < rows.length; i += 500) {
      await _db.from('perfs').upsert(
          rows.sublist(i, i + 500 > rows.length ? rows.length : i + 500));
    }
    return rows.length;
  }
}
