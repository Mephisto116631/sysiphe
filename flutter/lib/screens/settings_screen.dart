import 'dart:async';
import 'package:flutter/material.dart';
import '../app_flavor.dart';
import '../app_version.dart';
import '../models/avatar.dart';
import '../models/profile.dart';
import '../models/streak.dart';
import '../services/google_account.dart';
import '../services/profile_prefs.dart';
import '../services/reminders.dart';
import '../services/role.dart';
import '../services/session_store.dart';
import '../services/supabase_service.dart';
import '../theme.dart';
import '../widgets/avatar_editor.dart';
import '../widgets/avatar_view.dart';
import '../widgets/news_dialog.dart';
import '../widgets/streak_dialog.dart';
import '../widgets/update_flow.dart';
import 'model_screen.dart';
import 'profile_screen.dart' show ProfileScreen;
import 'settings/account_page.dart';
import 'settings/admin_page.dart';
import 'settings/app_page.dart';
import 'settings/common.dart';
import 'settings/exercises_page.dart';
import 'settings/help_page.dart';
import 'settings/reminders_page.dart';
import 'settings/streak_page.dart';
import 'settings/training_page.dart';
import '../services/error_log.dart';

/// État résumé affiché sous chaque entrée de l'écran principal.
class SettingsSummary {
  final double? weight;
  final bool enableCharges;
  final bool remindersOn;
  final int reminderHour;
  final int inactivityDays;
  final String? googleEmail;
  final bool streakOn;
  final Streak? streak; // null : pas encore assez de séances

  const SettingsSummary({
    this.streak,
    this.streakOn = true,
    this.weight,
    this.enableCharges = true,
    this.remindersOn = true,
    this.reminderHour = Reminders.defaultHour,
    this.inactivityDays = 2,
    this.googleEmail,
  });

  static Future<SettingsSummary> load(String userId) async {
    final s = await SupabaseService.instance.settings.getSettings(userId);
    String? email;
    try {
      email = GoogleAccount.currentEmail;
    } catch (e, s) {
      logError(e, s, 'reglages.email_google');
    }
    return SettingsSummary(
      weight: (s['weight'] as num?)?.toDouble(),
      enableCharges: s['enable_charges'] as bool? ?? true,
      remindersOn: await Reminders.enabled(),
      reminderHour: await Reminders.hour(),
      inactivityDays: (s['inactivity_days'] as num?)?.toInt() ?? 2,
      googleEmail: email,
      streakOn: await StreakPrefs.enabled(userId),
      streak: await _streak(userId),
    );
  }

  static Future<Streak?> _streak(String userId) async {
    try {
      final perfs = await SupabaseService.instance.perfs.getAllPerfs(userId);
      return computeStreak(perfs.map((p) => p.date), DateTime.now());
    } catch (_) {
      return null;
    }
  }
}

String _num(double v) => v % 1 == 0 ? v.toInt().toString() : '$v';

/// Réglages : en-tête du profil, puis une entrée par thème (sous-pages).
class SettingsScreen extends StatefulWidget {
  final String userId;
  final Profile profile;

  /// Résumé fourni directement (tests) : pas d'accès réseau.
  final Future<SettingsSummary> Function()? loadSummary;

  const SettingsScreen(
      {super.key,
      required this.userId,
      required this.profile,
      this.loadSummary});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  SettingsSummary? _s;
  late ProfileAvatar _avatar = widget.profile.avatar;

  @override
  void initState() {
    super.initState();
    _load();
    _loadAvatar();
  }

  Future<void> _loadAvatar() async {
    if (widget.loadSummary != null) return; // tests : pas de réseau
    try {
      final a = await SupabaseService.instance.profiles.getAvatar(widget.userId);
      if (mounted) setState(() => _avatar = a);
    } catch (e, s) {
      logError(e, s, 'reglages.avatar');
    }
  }

  /// Lettres (couleur), image prédéfinie ou photo du profil.
  Future<void> _editAvatar() async {
    final a = await editAvatar(context,
        initials: widget.profile.initials, current: _avatar);
    if (a == null || !mounted) return;
    final before = _avatar;
    setState(() => _avatar = a);
    try {
      await SupabaseService.instance.profiles.setAvatar(widget.userId, a);
      if (mounted) showSnack(context, 'Avatar enregistré');
    } catch (e) {
      if (!mounted) return;
      setState(() => _avatar = before);
      showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _load() async {
    try {
      final s = await (widget.loadSummary ??
          () => SettingsSummary.load(widget.userId))();
      if (mounted) setState(() => _s = s);
    } catch (_) {
      if (mounted) setState(() => _s ??= const SettingsSummary());
    }
  }

  /// Ouvre une sous-page puis rafraîchit les résumés au retour.
  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    unawaited(_load());
  }

  Future<void> _logout() async {
    await SessionStore.clear();
    // Session anonyme : on la ferme, ce téléphone perd son rattachement aux
    // profils et le PIN sera redemandé (une nouvelle session sera créée).
    // Session Google : gardée (ses profils restent accessibles sans PIN) ;
    // « Se déconnecter de Google » est dans Compte et sécurité.
    if (GoogleAccount.currentEmail == null) {
      await SupabaseService.instance.signOut();
    }
    if (!mounted) return;
    unawaited(Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
      (_) => false,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: InkWell(
                    key: const ValueKey('edit-avatar'),
                    customBorder: const CircleBorder(),
                    onTap: _editAvatar,
                    child: Badge(
                      backgroundColor: Colors.white,
                      alignment: Alignment.bottomRight,
                      offset: const Offset(-2, -12),
                      label: const Icon(Icons.edit,
                          size: 10, color: AppTheme.primaryBlue),
                      child: AvatarView(
                          initials: widget.profile.initials, avatar: _avatar),
                    ),
                  ),
                  title: Text(widget.profile.name,
                      style: theme.textTheme.titleMedium),
                  subtitle: Text(s == null
                      ? 'Profil actif'
                      : s.weight == null
                          ? 'Profil actif'
                          : 'Profil actif · ${_num(s.weight!)} kg'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading:
                      const Icon(Icons.swap_horiz, color: Colors.redAccent),
                  title: const Text('Changer de profil',
                      style: TextStyle(color: Colors.redAccent)),
                  onTap: _logout,
                ),
                if (s != null && s.streakOn && s.streak != null) ...[
                  const Divider(height: 1),
                  ListTile(
                    key: const ValueKey('settings-streak'),
                    leading: const Text('🔥', style: TextStyle(fontSize: 22)),
                    title: Text(s.streak!.current == 0
                        ? 'Streak à relancer'
                        : '${s.streak!.current} séance'
                            '${s.streak!.current > 1 ? 's' : ''} d\'affilée'),
                    subtitle: Text('Record : ${s.streak!.best} séances'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => StreakDialog(
                          streak: s.streak!, now: DateTime.now()),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                NavTile(
                  icon: Icons.fitness_center,
                  title: 'Entraînement',
                  subtitle: s == null
                      ? 'Poids, champ lest'
                      : '${s.weight == null ? 'Poids à renseigner' : 'Poids ${_num(s.weight!)} kg'} · lest '
                          '${s.enableCharges ? 'affiché' : 'masqué'}',
                  onTap: () => _open(TrainingPage(userId: widget.userId)),
                ),
                NavTile(
                  icon: Icons.list_alt,
                  title: 'Exercices',
                  subtitle: 'Nom, catégorie, assistable',
                  onTap: () => _open(
                      ExercisesPage(ops: ExerciseOps.supabase(widget.userId))),
                ),
                // Modèle mathématique de la planche : admin, planche activée.
                ListenableBuilder(
                  listenable: Listenable.merge(
                      [isAdminNotifier, plancheEnabledNotifier]),
                  builder: (_, __) =>
                      !isAdminNotifier.value || !plancheEnabledNotifier.value
                          ? const SizedBox.shrink()
                          : NavTile(
                              icon: Icons.functions,
                              title: 'Modèle de la planche',
                              subtitle: 'Coefficients communs à tous les '
                                  'profils (admin)',
                              onTap: () =>
                                  _open(ModelScreen(userId: widget.userId)),
                            ),
                ),
                NavTile(
                  icon: Icons.notifications_active_outlined,
                  title: 'Rappels',
                  subtitle: s == null
                      ? 'Séance conseillée, inactivité'
                      : s.remindersOn
                          ? '${s.reminderHour.toString().padLeft(2, '0')}:00 · '
                              'après ${s.inactivityDays} jour'
                              '${s.inactivityDays > 1 ? 's' : ''} sans séance'
                          : 'Désactivés',
                  onTap: () => _open(RemindersPage(userId: widget.userId)),
                ),
                NavTile(
                  icon: Icons.local_fire_department_outlined,
                  title: 'Streak',
                  subtitle: s == null || s.streakOn
                      ? 'Tes séances d\'affilée, à ton rythme'
                      : 'Désactivé',
                  onTap: () => _open(StreakPage(userId: widget.userId)),
                ),
                NavTile(
                  icon: Icons.lock_outline,
                  title: 'Compte et sécurité',
                  subtitle: s?.googleEmail != null
                      ? 'Google : ${s!.googleEmail} · PIN · profils'
                      : 'Google, PIN, profils',
                  onTap: () => _open(AccountPage(current: widget.profile)),
                ),
                NavTile(
                  icon: Icons.phone_android,
                  title: 'Application',
                  subtitle: 'Mises à jour, paramètres, espace',
                  trailingText: 'v${kAppVersion.split('+').first}',
                  onTap: () => _open(AppPage(
                      userId: widget.userId,
                      profileName: widget.profile.name)),
                ),
                // Visible seulement pour un profil admin.
                ValueListenableBuilder<bool>(
                  valueListenable: isAdminNotifier,
                  builder: (_, admin, __) => !admin
                      ? const SizedBox.shrink()
                      : NavTile(
                          icon: Icons.admin_panel_settings_outlined,
                          title: 'Admin',
                          subtitle: 'Export de la base, envoi de réglages',
                          onTap: () => _open(AdminPage(
                              userId: widget.userId,
                              profileName: widget.profile.name)),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                // Module Course : activer / retirer = installer l'autre
                // version de l'app (mêmes données).
                SwitchListTile(
                  key: const ValueKey('course-module'),
                  secondary: const Icon(Icons.directions_run,
                      color: Colors.deepOrange),
                  title: const Text('Module Course (GPS)'),
                  subtitle: const Text(kCourse
                      ? 'Activé · désactiver installe la version sans course'
                      : 'Suivi GPS des courses · tes données restent'),
                  value: kCourse,
                  onChanged: (_) => switchFlavor(context),
                ),
                NavTile(
                  icon: Icons.campaign_outlined,
                  title: 'Nouveautés',
                  subtitle: 'Ce qui a changé à chaque version',
                  onTap: () => _open(const NewsPage()),
                ),
                NavTile(
                  icon: Icons.menu_book_outlined,
                  title: 'Mode d\'emploi',
                  subtitle: 'Saisie, chrono, planche, stats, réglages…',
                  onTap: () => _open(const HelpPage()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
