import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/screens/markdown_doc_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';
import 'package:nihaisha_app/utils/fold_aware_routes.dart';

Widget _foldableApp() {
  return MaterialApp(
    home: Scaffold(
      body: Row(
        children: [
          const SizedBox(width: 412),
          SizedBox(
            width: 388,
            child: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const ValueKey('open-dialog'),
                  onPressed: () {
                    showFoldAwareDialog<void>(
                      context: context,
                      builder: (_) => const AlertDialog(
                        title: Text('右屏弹窗'),
                        content: Text('应留在触发按钮所在的右物理屏'),
                      ),
                    );
                  },
                  child: const Text('打开弹窗'),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets(
    'dialog opened from right panel stays on the right side of a hinge',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 900);
      tester.view.displayFeatures = [
        DisplayFeature(
          bounds: const Rect.fromLTWH(388, 0, 24, 900),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureHalfOpened,
        ),
      ];
      addTearDown(tester.view.resetDisplayFeatures);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_foldableApp());
      await tester.tap(find.byKey(const ValueKey('open-dialog')));
      await tester.pumpAndSettle();

      final dialog = tester.getRect(find.byType(AlertDialog));
      expect(dialog.left, greaterThanOrEqualTo(412));
      expect(dialog.right, lessThanOrEqualTo(800));
    },
  );

  testWidgets(
    'dialog uses the full inner display around a zero-width flat fold',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 900);
      tester.view.displayFeatures = [
        DisplayFeature(
          bounds: const Rect.fromLTWH(400, 0, 0, 900),
          type: DisplayFeatureType.fold,
          state: DisplayFeatureState.postureFlat,
        ),
      ];
      addTearDown(tester.view.resetDisplayFeatures);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_foldableApp());
      await tester.tap(find.byKey(const ValueKey('open-dialog')));
      await tester.pumpAndSettle();

      final dialog = tester.getRect(find.byType(AlertDialog));
      expect(dialog.left, greaterThanOrEqualTo(0));
      expect(dialog.right, lessThanOrEqualTo(800));
    },
  );

  testWidgets(
    'full-page route stays on the right physical panel of its source control',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 900);
      tester.view.displayFeatures = [
        DisplayFeature(
          bounds: const Rect.fromLTWH(388, 0, 24, 900),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureHalfOpened,
        ),
      ];
      addTearDown(tester.view.resetDisplayFeatures);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                const SizedBox(width: 412),
                Expanded(
                  child: Builder(
                    builder: (sourceContext) => Center(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(sourceContext).push<void>(
                            FoldAwareMaterialPageRoute<void>(
                              sourceContext: sourceContext,
                              builder: (_) => Scaffold(
                                body: SizedBox.expand(
                                  key: const ValueKey(
                                    'fold-aware-route-content',
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        child: const Text('打开右侧页面'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开右侧页面'));
      await tester.pumpAndSettle();

      final page = tester.getRect(
        find.byKey(const ValueKey('fold-aware-route-content')),
      );
      expect(page.left, greaterThanOrEqualTo(412));
      expect(page.right, 800);
      expect(page.width, 388);
    },
  );

  testWidgets(
    'full-page route uses the full available width when no fold is reported',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 790);
      tester.view.displayFeatures = [];
      addTearDown(tester.view.resetDisplayFeatures);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (sourceContext) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(sourceContext).push<void>(
                      FoldAwareMaterialPageRoute<void>(
                        sourceContext: sourceContext,
                        builder: (_) => Scaffold(
                          body: SizedBox.expand(
                            key: const ValueKey('ordinary-route-content'),
                          ),
                        ),
                      ),
                    );
                  },
                  child: const Text('打开普通页面'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开普通页面'));
      await tester.pumpAndSettle();

      final page = tester.getRect(
        find.byKey(const ValueKey('ordinary-route-content')),
      );
      expect(page.left, 0);
      expect(page.right, 402);
      expect(page.width, 402);
    },
  );

  testWidgets(
    'full-page route uses the full inner display around a zero-width flat fold',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 900);
      tester.view.displayFeatures = [
        DisplayFeature(
          bounds: const Rect.fromLTWH(400, 0, 0, 900),
          type: DisplayFeatureType.fold,
          state: DisplayFeatureState.postureFlat,
        ),
      ];
      addTearDown(tester.view.resetDisplayFeatures);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                const SizedBox(width: 412),
                Expanded(
                  child: Builder(
                    builder: (sourceContext) => Center(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(sourceContext).push<void>(
                            FoldAwareMaterialPageRoute<void>(
                              sourceContext: sourceContext,
                              builder: (_) => Scaffold(
                                body: SizedBox.expand(
                                  key: const ValueKey(
                                    'flat-fold-route-content',
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        child: const Text('打开折痕右侧页面'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开折痕右侧页面'));
      await tester.pumpAndSettle();

      final page = tester.getRect(
        find.byKey(const ValueKey('flat-fold-route-content')),
      );
      expect(page.left, 0);
      expect(page.right, 800);
      expect(page.width, 800);
    },
  );

  testWidgets(
    'dialog opened above or below a horizontal hinge stays in its source panel',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 760);
      tester.view.displayFeatures = [
        DisplayFeature(
          bounds: const Rect.fromLTWH(0, 368, 1000, 24),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureHalfOpened,
        ),
      ];
      addTearDown(tester.view.resetDisplayFeatures);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final scenario in [
        (Alignment.topCenter, true),
        (Alignment.bottomCenter, false),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: scenario.$1,
                child: Builder(
                  builder: (sourceContext) => TextButton(
                    onPressed: () => showFoldAwareDialog<void>(
                      context: sourceContext,
                      builder: (_) => const AlertDialog(
                        title: Text('水平铰链弹窗'),
                        content: Text('弹窗必须留在触发入口所在屏区'),
                      ),
                    ),
                    child: const Text('打开水平铰链弹窗'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('打开水平铰链弹窗'));
        await tester.pumpAndSettle();

        final dialog = tester.getRect(find.byType(AlertDialog));
        if (scenario.$2) {
          expect(dialog.top, greaterThanOrEqualTo(0));
          expect(dialog.bottom, lessThanOrEqualTo(368));
        } else {
          expect(dialog.top, greaterThanOrEqualTo(392));
          expect(dialog.bottom, lessThanOrEqualTo(760));
        }
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.byType(AlertDialog))).pop();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('fold-aware dialog receives live keyboard viewInsets', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(402, 790);
    tester.view.viewInsets = const FakeViewPadding();
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (sourceContext) => Center(
              child: TextButton(
                onPressed: () => showFoldAwareDialog<void>(
                  context: sourceContext,
                  builder: (_) => Builder(
                    builder: (dialogContext) => SizedBox(
                      width: 240,
                      height: 120,
                      child: Center(
                        child: Text(
                          'IME:${MediaQuery.viewInsetsOf(dialogContext).bottom}',
                          key: const ValueKey('fold-dialog-ime-inset'),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('打开键盘适配弹窗'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开键盘适配弹窗'));
    await tester.pumpAndSettle();
    expect(find.text('IME:0.0'), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('IME:280.0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown fold posture does not split a full-width dialog', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 900);
    tester.view.displayFeatures = [
      DisplayFeature(
        bounds: const Rect.fromLTWH(400, 0, 0, 900),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.unknown,
      ),
    ];
    addTearDown(tester.view.resetDisplayFeatures);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_foldableApp());
    await tester.tap(find.byKey(const ValueKey('open-dialog')));
    await tester.pumpAndSettle();

    final dialog = tester.getRect(find.byType(AlertDialog));
    expect(dialog.left, lessThan(400));
    expect(dialog.right, lessThanOrEqualTo(800));
  });

  testWidgets(
    'full-page route stays on the left physical panel when opened there',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 900);
      tester.view.displayFeatures = [
        DisplayFeature(
          bounds: const Rect.fromLTWH(388, 0, 24, 900),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureHalfOpened,
        ),
      ];
      addTearDown(tester.view.resetDisplayFeatures);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 388,
                  child: Builder(
                    builder: (sourceContext) => Center(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(sourceContext).push<void>(
                            FoldAwareMaterialPageRoute<void>(
                              sourceContext: sourceContext,
                              builder: (_) => Scaffold(
                                body: SizedBox.expand(
                                  key: const ValueKey('left-route-content'),
                                ),
                              ),
                            ),
                          );
                        },
                        child: const Text('打开左侧页面'),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开左侧页面'));
      await tester.pumpAndSettle();

      final page = tester.getRect(
        find.byKey(const ValueKey('left-route-content')),
      );
      expect(page.left, 0);
      expect(page.right, 388);
      expect(page.width, 388);
    },
  );

  testWidgets(
    'full-page route opened from a Scaffold body keeps status-bar inset',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 900);
      tester.view.padding = const FakeViewPadding(top: 44);
      tester.view.viewPadding = const FakeViewPadding(top: 44);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      EdgeInsets? routePadding;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(title: const Text('首页')),
            body: Builder(
              builder: (sourceContext) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(sourceContext).push<void>(
                      FoldAwareMaterialPageRoute<void>(
                        sourceContext: sourceContext,
                        builder: (_) => Builder(
                          builder: (routeContext) {
                            routePadding = MediaQuery.paddingOf(routeContext);
                            return Scaffold(
                              appBar: AppBar(title: const Text('详情')),
                              body: const SizedBox.expand(),
                            );
                          },
                        ),
                      ),
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();

      expect(routePadding?.top, 44);
      final titleRect = tester.getRect(find.text('详情'));
      expect(titleRect.top, greaterThanOrEqualTo(44));
    },
  );

  testWidgets(
    'fold-aware dialog opened from a Scaffold body keeps status-bar inset',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 900);
      tester.view.padding = const FakeViewPadding(top: 44);
      tester.view.viewPadding = const FakeViewPadding(top: 44);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(title: const Text('首页')),
            body: Builder(
              builder: (sourceContext) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showFoldAwareDialog<void>(
                      context: sourceContext,
                      builder: (_) => const SizedBox.expand(
                        key: ValueKey('dialog-inset-content'),
                      ),
                    );
                  },
                  child: const Text('打开弹窗'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开弹窗'));
      await tester.pumpAndSettle();

      final dialogRect = tester.getRect(
        find.byKey(const ValueKey('dialog-inset-content')),
      );
      expect(dialogRect.top, greaterThanOrEqualTo(44));
    },
  );

  testWidgets('太阳病 and 桂枝汤 detail pages keep app bar below status bar', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    tester.view.padding = const FakeViewPadding(top: 44);
    tester.view.viewPadding = const FakeViewPadding(top: 44);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final title in const ['太阳病', '桂枝汤']) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('app-$title'),
          theme: ThemeData(extensions: [AppColors.light]),
          home: Builder(
            builder: (sourceContext) => Scaffold(
              appBar: AppBar(title: const Text('经典')),
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(sourceContext).push<void>(
                      FoldAwareMaterialPageRoute<void>(
                        sourceContext: sourceContext,
                        builder: (_) => MarkdownDocScreen(
                          title: title,
                          content: '# $title\n\n太阳之为病，脉浮，头项强痛而恶寒。\n\n桂枝汤主之。',
                        ),
                      ),
                    );
                  },
                  child: Text('打开$title'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开$title'));
      await tester.pumpAndSettle();

      final appBarTitle = find.descendant(
        of: find.byType(AppBar),
        matching: find.text(title),
      );
      expect(appBarTitle, findsOneWidget);
      expect(tester.getRect(appBarTitle).top, greaterThanOrEqualTo(44));
    }
  });
}
