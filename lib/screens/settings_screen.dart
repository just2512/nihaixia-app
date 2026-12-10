import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:flutter/material.dart';

import '../data/settings_repository.dart';
import '../models/ai_model_config.dart';
import '../services/entitlement_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/text_scale_slider.dart';
import '../widgets/local_ai_data_clear_tile.dart';
import '../widgets/local_ai_backend_settings_tile.dart';
import '../widgets/local_ai_trace_debug_tile.dart';
import '../widgets/license_activation_settings_section.dart';
import 'app_dialogs.dart';
import 'ai_model_settings_screen.dart';
import '../utils/fold_aware_routes.dart';

/// 独立设置页：集中所有「模块级可自定义」设置，并与各排盘页内的开关双向同步。
/// 紫微 / 八字 的「晚子时」「长生十二神口径」读取同一份共享设置，保证全局一致。
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.resizeToAvoidBottomInset = true,
    @visibleForTesting this.aiModelSettingsAsyncExecutor,
  });

  /// Whether this screen's own [Scaffold] should avoid the keyboard inset.
  ///
  /// As the 设置 tab it is embedded under [AdaptiveHomeNavigation]; the outer
  /// Scaffold already handles the inset, and re-resizing here double-applies
  /// it on ColorOS, collapsing the body and letting a white gap cover the
  /// license token field. The standalone route (opened from the chat screen)
  /// keeps the default so its own Scaffold still avoids the keyboard.
  final bool resizeToAvoidBottomInset;

  /// Allows widget tests to control the model editor's asynchronous reads.
  /// Production callers leave this null and use the normal SQLite/Vault path.
  @visibleForTesting
  final AiModelSettingsAsyncExecutor? aiModelSettingsAsyncExecutor;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

enum _AiSettingsRuntime { local, cloud }

class _SettingsScreenState extends State<SettingsScreen> {
  final _settings = SettingsRepository.instance;
  // No runtime panel is active until the user explicitly chooses Local or Cloud.
  _AiSettingsRuntime? _selectedAiRuntime;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final entitlementService = EntitlementServiceScope.maybeOf(context);
    final settingsAndEntitlement = Listenable.merge([
      _settings,
      if (entitlementService != null) entitlementService,
    ]);
    return Scaffold(
      resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
      appBar: AppBar(title: const Text('设置')),
      // 监听共享设置变化，开关即时刷新（无需退出重进）。
      body: AnimatedBuilder(
        animation: settingsAndEntitlement,
        builder: (context, _) {
          final hasAiAccess = entitlementService?.snapshot.status ==
                  EntitlementServiceStatus.active &&
              entitlementService!.snapshot.aiAccess;
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              _sectionTitle('外观'),
              _themeModeTile(),
              _fontScaleTile(),
              _solarTermTile(cs),
              const Divider(height: AppSpacing.xl),
              _sectionTitle('诊断'),
              _genderTile(cs),
              _diagnosticLevelTile(cs),
              _autoCopyTile(cs),
              const Divider(height: AppSpacing.xl),
              _sectionTitle('使用 AI'),
              SwitchListTile(
                secondary: const Icon(Icons.tune_outlined),
                title: const Text('使用 AI'),
                subtitle: Text(_aiAccessSubtitle(entitlementService, hasAiAccess)),
                value: hasAiAccess && _settings.aiEnabled,
                onChanged: (enabled) => _setAiEnabled(enabled, entitlementService),
                contentPadding: EdgeInsets.zero,
              ),
              if (hasAiAccess && _settings.aiEnabled) ...[
                const Divider(height: AppSpacing.xl),
                _sectionTitle('AI 运行方式'),
                SegmentedButton<_AiSettingsRuntime>(
                  emptySelectionAllowed: true,
                  segments: const [
                    ButtonSegment(
                      value: _AiSettingsRuntime.local,
                      icon: Icon(Icons.memory_outlined),
                      label: Text('本地 AI'),
                    ),
                    ButtonSegment(
                      value: _AiSettingsRuntime.cloud,
                      icon: Icon(Icons.cloud_outlined),
                      label: Text('云端 AI'),
                    ),
                  ],
                  selected: _selectedAiRuntime == null
                      ? const <_AiSettingsRuntime>{}
                      : <_AiSettingsRuntime>{_selectedAiRuntime!},
                  onSelectionChanged: (selection) {
                    if (selection.isEmpty) {
                      setState(() => _selectedAiRuntime = null);
                      return;
                    }
                    _selectAiRuntime(selection.single);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _selectedAiRuntime == null
                      ? '请选择本地 AI 或云端 AI，再显示对应的配置入口。'
                      : '这里只切换当前配置面板；各任务实际使用的模型仍由任务模型分配明确决定。',
                ),
                const SizedBox(height: AppSpacing.md),
                if (_selectedAiRuntime == _AiSettingsRuntime.local) ...[
                  _sectionTitle('本地 AI 配置'),
                  const LocalAiBackendSettingsTile(),
                  ListTile(
                    leading: const Icon(Icons.memory_outlined),
                    title: const Text('本地模型与任务选择'),
                    subtitle: const Text('查看本地模型资产并配置各项任务使用的模型'),
                    trailing: const Icon(Icons.chevron_right),
                    contentPadding: EdgeInsets.zero,
                    onTap: () => _openAiModelSettings(AiRuntimeKind.local),
                  ),
                ] else if (_selectedAiRuntime == _AiSettingsRuntime.cloud) ...[
                  _sectionTitle('云端 AI 配置'),
                  ListTile(
                    leading: const Icon(Icons.cloud_outlined),
                    title: const Text('云端供应商与模型'),
                    subtitle: const Text('配置云端供应商，并为各项任务明确选择模型'),
                    trailing: const Icon(Icons.chevron_right),
                    contentPadding: EdgeInsets.zero,
                    onTap: () => _openAiModelSettings(AiRuntimeKind.cloud),
                  ),
                ],
              ],
              const Divider(height: AppSpacing.xl),
              if (entitlementService != null) ...[
                const Divider(height: AppSpacing.xl),
                _sectionTitle('专业版授权'),
                LicenseActivationSettingsSection(
                  entitlementService: entitlementService,
                ),
              ],
              const Divider(height: AppSpacing.xl),
              _sectionTitle('紫微斗数排盘'),
              _trueSolarTile(cs),
              _lateZiTile(cs, isBazi: false),
              _twelveStageTile(cs),
              const Divider(height: AppSpacing.xl),
              _sectionTitle('八字排盘'),
              _lateZiTile(cs, isBazi: true),
              _twelveStageTile(cs),
              const Divider(height: AppSpacing.xl),
              _sectionTitle('数据管理'),
              _clearHistoryTile(cs),
              _exportTile(cs),
              _clearCacheTile(cs),
              if (hasAiAccess &&
                  _settings.aiEnabled &&
                  _selectedAiRuntime == _AiSettingsRuntime.local)
                const LocalAiDataClearTile(),
              if (hasAiAccess &&
                  _settings.aiEnabled &&
                  _selectedAiRuntime == _AiSettingsRuntime.local &&
                  kDebugMode)
                const LocalAiTraceDebugTile(),
              const Divider(height: AppSpacing.xl),
              _aboutTile(cs),
            ],
          );
        },
      ),
    );
  }

  String _aiAccessSubtitle(
    EntitlementService? entitlementService,
    bool hasAiAccess,
  ) {
    if (hasAiAccess) {
      return '启用 AI 学习与辅助功能；关闭后保留模型配置、本地模型和凭证。';
    }
    return switch (entitlementService?.snapshot.status) {
      EntitlementServiceStatus.checking =>
        '正在核验专业版授权，暂不可用。',
      EntitlementServiceStatus.active =>
        '当前授权未包含 AI 使用权益。',
      EntitlementServiceStatus.temporarilyUnavailable =>
        '暂时无法核验专业版授权，请稍后重试。',
      EntitlementServiceStatus.invalid =>
        '专业版授权无效，请重新激活。',
      EntitlementServiceStatus.unlicensed || null =>
        '使用 AI 需要专业版授权，点击可查看提示。',
    };
  }

  void _openAiModelSettings(AiRuntimeKind runtimeScope) {
    Navigator.of(context).push(
      FoldAwareMaterialPageRoute<void>(
        sourceContext: context,
        builder: (_) => AiModelSettingsScreen(
          runtimeScope: runtimeScope,
          asyncExecutor: widget.aiModelSettingsAsyncExecutor,
        ),
      ),
    );
  }

  Future<void> _selectAiRuntime(_AiSettingsRuntime runtime) async {
    if (runtime == _AiSettingsRuntime.cloud &&
        !_settings.cloudDisclosureAcknowledged) {
      final acknowledged = await showFoldAwareDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('云端 AI 数据提示'),
          content: const Text(
            '使用云端 AI 时，本轮任务所需的文本、图片、音频或候选片段会发送到你配置的供应商处理。请确认只提交你愿意交由该供应商处理的内容。',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('我知道了'),
            ),
          ],
        ),
      );
      if (acknowledged != true || !mounted) return;
      await _settings.setCloudDisclosureAcknowledged(true);
    }
    if (!mounted) return;
    setState(() => _selectedAiRuntime = runtime);
  }

  void _setAiEnabled(bool enabled, EntitlementService? entitlementService) {
    if (!enabled) {
      _settings.setAiEnabled(false);
      return;
    }

    final snapshot = entitlementService?.snapshot;
    if (snapshot?.status == EntitlementServiceStatus.active &&
        snapshot!.aiAccess) {
      // Authorized users enter AI immediately; no confirmation dialog.
      _settings.setAiEnabled(true);
      return;
    }

    final message = switch (snapshot?.status) {
      EntitlementServiceStatus.checking => '正在核验专业版授权，请稍后再试。',
      EntitlementServiceStatus.active =>
        '当前授权未包含 AI 使用权益，请取得包含 AI 使用权益的专业版授权。',
      EntitlementServiceStatus.temporarilyUnavailable =>
        '暂时无法核验专业版授权，请稍后重试。',
      EntitlementServiceStatus.invalid => '专业版授权无效，请重新激活。',
      EntitlementServiceStatus.unlicensed || null =>
        '使用 AI 需要专业版授权，请先在“专业版授权”中激活。',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Text(t,
            style: const TextStyle(fontSize: AppType.title, fontWeight: FontWeight.bold)),
      );

  Widget _themeModeTile() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('暗黑模式', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('跟随系统')),
              ButtonSegment(value: ThemeMode.light, label: Text('浅色')),
              ButtonSegment(value: ThemeMode.dark, label: Text('深色')),
            ],
            selected: {_settings.themeMode},
            onSelectionChanged: (s) => _settings.setThemeMode(s.first),
          ),
        ],
      );

  Widget _fontScaleTile() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('字体大小', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: AppSpacing.sm),
          TextScaleSlider(
            value: _settings.textScaleFactor,
            onChanged: _settings.setTextScaleFactor,
          ),
        ],
      );

  Widget _solarTermTile(ColorScheme cs) => SwitchListTile(
        secondary: const Icon(Icons.spa_outlined),
        title: const Text('知识库顶部节气卡片'),
        subtitle: const Text('关闭后知识库首屏更清爽；节气养生仍可在「工具」里进入'),
        value: !_settings.hideSolarTermCard,
        onChanged: (v) => _settings.setHideSolarTermCard(!v),
        contentPadding: EdgeInsets.zero,
      );

  Widget _genderTile(ColorScheme cs) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('默认性别'),
            subtitle: Text(_settings.defaultGender.isEmpty
                ? '未设置（每次询问）'
                : _settings.defaultGender == 'male'
                    ? '男'
                    : '女'),
            contentPadding: EdgeInsets.zero,
          ),
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.xxl),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                ChoiceChip(
                  label: const Text('不设置'),
                  selected: _settings.defaultGender.isEmpty,
                  onSelected: (_) => _settings.setDefaultGender(''),
                ),
                ChoiceChip(
                  label: const Text('男'),
                  selected: _settings.defaultGender == 'male',
                  onSelected: (_) => _settings.setDefaultGender('male'),
                ),
                ChoiceChip(
                  label: const Text('女'),
                  selected: _settings.defaultGender == 'female',
                  onSelected: (_) => _settings.setDefaultGender('female'),
                ),
              ],
            ),
          ),
        ],
      );

  Widget _diagnosticLevelTile(ColorScheme cs) => ListTile(
        leading: const Icon(Icons.format_list_numbered),
        title: const Text('诊断详细度'),
        subtitle:
            Text(_settings.diagnosticLevel == 'simple' ? '简单模式' : '详细模式'),
        contentPadding: EdgeInsets.zero,
        trailing: SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'simple', label: Text('简单')),
            ButtonSegment(value: 'detailed', label: Text('详细')),
          ],
          selected: {_settings.diagnosticLevel},
          onSelectionChanged: (s) => _settings.setDiagnosticLevel(s.first),
        ),
      );

  Widget _autoCopyTile(ColorScheme cs) => SwitchListTile(
        secondary: const Icon(Icons.copy),
        title: const Text('诊断后自动复制处方'),
        subtitle: const Text('诊断完成后自动将处方复制到剪贴板'),
        value: _settings.autoCopyPrescription,
        onChanged: (v) => _settings.setAutoCopyPrescription(v),
        contentPadding: EdgeInsets.zero,
      );

  Widget _trueSolarTile(ColorScheme cs) => SwitchListTile(
        secondary: const Icon(Icons.wb_sunny_outlined),
        title: const Text('真太阳时校准'),
        subtitle: const Text('按出生地经度校正平太阳时时差'),
        value: _settings.useTrueSolarTime,
        onChanged: (v) => _settings.setUseTrueSolarTime(v),
        contentPadding: EdgeInsets.zero,
      );

  // 区分早晚子时的共享开关：八字 / 紫微共用，单一开关、默认关闭。
  Widget _lateZiTile(ColorScheme cs, {required bool isBazi}) => SwitchListTile(
        secondary: const Icon(Icons.nights_stay_outlined),
        title: const Text('区分早晚子时'),
        subtitle: const Text(
            '默认关闭：子时归自然日（日柱当天）。开启后由出生时刻自动判定'
            '晚子时（23:00–24:00，日柱当天、时柱次日）或早子时（00:00–01:00，属当日子时、日柱当天）'),
        value: _settings.distinguishZiShiEnabled,
        onChanged: (v) => _settings.setDistinguishZiShiEnabled(v),
        contentPadding: EdgeInsets.zero,
      );

  Widget _twelveStageTile(ColorScheme cs) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('长生十二神 · 起长生口径',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('火土同宫')),
              ButtonSegment(value: false, label: Text('水土同宫')),
            ],
            selected: {_settings.fireEarthSame},
            onSelectionChanged: (s) => _settings.setFireEarthSame(s.first),
          ),
        ],
      );

  Widget _clearHistoryTile(ColorScheme cs) => ListTile(
        leading: Icon(Icons.history, color: cs.error),
        title: const Text('清除诊断历史'),
        subtitle: const Text('删除所有诊断记录'),
        contentPadding: EdgeInsets.zero,
        onTap: () => confirmClearHistory(context),
      );

  Widget _exportTile(ColorScheme cs) => ListTile(
        leading: Icon(Icons.bookmark, color: cs.tertiary),
        title: const Text('导出收藏'),
        subtitle: const Text('将收藏导出为文本'),
        contentPadding: EdgeInsets.zero,
        onTap: () => exportBookmarks(context),
      );

  Widget _clearCacheTile(ColorScheme cs) => ListTile(
        leading: Icon(Icons.cleaning_services, color: cs.secondary),
        title: const Text('清理缓存'),
        subtitle: const Text('清理普通临时文件；不触碰本地 AI 附件与运行时缓存'),
        contentPadding: EdgeInsets.zero,
        onTap: () => clearAppCache(context),
      );

  Widget _aboutTile(ColorScheme cs) => ListTile(
        leading: const Icon(Icons.info_outline),
        title: const Text('关于'),
        subtitle: const Text('项目介绍、版本信息与开源致谢'),
        contentPadding: EdgeInsets.zero,
        onTap: () => showAboutPage(context),
      );

}
