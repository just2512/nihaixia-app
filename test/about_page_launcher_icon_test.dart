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
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
    );
    expect(find.byType(ColorFiltered), findsOneWidget);
  });

  test('About logo color filter removes the cold-white canvas', () async {
    final bytes = File(
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
    ).readAsBytesSync();
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      try {
        final sourceData = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(sourceData, isNotNull);
        final source = sourceData!.buffer.asUint8List(
          sourceData.offsetInBytes,
          sourceData.lengthInBytes,
        );
        final width = frame.image.width;
        final height = frame.image.height;
        int offsetAt(int x, int y) => (y * width + x) * 4;
        final topLeft = offsetAt(0, 0);
        expect(source[topLeft + 3], 255);
        expect(source[topLeft + 1], closeTo(236, 1));

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawImage(
          frame.image,
          Offset.zero,
          Paint()
            ..colorFilter = const ColorFilter.matrix(
              aboutLogoBackgroundRemovalMatrix,
            ),
        );
        final picture = recorder.endRecording();
        try {
          final filtered = await picture.toImage(width, height);
          try {
            final filteredData = await filtered.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            expect(filteredData, isNotNull);
            final rgba = filteredData!.buffer.asUint8List(
              filteredData.offsetInBytes,
              filteredData.lengthInBytes,
            );
            int alphaAt(int x, int y) => rgba[offsetAt(x, y) + 3];

            expect(alphaAt(0, 0), 0);
            expect(alphaAt(width - 1, 0), 0);
            expect(alphaAt(0, height - 1), 0);
            expect(alphaAt(width - 1, height - 1), 0);

            var hasOpaqueBrandRed = false;
            for (var i = 0; i < rgba.length; i += 4) {
              if (rgba[i + 3] > 240 &&
                  rgba[i] > rgba[i + 1] + 80 &&
                  rgba[i] > rgba[i + 2] + 80) {
                hasOpaqueBrandRed = true;
                break;
              }
            }
            expect(hasOpaqueBrandRed, isTrue);
          } finally {
            filtered.dispose();
          }
        } finally {
          picture.dispose();
        }
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  });
}
