import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'repository code does not call retired LocalAiService wrappers; Native legacy text route fails closed',
    () async {
      const implementation = 'lib/services/local_ai_service.dart';
      final serviceImport = RegExp(
        r'''(?:import|export|part)\s+['"][^'"]*local_ai_service\.dart['"]''',
      );
      final serviceType = RegExp(r'\bLocalAiService\b');
      final legacyInvocation = RegExp(
        r'''\b(?:[A-Za-z_$][A-Za-z0-9_$]*|LocalAiService\s*\(\s*\))\s*\.\s*(?:sendMessageWithContextAndTrace|sendMessageWithContext|sendMessageWithTrace|sendMessage|sendImageWithTrace|sendImage|sendAudioWithTrace|sendAudio)\s*\(''',
      );
      final rawLocalAiChannel = RegExp(
        r'''MethodChannel\s*\(\s*['"]com\.nihaisha\.app/local_ai['"]\s*\)''',
      );
      final legacyCallSites = <String>[];
      final rawChannelSites = <String>[];

      for (final root in ['lib', 'test']) {
        await for (final entity in Directory(root).list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;

          final relativePath = entity.path.replaceAll('\\', '/');
          if (relativePath == implementation) continue;

          final source = await entity.readAsString();
          if (serviceImport.hasMatch(source) || serviceType.hasMatch(source)) {
            for (final match in legacyInvocation.allMatches(source)) {
              final line = source.substring(0, match.start).split('\n').length;
              legacyCallSites.add('$relativePath:$line');
            }
          }

          if (root == 'lib' && relativePath != implementation &&
              rawLocalAiChannel.hasMatch(source)) {
            rawChannelSites.add(relativePath);
          }
        }
      }

      final serviceSource = await File(implementation).readAsString();
      for (final method in [
        'Future<String> sendMessage(',
        'Future<String> sendMessageWithTrace(',
        'Future<String> sendMessageWithContext(',
        'Future<String> sendMessageWithContextAndTrace(',
        'Future<String> sendImage(',
        'Future<String> sendImageWithTrace(',
        'Future<String> sendAudio(',
        'Future<String> sendAudioWithTrace(',
      ]) {
        expect(serviceSource, isNot(contains(method)),
            reason: 'Retired LocalAiService wrapper remains: $method');
      }

      final native = await File(
        'android/app/src/main/kotlin/com/nihaisha/nihaisha_app/MainActivity.kt',
      ).readAsString();

      // MainActivity remains the sole owner of the E4B Engine/Conversation
      // API. The two Embedding helpers are narrowly scoped to EmbeddingEngine
      // and ModelInfo metadata. LocalAiMtpPolicy only supplies fixed speculative
      // decoding configuration; it cannot create an Engine/Conversation or
      // send messages. Every helper is explicitly audited below.
      const auditedNativeHelpers = {
        'android/app/src/main/kotlin/com/nihaisha/nihaisha_app/LocalAiEmbeddingRuntime.kt',
        'android/app/src/main/kotlin/com/nihaisha/nihaisha_app/LocalEmbeddingRuntimePolicy.kt',
        'android/app/src/main/kotlin/com/nihaisha/nihaisha_app/LocalAiMtpPolicy.kt',
      };
      final nativeModelApi = RegExp(
        r'\.(?:sendMessage|createConversation|generateResponse)\s*\(',
      );
      final nativeModelImports = RegExp(
        r'^import com\.google\.ai\.edge\.litertlm',
        multiLine: true,
      );
      final forbiddenReasoningImports = RegExp(
        r'^import com\.google\.ai\.edge\.litertlm\.(?:Engine|EngineConfig|Conversation|ConversationConfig|Message|Contents|Content)\b',
        multiLine: true,
      );
      final unexpectedNativeModelCallSites = <String>[];
      await for (final entity in Directory(
        'android/app/src/main/kotlin',
      ).list(recursive: true, followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.kt')) continue;
        final relativePath = entity.path.replaceAll('\\', '/');
        if (relativePath ==
            'android/app/src/main/kotlin/com/nihaisha/nihaisha_app/MainActivity.kt') {
          continue;
        }
        final source = await entity.readAsString();
        if (nativeModelApi.hasMatch(source) ||
            (nativeModelImports.hasMatch(source) &&
                !auditedNativeHelpers.contains(relativePath)) ||
            (auditedNativeHelpers.contains(relativePath) &&
                forbiddenReasoningImports.hasMatch(source))) {
          unexpectedNativeModelCallSites.add(relativePath);
        }
      }
      expect(
        unexpectedNativeModelCallSites,
        isEmpty,
        reason: 'Native LiteRT Engine/Conversation calls must remain behind '
            'the audited MainActivity access gate.',
      );
      final legacyImageStart = native.indexOf('"sendImage" ->');
      final legacyAudioStart = native.indexOf('"sendAudio" ->', legacyImageStart);
      final legacyTextStart = native.indexOf('"sendMessage" ->', legacyAudioStart);
      final reasoningTextStart = native.indexOf('"sendReasoningMessage" ->', legacyTextStart);
      expect(legacyImageStart, greaterThanOrEqualTo(0));
      expect(legacyAudioStart, greaterThan(legacyImageStart));
      expect(legacyTextStart, greaterThan(legacyAudioStart));
      expect(reasoningTextStart, greaterThan(legacyTextStart));

      final legacyImageHandler = native.substring(legacyImageStart, legacyAudioStart);
      final legacyAudioHandler = native.substring(legacyAudioStart, legacyTextStart);
      final legacyTextHandler = native.substring(legacyTextStart, reasoningTextStart);
      expect(legacyImageHandler, contains('STRUCTURED_ATTACHMENT_PROTOCOL_REQUIRED'));
      expect(legacyImageHandler, isNot(contains('runAiTask')));
      expect(legacyImageHandler, isNot(contains('sendLocalImage(')));
      expect(legacyAudioHandler, contains('STRUCTURED_ATTACHMENT_PROTOCOL_REQUIRED'));
      expect(legacyAudioHandler, isNot(contains('runAiTask')));
      expect(legacyAudioHandler, isNot(contains('sendLocalAudio(')));
      expect(legacyTextHandler, contains('STRUCTURED_REASONING_PROTOCOL_REQUIRED'));
      expect(legacyTextHandler, isNot(contains('runAiTask')));
      expect(legacyTextHandler, isNot(contains('sendLocalMessage(')));
      expect(native, isNot(contains('private fun sendLocalMessage(')));
      expect(native, isNot(contains('private fun sendLocalImage(')));
      expect(native, isNot(contains('private fun sendLocalAudio(')));

      // Every live model-invoking MethodChannel route must opt into the
      // shared runAiTask authorization check. Old sendMessage/sendImage/
      // sendAudio routes are intentionally excluded because they fail closed.
      const modelInferenceRoutes = [
        'loadModel',
        'understandTcmInterviewAnswer',
        'extractSymptoms',
        'resolveAssistantIntent',
        'extractBaziSlots',
        'sendReasoningMessage',
        'sendReasoningAttachmentMessage',
        'restoreConversation',
      ];
      for (final method in modelInferenceRoutes) {
        final routeStart = native.indexOf('"$method" ->');
        expect(routeStart, greaterThanOrEqualTo(0), reason: method);
        final routeSeparator = String.fromCharCode(10) + '                    "';
        final nextRoute = native.indexOf(routeSeparator, routeStart + 1);
        final routeEnd = nextRoute < 0 ? native.length : nextRoute;
        final route = native.substring(routeStart, routeEnd);
        expect(
          route,
          contains('runAiTask(result, requiresAiAccess = true)'),
          reason: '$method must require Native AI access before model work.',
        );
      }
      expect(
        native,
        contains('if (requiresAiAccess) aiModelAccessGate.requireAccess()'),
        reason: 'runAiTask must enforce the single process AI access gate.',
      );

      legacyCallSites.sort();
      rawChannelSites.sort();

      expect(
        legacyCallSites,
        isEmpty,
        reason: 'Use sendReasoningMessage / sendReasoningAttachmentMessage '
            'instead of legacy unstructured LocalAiService methods.',
      );
      expect(
        rawChannelSites,
        isEmpty,
        reason: 'The local AI MethodChannel must be owned by LocalAiService.',
      );
    },
  );

  test(
    'fixed E4B MTP covers every Engine path without relaxing structured decoding',
    () async {
      final native = await File(
        'android/app/src/main/kotlin/com/nihaisha/nihaisha_app/MainActivity.kt',
      ).readAsString();
      final policy = await File(
        'android/app/src/main/kotlin/com/nihaisha/nihaisha_app/LocalAiMtpPolicy.kt',
      ).readAsString();
      final gradle = await File('android/app/build.gradle.kts').readAsString();
      final embeddingRuntime = await File(
        'android/app/src/main/kotlin/com/nihaisha/nihaisha_app/LocalAiEmbeddingRuntime.kt',
      ).readAsString();

      expect(
        gradle,
        contains(
          'implementation("com.google.ai.edge.litertlm:litertlm-android:0.20.1")',
        ),
        reason: 'The Android LiteRT-LM pin is the only published 0.20.x AAR '
            'that exposes SpeculativeDecodingConfig.',
      );
      expect(policy, contains('const val enabled: Boolean = true'));
      expect(
        policy,
        contains('const val acceptanceLenience: Float = 0.0f'),
        reason: 'A positive lenience changes the sampling distribution; '
            'lossless MTP must stay at 0.0.',
      );
      expect(
        embeddingRuntime,
        isNot(contains('LocalAiMtpPolicy')),
        reason: 'EmbeddingGemma 2 must not opt into E4B speculative decoding.',
      );

      // Four E4B Engine construction sites: preferred CPU, GPU, GPU failure
      // fallback and post-failure CPU recovery. `\b` excludes the helper call
      // named createEngineConfig.
      final engineStarts = RegExp(
        r'\bEngineConfig\(',
      ).allMatches(native).toList();
      expect(
        engineStarts.length,
        4,
        reason: 'Every E4B Engine path must be enumerated by this contract.',
      );
      for (final match in engineStarts) {
        final line = native.substring(0, match.start).split('\n').length;
        final blockEnd = native.indexOf('cacheDir = cachePath', match.start);
        expect(blockEnd, greaterThan(match.start), reason: 'EngineConfig:$line');
        final block = native.substring(match.start, blockEnd);
        expect(
          block,
          contains(
            'speculativeDecodingConfig = LocalAiMtpPolicy.createEngineConfig()',
          ),
          reason: 'EngineConfig at line $line does not apply fixed E4B MTP.',
        );
      }

      // MTP is a decode optimization only; the structured V1 response contract
      // must keep both JSON send sites and the opt-in response format flag.
      expect(RegExp(r'ResponseFormat\.json\(').allMatches(native).length, 2);
      expect(native, contains('enableResponseFormat = true'));
      expect(native, contains('StructuredReasoningResponseSchemaPolicy.schemaFor'));
    },
  );
}
