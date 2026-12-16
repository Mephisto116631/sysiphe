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

  await Supabase.initialize(
    url: _supabaseUrl,
    anonKey: _supabaseAnonKey,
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
