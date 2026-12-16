import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Une erreur notée par [logError].
class ErrorEntry {
  final DateTime at;
  final String where;
  final String message;

  const ErrorEntry(this.at, this.where, this.message);

  Map<String, dynamic> toJson() =>
      {'at': at.toIso8601String(), 'where': where, 'message': message};

  static ErrorEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    if (at == null) return null;
    return ErrorEntry(at, '${j['where'] ?? ''}', '${j['message'] ?? ''}');
  }

  @override
  String toString() {
    final t = at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} '
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)} '
        '[$where] $message';
  }
}

/// Journal des dernières erreurs de l'app, gardé sur le téléphone.
///
/// Les erreurs « non bloquantes » (son, vibration, notification, lecture de
/// préférences…) ne sont pas montrées à l'utilisateur, mais elles ne doivent
/// pas disparaître sans trace : elles sont notées ici et consultables dans
/// Réglages → Mode d'emploi → Journal des erreurs (copiable pour un
/// signalement). Jamais bloquant : le journal lui-même ignore ses propres
/// erreurs d'écriture.
class ErrorLog {
  ErrorLog._();
  static final instance = ErrorLog._();

  /// Nombre d'erreurs gardées (les plus anciennes sont oubliées).
  static const capacity = 50;
  static const _prefKey = 'error_log';
  static const _maxMessage = 500;

  final _entries = <ErrorEntry>[];

  /// Les erreurs, de la plus récente à la plus ancienne.
  List<ErrorEntry> get entries => List.unmodifiable(_entries.reversed);

  /// Relit le journal gardé sur le téléphone (au démarrage).
  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_prefKey);
      if (raw == null) return;
      final saved = (jsonDecode(raw) as List)
          .map(ErrorEntry.fromJson)
          .whereType<ErrorEntry>()
          .toList();
      _entries.insertAll(0, saved);
      _trim();
    } catch (_) {
      // Journal illisible : on repart d'un journal vide.
    }
  }

  void record(Object error, StackTrace? stack, String where) {
    var message = '$error';
    final frame = _firstAppFrame(stack);
    if (frame != null) message = '$message ($frame)';
    if (message.length > _maxMessage) {
      message = '${message.substring(0, _maxMessage)}…';
    }
    debugPrint('Sysiphe [$where] $message');
    _entries.add(ErrorEntry(DateTime.now(), where, message));
    _trim();
    _save();
  }

  Future<void> clear() async {
    _entries.clear();
    await _save();
  }

  /// Texte à copier pour un signalement.
  String asText() => entries.map((e) => e.toString()).join('\n');

  void _trim() {
    if (_entries.length > capacity) {
      _entries.removeRange(0, _entries.length - capacity);
    }
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          _prefKey, jsonEncode([for (final e in _entries) e.toJson()]));
    } catch (_) {
      // Écriture impossible : l'erreur reste en mémoire et dans la console.
    }
  }

  /// Première ligne de la pile qui vient du code de l'app (pas de Flutter).
  static String? _firstAppFrame(StackTrace? stack) {
    if (stack == null) return null;
    for (final line in stack.toString().split('\n')) {
      final i = line.indexOf('package:sysiphe/');
      if (i >= 0) return line.substring(i).replaceAll(')', '').trim();
    }
    return null;
  }
}

/// Note une erreur attrapée sans être montrée à l'utilisateur. [where] dit
/// d'où elle vient, ex. 'minuteur.lecture_reglages'.
void logError(Object error, StackTrace? stack, String where) =>
    ErrorLog.instance.record(error, stack, where);
