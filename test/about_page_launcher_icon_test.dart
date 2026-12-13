import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/main.dart' show buildAppTheme;
import 'package:nihaisha_app/screens/app_dialogs.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: '研纪',
      packageName: 'com.just2512.nihaisha',
      version: '2.0.0',
      buildNumber: '8048',
      buildSignature: '',
      installerStore: '',
    );
  });

  testWidgets('About page displays the standalone transparent brand mark',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showAboutPage(context),
              child: const Text('Open about'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open about'));
    await tester.pumpAndSettle();

    final icon = tester.widget<Image>(find.byType(Image).first);
    expect(icon.image, isA<AssetImage>());
    expect(
      (icon.image as AssetImage).assetName,
      'assets/images/yanji_logo_transparent.png',
    );
  });

  test('About logo PNG has a transparent canvas and preserves the brand mark',
      () async {
    final bytes = File('assets/images/yanji_logo_transparent.png').readAsBytesSync();
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(data, isNotNull);
        final rgba = data!.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final width = frame.image.width;
        final height = frame.image.height;
        int alphaAt(int x, int y) => rgba[(y * width + x) * 4 + 3];

        expect(alphaAt(0, 0), 0);
        expect(alphaAt(width - 1, 0), 0);
        expect(alphaAt(0, height - 1), 0);
        expect(alphaAt(width - 1, height - 1), 0);

        var hasBrandRed = false;
        for (var i = 0; i < rgba.length; i += 4) {
          if (rgba[i + 3] > 240 &&
              rgba[i] > rgba[i + 1] + 80 &&
              rgba[i] > rgba[i + 2] + 80) {
            hasBrandRed = true;
            break;
          }
        }
        expect(hasBrandRed, isTrue);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  });
}
