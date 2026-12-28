import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/widgets/adaptive_home_navigation.dart';

const _destinations = [
  AppNavigationDestination(
    icon: Icon(Icons.fact_check_outlined),
    selectedIcon: Icon(Icons.fact_check),
    label: '问诊',
  ),
  AppNavigationDestination(
    icon: Icon(Icons.library_books_outlined),
    selectedIcon: Icon(Icons.library_books),
    label: '知识',
  ),
  AppNavigationDestination(
    icon: Icon(Icons.build_outlined),
    selectedIcon: Icon(Icons.build),
    label: '工具',
  ),
  AppNavigationDestination(
    icon: Icon(Icons.bookmark_border),
    selectedIcon: Icon(Icons.bookmark),
    label: '收藏',
  ),
  AppNavigationDestination(
    icon: Icon(Icons.settings_outlined),
    selectedIcon: Icon(Icons.settings),
    label: '设置',
  ),
];

List<Widget> _screens() => List.generate(
      _destinations.length,
      (index) => Scaffold(
        body: Center(child: Text('内容页 $index')),
      ),
    );

class _CounterScreen extends StatefulWidget {
  const _CounterScreen();

  @override
  State<_CounterScreen> createState() => _CounterScreenState();
}

class _CounterScreenState extends State<_CounterScreen> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('计数：$_count'),
            ElevatedButton(
              onPressed: () => setState(() => _count++),
              child: const Text('增加'),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeyboardAwareSettingsScreen extends StatelessWidget {
  const _KeyboardAwareSettingsScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          key: const ValueKey('settings-keyboard-viewport'),
          height: constraints.maxHeight,
          child: const Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: TextField(
                decoration: InputDecoration(labelText: '授权令牌'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void main() {
  testWidgets(
    'Find N2 outer and inner window widths switch navigation without losing tab state',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 790);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var selectedIndex = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => AdaptiveHomeNavigation(
              currentIndex: selectedIndex,
              onDestinationSelected: (index) {
                setState(() => selectedIndex = index);
              },
              destinations: _destinations,
              screens: _screens(),
            ),
          ),
        ),
      );

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);

      await tester.tap(find.text('工具'));
      await tester.pumpAndSettle();
      expect(selectedIndex, 2);
      expect(find.text('内容页 2'), findsOneWidget);

      // Approximate logical window dimensions derived from OPPO's published
      // panel PPI/resolution. Runtime layout always uses actual window width.
      tester.view.physicalSize = const Size(775, 829);
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(
        tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
        2,
      );
      expect(find.text('内容页 2'), findsOneWidget);
    },
  );

  testWidgets('wide windows use the extended rail', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdaptiveHomeNavigation(
          currentIndex: 0,
          onDestinationSelected: (_) {},
          destinations: _destinations,
          screens: _screens(),
        ),
      ),
    );

    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isTrue);
  });

  testWidgets('half-open physical hinge keeps content on one safe panel', (tester) async {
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
        home: AdaptiveHomeNavigation(
          currentIndex: 1,
          onDestinationSelected: (_) {},
          destinations: _destinations,
          screens: _screens(),
        ),
      ),
    );

    final content = tester.getRect(find.byType(IndexedStack));
    expect(content.width, 388);
    expect(content.right, lessThanOrEqualTo(388));
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('内容页 1'), findsOneWidget);
  });

  testWidgets(
    'horizontal half-open hinge keeps root navigation and active tab within one panel',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 760);
      addTearDown(tester.view.resetDisplayFeatures);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final scenarios = [
        (
          DisplayFeatureType.hinge,
          const Rect.fromLTWH(0, 368, 1000, 24),
        ),
        (
          DisplayFeatureType.fold,
          const Rect.fromLTWH(0, 380, 1000, 0),
        ),
      ];

      for (final scenario in scenarios) {
        tester.view.displayFeatures = [
          DisplayFeature(
            bounds: scenario.$2,
            type: scenario.$1,
            state: DisplayFeatureState.postureHalfOpened,
          ),
        ];
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(
              'horizontal-root-${scenario.$1.name}-${scenario.$2.height}',
            ),
            home: AdaptiveHomeNavigation(
              currentIndex: 1,
              onDestinationSelected: (_) {},
              destinations: _destinations,
              screens: _screens(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
        final content = tester.getRect(find.byType(IndexedStack));
        final navigation = tester.getRect(find.byType(NavigationBar));
        final topPanel = content.bottom <= scenario.$2.top &&
            navigation.bottom <= scenario.$2.top;
        final bottomPanel = content.top >= scenario.$2.bottom &&
            navigation.top >= scenario.$2.bottom;
        expect(
          topPanel || bottomPanel,
          isTrue,
          reason:
              'root content and navigation must stay in one panel for ${scenario.$1}',
        );
        expect(find.text('内容页 1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('flat unfolded inner display uses the full width instead of splitting at the crease', (tester) async {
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
        home: AdaptiveHomeNavigation(
          currentIndex: 0,
          onDestinationSelected: (_) {},
          destinations: _destinations,
          screens: _screens(),
        ),
      ),
    );

    final rail = tester.getRect(find.byType(NavigationRail));
    final content = tester.getRect(find.byType(IndexedStack));
    expect(rail.left, 0);
    expect(content.left, rail.right);
    expect(content.right, 800);
    expect(content.width, greaterThan(700));
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('fully unfolded physical hinge keeps the tab content across the full inner display', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 900);
    tester.view.displayFeatures = [
      DisplayFeature(
        bounds: const Rect.fromLTWH(388, 0, 24, 900),
        type: DisplayFeatureType.hinge,
        state: DisplayFeatureState.postureFlat,
      ),
    ];
    addTearDown(tester.view.resetDisplayFeatures);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdaptiveHomeNavigation(
          currentIndex: 0,
          onDestinationSelected: (_) {},
          destinations: _destinations,
          screens: _screens(),
        ),
      ),
    );

    final rail = tester.getRect(find.byType(NavigationRail));
    final content = tester.getRect(find.byType(IndexedStack));
    expect(rail.left, 0);
    expect(content.left, rail.right);
    expect(content.right, 800);
    expect(content.width, greaterThan(700));
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('内容页 0'), findsOneWidget);
  });

  testWidgets('half-open zero-width fold keeps content on one safe panel', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 900);
    tester.view.displayFeatures = [
      DisplayFeature(
        bounds: const Rect.fromLTWH(400, 0, 0, 900),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureHalfOpened,
      ),
    ];
    addTearDown(tester.view.resetDisplayFeatures);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdaptiveHomeNavigation(
          currentIndex: 0,
          onDestinationSelected: (_) {},
          destinations: _destinations,
          screens: _screens(),
        ),
      ),
    );

    final content = tester.getRect(find.byType(IndexedStack));
    expect(content.width, greaterThan(350));
    expect(content.right, lessThanOrEqualTo(400));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('narrow half-open windows keep the active page within one panel', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(560, 900);
    tester.view.displayFeatures = [
      DisplayFeature(
        bounds: const Rect.fromLTWH(270, 0, 20, 900),
        type: DisplayFeatureType.hinge,
        state: DisplayFeatureState.postureHalfOpened,
      ),
    ];
    addTearDown(tester.view.resetDisplayFeatures);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdaptiveHomeNavigation(
          currentIndex: 2,
          onDestinationSelected: (_) {},
          destinations: _destinations,
          screens: _screens(),
        ),
      ),
    );

    final content = tester.getRect(find.byType(IndexedStack));
    expect(content.width, 270);
    expect(content.right, lessThanOrEqualTo(270));
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('内容页 2'), findsOneWidget);
  });

  testWidgets('unknown fold posture keeps the unfolded inner display available', (tester) async {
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

    await tester.pumpWidget(
      MaterialApp(
        home: AdaptiveHomeNavigation(
          currentIndex: 0,
          onDestinationSelected: (_) {},
          destinations: _destinations,
          screens: _screens(),
        ),
      ),
    );

    final rail = tester.getRect(find.byType(NavigationRail));
    final content = tester.getRect(find.byType(IndexedStack));
    expect(rail.left, 0);
    expect(content.left, rail.right);
    expect(content.right, 800);
    expect(content.width, greaterThan(700));
    expect(find.text('内容页 0'), findsOneWidget);
  });

  testWidgets('preserves a tab state across outer-inner-outer layout changes', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(402, 790);
    tester.view.displayFeatures = [];
    addTearDown(tester.view.resetDisplayFeatures);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdaptiveHomeNavigation(
          currentIndex: 0,
          onDestinationSelected: (_) {},
          destinations: _destinations,
          screens: [
            const _CounterScreen(),
            ..._screens().skip(1),
          ],
        ),
      ),
    );

    await tester.tap(find.text('增加'));
    await tester.pumpAndSettle();
    expect(find.text('计数：1'), findsOneWidget);

    tester.view.physicalSize = const Size(800, 900);
    tester.view.displayFeatures = [
      DisplayFeature(
        bounds: const Rect.fromLTWH(388, 0, 24, 900),
        type: DisplayFeatureType.hinge,
        state: DisplayFeatureState.postureHalfOpened,
      ),
    ];
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('计数：1'), findsOneWidget);

    tester.view.physicalSize = const Size(402, 790);
    tester.view.displayFeatures = [];
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('计数：1'), findsOneWidget);
  });
  testWidgets(
    'compact inner navigation avoids vertical labels at 200% text scale',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(775, 829);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: AdaptiveHomeNavigation(
            currentIndex: 0,
            onDestinationSelected: (_) {},
            destinations: _destinations,
            screens: _screens(),
          ),
        ),
      );

      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.labelType, NavigationRailLabelType.none);
      final content = tester.getRect(find.byType(IndexedStack));
      expect(content.width, greaterThan(650));
      expect(content.right, 775);
      expect(tester.takeException(), isNull);
    },
  );


  testWidgets(
    'collapsed navigation handle shadow follows the active color scheme',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(775, 829);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const expectedShadow = Color(0xFF31463B);
      final colorScheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF43594D),
        brightness: Brightness.dark,
      ).copyWith(shadow: expectedShadow);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: colorScheme, useMaterial3: true),
          home: AdaptiveHomeNavigation(
            currentIndex: 0,
            onDestinationSelected: (_) {},
            destinations: _destinations,
            screens: _screens(),
          ),
        ),
      );

      await tester.tap(find.byTooltip('收起菜单栏'));
      await tester.pumpAndSettle();

      final expandButton = find.byTooltip('展开菜单栏');
      expect(expandButton, findsOneWidget);
      final handle = tester.widget<Container>(
        find.ancestor(
          of: find.byIcon(Icons.chevron_right),
          matching: find.byType(Container),
        ).first,
      );
      final decoration = handle.decoration! as BoxDecoration;
      expect(
        decoration.boxShadow!.single.color,
        expectedShadow.withValues(alpha: 0.25),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'collapsed navigation keeps IME insets for settings token entry',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      // The collapsed handle exists only in the wide NavigationRail layout.
      tester.view.physicalSize = const Size(775, 829);
      tester.view.viewInsets = const FakeViewPadding();
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      final screens = _screens();
      screens[4] = const _KeyboardAwareSettingsScreen();
      await tester.pumpWidget(
        MaterialApp(
          home: AdaptiveHomeNavigation(
            currentIndex: 4,
            onDestinationSelected: (_) {},
            destinations: _destinations,
            screens: screens,
          ),
        ),
      );

      await tester.tap(find.byTooltip('收起菜单栏'));
      await tester.pumpAndSettle();

      final viewport = find.byKey(
        const ValueKey('settings-keyboard-viewport'),
      );
      final before = tester.getSize(viewport).height;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();

      final after = tester.getSize(viewport).height;
      expect(after, lessThan(before));
      expect(find.text('授权令牌'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );



  testWidgets(
    'landscape short window rail scrolls instead of overflowing',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      // Find N2 landscape logical height (~384) is shorter than the
      // NavigationRail intrinsic height with five destinations + logo.
      tester.view.physicalSize = const Size(900, 360);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: AdaptiveHomeNavigation(
            currentIndex: 0,
            onDestinationSelected: (_) {},
            destinations: _destinations,
            screens: _screens(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byTooltip('切换深色模式'), findsOneWidget);
      // With scrollable rail there is no RenderFlex bottom overflow.
      expect(tester.takeException(), isNull);
    },
  );
}
