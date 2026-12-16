import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/body.dart';
import '../../models/rest_advice.dart';
import '../error_log.dart';
import '../offline_store.dart';
import '../ui_prefs.dart';
import 'common.dart';

/// Coefficients du modèle de la planche (communs à tous les profils).
const kModelKeys = [
  'variantes_config',
  'formes_config',
  'elastiques_config',
  'tensions_config',
];

/// Réglages du profil (user_settings), modèle commun et repos conseillé
/// (app_config), historique du poids, envoi admin de réglages.
class SettingsRepository {
  SettingsRepository(this._db);

  final SupabaseClient _db;
  OfflineStore get _offline => OfflineStore.instance;
  static const _timeout = kRequestTimeout;

  // ─── Paramètres utilisateur (table user_settings, partagée avec Streamlit) ─

  Future<Map<String, dynamic>> getSettings(String userId) async {
    Map<String, dynamic> s;
    try {
      final res = await _db
          .from('user_settings')
          .select('*')
          .eq('user_id', userId)
          .maybeSingle()
          .timeout(_timeout);
      _offline.setSettings(userId, res ?? {});
      s = res ?? {};
    } catch (_) {
      // Réseau : derniers réglages connus ; sinon valeurs par défaut (même
      // règle que Python).
      s = _offline.settings(userId) ?? {};
    }
    // Coefficients de la planche : le modèle commun (celui de l'admin)
    // remplace ceux du profil, qui ne garde que son poids.
    final m = await getSharedModel();
    if (m == null) return s;
    return {
      ...s,
      for (final k in kModelKeys)
        if (m.value[k] != null) k: m.value[k],
    };
  }

  /// Modèle de la planche commun à tous les profils (app_config), avec sa
  /// version (date de modification). Dernier connu sans réseau ; null s'il
  /// n'existe pas encore (migration non appliquée) : chaque profil garde
  /// alors ses propres coefficients.
  Future<({Map<String, dynamic> value, String version})?>
      getSharedModel() async {
    const key = 'shared_effort_model';
    Map<String, dynamic>? row;
    try {
      final res = await _db
          .from('app_config')
          .select('value, updated_at')
          .eq('key', 'effort_model')
          .maybeSingle()
          .timeout(_timeout);
      row = res == null ? null : Map<String, dynamic>.from(res);
      await UiPrefs.setString(key, jsonEncode(row));
    } catch (_) {
      try {
        final c = await UiPrefs.getString(key);
        if (c != null) row = (jsonDecode(c) as Map?)?.cast<String, dynamic>();
      } catch (e, s) {
        logError(e, s, 'modele.copie_locale');
      }
    }
    final v = row?['value'];
    if (v is! Map) return null;
    return (
      value: Map<String, dynamic>.from(v),
      version: '${row?['updated_at'] ?? ''}'
    );
  }

  /// Réglages du repos conseillé (Auto), communs à tous les profils ; le
  /// dernier connu sans réseau, défauts s'ils n'existent pas.
  Future<RestAdviceConfig> getRestAdviceConfig() async {
    const key = 'rest_advice_config';
    try {
      final res = await _db
          .from('app_config')
          .select('value')
          .eq('key', 'rest_advice')
          .maybeSingle()
          .timeout(_timeout);
      final v = res?['value'];
      await UiPrefs.setString(key, jsonEncode(v));
      return RestAdviceConfig.fromJson(v);
    } catch (_) {
      try {
        final c = await UiPrefs.getString(key);
        return RestAdviceConfig.fromJson(c == null ? null : jsonDecode(c));
      } catch (_) {
        return const RestAdviceConfig();
      }
    }
  }

  /// Admin : réglages du repos conseillé, pour tous les profils.
  Future<void> setRestAdviceConfig(RestAdviceConfig c) async {
    await _db.rpc('admin_set_config',
        params: {'p_key': 'rest_advice', 'p_value': c.toJson()});
    await UiPrefs.setString('rest_advice_config', jsonEncode(c.toJson()));
  }

  /// Admin : enregistre le modèle commun (coefficients seulement).
  Future<void> setSharedModel(Map<String, dynamic> configs) async {
    await _db.rpc('admin_set_config', params: {
      'p_key': 'effort_model',
      'p_value': {
        for (final k in kModelKeys)
          if (configs[k] != null) k: configs[k],
      },
    });
  }

  /// Historique du poids (table weight_log, rempli par le serveur à chaque
  /// changement de user_settings.weight), du plus ancien au plus récent.
  /// Dernier connu sans réseau ; vide si la table n'existe pas encore.
  Future<List<WeightPoint>> getWeightLog(String userId) async {
    final key = 'weight_log_$userId';
    List<dynamic> rows;
    try {
      rows = await _db
          .from('weight_log')
          .select('at, weight')
          .eq('user_id', userId)
          .order('at')
          .timeout(_timeout);
      await UiPrefs.setString(key, jsonEncode(rows));
    } catch (_) {
      try {
        final c = await UiPrefs.getString(key);
        rows = c == null ? const [] : jsonDecode(c) as List;
      } catch (_) {
        rows = const [];
      }
    }
    return [
      for (final r in rows)
        if (r is Map && r['at'] != null && r['weight'] is num)
          WeightPoint(DateTime.parse('${r['at']}').toLocal(),
              (r['weight'] as num).toDouble()),
    ];
  }

  /// Upsert partiel : seules les colonnes de [data] sont modifiées, les
  /// réglages gérés par l'app web (calibration planche…) restent intacts.
  Future<void> saveSettings(String userId, Map<String, dynamic> data) async {
    await _db.from('user_settings').upsert({'user_id': userId, ...data});
  }

  /// Admin : envoie des réglages (profil + appareil) et/ou un message de
  /// présentation à un profil. Rôle vérifié par le serveur.
  Future<void> adminPushSettings(String profileId,
      {Map<String, dynamic> settings = const {},
      Map<String, Object> device = const {},
      Map<String, String>? message}) async {
    await _db.rpc('admin_push_settings', params: {
      'p_profile': profileId,
      'p_settings': settings,
      'p_device': device,
      'p_message': message,
    });
  }
}
