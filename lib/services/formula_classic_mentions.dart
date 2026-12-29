import 'package:flutter/services.dart';

import '../data/classic_lecture_data.dart';
import '../data/formula_repository.dart';

/// 「XX主之」——方名之后紧接主治标记（跳过收尾引号括号）。
/// 中间档精度：条文原文中只有「主之」才算专门介绍，舍去「宜/与/属/可/当」
/// 等弱信号，避免把对比/加减方条文也算进来。
final RegExp _versePrescribe = RegExp(r'^\s*[」』】\]）)]?\s*主之');

/// 方名被引号/链接标记拆开时先还原再匹配（上游 5e3974d3 书名号拆词修复）：
/// `甘草「附子汤」` → `甘草附子汤`（否则只会误命中「附子汤」）、
/// `[半夏散]及[汤]` → `半夏散及汤`。只删标记字符，保留内容。
String normalizeFormulaMentionText(String text) =>
    text.replaceAll(RegExp(r'[\[\]「」『』]'), '');

bool _maximalHas(String text, RegExp nameRe, String name) =>
    nameRe.allMatches(text).any((m) => m.group(0) == name);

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
    if (m.group(0) != name) continue;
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
    final candidates = <MapEntry<String, ClassicLecture>>[
      for (final lecture in kShangHanLectures)
        if (terms.any((term) => lecture.name.contains(term)))
          MapEntry('伤寒论', lecture),
      for (final lecture in kJinguiLectures)
        if (terms.any((term) => lecture.name.contains(term)))
          MapEntry('金匮要略', lecture),
    ];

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
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final effective = names.isEmpty ? <String>[fallbackName] : names;
    final regex = RegExp(effective.map(RegExp.escape).join('|'));
    if (names.isNotEmpty) _nameRe = regex;
    return regex;
  }

  static bool _quoteExplicitlyPrescribesFormula(
    String quote,
    RegExp nameRe,
    String formulaName,
  ) {
    final normalized = normalizeFormulaMentionText(quote);
    for (final match in nameRe.allMatches(normalized)) {
      if (match.group(0) != formulaName) continue;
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
    return first.replaceFirst(RegExp(r'^#+\s*'), '').trim();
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
    return lines.join('\n').trim();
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
