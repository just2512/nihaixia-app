import 'package:flutter/material.dart';
import '../theme/app_tokens.dart';
import '../utils/fold_aware_routes.dart';
import '../data/formula_repository.dart';
import '../data/herb_repository.dart';
import '../data/settings_repository.dart';
import '../engine/diagnostic_rules.dart';
import '../models/formula.dart';
import '../models/herb.dart';
import '../widgets/keep_alive_tab.dart';
import '../widgets/adaptive_master_detail.dart';
import '../widgets/meridian_icons.dart';
import '../widgets/solar_term_card.dart';
import '../theme/app_colors.dart';
import 'acupuncture_screen.dart';
import 'formula_detail_screen.dart';
import 'herb_detail_screen.dart';
import 'meridian_detail_screen.dart';
import 'neijing_knowledge_screen.dart';
import 'search_tab.dart';
import 'shanghan_jingui_screen.dart';
import 'bencao_library_screen.dart';

class KnowledgeScreen extends StatefulWidget {
  const KnowledgeScreen({super.key, this.resizeToAvoidBottomInset = true});

  /// Whether this screen's own [Scaffold] should avoid the keyboard inset.
  ///
  /// As the 知识 tab it is embedded under [AdaptiveHomeNavigation]; the outer
  /// Scaffold already handles the inset, and re-resizing here double-applies
  /// it on ColorOS, collapsing the body (solar card and tab content) and
  /// overflowing the search fields. Standalone callers keep the default.
  final bool resizeToAvoidBottomInset;

  @override
  State<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends State<KnowledgeScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 7, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
      appBar: AppBar(
        title: const Text('中医知识'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelPadding: const EdgeInsets.symmetric(horizontal: 16),
          indicatorSize: TabBarIndicatorSize.label,
          tabs: const [
            Tab(text: '六经'),
            Tab(text: '方剂'),
            Tab(text: '本草'),
            Tab(text: '针灸'),
            Tab(text: '内经'),
            Tab(text: '伤寒金匮'),
            Tab(text: '搜索'),
          ],
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 节气卡是辅助入口，正文（七 tab）才是主内容：上限压到 24%，
          // 短屏/横屏/键盘弹出时直接隐藏让位（键盘收起或转回自动恢复），
          // 节气养生仍可从「工具」进入；设置页的手动开关继续生效。
          final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
          final showSolarCard = constraints.maxHeight >= 360 && !keyboardVisible;
          final solarMaxHeight = constraints.maxHeight * 0.24;
          return Column(
            children: [
              // 高度受限时卡片自身可滚动，保证下方 TabBarView 始终有可用空间。
              ListenableBuilder(
                listenable: SettingsRepository.instance,
                builder: (context, _) {
                  if (!showSolarCard ||
                      SettingsRepository.instance.hideSolarTermCard) {
                    return const SizedBox.shrink();
                  }
                  return ConstrainedBox(
                    key: const ValueKey('knowledge-solar-card-viewport'),
                    constraints: BoxConstraints(maxHeight: solarMaxHeight),
                    child: const SingleChildScrollView(
                      primary: false,
                      child: SolarTermCard(),
                    ),
                  );
                },
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    KeepAliveTab(child: _MeridianTab()),
                    KeepAliveTab(child: _FormulaTab()),
                    KeepAliveTab(child: _HerbTab()),
                    const KeepAliveTab(child: AcupunctureScreen()),
                    const KeepAliveTab(child: NeijingKnowledgeScreen()),
                    const KeepAliveTab(child: ShangHanJinguiScreen()),
                    const KeepAliveTab(child: SearchTab()),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MeridianTab extends StatelessWidget {
  static const _meridianOrder = ['太阳', '阳明', '少阳', '太阴', '少阴', '厥阴'];

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _meridianOrder.length,
      itemBuilder: (context, index) {
        final name = _meridianOrder[index];
        final details = DiagnosticRules.meridianDetails[name];
        if (details == null) return const SizedBox.shrink();

        final color = context.colors.meridianColor(name);
        final healingTime = DiagnosticRules.meridianHealingTime[name] ?? '';
        final formulas = details['formulas'] as List<String>;

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          clipBehavior: Clip.antiAlias,
          child: Builder(
            builder: (itemContext) => InkWell(
            onTap: () {
              Navigator.of(itemContext, rootNavigator: true).push(
FoldAwareMaterialPageRoute(sourceContext: itemContext, 
                  builder: (_) => MeridianDetailScreen(meridian: name),
                ),
              );
            },
            child: Container(
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: color, width: 4)),
              ),
              child: ExpansionTile(
                leading: Icon(meridianIcon(name), size: 28, color: color),
                title: Text(
                  '$name病',
                  style: TextStyle(
                    fontSize: AppType.title,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 2),
                    Text(
                      '${details['nature']} · ${details['organ']}',
                      style: TextStyle(fontSize: AppType.caption, color: context.colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '核心脉证：${details['keyPulse']}',
                      style: const TextStyle(fontSize: AppType.caption),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Row(
                      children: [
                        Icon(Icons.access_time, size: 12, color: context.colors.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '欲解时：$healingTime',
                            style: TextStyle(fontSize: AppType.micro, color: context.colors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 核心症状
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: (details['coreSymptoms'] as List<String>)
                              .map((s) => Chip(
                                    label: Text(s, style: const TextStyle(fontSize: AppType.caption)),
                                    backgroundColor: context.colors.meridianContainer(name),
                                    side: BorderSide(color: context.colors.outlineVariant),
                                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 10),
                        // 常用方剂
                        Text('常用方剂 (${formulas.length})',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: AppType.body, color: color)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: formulas
                              .map((f) => ActionChip(
                                    label: Text(f, style: const TextStyle(fontSize: AppType.caption)),
                                    onPressed: () {
                                      final formula = FormulaRepository.getByName(f);
                                      if (formula != null) {
                                        Navigator.of(itemContext, rootNavigator: true).push(
FoldAwareMaterialPageRoute(sourceContext: itemContext, 
                                            builder: (_) => FormulaDetailScreen(formula: formula),
                                          ),
                                        );
                                      }
                                    },
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 8),
                        // 查看详情按钮
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () {
                              Navigator.of(itemContext, rootNavigator: true).push(
FoldAwareMaterialPageRoute(sourceContext: itemContext, 
                                  builder: (_) => MeridianDetailScreen(meridian: name),
                                ),
                              );
                            },
                            icon: const Icon(Icons.arrow_forward, size: 16),
                            label: const Text('查看详情', style: TextStyle(fontSize: AppType.caption)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          ),
        );
      },
    );
  }
}

class _FormulaTab extends StatefulWidget {
  @override
  State<_FormulaTab> createState() => _FormulaTabState();
}

class _FormulaTabState extends State<_FormulaTab> {
  String _selectedMeridian = '全部';
  String _selectedCategory = '全部';
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();
  String? _selectedFormulaId;

  static const _meridians = [
    '全部', '太阳', '阳明', '少阳', '太阴', '少阴', '厥阴'
  ];

  static const _categories = [
    '全部', '金疮药', '倪海厦经验方',
    '解表剂', '和解剂', '清热剂', '泻下剂',
    '温里剂', '补益剂', '理气剂', '活血化瘀剂',
    '祛湿剂', '化痰剂', '寒热并用剂', '外用剂',
    '祛风剂', '安神剂', '止血剂', '驱虫剂',
  ];

  // 过滤结果缓存：build 会在主题切换、tab 重入、每次输入时被调用，
  // 257 首方剂 × 四个字段 toLowerCase 全表扫描没必要反复做。
  String? _cacheKey;
  List<Formula> _cachedList = const [];

  List<Formula> _getFormulas() {
    final key = '$_selectedMeridian|$_selectedCategory|$_searchQuery';
    if (key == _cacheKey) return _cachedList;

    var list = FormulaRepository.getAll();
    if (_selectedMeridian != '全部') {
      list = list.where((f) => f.meridian.contains(_selectedMeridian)).toList();
    }
    if (_selectedCategory != '全部') {
      list = list.where((f) => f.category == _selectedCategory).toList();
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((f) =>
          f.name.toLowerCase().contains(q) ||
          f.indication.toLowerCase().contains(q) ||
          f.components.any((c) => c.name.toLowerCase().contains(q)) ||
          f.keywords.any((k) => k.toLowerCase().contains(q))
      ).toList();
    }
    _cacheKey = key;
    _cachedList = list;
    return list;
  }

  Widget _buildFormulaPreviewPlaceholder(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.medication_outlined, size: 40, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              '选择一首方剂',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              '在左侧筛选并选择条目，右侧显示内容摘要',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormulaPreviewHeader(BuildContext context, Formula formula) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Chip(label: Text(formula.meridian)),
            Chip(label: Text(formula.category)),
          ],
        ),
        const SizedBox(height: 8),
        Text(formula.name, style: Theme.of(context).textTheme.titleLarge),
        if (formula.alias.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(formula.alias, style: TextStyle(color: scheme.onSurfaceVariant)),
        ],
        const Divider(height: 20),
      ],
    );
  }

  Widget _buildFormulaPreviewBody(BuildContext context, Formula formula) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('适应证', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        SelectableText(formula.indication, style: const TextStyle(height: 1.6)),
        const SizedBox(height: 18),
        Text('组成', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        ...formula.components.map(
          (component) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              [
                component.name,
                if (component.dosage.isNotEmpty) component.dosage,
                if (component.role.isNotEmpty) component.role,
              ].join(' · '),
            ),
          ),
        ),
        if (formula.dosage.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('剂量资料', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          SelectableText(formula.dosage),
        ],
        if (formula.contraindication.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('禁忌资料', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          SelectableText(formula.contraindication),
        ],
        if (formula.explanation.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('说明', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          SelectableText(formula.explanation, style: const TextStyle(height: 1.6)),
        ],
      ],
    );
  }

  Widget _buildFormulaDetailButton(BuildContext context, Formula formula) {
    return Align(
      alignment: Alignment.centerRight,
      child: FilledButton.icon(
        onPressed: () => Navigator.of(context, rootNavigator: true).push(
          FoldAwareMaterialPageRoute(
            sourceContext: context,
            builder: (_) => FormulaDetailScreen(formula: formula),
          ),
        ),
        icon: const Icon(Icons.open_in_new, size: 18),
        label: const Text('打开完整详情'),
      ),
    );
  }

  Widget _buildFormulaPreview(BuildContext context, Formula formula) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        // Tall panes keep the detail button pinned below an independently
        // scrolling body. Short panes or large system fonts scroll the whole
        // preview so no fixed header/footer can overflow the pane.
        final compact = constraints.maxHeight < 240 * (0.8 + 0.35 * scale);
        final header = _buildFormulaPreviewHeader(context, formula);
        final body = _buildFormulaPreviewBody(context, formula);
        final button = _buildFormulaDetailButton(context, formula);
        const padding = EdgeInsets.fromLTRB(16, 12, 16, 12);
        if (compact) {
          return SingleChildScrollView(
            key: const ValueKey('formula-preview-scroll'),
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header,
                body,
                const SizedBox(height: 12),
                button,
              ],
            ),
          );
        }
        return Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              Expanded(
                child: SingleChildScrollView(
                  key: const ValueKey('formula-preview-body-scroll'),
                  child: body,
                ),
              ),
              const SizedBox(height: 12),
              button,
            ],
          ),
        );
      },
    );
  }

  Widget _buildFormulaFilterRow({
    required Key key,
    required List<String> labels,
    required String selected,
    required bool isChoice,
    required ValueChanged<String> onSelected,
  }) {
    return SingleChildScrollView(
      key: key,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
      child: Row(
        children: [
          for (final label in labels)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: isChoice
                  ? ChoiceChip(
                      label: Text(
                        label,
                        style: const TextStyle(fontSize: AppType.caption),
                      ),
                      selected: label == selected,
                      onSelected: (_) => onSelected(label),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    )
                  : FilterChip(
                      label: Text(
                        label,
                        style: const TextStyle(fontSize: AppType.caption),
                      ),
                      selected: label == selected,
                      onSelected: (_) => onSelected(label),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final formulas = _getFormulas();
    Formula? selectedFormula;
    for (final formula in formulas) {
      if (formula.id == _selectedFormulaId) {
        selectedFormula = formula;
        break;
      }
    }

    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 搜索框（紧凑高度，随系统字体放大自适应）
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: TextField(
            key: const ValueKey('formula-search-field'),
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: '搜索方剂名、适应证、药物组成...',
              prefixIcon: const Icon(Icons.search, size: 18),
              prefixIconConstraints:
                  const BoxConstraints(minWidth: 36, minHeight: 36),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {
                          _searchQuery = '';
                          _selectedFormulaId = null;
                        });
                      },
                    )
                  : null,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            onChanged: (v) => setState(() {
              _searchQuery = v.trim();
              _selectedFormulaId = null;
            }),
          ),
        ),
        // 六经筛选：横向滚动，不设固定高度，字体放大时自然撑开
        _buildFormulaFilterRow(
          key: const ValueKey('formula-meridian-filters'),
          labels: _meridians,
          selected: _selectedMeridian,
          isChoice: false,
          onSelected: (m) => setState(() {
            _selectedMeridian = m;
            _selectedFormulaId = null;
          }),
        ),
        // 分类筛选：横向滚动，不设固定高度，字体放大时自然撑开
        _buildFormulaFilterRow(
          key: const ValueKey('formula-category-filters'),
          labels: _categories,
          selected: _selectedCategory,
          isChoice: true,
          onSelected: (c) => setState(() {
            _selectedCategory = c;
            _selectedFormulaId = null;
          }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '共 ${formulas.length} 首方剂',
              style: TextStyle(
                fontSize: AppType.caption,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // 极端矮窗口或超大字号时，筛选区在自身区域内滚动，保证下方列表/
        // 详情始终保有可用高度；正常高度下筛选区按内容高度显示。
        // 上限 36%：筛选区始终明显小于正文列表（正文至少保留 64%）。
        final maxControlsHeight = constraints.maxHeight > 0
            ? constraints.maxHeight * 0.36
            : 0.0;
        return Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxControlsHeight),
              child: SingleChildScrollView(
                key: const ValueKey('formula-controls-scroll'),
                primary: false,
                child: controls,
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final useMasterDetail =
                      constraints.maxWidth >= AdaptiveMasterDetail.compactBreakpoint;
                  return AdaptiveMasterDetail(
                    master: ListView.builder(
                      key: const ValueKey('formula-list'),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: formulas.length,
                      itemBuilder: (context, index) {
                        final formula = formulas[index];
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          child: Builder(
                            builder: (itemContext) => ListTile(
                              selected: useMasterDetail &&
                                  formula.id == _selectedFormulaId,
                              title: Text(
                                formula.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                '${formula.meridian} · ${formula.category}\n${formula.indication.length > 40 ? '${formula.indication.substring(0, 40)}...' : formula.indication}',
                                style: const TextStyle(fontSize: AppType.caption),
                              ),
                              isThreeLine: true,
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () {
                                if (useMasterDetail) {
                                  setState(() => _selectedFormulaId = formula.id);
                                } else {
                                  Navigator.of(itemContext, rootNavigator: true).push(
                                    FoldAwareMaterialPageRoute(
                                      sourceContext: itemContext,
                                      builder: (_) =>
                                          FormulaDetailScreen(formula: formula),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        );
                      },
                    ),
                    detail: KeyedSubtree(
                      key: const ValueKey('formula-detail-pane'),
                      child: selectedFormula == null
                          ? _buildFormulaPreviewPlaceholder(context)
                          : _buildFormulaPreview(context, selectedFormula),
                    ),
                    minMasterWidth: 248,
                    maxMasterWidth: 320,
                    masterWidthFactor: 0.34,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HerbTab extends StatefulWidget {
  @override
  State<_HerbTab> createState() => _HerbTabState();
}

class _HerbTabState extends State<_HerbTab> {
  String _selectedCategory = '全部';
  String _selectedNature = '全部';
  String _selectedMeridian = '全部';
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();
  String? _selectedHerbName;

  static const _meridians = [
    '全部', '肺', '心', '肝', '脾', '肾', '胃', '胆', '大肠', '小肠', '膀胱', '三焦'
  ];

  // 同 _FormulaTab：过滤结果缓存，避免每次 build 重跑全表匹配。
  String? _cacheKey;
  List<Herb> _cachedList = const [];

  List<Herb> _getHerbs() {
    final key =
        '$_selectedCategory|$_selectedNature|$_selectedMeridian|$_searchQuery';
    if (key == _cacheKey) return _cachedList;

    var herbs = HerbRepository.getAll();
    if (_selectedCategory != '全部') {
      herbs = herbs.where((h) => h.category == _selectedCategory).toList();
    }
    if (_selectedNature != '全部') {
      herbs = herbs.where((h) => h.natureCategory == _selectedNature).toList();
    }
    if (_selectedMeridian != '全部') {
      herbs = herbs.where((h) => h.meridians.contains(_selectedMeridian)).toList();
    }
    if (_searchQuery.isNotEmpty) {
      // 走 HerbRepository.matchesQuery（含异名归一）。
      // 此前此处自行拼字符串匹配，漏了 canonicalOf，导致 103 个异名中 74 个在此页搜不到
      //（例：茈胡 → 应命中柴胡）。禁止改回本地匹配。
      herbs = herbs.where((h) => HerbRepository.matchesQuery(h, _searchQuery)).toList();
    }
    _cacheKey = key;
    _cachedList = herbs;
    return herbs;
  }

  Widget _buildHerbPreviewPlaceholder(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.eco_outlined, size: 40, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text('选择一味本草', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '在左侧筛选并选择条目，右侧显示内容摘要',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHerbPreview(BuildContext context, Herb herb) {
    Widget section(String title, String? value) {
      if (value == null || value.trim().isEmpty) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            SelectableText(value, style: const TextStyle(height: 1.6)),
          ],
        ),
      );
    }

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Chip(label: Text(herb.category)),
            Chip(label: Text('性类：${herb.natureCategory}')),
            if (herb.flavor.isNotEmpty) Chip(label: Text('味：${herb.flavor}')),
            if (herb.meridians.isNotEmpty)
              Chip(label: Text('归经：${herb.meridians.join(" ")}')),
          ],
        ),
        const SizedBox(height: 8),
        Text(herb.name, style: Theme.of(context).textTheme.titleLarge),
        const Divider(height: 24),
      ],
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        section('主治与功效', herb.action),
        section('性味', herb.nature),
        section('本经原文', herb.original),
        section('倪注', herb.niNote),
        section('容川注', herb.rongchuan),
        section('用量资料', herb.dosage),
        section('禁忌资料', herb.contraindication),
        section('临床资料', herb.clinicalNotes),
      ],
    );
    final detailButton = Align(
      alignment: Alignment.centerRight,
      child: FilledButton.icon(
        onPressed: () => Navigator.of(context, rootNavigator: true).push(
          FoldAwareMaterialPageRoute(sourceContext: context,
            builder: (_) => HerbDetailScreen(herb: herb),
          ),
        ),
        icon: const Icon(Icons.open_in_new, size: 18),
        label: const Text('打开完整详情'),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        // 矮窗口或超大字号时整块预览可滚动，避免固定的头部/按钮挤压溢出。
        final compact = constraints.maxHeight < 240 * (0.8 + 0.35 * scale);
        if (compact) {
          return SingleChildScrollView(
            key: const ValueKey('herb-preview-scroll'),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header,
                body,
                const SizedBox(height: 12),
                detailButton,
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              Expanded(
                child: SingleChildScrollView(
                  key: const ValueKey('herb-preview-body-scroll'),
                  child: body,
                ),
              ),
              const SizedBox(height: 12),
              detailButton,
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final herbs = _getHerbs();
    Herb? selectedHerb;
    for (final herb in herbs) {
      if (herb.name == _selectedHerbName) {
        selectedHerb = herb;
        break;
      }
    }
    final categories = HerbRepository.getCategories();
    final natures = HerbRepository.getNatureCategories();

    final headerControls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 搜索框
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: '搜索药名、功效、性味、分类...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {
                          _searchQuery = '';
                          _selectedHerbName = null;
                        });
                      },
                    )
                  : null,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            onChanged: (v) => setState(() {
              _searchQuery = v.trim();
              _selectedHerbName = null;
            }),
          ),
        ),
        // Category filter（自然高度，随系统字体缩放撑开）
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              for (final cat in categories)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilterChip(
                    label: Text(cat, style: const TextStyle(fontSize: AppType.caption)),
                    selected: cat == _selectedCategory,
                    onSelected: (_) => setState(() {
                      _selectedCategory = cat;
                      _selectedHerbName = null;
                    }),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
        // Nature + Meridian filter（自然高度）
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              for (final n in natures)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(n, style: const TextStyle(fontSize: AppType.caption)),
                    selected: n == _selectedNature && _selectedMeridian == '全部',
                    onSelected: (_) => setState(() {
                      _selectedNature = n;
                      _selectedMeridian = '全部';
                      _selectedHerbName = null;
                    }),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              for (final m in _meridians)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(m, style: const TextStyle(fontSize: AppType.caption)),
                    selected: m == _selectedMeridian,
                    onSelected: (_) => setState(() {
                      _selectedMeridian = m;
                      _selectedNature = '全部';
                      _selectedHerbName = null;
                    }),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
        // Count + lecture entry
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '共 ${herbs.length} 味药',
                  style: TextStyle(
                    fontSize: AppType.caption,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.menu_book_outlined, size: 16),
                label: const Text('讲稿', style: TextStyle(fontSize: AppType.caption)),
                onPressed: () => Navigator.of(context, rootNavigator: true).push(
FoldAwareMaterialPageRoute(
                    sourceContext: context,
                    builder: (_) => const BenCaoLibraryScreen(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, outerConstraints) {
        // 短屏/横屏/键盘弹出时，筛选区在自身区域内滚动，列表/详情始终保有高度。
        // 上限 36%：筛选区不大于正文，正文至少保留 64%。
        final maxControlsHeight = outerConstraints.maxHeight > 0
            ? outerConstraints.maxHeight * 0.36
            : 0.0;
        return Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxControlsHeight),
              child: SingleChildScrollView(
                key: const ValueKey('herb-controls-scroll'),
                primary: false,
                child: headerControls,
              ),
            ),
            // 本草列表与详情摘要
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final useMasterDetail =
                      constraints.maxWidth >= AdaptiveMasterDetail.compactBreakpoint;
                  return AdaptiveMasterDetail(
                    master: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: herbs.length,
                      itemBuilder: (context, index) {
                        final herb = herbs[index];
                        final action = herb.action ?? '';
                        final actionShort = action.length > 40
                            ? '${action.substring(0, 40)}...'
                            : action;
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          child: Builder(
                            builder: (itemContext) => ListTile(
                            selected: useMasterDetail &&
                                herb.name == _selectedHerbName,
                            leading: CircleAvatar(
                              backgroundColor:
                                  Theme.of(context).colorScheme.primaryContainer,
                              child: Text(
                                herb.name.substring(0, 1),
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            title: Row(
                              children: [
                                // 药材名可能较长（如「赤芝黑芝青芝白芝黄芝紫芝」），
                                // 200% 字号下必须允许换行，否则整行横向溢出。
                                Expanded(
                                  child: Text(
                                    herb.name,
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(herb.natureIcon, size: 14),
                              ],
                            ),
                            subtitle: Text(
                              '${herb.flavor.isNotEmpty ? "味${herb.flavor} " : ""}'
                              '${herb.meridians.isNotEmpty ? "归${herb.meridians.join(" ")} " : ""}'
                              '${herb.category}\n$actionShort',
                              style: const TextStyle(fontSize: AppType.caption),
                            ),
                            isThreeLine: true,
                            trailing: const Icon(Icons.chevron_right, size: 20),
                            onTap: () {
                              if (useMasterDetail) {
                                setState(() => _selectedHerbName = herb.name);
                              } else {
                                Navigator.of(itemContext, rootNavigator: true).push(
    FoldAwareMaterialPageRoute(sourceContext: itemContext,
                                    builder: (_) => HerbDetailScreen(herb: herb),
                                  ),
                                );
                              }
                            },
                          ),
                          ),
                        );
                      },
                    ),
                    detail: selectedHerb == null
                        ? _buildHerbPreviewPlaceholder(context)
                        : _buildHerbPreview(context, selectedHerb),
                    masterWidthFactor: 0.4,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
