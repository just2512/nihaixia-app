import 'dart:async';

import 'package:flutter/material.dart';
import '../theme/app_tokens.dart';
import '../utils/fold_aware_routes.dart';

import '../data/zhenjiu_lecture_index.dart';
import '../data/classic_lecture_data.dart';
import '../services/classic_search_service.dart';
import 'markdown_doc_screen.dart';

/// 通用「经典讲稿阅读库」屏：按条目列篇目，点按进入 [MarkdownDocScreen] 渲染原文。
///
/// 正文里出现的已知方剂名 / 药材名由 [MarkdownDocScreen] 自动包成链接，
/// 点击直跳方剂 / 药材详情 —— 内经、伤寒论、金匮要略三个阅读库共用此实现。
///
/// 顶部自带库内搜索（按篇名过滤）；正文全文检索由全局搜索页的「经典」分组承担
/// （索引见 `tool/build_classic_search_index.py`）。
class ClassicLibraryScreen extends StatefulWidget {
  final String title;
  final List<LectureIndex> lectures;
  final String? infoText;
  final String? footer;

  /// 左侧序号气泡文字，默认用数字化 seq。
  final String Function(int seq)? seqLabel;

  /// 副标题，默认不显示。
  final String Function(int seq)? seqSubtitle;

  /// Enables passage-level Ask AI for this library's stable local source group.
  final String? contextualAskModuleId;
  final bool contextualAskParagraphs;

  const ClassicLibraryScreen({
    super.key,
    required this.title,
    required this.lectures,
    this.infoText,
    this.footer,
    this.seqLabel,
    this.seqSubtitle,
    this.contextualAskModuleId,
    this.contextualAskParagraphs = false,
  });

  @override
  State<ClassicLibraryScreen> createState() => _ClassicLibraryScreenState();
}

class _ClassicLibraryScreenState extends State<ClassicLibraryScreen> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  /// 索引命中的 asset 集合（不截断）。
  ///
  /// 原先列表搜索只匹配 `name`，而伤寒 395 条里仅 5 条 name 含「条文N」，
  /// 导致搜「条文191」搜不到（name 写作「太阳·结胸痞·一百九十一」）。
  /// 现改为同时命中讲稿索引的标题+正文，与全局搜索同一数据源。
  Set<String> _indexAssets = const {};
  int _searchGen = 0;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    // 预热讲稿↔穴位索引：正文自动链接的排除名单取 json 单一来源；
    // 详情页「讲义讲解」也依赖它。失败静默降级（硬编码名单兜底）。
    ZhenJiuLectureIndex.load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  List<LectureIndex> get _filtered {
    final q = _query.trim();
    if (q.isEmpty) return widget.lectures;
    return widget.lectures
        .where((l) => l.name.contains(q) || _indexAssets.contains(l.asset))
        .toList();
  }

  /// 输入变化：先立即按 name 过滤，再防抖 300ms 做索引全文匹配。
  /// 与全局搜索页的防抖时长保持一致，避免逐键扫描全文索引。
  void _onQueryChanged(String v) {
    setState(() => _query = v);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _refreshIndexMatches(v);
    });
  }

  /// 按讲稿索引（标题+正文）刷新命中 asset；带代次防止乱序回写。
  Future<void> _refreshIndexMatches(String raw) async {
    final gen = ++_searchGen;
    final q = raw.trim();
    if (q.isEmpty) {
      if (mounted) setState(() => _indexAssets = const {});
      return;
    }
    final hits = await ClassicSearchService.matchAssets(q);
    if (!mounted || gen != _searchGen) return;
    setState(() => _indexAssets = hits);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lectures = _filtered;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 浅屏/横屏/键盘弹出时，顶部搜索区在自身区域内滚动（上限 35%），
          // 保证下方篇目列表始终有可用高度。
          final maxHeaderHeight = constraints.maxHeight > 0
              ? constraints.maxHeight * 0.35
              : 0.0;
          return Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeaderHeight),
                child: SingleChildScrollView(
                  key: const ValueKey('classic-library-header-scroll'),
                  primary: false,
                  child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              controller: _controller,
              decoration: InputDecoration(
                isDense: true,
                hintText: '搜索篇名 / 条文 / 正文…',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _controller.clear();
                          _searchGen++;
                          setState(() {
                            _query = '';
                            _indexAssets = const {};
                          });
                        },
                      ),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
              ),
              onChanged: _onQueryChanged,
            ),
          ),
                ),
              ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (widget.infoText != null) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    decoration: BoxDecoration(
                      color: cs.tertiaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.menu_book_outlined,
                            size: 18, color: cs.onTertiaryContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.infoText!,
                            style: TextStyle(
                              fontSize: AppType.caption,
                              color: cs.onTertiaryContainer,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (lectures.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        '没有匹配的篇目',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    ),
                  ),
                for (var index = 0; index < lectures.length; index++) ...[
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: CircleAvatar(
                      radius: 16,
                      backgroundColor: cs.primaryContainer,
                      child: Text(
                        widget.seqLabel?.call(lectures[index].seq) ??
                            '${lectures[index].seq}',
                        style: TextStyle(
                          fontSize: AppType.micro,
                          fontWeight: FontWeight.bold,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                    title: Text(
                      lectures[index].name,
                      style: const TextStyle(
                        fontSize: AppType.body,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: widget.seqSubtitle == null
                        ? null
                        : Text(
                            widget.seqSubtitle!(lectures[index].seq),
                            style: TextStyle(
                              fontSize: AppType.micro,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                    onTap: () {
                      final lecture = lectures[index];
                      Navigator.push(
                        context,
                        FoldAwareMaterialPageRoute(
                          sourceContext: context,
                          builder: (_) => MarkdownDocScreen(
                            title: lecture.name,
                            asset: lecture.asset,
                            footer: widget.footer,
                            linkFormulas: true,
                            contextualAskModuleId: widget.contextualAskModuleId,
                            contextualAskAnchorId: widget.contextualAskModuleId == null
                                ? null
                                : ClassicSearchService.contextualAnchorIdForReaderAsset(
                                    moduleId: widget.contextualAskModuleId!,
                                    asset: lecture.asset,
                                  ),
                            contextualAskSourceId: widget.contextualAskModuleId == null
                                ? null
                                : lecture.asset,
                            contextualAskParagraphs:
                                widget.contextualAskParagraphs,
                          ),
                        ),
                      );
                    },
                  ),
                  if (index < lectures.length - 1)
                    const Divider(height: 1, indent: 56),
                ],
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
