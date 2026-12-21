import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/theme/app_colors.dart';
import 'package:nihaisha_app/widgets/adaptive_home_navigation.dart';

Future<ui.Image> _decode(String path) async {
  final bytes = File(path).readAsBytesSync();
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    return frame.image;
  } finally {
    codec.dispose();
  }
}

Future<List<int>> _rgba(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes).toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const destinations = [
    AppNavigationDestination(
      icon: Icon(Icons.chat_bubble_outline),
      selectedIcon: Icon(Icons.chat),
      label: 'AI',
    ),
    AppNavigationDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings),
      label: '设置',
    ),
  ];

  Widget navigation({required Brightness brightness}) {
    return MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        colorScheme: AppColors.colorSchemeFor(brightness),
        extensions: brightness == Brightness.dark
            ? [AppColors.dark]
            : [AppColors.light],
        useMaterial3: true,
      ),
      home: AdaptiveHomeNavigation(
        currentIndex: 0,
        onDestinationSelected: (_) {},
        destinations: destinations,
        screens: const [Text('screen-0'), Text('screen-1')],
      ),
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets('侧栏使用官方品牌标记而非占位图标 ($brightness)', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 820);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(navigation(brightness: brightness));
      await tester.pumpAndSettle();

      final railFinder = find.byType(NavigationRail);
      expect(railFinder, findsOneWidget);
      final logo = find.descendant(
        of: railFinder,
        matching: find.byType(Image),
      );
      expect(logo, findsOneWidget);
      final image = tester.widget<Image>(logo);
      expect(image.image, isA<AssetImage>());
      expect(
        (image.image as AssetImage).assetName,
        'assets/images/brand_mark.png',
      );
      expect(
        find.descendant(
          of: railFinder,
          matching: find.byIcon(Icons.spa_outlined),
        ),
        findsNothing,
        reason: '侧栏不能再使用 Icons.spa_outlined 占位 Logo',
      );
      // The sidebar logo tile matches the launcher background so the red mark
      // stays visible in both light and dark themes.
      final tile = tester.widget<Container>(
        find.ancestor(of: logo, matching: find.byType(Container)).first,
      );
      final decoration = tile.decoration! as BoxDecoration;
      expect(decoration.color, const Color(0xFFEBECEE));
      expect(tester.takeException(), isNull);
    });
  }

  test('Android 启动图标、启动页与 Web 图标均复用同一官方品牌素材', () async {
    final brandBytes = File('assets/images/brand_mark.png').readAsBytesSync();
    expect(brandBytes, isNotEmpty);

    // Android launcher bitmaps are the official mark on the official tile.
    final launcher192 = await _decode(
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
    );
    final launcherRgba = await _rgba(launcher192);
    expect(launcher192.width, 192);
    expect(launcher192.height, 192);
    // Corner is the official background tile; mark contains brand red.
    expect(launcherRgba.sublist(0, 4), [235, 236, 238, 255]);
    var redPixels = 0;
    for (var i = 0; i < launcherRgba.length; i += 4) {
      if (launcherRgba[i] == 215 &&
          launcherRgba[i + 1] == 16 &&
          launcherRgba[i + 2] == 25) {
        redPixels++;
      }
    }
    expect(redPixels, greaterThan(3000));

    for (final density in const [
      'mdpi',
      'hdpi',
      'xhdpi',
      'xxhdpi',
      'xxxhdpi',
    ]) {
      final file = File(
        'android/app/src/main/res/mipmap-$density/ic_launcher.png',
      );
      expect(file.existsSync(), isTrue, reason: '缺少 launcher 图标 $density');
      expect(file.lengthSync(), greaterThan(100));
    }
    for (final name in const ['ic_launcher.xml', 'ic_launcher_round.xml']) {
      final adaptive = File(
        'android/app/src/main/res/mipmap-anydpi-v26/$name',
      ).readAsStringSync();
      expect(adaptive, contains('@color/ic_launcher_background'));
      expect(adaptive, contains('@drawable/ic_launcher_foreground'));
      expect(
        File('android/app/src/main/res/mipmap-anydpi/$name')
            .readAsStringSync(),
        contains('#D71019'),
      );
    }
    expect(
      File('android/app/src/main/res/drawable/ic_launcher_foreground.xml')
          .readAsStringSync(),
      allOf(contains('#D71019'), isNot(contains('#EBECEE'))),
    );
    expect(
      File('android/app/src/main/res/values/ic_launcher_background.xml')
          .readAsStringSync(),
      contains('#EBECEE'),
    );

    // Launch screen reuses the exact official true-alpha mark bytes.
    final launchMark =
        File('android/app/src/main/res/drawable-xxxhdpi/launch_brand_mark.png')
            .readAsBytesSync();
    expect(launchMark, orderedEquals(brandBytes));
    for (final path in const [
      'android/app/src/main/res/drawable/launch_background.xml',
      'android/app/src/main/res/drawable-v21/launch_background.xml',
    ]) {
      expect(
        File(path).readAsStringSync(),
        contains('@drawable/launch_brand_mark'),
      );
    }

    // Web icons are no longer the default Flutter blue placeholder; they use
    // the same official launcher tile / brand mark.
    final web192 = await _rgba(
      await _decode('web/icons/Icon-192.png'),
    );
    expect(web192, orderedEquals(launcherRgba));
    final maskable192 = await _rgba(
      await _decode('web/icons/Icon-maskable-192.png'),
    );
    expect(maskable192, orderedEquals(launcherRgba));
    for (final path in const [
      'web/icons/Icon-512.png',
      'web/icons/Icon-maskable-512.png',
    ]) {
      final image = await _decode(path);
      expect(image.width, 512);
      expect(image.height, 512);
      final rgba = await _rgba(image);
      expect(rgba.sublist(0, 4), [235, 236, 238, 255]);
      var hasRed = false;
      for (var i = 0; i < rgba.length; i += 4) {
        if (rgba[i] > rgba[i + 1] + 80 && rgba[i] > rgba[i + 2] + 80) {
          hasRed = true;
          break;
        }
      }
      expect(hasRed, isTrue, reason: '$path 缺少官方红色品牌标记');
    }
    final favicon = await _decode('web/favicon.png');
    expect(favicon.width, 16);
    expect(favicon.height, 16);

    // Source audits: sidebar and about entry both point at the official asset.
    final sidebar = File('lib/widgets/adaptive_home_navigation.dart')
        .readAsStringSync();
    expect(sidebar, contains("'assets/images/brand_mark.png'"));
    expect(sidebar, isNot(contains('Icons.spa_outlined')));
    expect(
      File('lib/screens/app_dialogs.dart').readAsStringSync(),
      contains("'assets/images/brand_mark.png'"),
    );
  });
}
