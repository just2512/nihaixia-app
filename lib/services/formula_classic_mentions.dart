import 'package:flutter/services.dart';

import '../data/classic_lecture_data.dart';
import '../data/formula_mention_index.dart';
import '../data/formula_repository.dart';
import '../models/formula.dart';

/// 「XX主之」——方名之后紧接主治标记（跳过收尾引号括号）。
/// 中间档精度：条文原文中只有「主之」才算专门介绍，舍去「宜/与/属/可/当」
/// 等弱信号，避免把对比/加减方条文也算进来。
final RegExp _versePrescribe = RegExp(r'^\s*[」』】\]）)]?\s*主之');

/// 方名被引号/链接标记拆开时先还原再匹配（上游 5e3974d3 书名号拆词修复）：
/// `甘草「附子汤」` → `甘草附子汤`（否则只会误命中「附子汤」）、
/// `[半夏散]及[汤]` → `半夏散及汤`。只删标记字符，保留内容。
String normalizeFormulaMentionText(String text) =>
    text.replaceAll(RegExp(r'[\[\]「」『』]'), '');

/// 宋本原文中与 App 正名词序不同、但确为同一方的写法（如宋本 301
/// 写「麻黄细辛附子汤」，App 正名为「麻黄附子细辛汤」）。
const Map<String, List<String>> _classicFormulaAliases = {
  '麻黄附子细辛汤': ['麻黄细辛附子汤'],
};

bool _matchesFormulaName(String matched, String name) =>
    matched == name ||
    (_classicFormulaAliases[name]?.contains(matched) ?? false);

bool _maximalHas(String text, RegExp nameRe, String name) =>
    nameRe.allMatches(text).any((m) => _matchesFormulaName(m.group(0) ?? '', name));

/// 少数条文原文用「宜」而非「主之」，或原文夹在讲解段里不在引用块，
/// 「XX主之」规则扫不到；按方名显式补挂资产。
///
/// 来源：上游 bc57dce0 的强制关联表（抵当丸 → shanghan/clause_134.md）；
/// fork 为 1955 编号，抵当丸条文（一四〇「宜抵当丸」）同样嵌在
/// `clause_134.md` 的讲解段内，故映射到该资产。
const Map<String, List<String>> kForcedFormulaClauseAssets = {
  '抵当丸': ['assets/shanghan/clause_134.md'],
};

/// 一条 伤寒论/金匮 资源是否专门介绍 [name]。
///
/// [asset] 用于强制关联表；不传时仅按正文规则判定。
bool clauseIntroducesFormula(
  String text,
  RegExp nameRe,
  String name, {
  String? asset,
}) {
  if (asset != null &&
      (kForcedFormulaClauseAssets[name]?.contains(asset) ?? false)) {
    return true;
  }
  final lines = text.split('\n');
  if (lines.isNotEmpty &&
      lines.first.trim().startsWith('#') &&
      _maximalHas(normalizeFormulaMentionText(lines.first), nameRe, name)) {
    return true;
  }
  final b = StringBuffer();
  var inBq = false;
  for (final ln in lines) {
    final s = ln.trim();
    if (s.startsWith('>')) {
      b.writeln(s);
      inBq = true;
    } else if (inBq && s.isNotEmpty && !s.startsWith('#')) {
      b.writeln(s);
    } else {
      inBq = false;
    }
  }
  final region = normalizeFormulaMentionText(b.toString());
  for (final m in nameRe.allMatches(region)) {
    if (!_matchesFormulaName(m.group(0) ?? '', name)) continue;
    final after = region.substring(m.end, (m.end + 5).clamp(0, region.length));
    if (_versePrescribe.hasMatch(after)) return true;
  }
  return false;
}

class _FormulaLectureAsset {
  const _FormulaLectureAsset({
    required this.book,
    required this.name,
    required this.asset,
    required this.text,
  });

  final String book;
  final String name;
  final String asset;
  final String text;
}

/// Loads the original classic clauses already displayed by the formula detail
/// page ("见于经典") so contextual deep interpretation can cite real bundled
/// text instead of inventing sources. Only blockquote original text is
/// projected; lecturer commentary is intentionally excluded.
class FormulaClassicContextService {
  const FormulaClassicContextService._();

  static const int maxClauses = 1;
  static const int maxQuoteCharacters = 140;
  static const int maxClausesPerBook = 1;

  static final Map<String, Future<List<_FormulaLectureAsset>>> _corpusFutures = {};
  static final Map<String, List<Map<String, String>>> _cache = {};
  static RegExp? _nameRe;

  /// Load only lecture assets whose index titles name this formula. The
  /// previous implementation loaded the entire Shanghan/Jingui corpus on the
  /// first formula question, even though only one short clause is projected.
  static Future<List<_FormulaLectureAsset>> _loadCorpus(
    String formulaName,
  ) async {
    final existing = _corpusFutures[formulaName];
    if (existing != null) return existing;

    final formula = FormulaRepository.getByName(formulaName);
    final terms = <String>{
      formulaName,
      if (formula != null)
        ...formula.alias
            .split(',')
            .map((alias) => alias.trim())
            .where((alias) => alias.isNotEmpty),
    };
    // Upstream 宋本 titles are the full clause text and are truncated with
    // "…", so a formula name can fall past the cut. Prefer the generated
    // formula mention index (same 见于经典 source used by the detail page)
    // and keep title matching as a fallback for index-missing setups.
    final index = await FormulaMentionIndex.load();
    final hits = index.hitsFor(formulaName);
    final seenAssets = <String>{};
    final candidates = <MapEntry<String, ClassicLecture>>[];
    void addCandidate(String book, ClassicLecture lecture) {
      if (seenAssets.add(lecture.asset)) {
        candidates.add(MapEntry(book, lecture));
      }
    }

    if (hits != null) {
      for (final seq in hits.shanghan) {
        if (seq >= 0 && seq < kShangHanLectures.length) {
          addCandidate('伤寒论', kShangHanLectures[seq]);
        }
      }
      for (final seq in hits.jingui) {
        if (seq >= 0 && seq < kJinguiLectures.length) {
          addCandidate('金匮要略', kJinguiLectures[seq]);
        }
      }
    }
    for (final lecture in kShangHanLectures) {
      if (terms.any((term) => _lectureTitleMatches(lecture.name, term))) {
        addCandidate('伤寒论', lecture);
      }
    }
    for (final lecture in kJinguiLectures) {
      if (terms.any((term) => _lectureTitleMatches(lecture.name, term))) {
        addCandidate('金匮要略', lecture);
      }
    }

    final future = _loadCandidateLectures(candidates);
    _corpusFutures[formulaName] = future;
    try {
      return await future;
    } catch (_) {
      _corpusFutures.remove(formulaName);
      rethrow;
    }
  }

  static Future<List<_FormulaLectureAsset>> _loadCandidateLectures(
    List<MapEntry<String, ClassicLecture>> candidates,
  ) async {
    if (candidates.isEmpty) return const [];
    final texts = await Future.wait(
      candidates.map((candidate) => rootBundle.loadString(candidate.value.asset)),
    );
    return List<_FormulaLectureAsset>.generate(
      candidates.length,
      (index) => _FormulaLectureAsset(
        book: candidates[index].key,
        name: candidates[index].value.name,
        asset: candidates[index].value.asset,
        text: texts[index],
      ),
      growable: false,
    );
  }


  static RegExp _formulaNameRegExp(String fallbackName) {
    final cached = _nameRe;
    if (cached != null) return cached;
    final names = FormulaRepository.getAll()
        .map((formula) => formula.name)
        .where((name) => name.isNotEmpty)
        .toList();
    final forms = <String>{
      ...names,
      for (final entry in _classicFormulaAliases.entries)
        if (names.contains(entry.key)) ...entry.value,
    }.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final effective = forms.isEmpty ? <String>[fallbackName] : forms;
    final regex = RegExp(effective.map(RegExp.escape).join('|'));
    if (names.isNotEmpty) _nameRe = regex;
    return regex;
  }

  /// Some lecture index titles are shortened with a trailing "…" that cuts the
  /// formula name itself (for example "…麻黄附子细辛…"). Match such a title
  /// when it ends with a distinctive prefix of [term]; the real passage is
  /// still verified by [clauseIntroducesFormula] and the quote check, so a
  /// truncated title can never attach an unrelated clause.
  static bool _lectureTitleMatches(String title, String term) {
    if (title.contains(term)) return true;
    final trimmed = title.trim();
    if (term.length < 5 || !trimmed.endsWith('…')) return false;
    final cut = trimmed.substring(0, trimmed.length - 1).trim();
    for (var length = term.length - 1; length >= 4; length--) {
      if (cut.endsWith(term.substring(0, length))) return true;
    }
    return false;
  }

  static bool _quoteExplicitlyPrescribesFormula(
    String quote,
    RegExp nameRe,
    String formulaName,
  ) {
    final normalized = normalizeFormulaMentionText(quote);
    for (final match in nameRe.allMatches(normalized)) {
      if (!_matchesFormulaName(match.group(0) ?? '', formulaName)) continue;
      final after = normalized.substring(
        match.end,
        (match.end + 5).clamp(0, normalized.length),
      );
      if (_versePrescribe.hasMatch(after)) return true;
    }
    return false;
  }

  static String _headingTitle(String text) {
    final first = text.split('\n').first.trim();
    if (!first.startsWith('#')) return '';
    final raw = first.replaceFirst(RegExp(r'^#+\s*'), '').trim();
    // Keep the navigational article label only (for example "条文12" or
    // "三一五"); the full heading often repeats the classic clause itself.
    final label = RegExp(
      r'^(条文\s*[0-9０-９]+|[0-9０-９一二三四五六七八九十百千零〇两]+)',
    ).firstMatch(raw);
    return label?.group(0)?.trim() ?? raw;
  }

  /// Some lecture assets carry the classic clause only in the heading (no
  /// blockquote), for example 伤寒论 315 / 麻黄附子细辛汤. The heading is the
  /// same original text shown by the detail page, so it is a valid fallback
  /// when the strict "formula name + 主之" check accepts it. A leading clause
  /// number such as "三一五：" is navigation metadata and is stripped.
  static String _headingOriginalQuote(String text) {
    final lines = text.split('\n');
    if (lines.isEmpty) return '';
    final first = lines.first.trim();
    if (!first.startsWith('#')) return '';
    return first
        .replaceFirst(RegExp(r'^#+\s*'), '')
        .replaceFirst(
          RegExp(r'^[0-9０-９一二三四五六七八九十百千零〇两]+[：:]\s*'),
          '',
        )
        .trim();
  }

  static String _originalQuote(String text) {
    final lines = <String>[];
    var inBq = false;
    for (final raw in text.split('\n')) {
      final s = raw.trim();
      if (s.startsWith('>')) {
        lines.add(s.replaceFirst(RegExp(r'^>\s?'), ''));
        inBq = true;
      } else if (inBq && s.isNotEmpty && !s.startsWith('#')) {
        lines.add(s);
      } else {
        if (lines.isNotEmpty) break;
        inBq = false;
      }
    }
    final quote = lines.join('\n').trim();
    if (quote.isNotEmpty) return quote;
    return _headingOriginalQuote(text);
  }

  static String _clip(String value, int max) {
    if (value.length <= max) return value;
    final end = value.lastIndexOf('\n', max);
    final cut = end > max * 0.5 ? end : max;
    return '${value.substring(0, cut).trimRight()}…';
  }

  /// Returns up to [maxClauses] compact `{book,title,quote}` maps for the
  /// formula [formulaName]. Deterministic order: 伤寒论 then 金匮要略, source
  /// order, at most [maxClausesPerBook] per book. Cached per formula name.
  static Future<List<Map<String, String>>> loadForFormula(
    String formulaName,
  ) async {
    final name = formulaName.trim();
    if (name.isEmpty) return const [];
    final cached = _cache[name];
    if (cached != null) return cached;
    final corpus = await _loadCorpus(name);
    final nameRe = _formulaNameRegExp(name);
    final results = <Map<String, String>>[];
    final seenQuotes = <String>{};
    final perBook = <String, int>{};
    for (final item in corpus) {
      if ((perBook[item.book] ?? 0) >= maxClausesPerBook) continue;
      if (!clauseIntroducesFormula(item.text, nameRe, name)) continue;
      final originalQuote = _originalQuote(item.text);
      // A heading such as “桂枝汤证” is useful for the reading-page index,
      // but it is not enough evidence for an AI citation. The quoted original
      // text itself must name this formula immediately before “主之”.
      if (!_quoteExplicitlyPrescribesFormula(originalQuote, nameRe, name)) {
        continue;
      }
      final quote = _clip(originalQuote, maxQuoteCharacters);
      if (quote.isEmpty || !seenQuotes.add(quote)) continue;
      results.add(<String, String>{
        'book': item.book,
        'title': _headingTitle(item.text).isEmpty
            ? item.name
            : _headingTitle(item.text),
        'quote': quote,
      });
      perBook[item.book] = (perBook[item.book] ?? 0) + 1;
      if (results.length >= maxClauses) break;
    }
    final unmodifiable = List<Map<String, String>>.unmodifiable(
      results.map(Map<String, String>.unmodifiable),
    );
    _cache[name] = unmodifiable;
    return unmodifiable;
  }
}

/// One App-recorded formula that is relevant to the current formula entry as
/// a modification (加味/去味/单味替换) or as a same-category differential.
class FormulaRelatedReference {
  const FormulaRelatedReference({
    required this.formula,
    required this.isModification,
  });

  final Formula formula;
  final bool isModification;

  String get relationLabel => isModification ? '加减方' : '同类鉴别方';

  Map<String, Object?> toContentJson() => <String, Object?>{
    'name': formula.name,
    'relation': isModification ? 'modification' : 'contrast',
    'category': formula.category,
    'meridian': formula.meridian,
    'components': formula.components
        .map(
          (component) => <String, Object?>{
            'name': component.name,
            'dosage': component.dosage,
          },
        )
        .toList(growable: false),
    'indication': formula.indication,
    'contraindication': formula.contraindication,
    'explanation': formula.explanation,
    'keywords': formula.keywords,
  };
}

class _FormulaRelatedCandidate {
  const _FormulaRelatedCandidate({
    required this.formula,
    required this.explicitMention,
    required this.sameCategory,
    required this.sameMeridian,
    required this.sharedCount,
    required this.delta,
    required this.ratio,
    required this.order,
  });

  final Formula formula;
  final bool explicitMention;
  final bool sameCategory;
  final bool sameMeridian;
  final int sharedCount;
  final int delta;
  final double ratio;
  final int order;
}

/// Derives a small, deterministic set of related formulas from the bundled
/// formula repository so differential diagnosis (鉴别) and modification
/// (加减) questions have real App evidence instead of rejecting every other
/// formula name as unsupported. No formula names are hardcoded; the call is
/// generic over all bundled entries and fails to an empty list when the
/// repository is not loaded.
class FormulaRelatedContextService {
  const FormulaRelatedContextService._();

  static const int maxModifications = 1;
  static const int maxContrasts = 1;
  static const int maxRelated = maxModifications + maxContrasts;
  static const double maxContrastRatio = 0.75;

  static List<FormulaRelatedReference> relatedForName(String formulaName) {
    final formula = FormulaRepository.getByName(formulaName);
    if (formula == null || FormulaRepository.getAll().isEmpty) {
      return const [];
    }
    return relatedFor(formula);
  }

  static List<FormulaRelatedReference> relatedFor(Formula target) {
    final all = FormulaRepository.getAll();
    if (all.isEmpty) return const [];
    final targetComponents = _canonicalComponents(target);
    if (targetComponents.isEmpty) return const [];
    final targetMeridians = _meridians(target.meridian);
    final targetText = _comparisonText(target);
    final modifications = <_FormulaRelatedCandidate>[];
    final contrasts = <_FormulaRelatedCandidate>[];
    for (var index = 0; index < all.length; index++) {
      final candidate = all[index];
      if (candidate.name == target.name) continue;
      final candidateComponents = _canonicalComponents(candidate);
      final shared = targetComponents.intersection(candidateComponents);
      if (shared.isEmpty) continue;
      final sameCategory = candidate.category == target.category;
      final sameMeridian = _meridians(candidate.meridian)
          .intersection(targetMeridians)
          .isNotEmpty;
      final delta =
          targetComponents.difference(candidateComponents).length +
          candidateComponents.difference(targetComponents).length;
      final explicitMention =
          _textMentionsFormula(_comparisonText(candidate), target.name) ||
          _textMentionsFormula(targetText, candidate.name);
      final modification =
          shared.length >= 2 &&
          (delta <= 2 ||
              targetComponents.containsAll(candidateComponents) ||
              candidateComponents.containsAll(targetComponents));
      final ratio = shared.length / targetComponents.length;
      final entry = _FormulaRelatedCandidate(
        formula: candidate,
        explicitMention: explicitMention,
        sameCategory: sameCategory,
        sameMeridian: sameMeridian,
        sharedCount: shared.length,
        delta: delta,
        ratio: ratio,
        order: index,
      );
      if (modification) {
        modifications.add(entry);
      } else if (sameCategory && sameMeridian && ratio <= maxContrastRatio) {
        contrasts.add(entry);
      }
    }
    modifications.sort((a, b) {
      var compare = _compareBool(a.explicitMention, b.explicitMention);
      if (compare != 0) return compare;
      compare = _compareBool(a.sameCategory, b.sameCategory);
      if (compare != 0) return compare;
      compare = _compareBool(a.sameMeridian, b.sameMeridian);
      if (compare != 0) return compare;
      compare = b.sharedCount.compareTo(a.sharedCount);
      if (compare != 0) return compare;
      compare = a.delta.compareTo(b.delta);
      if (compare != 0) return compare;
      return a.order.compareTo(b.order);
    });
    contrasts.sort((a, b) {
      var compare = _compareBool(a.explicitMention, b.explicitMention);
      if (compare != 0) return compare;
      compare = a.ratio.compareTo(b.ratio);
      if (compare != 0) return compare;
      compare = a.formula.components.length.compareTo(
        b.formula.components.length,
      );
      if (compare != 0) return compare;
      return a.order.compareTo(b.order);
    });

    final picked = <FormulaRelatedReference>[];
    void pick(
      _FormulaRelatedCandidate candidate, {
      required bool modification,
    }) {
      if (picked.length >= maxRelated) return;
      final aliases = _aliases(candidate.formula);
      for (final existing in picked) {
        if (_aliases(existing.formula).contains(candidate.formula.name) ||
            aliases.contains(existing.formula.name)) {
          return;
        }
      }
      picked.add(
        FormulaRelatedReference(
          formula: candidate.formula,
          isModification: modification,
        ),
      );
    }

    for (final candidate in modifications) {
      if (picked.length >= maxModifications) break;
      pick(candidate, modification: true);
    }
    for (final candidate in contrasts) {
      if (picked.length >= maxRelated) break;
      if (picked.any((item) => !item.isModification)) break;
      pick(candidate, modification: false);
    }
    return List<FormulaRelatedReference>.unmodifiable(picked);
  }

  static int _compareBool(bool a, bool b) {
    if (a == b) return 0;
    return a ? -1 : 1;
  }

  static Set<String> _aliases(Formula formula) => formula.alias
      .split(',')
      .map((alias) => alias.trim())
      .where((alias) => alias.isNotEmpty)
      .toSet();

  static Set<String> _meridians(String meridian) => meridian
      .split('/')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toSet();

  static Set<String> _canonicalComponents(Formula formula) => formula.components
      .map((component) => _canonicalComponentName(component.name))
      .where((name) => name.isNotEmpty)
      .toSet();

  static String _canonicalComponentName(String raw) {
    var name = raw.replaceAll(RegExp(r'[（(][^（()）]*[)）]'), '').trim();
    name = name.replaceFirst(RegExp(r'^(炮|炙|生|制|炒|酒|醋|蜜|煅)'), '');
    return name.trim();
  }

  static String _comparisonText(Formula formula) => [
    formula.explanation,
    formula.indication,
    formula.contraindication,
  ].where((part) => part.trim().isNotEmpty).join('。');

  static bool _textMentionsFormula(String text, String formulaName) {
    final name = formulaName.trim();
    if (name.isEmpty || text.isEmpty) return false;
    if (text.contains(name)) return true;
    final core = name.replaceFirst(RegExp(r'[汤丸散膏丹煎方]$'), '');
    if (core.length < 2 || core == name) return false;
    const continuations = '加去汤方变类证主化裁';
    for (final match in RegExp(RegExp.escape(core)).allMatches(text)) {
      final nextIndex = match.end;
      if (nextIndex >= text.length) continue;
      if (continuations.contains(text[nextIndex])) return true;
    }
    return false;
  }
}
