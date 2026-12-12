import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/widgets/local_ai_backend_settings_tile.dart';

void main() {

  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.nihaisha.app/local_ai');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Map<String, Object?> modelStatus({
    String preferredBackend = 'gpu',
    String backend = 'not_loaded',
    bool installed = true,
    bool fileExists = true,
    bool hashVerified = true,
    bool ready = false,
    String? backendFallbackReason,
  }) =>
      <String, Object?>{
        'installed': installed,
        'fileExists': fileExists,
        'hashVerified': hashVerified,
        'ready': ready,
        'modelPath': '/app/files/ai_models/gemma-4-E4B-it.litertlm',
        'sizeBytes': 3659530240,
        'expectedSizeBytes': 3659530240,
        'backend': backend,
        'preferredBackend': preferredBackend,
        if (backendFallbackReason != null)
          'backendFallbackReason': backendFallbackReason,
      };

  setUp(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  testWidgets('keeps E4B import available when Native reports stale ready without a verified asset',
      (tester) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getModelStatus') {
        return modelStatus(
          installed: false,
          fileExists: false,
          hashVerified: false,
          ready: true,
        );
      }
      if (call.method == 'importModel') return modelStatus();
      throw PlatformException(code: 'unexpected_method', message: call.method);
    });

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LocalAiBackendSettingsTile())),
    );
    await tester.pumpAndSettle();

    final importButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('import-e4b-model')),
    );
    expect(importButton.onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('import-e4b-model')));
    await tester.pumpAndSettle();

    expect(calls.map((call) => call.method),
        containsAllInOrder(['getModelStatus', 'importModel']));
    expect(find.text('Gemma 4 E4B 已导入并通过文件校验。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'allows E4B import immediately while Native model status remains queued',
      (tester) async {
    final calls = <MethodCall>[];
    final pendingStatus = Completer<Map<String, Object?>?>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getModelStatus') return pendingStatus.future;
      if (call.method == 'importModel') return modelStatus();
      throw PlatformException(code: 'unexpected_method', message: call.method);
    });

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LocalAiBackendSettingsTile())),
    );
    await tester.pump();

    // The initial Native status call deliberately remains unresolved. The
    // model file picker must still be actionable without waiting 8 seconds.
    final importButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('import-e4b-model')),
    );
    expect(importButton.onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey('import-e4b-model')));
    await tester.pumpAndSettle();

    expect(
      calls.map((call) => call.method),
      containsAllInOrder(['getModelStatus', 'importModel']),
    );
    expect(find.text('Gemma 4 E4B 已导入并通过文件校验。'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The timed-out native Future can finish later; it must not re-disable
    // the import surface or overwrite the successful import state.
    pendingStatus.complete(modelStatus(installed: false, fileExists: false));
    await tester.pump();
    expect(find.text('Gemma 4 E4B 已导入并通过文件校验。'), findsOneWidget);
  });

  testWidgets(
      'keeps E4B import available when Native model status cannot be read',
      (tester) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getModelStatus') {
        throw PlatformException(
          code: 'STATUS_UNAVAILABLE',
          message: 'Native model status unavailable',
        );
      }
      if (call.method == 'importModel') return modelStatus();
      throw PlatformException(code: 'unexpected_method', message: call.method);
    });

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LocalAiBackendSettingsTile())),
    );
    await tester.pumpAndSettle();

    final importButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('import-e4b-model')),
    );
    expect(importButton.onPressed, isNotNull);
    expect(find.text('Native model status unavailable'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('import-e4b-model')));
    await tester.pumpAndSettle();

    expect(calls.map((call) => call.method),
        containsAllInOrder(['getModelStatus', 'importModel']));
    expect(find.text('Gemma 4 E4B 已导入并通过文件校验。'), findsOneWidget);
    expect(find.text('Native model status unavailable'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('imports the fixed Gemma 4 E4B asset from Local model settings',
      (tester) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getModelStatus') {
        return modelStatus(installed: false, fileExists: false, hashVerified: false);
      }
      if (call.method == 'importModel') return modelStatus();
      throw PlatformException(code: 'unexpected_method', message: call.method);
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LocalAiBackendSettingsTile()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import-e4b-model')));
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method),
        containsAllInOrder(['getModelStatus', 'importModel']));
    expect(find.byKey(const ValueKey('import-e4b-model')), findsNothing);
    expect(find.text('Gemma 4 E4B 已导入并通过文件校验。'), findsOneWidget);
    expect(find.byKey(const ValueKey('load-e4b-model')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loads the imported fixed Gemma 4 E4B from Local model settings',
      (tester) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getModelStatus') return modelStatus();
      if (call.method == 'loadModel') return modelStatus(backend: 'gpu', ready: true);
      throw PlatformException(code: 'unexpected_method', message: call.method);
    });
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LocalAiBackendSettingsTile())),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('load-e4b-model')));
    await tester.pumpAndSettle();

    expect(calls.map((call) => call.method),
        containsAllInOrder(['getModelStatus', 'loadModel']));
    expect(find.text('当前实际运行：GPU'), findsOneWidget);
    expect(find.byKey(const ValueKey('load-e4b-model')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows both backend choices and the actual Native backend',
      (tester) async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => modelStatus(
        preferredBackend: 'cpu',
        backend: 'cpu',
        ready: true,
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LocalAiBackendSettingsTile()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('GPU'), findsOneWidget);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('当前实际运行：CPU'), findsOneWidget);
  });

  testWidgets('shows the Native GPU-to-CPU fallback reason', (tester) async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => modelStatus(
        preferredBackend: 'gpu',
        backend: 'cpu',
        ready: true,
        backendFallbackReason: 'GPU 初始化失败：OpenCL 不可用',
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LocalAiBackendSettingsTile()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('当前实际运行：CPU'), findsOneWidget);
    expect(find.text('GPU 初始化失败：OpenCL 不可用'), findsOneWidget);
  });

  testWidgets('selecting CPU persists the preference and rebuilds the model',
      (tester) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getModelStatus') {
        return modelStatus(
          preferredBackend: 'gpu',
          backend: 'gpu',
          ready: true,
        );
      }
      if (call.method == 'setBackendPreference') {
        return modelStatus(
          preferredBackend: 'cpu',
          backend: 'cpu',
          ready: true,
        );
      }
      return null;
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LocalAiBackendSettingsTile()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('CPU'));
    await tester.pumpAndSettle();

    expect(
      calls.map((call) => call.method),
      containsAllInOrder(['getModelStatus', 'setBackendPreference']),
    );
    expect(calls.last.arguments, <String, Object?>{'backend': 'cpu'});
    expect(find.text('当前实际运行：CPU'), findsOneWidget);
  });

  testWidgets('after a failed switch the user can select the other backend',
      (tester) async {
    final calls = <MethodCall>[];
    var preference = 'gpu';

    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getModelStatus') {
        return modelStatus(preferredBackend: preference);
      }
      if (call.method == 'setBackendPreference') {
        final requested = call.arguments['backend'] as String;
        preference = requested;
        if (requested == 'cpu') {
          throw PlatformException(
            code: 'LOCAL_AI_ERROR',
            message: 'CPU 初始化失败',
          );
        }
        return modelStatus(preferredBackend: preference);
      }
      return null;
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LocalAiBackendSettingsTile()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('CPU'));
    await tester.pumpAndSettle();

    expect(find.textContaining('可选择另一后端后重试'), findsOneWidget);
    expect(calls.last.method, 'getModelStatus');

    await tester.tap(find.text('GPU'));
    await tester.pumpAndSettle();

    expect(calls.last.method, 'setBackendPreference');
    expect(calls.last.arguments, <String, Object?>{'backend': 'gpu'});
    expect(find.textContaining('可选择另一后端后重试'), findsNothing);
  });

  testWidgets('shows a retry action when the runtime fell back from GPU to CPU',
      (tester) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getModelStatus') {
        return modelStatus(
          preferredBackend: 'gpu',
          backend: 'cpu',
          ready: true,
        );
      }
      if (call.method == 'setBackendPreference') {
        return modelStatus(
          preferredBackend: 'gpu',
          backend: 'gpu',
          ready: true,
        );
      }
      return null;
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LocalAiBackendSettingsTile()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('所选偏好：GPU；当前实际运行：CPU（以 Native 实际值为准）'), findsOneWidget);
    await tester.tap(find.text('重新尝试 GPU'));
    await tester.pumpAndSettle();

    expect(calls.last.method, 'setBackendPreference');
    expect(calls.last.arguments, <String, Object?>{'backend': 'gpu'});
  });
}
