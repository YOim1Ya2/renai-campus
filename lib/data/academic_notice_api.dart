import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException, SocketException;

import 'package:http/http.dart' as http;

import 'academic_notice_models.dart';

class AcademicNoticeException implements Exception {
  const AcademicNoticeException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AcademicNoticeNetworkException extends AcademicNoticeException {
  const AcademicNoticeNetworkException([super.message = '网络连接失败，请稍后重试']);
}

/// Cookie-less public scraper for TJRAC JWC 校园快讯 (VSB CMS).
///
/// Strictly isolated from [CookieSession]: never sends academic cookies to
/// www.tjrac.edu.cn and refuses non-HTTPS or foreign hosts.
class AcademicNoticeApi {
  AcademicNoticeApi({
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now;

  static const host = 'www.tjrac.edu.cn';
  static const defaultListUrl = 'https://www.tjrac.edu.cn/jwc/xykx.htm';
  static const defaultDepartment = '教务处';
  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36';

  final http.Client _client;
  final Duration timeout;
  final DateTime Function() _clock;

  Future<AcademicNoticeListPage> fetchList({String? pageUrl}) async {
    final target = _validateUri(pageUrl ?? defaultListUrl);
    final html = await _getHtml(target);
    return parseListHtml(html, pageUrl: target.toString(), fetchedAt: _clock());
  }

  Future<AcademicNoticeDetail> fetchDetail(
    AcademicNoticeSummary summary,
  ) async {
    final target = _validateUri(summary.detailUrl);
    final html = await _getHtml(target);
    return parseDetailHtml(html, summary: summary);
  }

  void close() => _client.close();

  Uri _validateUri(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'https' || uri.host != host) {
      throw const AcademicNoticeException('快讯地址无效');
    }
    return uri;
  }

  Future<String> _getHtml(Uri uri) async {
    try {
      final response = await _client
          .get(
            uri,
            headers: const {
              'User-Agent': _userAgent,
              'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8',
            },
          )
          .timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AcademicNoticeException(
          '教务快讯暂时不可用（HTTP ${response.statusCode}）',
        );
      }
      return utf8.decode(response.bodyBytes, allowMalformed: true);
    } on AcademicNoticeException {
      rethrow;
    } on TimeoutException {
      throw const AcademicNoticeNetworkException('连接超时，请检查网络后重试');
    } on SocketException {
      throw const AcademicNoticeNetworkException();
    } on HandshakeException {
      throw const AcademicNoticeNetworkException();
    } on http.ClientException {
      throw const AcademicNoticeNetworkException();
    } catch (_) {
      throw const AcademicNoticeNetworkException();
    }
  }

  /// Parses the VSB 校园快讯 list `<ul><li>...</li></ul>` and dynamic pagination.
  static AcademicNoticeListPage parseListHtml(
    String html, {
    required String pageUrl,
    DateTime? fetchedAt,
  }) {
    final baseUri = Uri.parse(pageUrl);
    final items = <AcademicNoticeSummary>[];
    final seenUrls = <String>{};

    final liPattern = RegExp(
      r'<li[^>]*>\s*<a\b([^>]*href=["\x27]((?:\.\./)*info/\d+/\d+\.htm)["\x27][^>]*)>([\s\S]*?)</a>\s*(\d{4}-\d{2}-\d{2})',
      caseSensitive: false,
    );
    for (final match in liPattern.allMatches(html)) {
      final attrs = match.group(1) ?? '';
      final href = match.group(2) ?? '';
      final inner = match.group(3) ?? '';
      final date = (match.group(4) ?? '').trim();

      final resolved = baseUri.resolve(href).toString();
      if (!seenUrls.add(resolved)) continue;

      final titleAttr = RegExp(
        r'title=["\x27]([^"\x27]*)["\x27]',
        caseSensitive: false,
      ).firstMatch(attrs);
      final rawTitle = titleAttr != null && titleAttr.group(1)!.trim().isNotEmpty
          ? titleAttr.group(1)!
          : _stripTags(inner);
      final title = _cleanInline(rawTitle);
      if (title.isEmpty) continue;

      items.add(
        AcademicNoticeSummary(
          id: _extractId(resolved),
          title: title,
          department: defaultDepartment,
          date: date,
          detailUrl: resolved,
        ),
      );
    }

    if (items.isEmpty) {
      throw const AcademicNoticeException('暂未解析到校园快讯列表');
    }

    final nextMatch = RegExp(
      r'<span[^>]*class=["\x27][^"\x27]*p_next[^"\x27]*["\x27][^>]*>\s*<a\b[^>]*href=["\x27]([^"\x27]+)["\x27]',
      caseSensitive: false,
    ).firstMatch(html);
    final nextPageUrl = nextMatch == null
        ? null
        : baseUri.resolve(_decodeEntities(nextMatch.group(1)!)).toString();

    final totalMatch = RegExp(
      r'<span[^>]*class=["\x27][^"\x27]*p_t[^"\x27]*["\x27][^>]*>\s*共\s*(\d+)\s*条',
      caseSensitive: false,
    ).firstMatch(html);
    final totalCount = totalMatch == null
        ? null
        : int.tryParse(totalMatch.group(1)!);

    return AcademicNoticeListPage(
      items: List.unmodifiable(items),
      nextPageUrl: nextPageUrl,
      totalCount: totalCount,
      fetchedAt: fetchedAt ?? DateTime.now(),
    );
  }

  /// Parses the VSB detail page (`_newscontent_fromname` / `.v_news_content`)
  /// into ordered text paragraphs and inline image blocks.
  static AcademicNoticeDetail parseDetailHtml(
    String html, {
    required AcademicNoticeSummary summary,
  }) {
    final baseUri = Uri.parse(summary.detailUrl);
    final cleaned = html
        .replaceAll(RegExp(r'<script\b[\s\S]*?</script>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<style\b[\s\S]*?</style>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');

    final titleMatch = RegExp(
      r'<div[^>]*class=["\x27][^"\x27]*conth1[^"\x27]*["\x27][^>]*>([\s\S]*?)</div>',
      caseSensitive: false,
    ).firstMatch(cleaned);
    final title = titleMatch == null
        ? summary.title
        : _cleanInline(_stripTags(titleMatch.group(1)!));

    var date = summary.date;
    var department = summary.department.isNotEmpty
        ? summary.department
        : defaultDepartment;
    final metaMatch = RegExp(
      r'<div[^>]*class=["\x27][^"\x27]*conthsj[^"\x27]*["\x27][^>]*>([\s\S]*?)</div>',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (metaMatch != null) {
      final metaText = _cleanInline(_stripTags(metaMatch.group(1)!));
      final dateMatch = RegExp(r'日期[：:]\s*(\d{4}-\d{2}-\d{2})').firstMatch(metaText);
      if (dateMatch != null) date = dateMatch.group(1)!;
      final sourceMatch = RegExp(
        r'信息来源[：:]\s*(.*?)(?=\s*点击数[：:]|$)',
      ).firstMatch(metaText);
      final source = sourceMatch?.group(1)?.trim() ?? '';
      if (source.isNotEmpty && !source.startsWith('点击数')) {
        department = source;
      }
    }

    final bodyHtml = _extractBodyContainer(cleaned);
    final blocks = <AcademicNoticeBlock>[];
    _parseBodyBlocks(bodyHtml, baseUri, blocks);

    final attachmentScope = _extractAttachmentScope(cleaned, bodyHtml);
    final attachments = _extractAttachments(attachmentScope, baseUri);
    final updatedSummary = AcademicNoticeSummary(
      id: summary.id,
      title: title.isNotEmpty ? title : summary.title,
      department: department,
      date: date,
      detailUrl: summary.detailUrl,
    );

    return AcademicNoticeDetail(
      summary: updatedSummary,
      blocks: List.unmodifiable(blocks),
      attachments: List.unmodifiable(attachments),
    );
  }

  static String _extractAttachmentScope(String html, String bodyHtml) {
    final formOpen = RegExp(
      r'<form\b[^>]*name=["\x27]_newscontent_fromname["\x27][^>]*>',
      caseSensitive: false,
    ).firstMatch(html);
    if (formOpen != null) {
      final formClose = RegExp(
        r'</form\s*>',
        caseSensitive: false,
      ).firstMatch(html.substring(formOpen.end));
      if (formClose != null) {
        return html.substring(formOpen.end, formOpen.end + formClose.start);
      }
      return html.substring(formOpen.end);
    }
    return bodyHtml.isNotEmpty ? bodyHtml : html;
  }

  static const _blockTags = <String>{
    'p',
    'div',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'blockquote',
    'pre',
    'section',
    'article',
    'header',
    'footer',
    'aside',
    'figure',
    'figcaption',
    'hr',
  };

  /// Tag-aware streaming parser that preserves nested containers, headings,
  /// tables, ordered/unordered lists, and inline images in document order.
  static void _parseBodyBlocks(
    String html,
    Uri baseUri,
    List<AcademicNoticeBlock> target,
  ) {
    final tagPattern = RegExp(r'<(/?)([a-zA-Z][a-zA-Z0-9]*)\b([^>]*)>');
    final textBuffer = StringBuffer();
    var cursor = 0;

    void flushTextBuffer() {
      if (textBuffer.isEmpty) return;
      final raw = textBuffer.toString();
      textBuffer.clear();
      final lines = _decodeEntities(raw)
          .split('\n')
          .map((line) => line.replaceAll(RegExp(r'[\t\r\u00a0 ]+'), ' ').trim())
          .where((line) => line.isNotEmpty)
          .toList();
      final text = lines.join('\n').trim();
      if (text.isNotEmpty) {
        target.add(AcademicNoticeTextBlock(text));
      }
    }

    int findBalancedEnd(String tagName, int fromIndex) {
      final pair = RegExp(
        '<(/?)$tagName\\b[^>]*>',
        caseSensitive: false,
      );
      var depth = 1;
      for (final m in pair.allMatches(html, fromIndex)) {
        final isClosing = m.group(1) == '/';
        final selfClosing = m.group(0)!.endsWith('/>');
        if (isClosing) {
          depth--;
          if (depth == 0) return m.end;
        } else if (!selfClosing) {
          depth++;
        }
      }
      return html.length;
    }

    while (cursor < html.length) {
      final match = tagPattern.matchAsPrefix(html, cursor) ??
          tagPattern.firstMatch(html.substring(cursor));
      if (match == null) {
        textBuffer.write(html.substring(cursor));
        break;
      }
      final matchStart = match.input == html ? match.start : cursor + match.start;
      final matchEnd = match.input == html ? match.end : cursor + match.end;
      if (matchStart > cursor) {
        textBuffer.write(html.substring(cursor, matchStart));
      }

      final isClosing = match.group(1) == '/';
      final tag = match.group(2)!.toLowerCase();
      final attrs = match.group(3) ?? '';

      if (!isClosing && tag == 'br') {
        textBuffer.write('\n');
        cursor = matchEnd;
        continue;
      }

      if (!isClosing && tag == 'img') {
        flushTextBuffer();
        _tryAddImage(attrs, baseUri, target);
        cursor = matchEnd;
        continue;
      }

      if (!isClosing && tag == 'table') {
        flushTextBuffer();
        final tableEnd = findBalancedEnd('table', matchEnd);
        final innerEnd = tableEnd > matchEnd
            ? _stripTrailingCloseTag(html, matchEnd, tableEnd, 'table')
            : matchEnd;
        _parseTableBlock(html.substring(matchEnd, innerEnd), baseUri, target);
        cursor = tableEnd;
        continue;
      }

      if (!isClosing && (tag == 'ul' || tag == 'ol')) {
        flushTextBuffer();
        final listEnd = findBalancedEnd(tag, matchEnd);
        final innerEnd = listEnd > matchEnd
            ? _stripTrailingCloseTag(html, matchEnd, listEnd, tag)
            : matchEnd;
        _parseListBlock(
          html.substring(matchEnd, innerEnd),
          ordered: tag == 'ol',
          baseUri: baseUri,
          target: target,
        );
        cursor = listEnd;
        continue;
      }

      if (_blockTags.contains(tag)) {
        flushTextBuffer();
      }
      cursor = matchEnd;
    }

    flushTextBuffer();
  }

  static int _stripTrailingCloseTag(
    String html,
    int start,
    int end,
    String tagName,
  ) {
    final slice = html.substring(start, end);
    final closeIdx = slice.toLowerCase().lastIndexOf('</$tagName');
    return closeIdx < 0 ? end : start + closeIdx;
  }

  static void _tryAddImage(
    String attrs,
    Uri baseUri,
    List<AcademicNoticeBlock> target,
  ) {
    final src = _extractAttr(attrs, 'src') ?? _extractAttr(attrs, 'orisrc');
    if (src == null || src.trim().isEmpty) return;
    final resolved = baseUri.resolve(_decodeEntities(src.trim()));
    if (resolved.scheme == 'https' || resolved.scheme == 'http') {
      target.add(
        AcademicNoticeImageBlock(
          url: resolved.toString(),
          alt: _decodeEntities(_extractAttr(attrs, 'alt') ?? '').trim(),
        ),
      );
    }
  }

  static void _parseTableBlock(
    String tableHtml,
    Uri baseUri,
    List<AcademicNoticeBlock> target,
  ) {
    final rows = <String>[];
    final rowPattern = RegExp(r'<tr\b[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final cellPattern = RegExp(
      r'<t[hd]\b[^>]*>([\s\S]*?)</t[hd]>',
      caseSensitive: false,
    );
    final imgPattern = RegExp(r'<img\b([^>]*)>', caseSensitive: false);

    final rowMatches = rowPattern.allMatches(tableHtml).toList();
    if (rowMatches.isEmpty) {
      _appendInlineBlocks(tableHtml, baseUri, target);
      return;
    }

    for (final rowMatch in rowMatches) {
      final rowInner = rowMatch.group(1) ?? '';
      final cells = <String>[];
      for (final cellMatch in cellPattern.allMatches(rowInner)) {
        final cellHtml = cellMatch.group(1) ?? '';
        for (final img in imgPattern.allMatches(cellHtml)) {
          _tryAddImage(img.group(1) ?? '', baseUri, target);
        }
        final cellText = _cleanInline(
          _stripTags(
            cellHtml.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' '),
          ),
        );
        if (cellText.isNotEmpty) {
          cells.add(cellText);
        }
      }
      if (cells.isNotEmpty) {
        rows.add(cells.join(' | '));
      }
    }

    if (rows.isNotEmpty) {
      target.add(AcademicNoticeTextBlock(rows.join('\n')));
    }
  }

  static void _parseListBlock(
    String listHtml, {
    required bool ordered,
    required Uri baseUri,
    required List<AcademicNoticeBlock> target,
  }) {
    final liPattern = RegExp(r'<li\b[^>]*>([\s\S]*?)</li>', caseSensitive: false);
    final imgPattern = RegExp(r'<img\b([^>]*)>', caseSensitive: false);
    final lines = <String>[];
    var index = 0;

    final matches = liPattern.allMatches(listHtml).toList();
    if (matches.isEmpty) {
      _appendInlineBlocks(listHtml, baseUri, target);
      return;
    }

    for (final match in matches) {
      final itemHtml = match.group(1) ?? '';
      final text = _cleanInline(
        _stripTags(
          itemHtml.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' '),
        ),
      );
      if (text.isNotEmpty) {
        index++;
        final prefix = ordered ? '$index. ' : '• ';
        lines.add('$prefix$text');
      }
      final images = imgPattern.allMatches(itemHtml).toList();
      if (images.isNotEmpty) {
        if (lines.isNotEmpty) {
          target.add(AcademicNoticeTextBlock(lines.join('\n')));
          lines.clear();
        }
        for (final img in images) {
          _tryAddImage(img.group(1) ?? '', baseUri, target);
        }
      }
    }
    if (lines.isNotEmpty) {
      target.add(AcademicNoticeTextBlock(lines.join('\n')));
    }
  }

  static String _extractBodyContainer(String html) {
    final newsContentMarker = RegExp(
      r'<div[^>]*class=["\x27][^"\x27]*v_news_content[^"\x27]*["\x27][^>]*>',
      caseSensitive: false,
    ).firstMatch(html);
    if (newsContentMarker != null) {
      return _extractBalancedDivInner(html, newsContentMarker);
    }
    final vsbContentMarker = RegExp(
      r'<div[^>]*id=["\x27]vsb_content["\x27][^>]*>',
      caseSensitive: false,
    ).firstMatch(html);
    if (vsbContentMarker != null) {
      return _extractBalancedDivInner(html, vsbContentMarker);
    }
    return '';
  }

  static String _extractBalancedDivInner(String html, RegExpMatch openMatch) {
    final contentStart = openMatch.end;
    final tagPattern = RegExp(r'</?div\b[^>]*>', caseSensitive: false);
    var depth = 1;
    for (final match in tagPattern.allMatches(html, contentStart)) {
      final token = match.group(0)!.toLowerCase();
      if (token.startsWith('</div')) {
        depth--;
        if (depth == 0) return html.substring(contentStart, match.start);
      } else {
        depth++;
      }
    }
    return html.substring(contentStart);
  }

  static void _appendInlineBlocks(
    String fragment,
    Uri baseUri,
    List<AcademicNoticeBlock> target,
  ) {
    final imgPattern = RegExp(r'<img\b([^>]*)>', caseSensitive: false);
    var cursor = 0;

    void pushText(String raw) {
      final withNewlines = raw.replaceAll(
        RegExp(r'<br\s*/?>', caseSensitive: false),
        '\n',
      );
      final lines = _decodeEntities(_stripTags(withNewlines))
          .split('\n')
          .map((line) => line.replaceAll(RegExp(r'[\t\r\u00a0 ]+'), ' ').trim())
          .where((line) => line.isNotEmpty)
          .toList();
      final text = lines.join('\n').trim();
      if (text.isNotEmpty) target.add(AcademicNoticeTextBlock(text));
    }

    for (final match in imgPattern.allMatches(fragment)) {
      pushText(fragment.substring(cursor, match.start));
      final attrs = match.group(1) ?? '';
      final src = _extractAttr(attrs, 'src') ?? _extractAttr(attrs, 'orisrc');
      if (src != null && src.trim().isNotEmpty) {
        final resolved = baseUri.resolve(_decodeEntities(src.trim()));
        if (resolved.scheme == 'https' || resolved.scheme == 'http') {
          target.add(
            AcademicNoticeImageBlock(
              url: resolved.toString(),
              alt: _decodeEntities(_extractAttr(attrs, 'alt') ?? '').trim(),
            ),
          );
        }
      }
      cursor = match.end;
    }
    pushText(fragment.substring(cursor));
  }

  static List<AcademicNoticeAttachment> _extractAttachments(
    String html,
    Uri baseUri,
  ) {
    final result = <AcademicNoticeAttachment>[];
    final seen = <String>{};
    final linkPattern = RegExp(
      r'<a\b([^>]*href=["\x27]([^"\x27]+)["\x27][^>]*)>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    for (final match in linkPattern.allMatches(html)) {
      final href = _decodeEntities(match.group(2) ?? '').trim();
      final lower = href.toLowerCase();
      final isFile =
          lower.contains('downloadattachurl') ||
          RegExp(r'\.(pdf|docx?|xlsx?|pptx?|zip|rar)(\?|$)').hasMatch(lower);
      if (!isFile) continue;
      final resolvedUri = baseUri.resolve(href);
      if (resolvedUri.scheme != 'https' && resolvedUri.scheme != 'http') {
        continue;
      }
      final resolved = resolvedUri.toString();
      if (!seen.add(resolved)) continue;
      final name = _cleanInline(_stripTags(match.group(3) ?? ''));
      result.add(
        AcademicNoticeAttachment(
          name: name.isNotEmpty ? name : resolved.split('/').last,
          url: resolved,
        ),
      );
    }
    return result;
  }

  static String _extractId(String url) {
    final match = RegExp(r'/info/(\d+)/(\d+)\.htm').firstMatch(url);
    if (match != null) return '${match.group(1)}-${match.group(2)}';
    return url;
  }

  static String? _extractAttr(String attrs, String name) {
    final match = RegExp(
      '\\b$name=["\']([^"\']*)["\']',
      caseSensitive: false,
    ).firstMatch(attrs);
    return match?.group(1);
  }

  static String _stripTags(String html) =>
      html.replaceAll(RegExp(r'<[^>]+>'), '');

  static String _cleanInline(String text) => _decodeEntities(text)
      .replaceAll(RegExp(r'[\t\r\n\u00a0 ]+'), ' ')
      .trim();

  static String _decodeEntities(String input) {
    var out = input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&ldquo;', '“')
        .replaceAll('&rdquo;', '”')
        .replaceAll('&lsquo;', '‘')
        .replaceAll('&rsquo;', '’')
        .replaceAll('&mdash;', '—')
        .replaceAll('&ndash;', '–');
    out = out.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      return _isValidUnicodeScalar(code) ? String.fromCharCode(code!) : m.group(0)!;
    });
    out = out.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      return _isValidUnicodeScalar(code) ? String.fromCharCode(code!) : m.group(0)!;
    });
    return out;
  }

  static bool _isValidUnicodeScalar(int? code) =>
      code != null &&
      code >= 0 &&
      code <= 0x10FFFF &&
      (code < 0xD800 || code > 0xDFFF);
}
