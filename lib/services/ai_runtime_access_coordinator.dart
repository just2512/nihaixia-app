import 'dart:async';

import 'package:flutter/widgets.dart';

import '../licensing/ai_model_access_platform.dart';
import 'entitlement_service.dart';

enum AiRuntimeAccessStatus {
  checking,
  active,
  disabled,
  temporarilyUnavailable,
}

/// Effective AI access snapshot after combining the verified License fact
/// and user preference. Native acknowledgement is an additional Local-only gate;
/// Cloud access is exposed separately and never depends on the Native Gate.
@immutable
class AiRuntimeAccessSnapshot {
  const AiRuntimeAccessSnapshot({
    required this.status,
    required this.aiEnabled,
    required this.entitlementStatus,
    required this.aiAccessGranted,
    required this.nativeEnabled,
    this.failureCode,
  });

  final AiRuntimeAccessStatus status;
  final bool aiEnabled;
  final EntitlementServiceStatus entitlementStatus;
  final bool aiAccessGranted;

  /// Null means Native acknowledgement is unknown, never "probably enabled".
  final bool? nativeEnabled;
  final String? failureCode;

  /// Native runtime access requires the process-local Native Gate acknowledgement.
  bool get canUseAi =>
      status == AiRuntimeAccessStatus.active &&
      aiEnabled &&
      entitlementStatus == EntitlementServiceStatus.active &&
      aiAccessGranted &&
      nativeEnabled == true;

  /// Cloud HTTP access shares entitlement and the user preference, but does not
  /// depend on Android/Native LiteRT Gate acknowledgement. A failed entitlement
  /// refresh remains UNKNOWN even if the last published entitlement was active.
  bool get canUseCloudAi =>
      aiEnabled &&
      entitlementStatus == EntitlementServiceStatus.active &&
      aiAccessGranted &&
      failureCode != 'ENTITLEMENT_REFRESH_FAILED' &&
      failureCode != 'ENTITLEMENT_REFRESH_IN_PROGRESS';
}

/// The only Dart owner that synchronizes effective AI access to Native.
///
/// EntitlementService publishes verified entitlement facts only. Settings
/// publishes the user's preference only. This coordinator combines both and
/// serializes transitions to the existing process-local Native LiteRT gate.
class AiRuntimeAccessCoordinator extends ChangeNotifier with WidgetsBindingObserver {
  AiRuntimeAccessCoordinator({
    required Listenable entitlementListenable,
    required EntitlementSnapshot Function() readEntitlement,
    required Listenable settingsListenable,
    required bool Function() readAiEnabled,
    required AiModelAccessPlatform nativeAccessPlatform,
    required Future<void> Function() refreshEntitlement,
    this.synchronizationTimeout = const Duration(seconds: 2),
  })  : _entitlementListenable = entitlementListenable,
        _readEntitlement = readEntitlement,
        _settingsListenable = settingsListenable,
        _readAiEnabled = readAiEnabled,
        _nativeAccessPlatform = nativeAccessPlatform,
        _refreshEntitlement = refreshEntitlement {
    _entitlementListenable.addListener(_onSourceChanged);
    _settingsListenable.addListener(_onSourceChanged);
    WidgetsBinding.instance.addObserver(this);
    final input = _readInputs();
    _snapshot = _snapshotFor(
      input,
      status: _closedStatus(input.entitlement.status),
      nativeEnabled: null,
    );
  }

  final Listenable _entitlementListenable;
  final EntitlementSnapshot Function() _readEntitlement;
  final Listenable _settingsListenable;
  final bool Function() _readAiEnabled;
  final AiModelAccessPlatform _nativeAccessPlatform;
  final Future<void> Function() _refreshEntitlement;
  final Duration synchronizationTimeout;

  AiRuntimeAccessSnapshot _snapshot = const AiRuntimeAccessSnapshot(
    status: AiRuntimeAccessStatus.checking,
    aiEnabled: true,
    entitlementStatus: EntitlementServiceStatus.checking,
    aiAccessGranted: false,
    nativeEnabled: null,
  );

  AiRuntimeAccessSnapshot get snapshot => _snapshot;

  /// Legacy Native runtime availability; Cloud callers must use canUseCloudAi.
  bool get canUseAi => _snapshot.canUseAi;

  /// Effective entitlement + user preference for Cloud HTTP requests.
  bool get canUseCloudAi => _snapshot.canUseCloudAi;

  Future<void> _operationTail = Future<void>.value();
  Future<void>? _initializationFuture;
  int _generation = 0;
  bool? _nativeEnabled;
  bool _initialized = false;
  bool _disposed = false;
  bool _resumeRefreshFailed = false;
  bool _refreshingEntitlement = false;
  Future<void>? _entitlementRefreshInFlight;
  Future<void>? _lifecycleRefresh;

  /// Performs an initial Native synchronization. The Native gate starts
  /// closed at process creation; this call also confirms that state before
  /// verified entitlement can open it.
  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    final inFlight = _initializationFuture;
    if (inFlight != null) return inFlight;

    final future = _requestReconcile(force: true);
    _initializationFuture = future.whenComplete(() {
      _initialized = true;
      _initializationFuture = null;
    });
    return _initializationFuture!;
  }

  /// Re-verifies the stored entitlement and then forces a Native gate
  /// acknowledgement. Explicit retry and app resume use the same path.
  Future<void> retrySynchronization() => _refreshAndReconcile();

  Future<void> _refreshAndReconcile() {
    final inFlight = _entitlementRefreshInFlight;
    if (inFlight != null) return inFlight;

    // Register the shared Future before publishing the in-progress snapshot.
    // Listener callbacks are synchronous and may re-enter retrySynchronization.
    final completer = Completer<void>();
    final shared = completer.future;
    _entitlementRefreshInFlight = shared;
    unawaited(_completeSharedRefresh(completer, shared));
    return shared;
  }

  Future<void> _completeSharedRefresh(
    Completer<void> completer,
    Future<void> shared,
  ) async {
    try {
      await _performRefreshAndReconcile();
      completer.complete();
    } on Object catch (error, stackTrace) {
      completer.completeError(error, stackTrace);
    } finally {
      if (identical(_entitlementRefreshInFlight, shared)) {
        _entitlementRefreshInFlight = null;
      }
    }
  }

  Future<void> _performRefreshAndReconcile() async {
    _resumeRefreshFailed = false;
    _refreshingEntitlement = true;
    // Revoke Cloud access synchronously while re-verification is in flight.
    // Explicit retries are not necessarily represented by _lifecycleRefresh,
    // so Gateway.synchronize() alone cannot be relied on to wait for them.
    final input = _readInputs();
    _publish(
      _snapshotFor(
        input,
        status: AiRuntimeAccessStatus.temporarilyUnavailable,
        nativeEnabled: _nativeEnabled,
        failureCode: 'ENTITLEMENT_REFRESH_IN_PROGRESS',
      ),
    );
    try {
      await _refreshEntitlement();
    } on Object {
      // Do not reuse a previously active entitlement after an unexpected
      // refresh exception. The following reconciliation must revoke Native.
      _resumeRefreshFailed = true;
    } finally {
      _refreshingEntitlement = false;
    }
    // Entitlement refresh may publish checking and then its verified result.
    // Ignore intermediate notifications and reconcile once from the latest snapshot.
    await _requestReconcile(force: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_disposed) {
      _lifecycleRefresh = _refreshAndReconcile();
      unawaited(_lifecycleRefresh);
    }
  }

  /// Waits for app-resume refreshes and queued source transitions. Primarily
  /// useful for deterministic tests and explicit app-level handoff.
  Future<void> synchronize() async {
    final lifecycleRefresh = _lifecycleRefresh;
    if (lifecycleRefresh != null) await lifecycleRefresh;
    await _operationTail;
  }

  void _onSourceChanged() {
    if (_disposed || _refreshingEntitlement) return;
    unawaited(_requestReconcile());
  }

  _RuntimeAccessInputs _readInputs() => _RuntimeAccessInputs(
        entitlement: _readEntitlement(),
        aiEnabled: _readAiEnabled(),
      );

  bool _shouldEnable(_RuntimeAccessInputs input) =>
      !_resumeRefreshFailed &&
      input.aiEnabled &&
      input.entitlement.status == EntitlementServiceStatus.active &&
      input.entitlement.aiAccess;

  Future<void> _requestReconcile({bool force = false}) {
    if (_disposed) return Future<void>.value();

    final input = _readInputs();
    final desired = _shouldEnable(input);
    final generation = ++_generation;

    // Revoke the Dart-side request boundary synchronously when either source
    // becomes ineligible. A later Native release acknowledgement is required
    // before this coordinator reports the resources as released.
    _publish(
      _snapshotFor(
        input,
        status: _resumeRefreshFailed
            ? AiRuntimeAccessStatus.temporarilyUnavailable
            : desired
                ? AiRuntimeAccessStatus.checking
                : _closedStatus(input.entitlement.status),
        nativeEnabled: _nativeEnabled,
        failureCode:
            _resumeRefreshFailed ? 'ENTITLEMENT_REFRESH_FAILED' : null,
      ),
    );

    final operation = _operationTail.then<void>(
      (_) => _apply(generation, input, desired, force: force),
    );
    _operationTail = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return operation;
  }

  Future<void> _apply(
    int generation,
    _RuntimeAccessInputs input,
    bool desired, {
    required bool force,
  }) async {
    if (_disposed || generation != _generation) return;

    if (!force && _nativeEnabled == desired) {
      if (generation == _generation) {
        _publish(
          _snapshotFor(
            input,
            status: _resumeRefreshFailed
                ? AiRuntimeAccessStatus.temporarilyUnavailable
                : desired
                    ? AiRuntimeAccessStatus.active
                    : _closedStatus(input.entitlement.status),
            nativeEnabled: desired,
            failureCode:
                _resumeRefreshFailed ? 'ENTITLEMENT_REFRESH_FAILED' : null,
          ),
        );
      }
      return;
    }

    try {
      await _nativeAccessPlatform
          .setEnabled(desired)
          .timeout(synchronizationTimeout);
      _nativeEnabled = desired;
    } on Object {
      _nativeEnabled = null;

      // A failed enable acknowledgement is ambiguous. Best-effort close the
      // Native gate and keep the effective Dart gate unavailable regardless
      // of whether the close acknowledgement succeeds.
      if (desired) {
        try {
          await _nativeAccessPlatform
              .setEnabled(false)
              .timeout(synchronizationTimeout);
          _nativeEnabled = false;
        } on Object {
          _nativeEnabled = null;
        }
      }

      if (!_disposed && generation == _generation) {
        _publish(
          _snapshotFor(
            input,
            status: AiRuntimeAccessStatus.temporarilyUnavailable,
            nativeEnabled: _nativeEnabled,
            // Preserve a failed entitlement re-verification as the
            // dominant Cloud denial reason. Native release failure must not
            // mask it and accidentally make the previous entitlement usable.
            failureCode: _resumeRefreshFailed
                ? 'ENTITLEMENT_REFRESH_FAILED'
                : 'NATIVE_GATE_SYNC_FAILED',
          ),
        );
      }
      return;
    }

    // A newer source change may have arrived while the platform call was
    // pending. Its queued generation performs the compensating transition.
    if (_disposed || generation != _generation) return;

    _publish(
      _snapshotFor(
        input,
        status: _resumeRefreshFailed
            ? AiRuntimeAccessStatus.temporarilyUnavailable
            : desired
                ? AiRuntimeAccessStatus.active
                : _closedStatus(input.entitlement.status),
        nativeEnabled: desired,
        failureCode:
            _resumeRefreshFailed ? 'ENTITLEMENT_REFRESH_FAILED' : null,
      ),
    );
  }

  AiRuntimeAccessStatus _closedStatus(
    EntitlementServiceStatus entitlementStatus,
  ) {
    if (entitlementStatus == EntitlementServiceStatus.checking) {
      return AiRuntimeAccessStatus.checking;
    }
    if (entitlementStatus ==
        EntitlementServiceStatus.temporarilyUnavailable) {
      return AiRuntimeAccessStatus.temporarilyUnavailable;
    }
    return AiRuntimeAccessStatus.disabled;
  }

  AiRuntimeAccessSnapshot _snapshotFor(
    _RuntimeAccessInputs input, {
    required AiRuntimeAccessStatus status,
    required bool? nativeEnabled,
    String? failureCode,
  }) =>
      AiRuntimeAccessSnapshot(
        status: status,
        aiEnabled: input.aiEnabled,
        entitlementStatus: input.entitlement.status,
        aiAccessGranted: input.entitlement.aiAccess,
        nativeEnabled: nativeEnabled,
        failureCode: failureCode,
      );

  void _publish(AiRuntimeAccessSnapshot next) {
    if (_disposed) return;
    final previous = _snapshot;
    if (previous.status == next.status &&
        previous.aiEnabled == next.aiEnabled &&
        previous.entitlementStatus == next.entitlementStatus &&
        previous.aiAccessGranted == next.aiAccessGranted &&
        previous.nativeEnabled == next.nativeEnabled &&
        previous.failureCode == next.failureCode) {
      return;
    }
    _snapshot = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _entitlementListenable.removeListener(_onSourceChanged);
    _settingsListenable.removeListener(_onSourceChanged);
    super.dispose();
  }
}

class _RuntimeAccessInputs {
  const _RuntimeAccessInputs({
    required this.entitlement,
    required this.aiEnabled,
  });

  final EntitlementSnapshot entitlement;
  final bool aiEnabled;
}

/// Exposes the single app-wide coordinator without creating another access
/// state or entitlement store.
class AiRuntimeAccessCoordinatorScope extends InheritedWidget {
  const AiRuntimeAccessCoordinatorScope({
    required this.coordinator,
    required super.child,
    super.key,
  });

  final AiRuntimeAccessCoordinator coordinator;

  static AiRuntimeAccessCoordinator? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<
              AiRuntimeAccessCoordinatorScope>()
          ?.coordinator;

  @override
  bool updateShouldNotify(AiRuntimeAccessCoordinatorScope oldWidget) =>
      !identical(coordinator, oldWidget.coordinator);
}
