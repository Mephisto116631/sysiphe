import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app_flavor.dart';
import '../app_version.dart';
import 'error_log.dart';

/// Version complète « 2.3.0+12 » → (nom, numéro de build).
(String, int)? parseVersion(String v) {
  final m = RegExp(r'(\d+\.\d+\.\d+)\+(\d+)').firstMatch(v);
  return m == null ? null : (m.group(1)!, int.parse(m.group(2)!));
}

class UpdateInfo {
  final String version; // « 2.3.1 »
  final int build; // numéro du run CI = versionCode Android
  final String apkUrl;
  final int size; // octets
  final String apkName; // sysiphe.apk ou sysiphe-course.apk
  const UpdateInfo(this.version, this.build, this.apkUrl, this.size,
      {this.apkName = 'sysiphe.apk'});

  String get label => '$version+$build';

  /// Nom du fichier téléchargé : « sysiphe-2.18.0+50.apk » ou
  /// « sysiphe-course-2.18.0+50.apk » (jamais confondus).
  String get fileName => apkName.replaceFirst('.apk', '-$label.apk');
}

/// Lit la réponse de l'API GitHub « dernière Release ». Le numéro de build
/// est dans le texte de la Release (« Build 2.3.0+12 — commit … »), écrit
/// par build-flutter.yml. null si la Release n'a pas d'APK ou pas de build.
///
/// [apkName] : l'APK de la version voulue (`sysiphe.apk` sans course,
/// `sysiphe-course.apk` avec). Anciennes Releases (un seul APK) : seul
/// `sysiphe.apk` existe.
UpdateInfo? parseRelease(Map<String, dynamic> json,
    {String apkName = kApkName}) {
  final v = parseVersion((json['body'] as String?) ?? '');
  final assets =
      ((json['assets'] as List?) ?? const []).cast<Map<String, dynamic>>();
  final apk = assets.where((a) => a['name'] == apkName);
  if (v == null || apk.isEmpty) return null;
  return UpdateInfo(v.$1, v.$2, apk.first['browser_download_url'] as String,
      (apk.first['size'] as num?)?.toInt() ?? 0,
      apkName: apkName);
}

/// Plus récente que la version installée ? Comparaison sur le numéro de
/// build (il augmente à chaque build). Build local « dev » : jamais.
bool isNewer(UpdateInfo latest, String current) {
  final cur = parseVersion(current);
  return cur != null && latest.build > cur.$2;
}

/// Mise à jour intégrée depuis les Releases GitHub (dépôt public).
class UpdateService {
  static const _latestUrl =
      'https://api.github.com/repos/Mephisto116631/sysiphe/releases/latest';
  static const _channel = MethodChannel('sysiphe/update');
  static const _autoKey = 'auto_update_download';
  static const _skipKey = 'skipped_update_build';

  /// Réglage : télécharger la mise à jour dès qu'elle est détectée (au
  /// lancement), pour l'installer ensuite en un appui.
  static Future<bool> autoDownload() async =>
      (await SharedPreferences.getInstance()).getBool(_autoKey) ?? false;
  static Future<void> setAutoDownload(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_autoKey, v);

  /// Dernière version que l'utilisateur a choisi d'ignorer (numéro de build).
  static Future<int> skippedBuild() async =>
      (await SharedPreferences.getInstance()).getInt(_skipKey) ?? 0;
  static Future<void> skipBuild(int build) async =>
      (await SharedPreferences.getInstance()).setInt(_skipKey, build);

  /// Fichiers temporaires de l'appli : APK de mise à jour (jamais supprimés
  /// auparavant : ~58 Mo à chaque mise à jour) et anciens exports CSV.
  static Future<List<File>> _tempFiles({String? keepFile}) async {
    final out = <File>[];
    try {
      final d = await _channel.invokeMethod<String>('updatesDir');
      if (d != null && await Directory(d).exists()) {
        await for (final e in Directory(d).list()) {
          if (e is! File) continue;
          final name = e.uri.pathSegments.last;
          if (keepFile != null && name == keepFile) continue;
          out.add(e);
        }
      }
    } catch (e, s) {
      logError(e, s, 'maj.liste_apk');
    }
    try {
      await for (final e in Directory.systemTemp.list()) {
        if (e is! File) continue;
        final name = e.uri.pathSegments.last;
        // « thesee-export- » : exports de la v2.8.0 (nom Thésée abandonné).
        if ((name.startsWith('sysiphe-export-') ||
                name.startsWith('thesee-export-')) &&
            name.endsWith('.csv')) {
          out.add(e);
        }
      }
    } catch (e, s) {
      logError(e, s, 'maj.liste_exports');
    }
    return out;
  }

  /// Octets occupés par ces fichiers temporaires.
  static Future<int> cacheBytes() async {
    var n = 0;
    for (final f in await _tempFiles()) {
      try {
        n += await f.length();
      } catch (e, s) {
        logError(e, s, 'maj.taille_cache');
      }
    }
    return n;
  }

  /// Supprime les APK obsolètes (déjà installés ou interrompus) et les
  /// exports CSV ; garde seulement l'APK [keepFile] (mise à jour prête).
  /// Retourne les octets libérés.
  static Future<int> cleanup({String? keepFile}) async {
    var freed = 0;
    for (final f in await _tempFiles(keepFile: keepFile)) {
      try {
        final len = await f.length();
        await f.delete();
        freed += len;
      } catch (e, s) {
        logError(e, s, 'maj.nettoyage');
      }
    }
    return freed;
  }

  /// APK déjà téléchargé en entier (taille conforme), sinon null.
  static Future<File?> cachedApk(UpdateInfo info) async {
    try {
      final dir = await _channel.invokeMethod<String>('updatesDir');
      final f = File('$dir/${info.fileName}');
      return await f.exists() && (info.size == 0 || await f.length() == info.size)
          ? f
          : null;
    } catch (_) {
      return null;
    }
  }

  /// Dernière Release si elle est plus récente que l'app, sinon null.
  static Future<UpdateInfo?> checkForUpdate() async {
    final info = parseRelease(await _latestRelease());
    return info != null && isNewer(info, kAppVersion) ? info : null;
  }

  /// L'autre version de l'app (avec ou sans le module Course), dans la
  /// dernière Release ; null si elle n'y est pas.
  static Future<UpdateInfo?> otherFlavor() async =>
      parseRelease(await _latestRelease(), apkName: kOtherApkName);

  static Future<Map<String, dynamic>> _latestRelease() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse(_latestUrl));
      req.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'sysiphe-app');
      final res = await req.close();
      if (res.statusCode != 200) {
        throw HttpException('GitHub a répondu ${res.statusCode}');
      }
      final body = await res.transform(utf8.decoder).join();
      return jsonDecode(body) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  /// Télécharge l'APK dans le cache ; [onProgress] reçoit 0..1.
  static Future<File> download(UpdateInfo info,
      {void Function(double)? onProgress}) async {
    final dir = await _channel.invokeMethod<String>('updatesDir');
    final file = File('$dir/${info.fileName}');
    final part = File('${file.path}.part'); // jamais d'APK à moitié écrit
    final client = HttpClient();
    try {
      final res = await (await client.getUrl(Uri.parse(info.apkUrl))).close();
      if (res.statusCode != 200) {
        throw HttpException('Téléchargement : HTTP ${res.statusCode}');
      }
      final total = res.contentLength > 0 ? res.contentLength : info.size;
      final sink = part.openWrite();
      var received = 0;
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
      await sink.close();
      await part.rename(file.path);
      return file;
    } finally {
      client.close();
    }
  }

  /// Ouvre l'installeur Android. Retourne false si Android demande d'abord
  /// l'autorisation « installer des applis inconnues » (écran ouvert).
  static Future<bool> install(File apk) async {
    final r = await _channel
        .invokeMethod<String>('installApk', {'path': apk.path});
    return r == 'started';
  }
}
