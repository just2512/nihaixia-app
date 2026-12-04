import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AiRuntimeAccessCoordinator is the sole Dart owner of Native Gate writes', () {
    final coordinator = File(
      'lib/services/ai_runtime_access_coordinator.dart',
    ).readAsStringSync();
    final entitlement = File(
      'lib/services/entitlement_service.dart',
    ).readAsStringSync();
    final main = File('lib/main.dart').readAsStringSync();

    expect(coordinator, contains('.setEnabled(desired)'));
    expect(entitlement, isNot(contains('setEnabled(')));
    expect(entitlement, isNot(contains('ai_model_access_platform.dart')));
    expect(main, contains('AiRuntimeAccessCoordinator('));
    expect(main, contains('AiRuntimeAccessCoordinatorScope('));
  });

  test('the global preference reuses user_settings without changing schema', () {
    final settings = File('lib/data/settings_repository.dart').readAsStringSync();
    final database = File('lib/data/database_helper.dart').readAsStringSync();

    expect(settings, contains("'ai_enabled'"));
    expect(settings, contains('bool _aiEnabled = true'));
    expect(database, contains('version: 10'));
    expect(settings, isNot(contains('CREATE TABLE')));
  });
}
