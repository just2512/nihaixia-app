import 'package:flutter/material.dart';
import 'package:nihaisha_app/screens/solar_term_section_screen.dart';
import 'package:nihaisha_app/services/solar_term_service.dart';
import 'package:nihaisha_app/utils/fold_aware_routes.dart';

/// 知识库页顶部「节气养生」入口卡。
///
/// 展示当前节气与距下一节气倒计时作为引导，点击进入独立节气板块
/// [SolarTermSectionScreen]。已移除旧版「本草推荐」联动内容。
class SolarTermCard extends StatelessWidget {
  const SolarTermCard({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final info = getCurrentSolarTerm();
    final approxDate = info.currentTerm.isEmpty
        ? ''
        : getTermApproxDate(info.currentTerm);
    final title = info.currentTerm.isEmpty
        ? '节气养生'
        : '当前节气 · ${info.currentTerm}';
    final metaStyle = TextStyle(
      fontSize: 12,
      color: cs.onSurfaceVariant,
    );
    final secondaryStyle = TextStyle(
      fontSize: 11,
      color: cs.onSurfaceVariant,
    );
    const description = '24 节气健康知识 · 倪师节气养生解析';

    final titleWidget = Text(
      title,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.bold,
        color: cs.primary,
      ),
    );
    final daysLeft = info.daysLeft > 0
        ? Text('距${info.nextTerm} ${info.daysLeft} 天', style: metaStyle)
        : null;
    final approxWidget = approxDate.isEmpty
        ? null
        : Text(
            '约 $approxDate · 太阳黄经 ${getTermSolarLongitude(info.currentTerm)}°',
            style: secondaryStyle,
          );

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          FoldAwareMaterialPageRoute(
            sourceContext: context,
            builder: (_) => const SolarTermSectionScreen(),
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: cs.primary, width: 4)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Wide screens keep every line of information in one compact
              // row; narrow screens use compact stacked lines. No fixed height
              // is imposed, so large system font scales wrap instead of clipping.
              final isWide = constraints.maxWidth >= 560;
              final content = isWide
                  ? Wrap(
                      spacing: 12,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        titleWidget,
                        ?daysLeft,
                        ?approxWidget,
                        Text(description, style: metaStyle),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            titleWidget,
                            ?daysLeft,
                          ],
                        ),
                        if (approxWidget != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: approxWidget,
                          ),
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(description, style: metaStyle),
                        ),
                      ],
                    );
              return Row(
                children: [
                  Icon(Icons.spa_outlined, color: cs.primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: content),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
