import 'package:flutter/material.dart';
import '../utils/fold_aware_routes.dart';
import 'dosage_converter_screen.dart';
import 'ziwuliuzhu_screen.dart';
import 'yunqi_screen.dart';
import 'diagnosis_history_screen.dart';
import 'ziwei_chart_screen.dart';
import 'yijing_screen.dart';
import 'bazi_paipan_screen.dart';
import 'critical_illness_list_screen.dart';
import 'medical_case_library_screen.dart';
import 'guji_library_screen.dart';
import 'daily_almanac_screen.dart';
import 'yuxiaji_omen_screen.dart';
import 'dream_screen.dart';
import 'guansha_screen.dart';
import 'saved_charts_screen.dart';
import 'solar_term_section_screen.dart';
import 'symptom_check_screen.dart';
import 'chenggu_bone_screen.dart';
import 'shousheng_debt_screen.dart';
import 'huangdi_siji_screen.dart';
import 'sanshan_lingqian_screen.dart';
import 'xiaoliuren_screen.dart';
import 'meihua_screen.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/zone_section.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('实用工具')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: [
          ZoneSection(
            zone: Zone.tcm,
            title: '中医区',
            icon: Icons.local_hospital,
            children: [
              _ToolCard(
                icon: Icons.straighten,
                title: '经方剂量换算器',
                subtitle: '古代度量衡（两/升/铢）→ 现代克数',
                color: colorScheme.primary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const DosageConverterScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.trending_up,
                title: '诊断历史趋势',
                subtitle: '六经传变可视化、健康变化追踪',
                color: colorScheme.error,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const DiagnosisHistoryScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.access_time,
                title: '中医时辰开穴综合计算器',
                subtitle: '纳子 / 纳甲 / 灵龟 / 飞腾四法开穴',
                color: colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const ZiWuLiuZhuScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.grain,
                title: '五运六气推算',
                subtitle: '岁运 / 司天在泉 / 客气六步 / 客主加临',
                color: colorScheme.secondary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const YunQiScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.medical_information,
                title: '闭门课 · 重症临床',
                subtitle: '血癌/红斑狼疮/脑瘤/肾衰竭/乳癌/肝癌 · 倪师重症思路',
                color: context.colors.danger,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, 
                    builder: (_) => const CriticalIllnessListScreen(),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.history_edu,
                title: '倪师医案库（1256 例）',
                subtitle: '全量结构化医案 · 按诊断/方剂/结果检索',
                color: context.colors.info,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, 
                    builder: (_) => const MedicalCaseLibraryScreen(),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.auto_stories_outlined,
                title: '古籍原文',
                subtitle: '灵枢 / 针灸大成 · 原文全文阅读',
                color: Theme.of(context).colorScheme.secondary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const GujiLibraryScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.spa_outlined,
                title: '节气养生',
                subtitle: '24 节气健康知识 · 倪师节气解析',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const SolarTermSectionScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.checklist_rtl,
                title: '症状自查（一页勾选）',
                subtitle: '寒热总纲 + 十问一页勾选 · 本地规则引擎辨证',
                color: colorScheme.primary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const SymptomCheckScreen()),
                ),
              ),
            ],
          ),
          ZoneSection(
            zone: Zone.metaphysics,
            title: '玄学区',
            icon: Icons.auto_awesome,
            children: [
              _ToolCard(
                icon: Icons.auto_awesome,
                title: '紫微斗数排盘',
                subtitle: '民俗文化参考 · 十二宫 / 四化 / 大限',
                color: colorScheme.secondary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const ZiweiChartScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.view_column_outlined,
                title: '八字排盘',
                subtitle: '四柱 + 十神 + 旬空 + 刑冲合害 + 长生十二神 · 民俗参考',
                color: colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const BaZiPaipanScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.change_history,
                title: '易经六十四卦',
                subtitle: '时间/数字/手动起卦 · 卦辞爻辞 · 倪师人间道',
                color: context.colors.meridianJueyin,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const YiJingScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.calendar_month_outlined,
                title: '每日黄历',
                subtitle: '建除/彭祖百忌/冲煞/宜忌 · 民俗文化参考',
                color: context.colors.success,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const DailyAlmanacScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.auto_awesome,
                title: '玉匣灵兆',
                subtitle: '面热/眼跳/耳鸣/心惊 · 十二时辰兆占 · 民俗文化参考',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const YuxiajiOmenScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.nightlight_round,
                title: '周公解梦',
                subtitle: '搜梦境查吉凶 · 民俗文化参考',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const DreamScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.child_care,
                title: '小儿关煞',
                subtitle: '生辰测关煞 · 民俗文化参考',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const GuanshaScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.auto_awesome_mosaic,
                title: '三山国王灵签',
                subtitle: '祖庙 92 签 · 求签/签谱 · 民俗文化参考',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const SanshanLingqianScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.timelapse,
                title: '小六壬',
                subtitle: '时间起课 · 六宫顺数 · 民俗文化参考',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const XiaoliurenScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.filter_vintage,
                title: '梅花易数',
                subtitle: '时间/数字/随机起卦 · 体用生克 · 民俗文化参考',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const MeihuaScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.scale_outlined,
                title: '袁天罡称骨算命',
                subtitle: '生辰骨重 · 称骨歌诀 · 民俗文化参考',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const ChengguBoneScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.account_balance_outlined,
                title: '受生债查询',
                subtitle: '禄库受生经 · 五斗金章受生经 · 民俗文化参考',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const ShoushengDebtScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.accessibility_new,
                title: '轩辕黄帝四季歌',
                subtitle: '出生季节·时辰定黄帝部位 · 民俗文化参考',
                color: Theme.of(context).colorScheme.tertiary,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const HuangdiSijiScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ToolCard(
                icon: Icons.bookmark_add_outlined,
                title: '我的命盘库',
                subtitle: '收藏生辰排盘 · 随时回看命盘',
                color: context.colors.info,
                onTap: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const SavedChartsScreen()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ToolCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 图标底衬色：同色系 14% 浅底，让卡片在分区背景上层次分明。
    final iconBackground = Color.alphaBlend(
      color.withValues(alpha: 0.14),
      scheme.surface,
    );
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, size: 22, color: color),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: AppType.title,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: AppType.caption,
                        height: 1.35,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(Icons.chevron_right, size: 20, color: scheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}
