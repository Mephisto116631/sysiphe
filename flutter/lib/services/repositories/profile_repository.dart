import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/avatar.dart';
import '../../models/csv.dart';
import '../../models/profile.dart';
import '../error_log.dart';
import '../ui_prefs.dart';
import 'common.dart';

/// Profils : liste, PIN, rattachement de l'appareil, avatar, admin.
class ProfileRepository {
  ProfileRepository(this._db, {required this.ensureSession});

  final SupabaseClient _db;

  /// Session Supabase garantie (anonyme si besoin), fournie par
  /// SupabaseService.
  final Future<void> Function() ensureSession;
  static const _timeout = kRequestTimeout;

  // ─── Profils ──────────────────────────────────────────────────────────────

  // Toutes les opérations de profil passent par les RPC du serveur, avec la
  // session de l'appareil. Sans session (réseau absent…), ensureSession()
  // lève une erreur : l'appelant l'affiche ou réessaie plus tard. Aucun
  // repli local (supprimé en v2.32.2 : il ne fonctionnait plus depuis la RLS).

  /// Profils pour l'écran de connexion (RPC : le hash du PIN n'est pas
  /// exposé ; is_member indique si cet appareil est déjà rattaché).
  Future<List<Profile>> getProfiles() async {
    await ensureSession();
    final res = await _db.rpc('list_profiles');
    return (res as List)
        .map((j) => Profile.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  /// Vérifie le PIN côté serveur et rattache cet appareil au profil.
  /// [pin] null pour un profil sans PIN.
  Future<ClaimResult> claimProfile(String profileId, {String? pin}) async {
    await ensureSession();
    final res = await _db.rpc('claim_profile',
        params: {'p_profile': profileId, 'p_pin': pin?.trim()});
    return switch (res as String?) {
      'ok' => ClaimResult.ok,
      'locked' => ClaimResult.locked,
      _ => ClaimResult.badPin,
    };
  }

  /// Cet appareil a-t-il déjà accès au profil ? Sans session ni réseau,
  /// lève une erreur (jamais « oui » par défaut) : l'appelant ne redemande
  /// pas le PIN et vérifiera à la prochaine ouverture.
  Future<bool> isMember(String profileId) async {
    await ensureSession();
    final res = await _db
        .rpc('is_profile_member', params: {'p_profile': profileId});
    return res == true;
  }

  /// Rôle du profil, lu par le serveur (« admin » seulement si cet appareil
  /// est rattaché à un profil admin). Faux hors ligne ou en cas d'erreur.
  Future<bool> isAdmin(String profileId) async {
    try {
      await ensureSession();
      final res =
          await _db.rpc('profile_role', params: {'p_profile': profileId});
      return res == 'admin';
    } catch (_) {
      return false;
    }
  }

  /// Export admin : toutes les séries de tous les profils, au format CSV.
  /// La vérification du rôle est faite par le serveur (RPC admin_export_perfs).
  Future<(String csv, int rows)> exportAllPerfsCsv() async {
    final data = await _db.rpc('admin_export_perfs') as List;
    final names = {for (final p in await getProfiles()) p.id: p.name};
    const cols = [
      'date', 'exercice', 'serie', 'performance', 'unite', 'charge',
      'categorie', 'variante', 'forme', 'elastique', 'tension', 'ecartement',
      'effort_pondere'
    ];
    final sb = StringBuffer('profil,${cols.join(',')}\n');
    for (final r in data.cast<Map<String, dynamic>>()) {
      sb.writeln([
        csvCell(names[r['user_id']] ?? r['user_id']),
        for (final c in cols) csvCell(r[c]),
      ].join(','));
    }
    return (sb.toString(), data.length);
  }

  /// Crée un profil (PIN facultatif) rattaché à cet appareil et le renvoie.
  Future<Profile> createProfile(String name, {String? pin}) async {
    await ensureSession();
    final id = await _db.rpc('create_profile', params: {
      'p_name': name.trim(),
      'p_pin': (pin == null || pin.trim().isEmpty) ? null : pin.trim(),
    }) as String;
    return Profile(
        id: id,
        name: name.trim(),
        hasPin: pin != null && pin.trim().isNotEmpty,
        isMember: true);
  }

  /// Avatar du profil (lettres, image ou photo). Le dernier connu est gardé
  /// sur le téléphone (affichage hors ligne).
  Future<ProfileAvatar> getAvatar(String profileId) async {
    final key = 'avatar.$profileId';
    try {
      final row = await _db
          .from('profiles')
          .select('avatar')
          .eq('id', profileId)
          .maybeSingle()
          .timeout(_timeout);
      final a = ProfileAvatar.fromJson(row?['avatar']);
      await UiPrefs.setString(key, jsonEncode(a.toJson()));
      return a;
    } catch (_) {
      return ProfileAvatar.fromJson(await UiPrefs.getString(key));
    }
  }

  Future<void> setAvatar(String profileId, ProfileAvatar a) async {
    await _db
        .from('profiles')
        .update({'avatar': a.toJson()}).eq('id', profileId);
    await UiPrefs.setString('avatar.$profileId', jsonEncode(a.toJson()));
  }

  Future<void> renameProfile(String profileId, String name) async {
    await _db
        .from('profiles')
        .update({'name': name.trim()}).eq('id', profileId);
  }

  /// Supprime le profil (admin seulement, vérifié par le serveur) ; ses
  /// séries restent en base. Erreurs : forbidden, admin_profile, not_found.
  Future<void> deleteProfile(String profileId) async {
    await _db.rpc('admin_delete_profile', params: {'p_profile': profileId});
  }

  Future<void> touchLogin(String profileId) async {
    try {
      await _db.from('profiles').update(
          {'last_login': DateTime.now().toIso8601String()}).eq('id', profileId);
    } catch (e, s) {
      logError(e, s, 'profil.derniere_connexion');
    }
  }

  Future<void> setPin(String profileId, String pin) async {
    await ensureSession();
    await _db.rpc('set_profile_pin',
        params: {'p_profile': profileId, 'p_pin': pin.trim()});
  }
}

/// Réponse de la vérification du PIN par le serveur.
enum ClaimResult { ok, badPin, locked }
