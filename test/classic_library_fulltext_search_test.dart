// 阅读库列表搜索：按讲稿索引（标题+正文）筛选（上游 ffff7ba4 代码切片）。
// 运行：flutter test test/classic_library_fulltext_search_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/data/classic_lecture_data.dart';
import 'package:nihaisha_app/screens/classic_library_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';

void main() {
  testWidgets('阅读库列表搜索可命中索引正文（不只看篇名）', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: AppColors.colorSchemeFor(Brightness.light),
          extensions: [AppColors.light],
        ),
        home: const ClassicLibraryScreen(
          title: '伤寒论',
          lectures: [
            ClassicLecture(
              seq: 1,
              name: '太阳·结胸痞·一百九十一',
              asset: 'assets/shanghan/clause_181.md',
            ),
            ClassicLecture(
              seq: 2,
              name: '太阳病篇·条文1（总纲）',
              asset: 'assets/shanghan/clause_000.md',
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('太阳·结胸痞'), findsOneWidget);
    expect(find.textContaining('条文1（总纲）'), findsOneWidget);

    // 同步上游宋本统一版后，索引标题改用宋本条号（「一八一、…」），用
    // clause_181 独有的正文词「何缘得」验证列表搜索命中索引正文而非仅篇名。
    await tester.enterText(find.byType(TextField), '何缘得');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();

    expect(find.textContaining('太阳·结胸痞'), findsOneWidget);
    expect(find.textContaining('条文1（总纲）'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
