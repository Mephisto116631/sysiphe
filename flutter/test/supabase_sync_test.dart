// File hors ligne de bout en bout : SupabaseService (vrai client Supabase)
// → faux serveur PostgREST en mémoire. Vérifie les requêtes réellement
// envoyées (upsert idempotent sur client_id…), pas seulement la logique de
// la file (déjà couverte par offline_test.dart avec un envoi factice).
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sysiphe/models/course.dart';
import 'package:sysiphe/models/perf.dart';
import 'package:sysiphe/services/offline_store.dart';
import 'package:sysiphe/services/supabase_service.dart';
import 'package:sysiphe/services/sync_service.dart';

const _json = {'content-type': 'application/json; charset=utf-8'};

/// Serveur PostgREST minimal : tables perfs et courses, insert avec
/// « ignore-duplicates » sur client_id, update et delete par id.
class FakeRest {
  bool online = true;

  /// Le serveur enregistre puis la réponse se perd (coupure en route).
  bool loseResponse = false;

  /// Refus du serveur (droits…) : message renvoyé en 403.
  String? refuse;

  final tables = <String, List<Map<String, dynamic>>>{
    'perfs': [],
    'courses': [],
  };
  final requests = <http.Request>[];
  int _next = 100;

  late final client = SupabaseClient(
    'http://faux.serveur',
    'cle-publique',
    httpClient: MockClient(_handle),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  List<String> get log =>
      [for (final r in requests) '${r.method} ${r.url.pathSegments.last}'];

  // postgrest lit response.request : on rattache la requête à la réponse.
  static http.Response _reply(http.Request r, http.Response res) =>
      http.Response.bytes(res.bodyBytes, res.statusCode,
          headers: res.headers, request: r);

  Future<http.Response> _handle(http.Request r) async {
    if (!online) {
      throw const SocketException('Failed host lookup: faux.serveur');
    }
    requests.add(r);
    if (refuse != null) {
      return _reply(
          r,
          http.Response(jsonEncode({'message': refuse, 'code': '42501'}), 403,
              headers: _json));
    }
    final rows = tables[r.url.pathSegments.last]!;
    int idFilter() =>
        int.parse(r.url.queryParameters['id']!.replaceFirst('eq.', ''));
    late http.Response res;
    switch (r.method) {
      case 'POST':
        final body = jsonDecode(r.body);
        final out = <Map<String, dynamic>>[];
        for (final m
            in (body is List ? body : [body]).cast<Map<String, dynamic>>()) {
          final dup = m['client_id'] != null &&
              rows.any((x) => x['client_id'] == m['client_id']);
          if (dup) {
            final ignore =
                r.url.queryParameters['on_conflict'] == 'client_id' &&
                    (r.headers['Prefer'] ?? '')
                        .contains('resolution=ignore-duplicates');
            if (ignore) continue;
            return _reply(
                r,
                http.Response(
                    jsonEncode({
                      'message': 'duplicate key value violates unique '
                          'constraint "perfs_client_id_key"',
                      'code': '23505'
                    }),
                    409,
                    headers: _json));
          }
          final row = {...m, 'id': _next++};
          rows.add(row);
          out.add(row);
        }
        res = http.Response(jsonEncode(out), 201, headers: _json);
      case 'PATCH':
        final patch = jsonDecode(r.body) as Map<String, dynamic>;
        for (final x in rows.where((x) => x['id'] == idFilter())) {
          x.addAll(patch);
        }
        res = http.Response('', 204);
      case 'DELETE':
        rows.removeWhere((x) => x['id'] == idFilter());
        res = http.Response('', 204);
      default:
        res = http.Response('', 405);
    }
    if (loseResponse) {
      loseResponse = false;
      throw const SocketException('Connection closed');
    }
    return _reply(r, res);
  }
}

Perf perf(double v, {int serie = 1}) => Perf(
      userId: 'u',
      date: DateTime(2026, 12, 16),
      exercice: 'Traction',
      serie: serie,
      performance: v,
      unite: 'Reps',
    );

void main() {
  late FakeRest server;
  late SupabaseService svc;
  late OfflineStore store;
  late SyncService sync;
  final realStore = OfflineStore.instance;
  final realSync = SyncService.instance;

  setUp(() {
    server = FakeRest();
    svc = SupabaseService(server.client);
    store = OfflineStore.memory();
    sync = SyncService(
      store: store,
      sender: svc.sendPending,
      retryEvery: const Duration(hours: 1),
    );
    OfflineStore.instance = store;
    SyncService.instance = sync;
    store.setAllPerfs('u', []);
  });
  tearDown(() async {
    sync.dispose();
    await server.client.dispose();
    OfflineStore.instance = realStore;
    SyncService.instance = realSync;
  });

  test('en ligne : upsert idempotent sur client_id, copie locale à jour',
      () async {
    expect(await svc.perfs.savePerfs([perf(10), perf(8, serie: 2)]), isTrue);
    final r = server.requests.single;
    expect(r.method, 'POST');
    expect(r.url.queryParameters['on_conflict'], 'client_id');
    expect(r.headers['Prefer'], contains('resolution=ignore-duplicates'));
    final sent = jsonDecode(r.body) as List;
    expect(sent.map((m) => (m as Map)['client_id']), everyElement(isNotNull));
    expect(server.tables['perfs'], hasLength(2));
    expect(store.view('u').map((p) => p.id), containsAll([100, 101]));
    expect(store.pendingCount(), 0);
  });

  test('hors ligne puis retour du réseau : envoyées une seule fois', () async {
    server.online = false;
    expect(await svc.perfs.savePerfs([perf(10), perf(8, serie: 2)]), isFalse);
    expect(store.pendingCount(), 2);
    expect(store.view('u').every((p) => p.pending), isTrue);
    expect(sync.offline.value, isTrue);

    server.online = true;
    expect(await sync.flush(), 2);
    expect(server.tables['perfs'], hasLength(2));
    expect(store.pendingCount(), 0);
    expect(store.view('u').map((p) => p.id), containsAll([100, 101]));
    expect(sync.offline.value, isFalse);
  });

  test('réponse perdue puis renvoi : pas de doublon côté serveur', () async {
    server.online = false;
    await svc.perfs.savePerfs([perf(10)]);
    server.online = true;
    server.loseResponse = true; // enregistrée, mais le téléphone l'ignore
    expect(await sync.flush(), 0);
    expect(store.pendingCount(), 1);
    expect(server.tables['perfs'], hasLength(1));

    expect(await sync.flush(), 1); // renvoi : même client_id, ignoré
    expect(server.tables['perfs'], hasLength(1));
    expect(store.pendingCount(), 0);
  });

  test('série en attente supprimée : rien ne part', () async {
    server.online = false;
    await svc.perfs.savePerfs([perf(10)]);
    final id = store.view('u').single.id!;
    expect(id, isNegative);
    await svc.perfs.deletePerf(id);
    expect(store.pendingCount(), 0);

    server.online = true;
    expect(await sync.flush(), 0);
    expect(server.requests, isEmpty);
    expect(server.tables['perfs'], isEmpty);
  });

  test('série envoyée corrigée puis supprimée hors ligne', () async {
    await svc.perfs.savePerfs([perf(10), perf(8, serie: 2)]);
    server.online = false;
    await svc.perfs.updatePerfValue(100, 12);
    await svc.perfs.deletePerf(101);
    expect(store.outbox.map((o) => o.kind), ['update', 'delete']);

    server.online = true;
    expect(await sync.flush(), 2);
    expect(server.log, ['POST perfs', 'PATCH perfs', 'DELETE perfs']);
    expect(server.requests[1].url.queryParameters['id'], 'eq.100');
    expect(server.tables['perfs']!.map((x) => (x['id'], x['performance'])),
        [(100, 12)]);
  });

  test('refus du serveur : erreur remontée, rien en file', () async {
    server.refuse = 'new row violates row-level security policy';
    await expectLater(
        svc.perfs.savePerfs([perf(10)]), throwsA(isA<PostgrestException>()));
    expect(store.pendingCount(), 0);
    expect(sync.offline.value, isFalse);
  });

  test('course hors ligne puis envoyée', () async {
    final c = Course(
      userId: 'u',
      debut: DateTime(2026, 12, 16, 7),
      distanceM: 5000,
      dureeS: 1500,
      dureeTotaleS: 1520,
    );
    server.online = false;
    expect(await svc.courses.saveCourse(c), isFalse);
    expect(store.courses('u').single.pending, isTrue);

    server.online = true;
    expect(await sync.flush(), 1);
    expect(
        server.requests.single.url.queryParameters['on_conflict'], 'client_id');
    expect(server.tables['courses']!.single['distance_m'], 5000);
    expect(store.courses('u').single.id, 100);
  });
}
