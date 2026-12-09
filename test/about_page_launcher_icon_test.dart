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

  testWidgets('About page displays the actual launcher icon asset',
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
  });
}
