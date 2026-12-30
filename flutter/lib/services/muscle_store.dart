import 'dart:convert';
import '../models/muscles.dart';
import 'data_events.dart';
import 'supabase_service.dart';
import 'ui_prefs.dart';

/// Groupes musculaires choisis par l'utilisateur pour ses exercices
/// (exercice → groupes). Gardés sur l'appareil, et dans user_settings
/// (colonne muscle_groups) quand elle existe.
class MuscleStore {
  static const _col = 'muscle_groups';
  static String _local(String userId) => 'muscle_groups_$userId';

  static Map<String, Set<Muscle>> decode(Object? raw) {
    if (raw is String) {
      try {
        raw = jsonDecode(raw);
      } catch (_) {
        return {};
      }
    }
    if (raw is! Map) return {};
    final out = <String, Set<Muscle>>{};
    raw.forEach((k, v) {
      if (v is! List) return;
      final set = {
        for (final n in v)
          if (Muscle.byName('$n') != null) Muscle.byName('$n')!,
      };
      if (set.isNotEmpty) out['$k'] = set;
    });
    return out;
  }

  static Map<String, List<String>> encode(Map<String, Set<Muscle>> m) => {
        for (final e in m.entries)
          if (e.value.isNotEmpty)
            e.key: (e.value.map((x) => x.name).toList()..sort()),
      };

  /// Réglage du profil, sinon copie de l'appareil, sinon rien.
  static Future<Map<String, Set<Muscle>>> load(String userId) async {
    try {
      final s = await SupabaseService.instance.settings.getSettings(userId);
      if (s[_col] is Map) return decode(s[_col]);
    } catch (_) {/* hors ligne ou colonne absente */}
    try {
      return decode(await UiPrefs.getString(_local(userId)));
    } catch (_) {
      return {};
    }
  }

  /// Copie sur l'appareil toujours ; envoi au profil en meilleur effort.
  /// Retourne false si l'envoi a échoué (colonne non créée, réseau).
  static Future<bool> save(String userId, Map<String, Set<Muscle>> m) async {
    final data = encode(m);
    try {
      await UiPrefs.setString(_local(userId), jsonEncode(data));
    } catch (_) {/* non bloquant */}
    muscleGroupsVersion.value++;
    try {
      await SupabaseService.instance.settings.saveSettings(userId, {_col: data});
      return true;
    } catch (_) {
      return false;
    }
  }
}
