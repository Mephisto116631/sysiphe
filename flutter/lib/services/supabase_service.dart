import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'offline_store.dart';
import 'sync_service.dart';
import 'error_log.dart';
import 'repositories/common.dart';
import 'repositories/course_repository.dart';
import 'repositories/perf_repository.dart';
import 'repositories/profile_repository.dart';
import 'repositories/settings_repository.dart';

export 'repositories/course_repository.dart';
export 'repositories/perf_repository.dart';
export 'repositories/profile_repository.dart';
export 'repositories/settings_repository.dart';

/// Point d'entrée Supabase de l'app : client, session et envoi de la file
/// hors ligne. Les données passent par les dépôts par domaine :
/// [profiles], [perfs], [courses], [settings].
class SupabaseService {
  static SupabaseService? _instance;
  static SupabaseService get instance =>
      _instance ??= SupabaseService(Supabase.instance.client);

  /// Remplace le service partagé (tests : client HTTP factice).
  @visibleForTesting
  static set instance(SupabaseService s) => _instance = s;

  /// [db] est injecté : l'app passe le client de Supabase.initialize, les
  /// tests un SupabaseClient branché sur un faux serveur HTTP.
  SupabaseService(this._db);

  final SupabaseClient _db;

  // ─── Mode hors ligne ──────────────────────────────────────────────────────
  // Les lectures réussies sont copiées sur le téléphone (OfflineStore) ; sans
  // réseau on relit cette copie. Les séries saisies sans réseau partent dans
  // une file d'attente envoyée par SyncService au retour du réseau.

  static const _timeout = kRequestTimeout;

  /// Branche l'envoi de la file d'attente (appelé au démarrage).
  void startSync() {
    SyncService.instance.sender = sendPending;
    SyncService.instance.start();
  }

  /// Envoie une opération en attente (insert idempotent grâce à client_id).
  Future<Map<String, dynamic>?> sendPending(PendingOp op) async {
    switch (op.kind) {
      case 'insert':
        final res = await _db
            .from('perfs')
            .upsert(op.data, onConflict: 'client_id', ignoreDuplicates: true)
            .select()
            .timeout(_timeout);
        final rows = res as List;
        return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first as Map);
      case 'update':
        final d = {...op.data}..remove('id');
        await _db
            .from('perfs')
            .update(d)
            .eq('id', op.data['id'] as Object)
            .timeout(_timeout);
        return null;
      case 'delete':
        await _db
            .from('perfs')
            .delete()
            .eq('id', op.data['id'] as Object)
            .timeout(_timeout);
        return null;
      case 'course_insert':
        final res = await _db
            .from('courses')
            .upsert(op.data, onConflict: 'client_id', ignoreDuplicates: true)
            .select()
            .timeout(_timeout);
        final rows = res as List;
        return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first as Map);
      case 'course_delete':
        await _db
            .from('courses')
            .delete()
            .eq('id', op.data['id'] as Object)
            .timeout(_timeout);
        return null;
    }
    return null;
  }

  // ─── Session ──────────────────────────────────────────────────────────────

  Future<void>? _sessionReady;

  /// Garantit une session Supabase (anonyme si besoin). Le SDK la conserve
  /// sur le téléphone et la renouvelle seul : elle n'est créée qu'une fois.
  /// Les appels suivants ne coûtent rien (pas de réseau).
  Future<void> ensureSession() {
    if (_db.auth.currentSession != null) return Future.value();
    return _sessionReady ??= _db.auth.signInAnonymously().then((_) {}).whenComplete(
          () => _sessionReady = null,
        );
  }

  /// Ferme la session (« Changer de profil »). Erreurs réseau ignorées : la
  /// session locale est supprimée de toute façon.
  Future<void> signOut() async {
    try {
      await _db.auth.signOut();
    } catch (e, s) {
      logError(e, s, 'session.deconnexion');
    }
  }

  // ─── Dépôts par domaine ───────────────────────────────────────────────────

  late final profiles = ProfileRepository(_db, ensureSession: ensureSession);
  late final perfs = PerfRepository(_db);
  late final courses = CourseRepository(_db);
  late final settings = SettingsRepository(_db);
}
