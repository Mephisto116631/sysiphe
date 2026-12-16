import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'models/profile.dart';
import 'screens/home_screen.dart';
import 'screens/profile_screen.dart';
import 'services/error_log.dart';
import 'services/offline_store.dart';
import 'services/session_store.dart';
import 'services/supabase_service.dart';
import 'theme.dart';

// Injectés à la compilation via --dart-define (GitHub Actions secrets)
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Erreurs non attrapées : notées dans le journal (Réglages → Mode d'emploi
  // → Journal des erreurs) en plus de l'affichage habituel.
  await ErrorLog.instance.load();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    logError(details.exception, details.stack, 'flutter');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logError(error, stack, 'non_attrapee');
    return true;
  };

  // Portrait uniquement (app mobile fitness)
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  await initializeDateFormatting('fr_FR', null);

  // APK construit sans --dart-define : écran d'explication au lieu d'un
  // plantage obscur au premier appel réseau.
  final missing = missingConfig(url: _supabaseUrl, key: _supabaseAnonKey);
  if (missing.isNotEmpty) {
    runApp(ConfigErrorApp(missing: missing));
    return;
  }

  await Supabase.initialize(
    url: _supabaseUrl,
    // Clé publique du projet (ex-« anon key ») : même valeur, nouveau nom.
    publishableKey: _supabaseAnonKey,
  );

  // Mode hors ligne : copie locale et file d'attente, envoyée dès que le
  // réseau revient.
  await OfflineStore.instance.load();
  SupabaseService.instance.startSync();

  // Profil mémorisé : on entre directement, sans liste ni PIN
  // (lu localement, fonctionne même sans réseau).
  final saved = await SessionStore.load();

  runApp(SysipheApp(savedProfile: saved));
}

/// Paramètres de compilation manquants (vide si tout est là).
List<String> missingConfig({required String url, required String key}) => [
      if (url.trim().isEmpty) 'SUPABASE_URL',
      if (key.trim().isEmpty) 'SUPABASE_ANON_KEY',
    ];

/// Affiché quand l'APK a été construit sans l'URL ou la clé Supabase.
class ConfigErrorApp extends StatelessWidget {
  final List<String> missing;

  const ConfigErrorApp({super.key, required this.missing});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.build_circle_outlined, size: 48),
                const SizedBox(height: 16),
                const Text('Version de l\'app mal construite',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Text('Paramètre(s) manquant(s) : ${missing.join(', ')}.\n\n'
                    'Installe la dernière version depuis la page des Releases '
                    'GitHub, ou reconstruis l\'APK avec '
                    '--dart-define=SUPABASE_URL=… et '
                    '--dart-define=SUPABASE_ANON_KEY=….'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SysipheApp extends StatelessWidget {
  final Profile? savedProfile;

  const SysipheApp({super.key, this.savedProfile});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sysiphe',
      theme: AppTheme.light,
      debugShowCheckedModeBanner: false,
      home: savedProfile != null
          ? HomeScreen(profile: savedProfile!)
          : const ProfileScreen(),
    );
  }
}
