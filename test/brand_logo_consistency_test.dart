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


typedef _RedBounds = ({double left, double top, double right, double bottom});

Future<_RedBounds> _redBounds(String path) async {
  final image = await _decode(path);
  final rgba = await _rgba(image);
  int? minX;
  int? minY;
  int? maxX;
  int? maxY;
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final offset = (y * image.width + x) * 4;
      final red = rgba[offset];
      final green = rgba[offset + 1];
      final blue = rgba[offset + 2];
      if (red > green + 80 && red > blue + 80) {
        minX = minX == null || x < minX ? x : minX;
        minY = minY == null || y < minY ? y : minY;
        maxX = maxX == null || x > maxX ? x : maxX;
        maxY = maxY == null || y > maxY ? y : maxY;
      }
    }
  }
  expect(minX, isNotNull, reason: '$path 缺少品牌红图形');
  final width = image.width.toDouble();
  final height = image.height.toDouble();
  return (
    left: minX! / width,
    top: minY! / height,
    right: (maxX! + 1) / width,
    bottom: (maxY! + 1) / height,
  );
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

  test('品牌图形唯一权威来源：SVG 与 Android 矢量路径一致，应用只引用 brand_mark.png', () async {
    final svg = File('docs/images/logo.svg').readAsStringSync();
    final svgPaths = RegExp(r'<path d="([^"]+)"')
        .allMatches(svg)
        .map((match) => match.group(1)!)
        .toList();
    expect(svgPaths.length, 2, reason: '权威 SVG 必须只有两条开卷轮廓路径');

    // Adaptive 前景与 API 24–25 回退矢量必须逐字复用 SVG 轮廓，不得另画近似图标。
    for (final path in const [
      'android/app/src/main/res/drawable/ic_launcher_foreground.xml',
      'android/app/src/main/res/mipmap-anydpi/ic_launcher.xml',
      'android/app/src/main/res/mipmap-anydpi/ic_launcher_round.xml',
    ]) {
      final source = File(path).readAsStringSync();
      final vectorPaths = RegExp(
        r'android:fillColor="#D71019"[^>]*android:pathData="([^"]+)"',
      )
          .allMatches(source)
          .map((match) => match.group(1)!)
          .toList();
      expect(
        vectorPaths,
        orderedEquals(svgPaths),
        reason: '$path 必须与权威 SVG 路径完全一致',
      );
    }

    // 资源唯一性：assets/images 下只允许一个品牌标记位图。
    final brandImageFiles = Directory('assets/images')
        .listSync()
        .whereType<File>()
        .map((file) => file.uri.pathSegments.last)
        .where(
          (name) => RegExp(
            r'brand|logo|icon',
            caseSensitive: false,
          ).hasMatch(name),
        )
        .toList()
      ..sort();
    expect(brandImageFiles, ['brand_mark.png']);

    // 引用一致性：lib 中出现的品牌类图片资产只能是 brand_mark.png。
    final brandRefs = <String>{};
    final assetPattern = RegExp(r"'assets/images/([^']+)'");
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      for (final match in assetPattern.allMatches(source)) {
        final name = match.group(1)!;
        if (RegExp(
          r'brand|logo|icon',
          caseSensitive: false,
        ).hasMatch(name)) {
          brandRefs.add('assets/images/$name');
        }
      }
    }
    expect(brandRefs, {'assets/images/brand_mark.png'});

    // Launcher 各密度与 Web 512 图标必须是同一图形按比例缩放（归一化包围盒一致）。
    final reference = await _redBounds(
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
    );
    const densitySizes = <String, int>{
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final entry in densitySizes.entries) {
      final path =
          'android/app/src/main/res/mipmap-${entry.key}/ic_launcher.png';
      final image = await _decode(path);
      expect(image.width, entry.value, reason: '$path 尺寸');
      expect(image.height, entry.value, reason: '$path 尺寸');
      final bounds = await _redBounds(path);
      expect(bounds.left, closeTo(reference.left, 0.03), reason: path);
      expect(bounds.top, closeTo(reference.top, 0.03), reason: path);
      expect(bounds.right, closeTo(reference.right, 0.03), reason: path);
      expect(bounds.bottom, closeTo(reference.bottom, 0.03), reason: path);
    }
    for (final path in const [
      'web/icons/Icon-512.png',
      'web/icons/Icon-maskable-512.png',
    ]) {
      final bounds = await _redBounds(path);
      expect(bounds.left, closeTo(reference.left, 0.03), reason: path);
      expect(bounds.top, closeTo(reference.top, 0.03), reason: path);
      expect(bounds.right, closeTo(reference.right, 0.03), reason: path);
      expect(bounds.bottom, closeTo(reference.bottom, 0.03), reason: path);
    }
  });
}
