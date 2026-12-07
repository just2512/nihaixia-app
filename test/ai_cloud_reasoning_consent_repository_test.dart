import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_cloud_reasoning_consent.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory directory;
  late Database db;
  late AiCloudReasoningConsentRepository repository;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ai-cloud-consent-');
    DatabaseHelper.configureTestDatabase(
      'ai-cloud-consent.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    db = await DatabaseHelper.instance.database;
    repository = AiCloudReasoningConsentRepository();
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  AiProviderConfig provider({
    String id = 'provider-a',
    String adapter = 'chat-completions-v1',
    String url = 'https://api.example.test/v1',
    bool enabled = true,
    DateTime? createdAt,
    String? credentialRef =
        'aicred:v1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
  }) =>
      AiProviderConfig(
        providerId: id,
        displayName: 'Provider',
        protocolAdapterId: adapter,
        baseUrl: url,
        credentialRef: credentialRef,
        enabled: enabled,
        createdAt: createdAt ?? DateTime.utc(2026, 12, 3),
      );

  Future<void> persist(AiProviderConfig value) async {
    await db.insert(
      'ai_provider_configs',
      value.toDatabaseRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  String keyFor(String id) =>
      'ai_cloud_reasoning_consent_v1:' +
      base64Url.encode(utf8.encode(id)).replaceAll('=', '');

  group('AiCloudReasoningConsentRepository', () {
    test('defaults to no consent and round-trips independent scopes', () async {
      final p = provider();
      await persist(p);
      expect(await repository.loadForProvider(p), isNull);

      await repository.saveForProvider(
        p,
        allowUserText: true,
        allowSessionState: true,
        allowKnowledge: false,
        allowUserImage: true,
        allowUserAudio: true,
      );

      final loaded = await repository.loadForProvider(p);
      expect(loaded, isA<AiCloudReasoningConsent>());
      expect(loaded!.providerId, p.providerId);
      expect(loaded.confirmedProviderId, p.providerId);
      expect(loaded.allowUserText, isTrue);
      expect(loaded.allowSessionState, isTrue);
      expect(loaded.allowKnowledge, isFalse);
      expect(loaded.allowUserImage, isTrue);
      expect(loaded.allowUserAudio, isTrue);
    });


    test('legacy v1 text consent does not authorize image', () async {
      final p = provider();
      await persist(p);
      await db.insert('user_settings', {
        'key': keyFor(p.providerId),
        'value': jsonEncode({
          'schemaVersion': 1,
          'providerId': p.providerId,
          'protocolAdapterId': p.protocolAdapterId,
          'baseUrl': p.baseUrl,
          'providerCreatedAt': p.createdAt.toIso8601String(),
          'allowUserText': true,
          'allowSessionState': true,
          'allowKnowledge': false,
          'grantedAt': DateTime.utc(2026, 12, 5).toIso8601String(),
        }),
      });

      final loaded = await repository.loadForProvider(p);

      expect(loaded?.allowUserText, isTrue);
      expect(loaded?.allowSessionState, isTrue);
      expect(loaded?.allowKnowledge, isFalse);
      expect(loaded?.allowUserImage, isFalse);
      expect(loaded?.allowUserAudio, isFalse);
    });

    test('legacy v2 image consent does not authorize audio', () async {
      final p = provider();
      await persist(p);
      await db.insert('user_settings', {
        'key': keyFor(p.providerId),
        'value': jsonEncode({
          'schemaVersion': 2,
          'providerId': p.providerId,
          'protocolAdapterId': p.protocolAdapterId,
          'baseUrl': p.baseUrl,
          'providerCreatedAt': p.createdAt.toIso8601String(),
          'allowUserText': true,
          'allowSessionState': false,
          'allowKnowledge': false,
          'allowUserImage': true,
          'grantedAt': DateTime.utc(2026, 12, 6).toIso8601String(),
        }),
      });

      final loaded = await repository.loadForProvider(p);

      expect(loaded?.allowUserText, isTrue);
      expect(loaded?.allowUserImage, isTrue);
      expect(loaded?.allowUserAudio, isFalse);
    });

    test('schema v3 without an explicit audio boolean fails closed', () async {
      final p = provider();
      await persist(p);
      await db.insert('user_settings', {
        'key': keyFor(p.providerId),
        'value': jsonEncode({
          'schemaVersion': 3,
          'providerId': p.providerId,
          'protocolAdapterId': p.protocolAdapterId,
          'baseUrl': p.baseUrl,
          'providerCreatedAt': p.createdAt.toIso8601String(),
          'allowUserText': true,
          'allowSessionState': false,
          'allowKnowledge': false,
          'allowUserImage': true,
          'grantedAt': DateTime.utc(2026, 12, 7).toIso8601String(),
        }),
      });

      expect(await repository.loadForProvider(p), isNull);
    });

    test('does not persist credentialRef or secret material', () async {
      const credentialRef =
          'aicred:v1:BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
      final p = provider(credentialRef: credentialRef);
      await persist(p);
      await repository.saveForProvider(
        p,
        allowUserText: true,
        allowSessionState: false,
        allowKnowledge: true,
      );

      final rows = await db.query(
        'user_settings',
        where: 'key = ?',
        whereArgs: [keyFor(p.providerId)],
      );
      expect(rows, hasLength(1));
      final value = rows.single['value'] as String;
      expect(value, isNot(contains(credentialRef)));
      expect(value, isNot(contains('api-key-secret')));
      expect(value, contains('"allowSessionState":false'));
      expect(value, contains('"allowKnowledge":true'));
      expect(value, contains('"schemaVersion":3'));
      expect(value, contains('"allowUserImage":false'));
      expect(value, contains('"allowUserAudio":false'));
    });

    test('invalidates consent when provider endpoint or adapter changes', () async {
      final p = provider();
      await persist(p);
      await repository.saveForProvider(
        p,
        allowUserText: true,
        allowSessionState: true,
        allowKnowledge: true,
      );

      final changed = provider(url: 'https://other.example.test/v1');
      await persist(changed);
      expect(await repository.loadForProvider(changed), isNull);
      expect(await repository.loadForProvider(p), isNull);

      final changedAdapter = provider(adapter: 'another-adapter');
      await persist(changedAdapter);
      expect(await repository.loadForProvider(changedAdapter), isNull);
    });

    test('does not transfer consent to a recreated provider with the same ID',
        () async {
      final p = provider();
      await persist(p);
      await repository.saveForProvider(
        p,
        allowUserText: true,
        allowSessionState: false,
        allowKnowledge: false,
      );

      final recreated = provider(createdAt: DateTime.utc(2026, 12, 4));
      await persist(recreated);
      expect(await repository.loadForProvider(recreated), isNull);
    });

    test('rejects a stale provider snapshot when saving consent', () async {
      final oldProvider = provider();
      await persist(oldProvider);
      final currentProvider = provider(url: 'https://updated.example.test/v1');
      await persist(currentProvider);

      await expectLater(
        repository.saveForProvider(
          oldProvider,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: false,
        ),
        throwsA(isA<AiCloudReasoningConsentException>().having(
          (e) => e.code,
          'code',
          'AI_CLOUD_CONSENT_PROVIDER_CHANGED',
        )),
      );
      expect(await repository.loadForProvider(currentProvider), isNull);
    });

    test('fails closed for disabled providers and requires user text', () async {
      final disabled = provider(enabled: false);
      await persist(disabled);
      expect(await repository.loadForProvider(disabled), isNull);
      await expectLater(
        repository.saveForProvider(
          disabled,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: false,
        ),
        throwsA(isA<AiCloudReasoningConsentException>().having(
          (e) => e.code,
          'code',
          'AI_CLOUD_CONSENT_PROVIDER_DISABLED',
        )),
      );

      final enabled = provider();
      await persist(enabled);
      await expectLater(
        repository.saveForProvider(
          enabled,
          allowUserText: false,
          allowSessionState: true,
          allowKnowledge: true,
        ),
        throwsA(isA<AiCloudReasoningConsentException>().having(
          (e) => e.code,
          'code',
          'AI_CLOUD_CONSENT_USER_TEXT_REQUIRED',
        )),
      );
    });

    test('treats malformed persisted consent as absent', () async {
      final p = provider();
      await persist(p);
      await db.insert('user_settings', {
        'key': keyFor(p.providerId),
        'value': '{invalid-json',
      });
      expect(await repository.loadForProvider(p), isNull);
    });

    test('revokes only the selected provider grant', () async {
      final a = provider(id: 'provider-a');
      final b = provider(id: 'provider-b');
      await persist(a);
      await persist(b);
      for (final p in [a, b]) {
        await repository.saveForProvider(
          p,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: false,
        );
      }

      await repository.revokeForProvider(a.providerId);
      expect(await repository.loadForProvider(a), isNull);
      expect(await repository.loadForProvider(b), isNotNull);
    });
  });
}
