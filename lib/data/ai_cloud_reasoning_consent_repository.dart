import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/ai_cloud_reasoning_consent.dart';
import '../models/ai_provider_config.dart';
import 'database_helper.dart';

class AiCloudReasoningConsentException implements Exception {
  const AiCloudReasoningConsentException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudReasoningConsentException($code)';
}

/// Stores Provider-bound data scopes in user_settings, without persisting
/// credentialRef, secrets, prompt content, session state or evidence text.
class AiCloudReasoningConsentRepository {
  AiCloudReasoningConsentRepository({DatabaseHelper? databaseHelper})
      : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  static const String _keyPrefix = 'ai_cloud_reasoning_consent_v1:';
  static const int _legacySchemaVersion = 1;
  static const int _imageSchemaVersion = 2;
  static const int _schemaVersion = 3;

  final DatabaseHelper _databaseHelper;

  Future<AiCloudReasoningConsent?> loadForProvider(
    AiProviderConfig provider,
  ) async {
    if (!provider.enabled || provider.providerId.trim().isEmpty) return null;

    final db = await _databaseHelper.database;
    final current =
        await _readPersistedProvider(db, provider.providerId);
    if (current == null ||
        !current.enabled ||
        !_sameProviderIdentity(current, provider)) {
      return null;
    }

    final rows = await db.query(
      'user_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [_storageKey(provider.providerId)],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final Map<String, Object?> stored;
    try {
      final decoded = jsonDecode(rows.single['value'] as String);
      if (decoded is! Map) return null;
      stored = Map<String, Object?>.from(decoded);
    } on Object {
      return null;
    }

    final grantedAt = stored['grantedAt'];
    final schemaVersion = stored['schemaVersion'];
    final isLegacyTextOnly = schemaVersion == _legacySchemaVersion;
    final isImageSchema =
        schemaVersion == _imageSchemaVersion || schemaVersion == _schemaVersion;
    final isCurrent = schemaVersion == _schemaVersion;
    if ((!isLegacyTextOnly && !isImageSchema) ||
        stored['providerId'] != provider.providerId ||
        stored['protocolAdapterId'] != provider.protocolAdapterId ||
        stored['baseUrl'] != provider.baseUrl ||
        stored['providerCreatedAt'] != _utc(provider.createdAt) ||
        stored['allowUserText'] != true ||
        stored['allowSessionState'] is! bool ||
        stored['allowKnowledge'] is! bool ||
        (isImageSchema && stored['allowUserImage'] is! bool) ||
        (isCurrent && stored['allowUserAudio'] is! bool) ||
        grantedAt is! String ||
        DateTime.tryParse(grantedAt) == null) {
      return null;
    }

    return AiCloudReasoningConsent(
      providerId: provider.providerId,
      confirmedProviderId: provider.providerId,
      allowUserText: true,
      allowSessionState: stored['allowSessionState'] as bool,
      allowKnowledge: stored['allowKnowledge'] as bool,
      allowUserImage:
          isImageSchema ? stored['allowUserImage'] as bool : false,
      allowUserAudio: isCurrent ? stored['allowUserAudio'] as bool : false,
    );
  }

  Future<void> saveForProvider(
    AiProviderConfig provider, {
    required bool allowUserText,
    required bool allowSessionState,
    required bool allowKnowledge,
    bool allowUserImage = false,
    bool allowUserAudio = false,
  }) async {
    if (!provider.enabled) {
      throw const AiCloudReasoningConsentException(
        'AI_CLOUD_CONSENT_PROVIDER_DISABLED',
      );
    }
    if (provider.providerId.trim().isEmpty) {
      throw const AiCloudReasoningConsentException(
        'AI_CLOUD_CONSENT_PROVIDER_ID_REQUIRED',
      );
    }
    if (!allowUserText) {
      throw const AiCloudReasoningConsentException(
        'AI_CLOUD_CONSENT_USER_TEXT_REQUIRED',
      );
    }

    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final persisted =
          await _readPersistedProvider(txn, provider.providerId);
      if (persisted == null) {
        throw const AiCloudReasoningConsentException(
          'AI_CLOUD_CONSENT_PROVIDER_MISSING',
        );
      }
      if (!persisted.enabled ||
          !provider.enabled ||
          !_sameProviderIdentity(persisted, provider)) {
        throw const AiCloudReasoningConsentException(
          'AI_CLOUD_CONSENT_PROVIDER_CHANGED',
        );
      }

      final value = jsonEncode(<String, Object?>{
        'schemaVersion': _schemaVersion,
        'providerId': provider.providerId,
        'protocolAdapterId': provider.protocolAdapterId,
        'baseUrl': provider.baseUrl,
        'providerCreatedAt': _utc(provider.createdAt),
        'allowUserText': true,
        'allowSessionState': allowSessionState,
        'allowKnowledge': allowKnowledge,
        'allowUserImage': allowUserImage,
        'allowUserAudio': allowUserAudio,
        'grantedAt': DateTime.now().toUtc().toIso8601String(),
      });
      await txn.insert(
        'user_settings',
        {'key': _storageKey(provider.providerId), 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> revokeForProvider(String providerId) async {
    if (providerId.trim().isEmpty) {
      throw const AiCloudReasoningConsentException(
        'AI_CLOUD_CONSENT_PROVIDER_ID_REQUIRED',
      );
    }
    final db = await _databaseHelper.database;
    await db.delete(
      'user_settings',
      where: 'key = ?',
      whereArgs: [_storageKey(providerId)],
    );
  }

  Future<AiProviderConfig?> _readPersistedProvider(
    DatabaseExecutor db,
    String providerId,
  ) async {
    final rows = await db.query(
      'ai_provider_configs',
      where: 'provider_id = ?',
      whereArgs: [providerId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    try {
      return AiProviderConfig.fromDatabaseRow(rows.single);
    } on Object {
      return null;
    }
  }

  bool _sameProviderIdentity(
    AiProviderConfig persisted,
    AiProviderConfig requested,
  ) =>
      persisted.providerId == requested.providerId &&
      persisted.protocolAdapterId == requested.protocolAdapterId &&
      persisted.baseUrl == requested.baseUrl &&
      persisted.createdAt.isAtSameMomentAs(requested.createdAt);

  String _storageKey(String providerId) =>
      _keyPrefix +
      base64Url.encode(utf8.encode(providerId)).replaceAll('=', '');

  String _utc(DateTime value) => value.toUtc().toIso8601String();
}
