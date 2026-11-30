import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';

class _EntitlementSource extends ChangeNotifier {
  EntitlementSnapshot snapshot = EntitlementSnapshot(
    status: EntitlementServiceStatus.checking,
  );

  void publish(EntitlementSnapshot next) {
    snapshot = next;
    notifyListeners();
  }
}

class _SettingsSource extends ChangeNotifier {
  bool aiEnabled = true;

  void setAiEnabled(bool value) {
    aiEnabled = value;
    notifyListeners();
  }
}

class _FakeNativeAccess implements AiModelAccessPlatform {
  final List<bool> requests = <bool>[];
  bool? enabled;
  bool failEnable = false;
  bool failDisable = false;
  Completer<void>? pendingEnable;
  Completer<void>? pendingDisable;

  @override
  Future<void> setEnabled(bool value) async {
    requests.add(value);
    if (value && pendingEnable != null) {
      await pendingEnable!.future;
      pendingEnable = null;
    }
    if (!value && pendingDisable != null) {
      await pendingDisable!.future;
      pendingDisable = null;
    }
    if (value ? failEnable : failDisable) {
      throw const AiModelAccessPlatformFailure('injected native acknowledgement failure');
    }
    enabled = value;
  }
}

EntitlementSnapshot _activeEntitlement() => EntitlementSnapshot(
      status: EntitlementServiceStatus.active,
      aiAccess: true,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AiRuntimeAccessCoordinator', () {
    late _EntitlementSource entitlement;
    late _SettingsSource settings;
    late _FakeNativeAccess nativeAccess;
    late Future<void> Function() refreshEntitlement;
    late AiRuntimeAccessCoordinator coordinator;

    AiRuntimeAccessCoordinator createCoordinator() =>
        AiRuntimeAccessCoordinator(
          entitlementListenable: entitlement,
          readEntitlement: () => entitlement.snapshot,
          settingsListenable: settings,
          readAiEnabled: () => settings.aiEnabled,
          nativeAccessPlatform: nativeAccess,
          refreshEntitlement: () => refreshEntitlement(),
          synchronizationTimeout: const Duration(milliseconds: 100),
        );

    setUp(() {
      entitlement = _EntitlementSource();
      settings = _SettingsSource();
      nativeAccess = _FakeNativeAccess();
      refreshEntitlement = () async {};
    });

    tearDown(() {
      coordinator.dispose();
      entitlement.dispose();
      settings.dispose();
    });

    test('starts fail-closed and confirms Native close while entitlement is checking', () async {
      nativeAccess.enabled = true; // Simulate an unconfirmed prior Native state.
      coordinator = createCoordinator();

      await coordinator.initialize();

      expect(nativeAccess.requests, [false]);
      expect(nativeAccess.enabled, isFalse);
      expect(coordinator.canUseAi, isFalse);
      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.checking);
      expect(coordinator.snapshot.nativeEnabled, isFalse);
    });

    test('opens Native only when verified ai_access and user preference are both active', () async {
      entitlement.publish(_activeEntitlement());
      coordinator = createCoordinator();

      await coordinator.initialize();

      expect(nativeAccess.requests, [true]);
      expect(nativeAccess.enabled, isTrue);
      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.active);
      expect(coordinator.canUseAi, isTrue);
      expect(coordinator.canUseCloudAi, isTrue);
    });

    test('Cloud access is independent from a failed or unknown Native Gate acknowledgement', () async {
      entitlement.publish(_activeEntitlement());
      nativeAccess
        ..failEnable = true
        ..failDisable = true;
      coordinator = createCoordinator();

      await coordinator.initialize();

      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.temporarilyUnavailable);
      expect(coordinator.snapshot.failureCode, 'NATIVE_GATE_SYNC_FAILED');
      expect(coordinator.snapshot.nativeEnabled, isNull);
      expect(coordinator.canUseAi, isFalse);
      expect(coordinator.canUseCloudAi, isTrue);
    });

    test('ai_access false rejects both Cloud and Native access', () async {
      entitlement.publish(
        EntitlementSnapshot(
          status: EntitlementServiceStatus.active,
          aiAccess: false,
        ),
      );
      coordinator = createCoordinator();

      await coordinator.initialize();

      expect(coordinator.canUseCloudAi, isFalse);
      expect(coordinator.canUseAi, isFalse);
      expect(coordinator.snapshot.aiAccessGranted, isFalse);
      expect(nativeAccess.enabled, isFalse);
    });

    test('temporarily unavailable entitlement denies Cloud access', () async {
      entitlement.publish(
        EntitlementSnapshot(
          status: EntitlementServiceStatus.temporarilyUnavailable,
          aiAccess: true,
        ),
      );
      coordinator = createCoordinator();

      await coordinator.initialize();

      expect(coordinator.canUseCloudAi, isFalse);
      expect(coordinator.canUseAi, isFalse);
    });

    test('an active entitlement cannot override the user-disabled preference', () async {
      entitlement.publish(_activeEntitlement());
      settings.aiEnabled = false;
      coordinator = createCoordinator();

      await coordinator.initialize();

      expect(nativeAccess.requests, [false]);
      expect(nativeAccess.enabled, isFalse);
      expect(coordinator.canUseAi, isFalse);
      expect(coordinator.canUseCloudAi, isFalse);
      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.disabled);
    });

    test('an entitlement refresh cannot reopen AI while the user preference remains off', () async {
      entitlement.publish(_activeEntitlement());
      coordinator = createCoordinator();
      await coordinator.initialize();
      settings.setAiEnabled(false);
      await coordinator.synchronize();

      entitlement.publish(
        EntitlementSnapshot(status: EntitlementServiceStatus.checking),
      );
      await coordinator.synchronize();
      entitlement.publish(_activeEntitlement());
      await coordinator.synchronize();

      expect(nativeAccess.requests, [true, false]);
      expect(nativeAccess.enabled, isFalse);
      expect(coordinator.canUseAi, isFalse);
      expect(coordinator.canUseCloudAi, isFalse);
    });

    test('disabling the preference revokes the Dart gate before Native release completes', () async {
      entitlement.publish(_activeEntitlement());
      coordinator = createCoordinator();
      await coordinator.initialize();
      expect(coordinator.canUseAi, isTrue);

      nativeAccess.pendingDisable = Completer<void>();
      settings.setAiEnabled(false);
      expect(coordinator.canUseAi, isFalse);

      await Future<void>.delayed(Duration.zero);
      expect(nativeAccess.requests, [true, false]);
      expect(nativeAccess.enabled, isTrue);

      nativeAccess.pendingDisable!.complete();
      await coordinator.synchronize();

      expect(nativeAccess.enabled, isFalse);
      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.disabled);
    });

    test('entitlement refresh to checking closes access and later active state reopens it', () async {
      entitlement.publish(_activeEntitlement());
      coordinator = createCoordinator();
      await coordinator.initialize();
      expect(coordinator.canUseAi, isTrue);

      entitlement.publish(
        EntitlementSnapshot(status: EntitlementServiceStatus.checking),
      );
      expect(coordinator.canUseAi, isFalse);
      expect(coordinator.canUseCloudAi, isFalse);
      await coordinator.synchronize();
      expect(nativeAccess.enabled, isFalse);

      entitlement.publish(_activeEntitlement());
      await coordinator.synchronize();
      expect(nativeAccess.enabled, isTrue);
      expect(coordinator.canUseAi, isTrue);
      expect(nativeAccess.requests, [true, false, true]);
    });

    test('a stale enable acknowledgement is followed by the newer disable', () async {
      entitlement.publish(_activeEntitlement());
      nativeAccess.pendingEnable = Completer<void>();
      coordinator = createCoordinator();

      final enabling = coordinator.initialize();
      await Future<void>.delayed(Duration.zero);
      expect(nativeAccess.requests, [true]);

      settings.setAiEnabled(false);
      expect(coordinator.canUseAi, isFalse);

      nativeAccess.pendingEnable!.complete();
      await enabling;
      await coordinator.synchronize();

      expect(nativeAccess.requests, [true, false]);
      expect(nativeAccess.enabled, isFalse);
      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.disabled);
      expect(coordinator.canUseAi, isFalse);
    });

    test('failed enable is rolled back and never published as active', () async {
      entitlement.publish(_activeEntitlement());
      nativeAccess.failEnable = true;
      coordinator = createCoordinator();

      await coordinator.initialize();

      expect(nativeAccess.requests, [true, false]);
      expect(nativeAccess.enabled, isFalse);
      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.temporarilyUnavailable);
      expect(coordinator.snapshot.failureCode, 'NATIVE_GATE_SYNC_FAILED');
      expect(coordinator.canUseAi, isFalse);
    });

    test('app resume re-verifies entitlement and reconciles a lost Native gate state', () async {
      entitlement.publish(_activeEntitlement());
      coordinator = createCoordinator();
      await coordinator.initialize();
      expect(coordinator.canUseAi, isTrue);

      var refreshCount = 0;
      refreshEntitlement = () async {
        refreshCount++;
        entitlement.publish(_activeEntitlement());
      };
      // Simulate a Native process/gate reset while the app was backgrounded.
      nativeAccess.enabled = false;

      coordinator.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await coordinator.synchronize();

      expect(refreshCount, 1);
      expect(nativeAccess.requests, [true, true]);
      expect(nativeAccess.enabled, isTrue);
      expect(coordinator.canUseAi, isTrue);
    });

    test('explicit entitlement refresh immediately revokes Cloud access until verified', () async {
      entitlement.publish(_activeEntitlement());
      coordinator = createCoordinator();
      await coordinator.initialize();
      expect(coordinator.canUseCloudAi, isTrue);

      final refreshStarted = Completer<void>();
      final finishRefresh = Completer<void>();
      var refreshCalls = 0;
      Future<void>? listenerRetry;
      void reenterOnRefreshSnapshot() {
        if (coordinator.snapshot.failureCode ==
                'ENTITLEMENT_REFRESH_IN_PROGRESS' &&
            listenerRetry == null) {
          listenerRetry = coordinator.retrySynchronization();
        }
      }

      coordinator.addListener(reenterOnRefreshSnapshot);
      refreshEntitlement = () async {
        refreshCalls += 1;
        refreshStarted.complete();
        await finishRefresh.future;
      };
      final retry = coordinator.retrySynchronization();
      expect(identical(listenerRetry, retry), isTrue,
          reason: 'Synchronous snapshot listeners must reuse the registered Future');
      await refreshStarted.future;
      final concurrentRetry = coordinator.retrySynchronization();
      expect(identical(concurrentRetry, retry), isTrue);
      expect(refreshCalls, 1,
          reason: 'App resume and manual retry must share one in-flight verification');

      expect(
        coordinator.snapshot.failureCode,
        'ENTITLEMENT_REFRESH_IN_PROGRESS',
      );
      expect(coordinator.snapshot.canUseCloudAi, isFalse);
      expect(coordinator.canUseCloudAi, isFalse);

      finishRefresh.complete();
      await retry;
      coordinator.removeListener(reenterOnRefreshSnapshot);
      expect(coordinator.snapshot.failureCode, isNull);
      expect(coordinator.canUseCloudAi, isTrue);
    });

    test('resume refresh failure revokes stale active access until retry verifies again', () async {
      entitlement.publish(_activeEntitlement());
      coordinator = createCoordinator();
      await coordinator.initialize();
      expect(coordinator.canUseAi, isTrue);

      refreshEntitlement = () async {
        throw StateError('injected entitlement refresh failure');
      };
      // A simultaneous Native close failure must not overwrite the more
      // important entitlement re-verification failure for Cloud callers.
      nativeAccess.failDisable = true;
      coordinator.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await coordinator.synchronize();

      expect(nativeAccess.requests, [true, false]);
      expect(nativeAccess.enabled, isTrue);
      expect(coordinator.snapshot.nativeEnabled, isNull);
      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.temporarilyUnavailable);
      expect(coordinator.snapshot.failureCode, 'ENTITLEMENT_REFRESH_FAILED');
      expect(coordinator.canUseAi, isFalse);
      expect(coordinator.canUseCloudAi, isFalse);

      refreshEntitlement = () async {
        entitlement.publish(_activeEntitlement());
      };
      nativeAccess.failDisable = false;
      await coordinator.retrySynchronization();

      expect(nativeAccess.requests, [true, false, true]);
      expect(nativeAccess.enabled, isTrue);
      expect(coordinator.canUseAi, isTrue);
      expect(coordinator.canUseCloudAi, isTrue);
    });

    test('failed Native release remains UNKNOWN until an explicit retry succeeds', () async {
      nativeAccess.enabled = true;
      nativeAccess.failDisable = true;
      coordinator = createCoordinator();

      await coordinator.initialize();

      expect(nativeAccess.enabled, isTrue);
      expect(coordinator.snapshot.nativeEnabled, isNull);
      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.temporarilyUnavailable);
      expect(coordinator.canUseAi, isFalse);

      nativeAccess.failDisable = false;
      await coordinator.retrySynchronization();

      expect(nativeAccess.enabled, isFalse);
      expect(coordinator.snapshot.nativeEnabled, isFalse);
      expect(coordinator.snapshot.status, AiRuntimeAccessStatus.checking);
      expect(coordinator.canUseAi, isFalse);
    });
  });
}
