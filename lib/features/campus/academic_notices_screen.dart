import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_pull_to_refresh.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../data/academic_notice_api.dart';
import '../../data/academic_notice_models.dart';
import '../../theme/palette.dart';
import 'campus_external_links.dart';

class AcademicNoticesScreen extends StatefulWidget {
  const AcademicNoticesScreen({
    super.key,
    this.api,
    this.urlLauncher,
    this.imageBuilder,
  });

  /// Optional injected API client (caller retains ownership when supplied).
  final AcademicNoticeApi? api;
  final CampusUrlLauncher? urlLauncher;
  final Widget Function(BuildContext context, String url, String alt)?
  imageBuilder;

  @override
  State<AcademicNoticesScreen> createState() => _AcademicNoticesScreenState();
}

class _AcademicNoticesScreenState extends State<AcademicNoticesScreen> {
  late final AcademicNoticeApi _api;
  late final bool _ownsApi;

  List<AcademicNoticeSummary> _items = const [];
  String? _nextPageUrl;
  int? _totalCount;
  int _requestSeq = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ownsApi = widget.api == null;
    _api = widget.api ?? AcademicNoticeApi();
    _loadFirstPage();
  }

  @override
  void dispose() {
    if (_ownsApi) _api.close();
    super.dispose();
  }

  Future<void> _loadFirstPage() async {
    final seq = ++_requestSeq;
    if (mounted) {
      setState(() {
        _loading = _items.isEmpty;
        _loadingMore = false;
        _error = null;
      });
    }
    try {
      final page = await _api.fetchList();
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _items = page.items;
        _nextPageUrl = page.nextPageUrl;
        _totalCount = page.totalCount;
        _loading = false;
        _error = null;
      });
    } on AcademicNoticeException catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _error = '加载校园快讯失败，请稍后重试';
      });
    }
  }

  Future<void> _loadMore() async {
    final nextUrl = _nextPageUrl;
    if (nextUrl == null || _loadingMore) return;
    final seq = _requestSeq;
    setState(() {
      _loadingMore = true;
      _error = null;
    });
    try {
      final page = await _api.fetchList(pageUrl: nextUrl);
      if (!mounted || seq != _requestSeq) return;
      final existing = {for (final item in _items) item.detailUrl};
      final merged = [
        ..._items,
        for (final item in page.items)
          if (!existing.contains(item.detailUrl)) item,
      ];
      setState(() {
        _items = merged;
        _nextPageUrl = page.nextPageUrl;
        _totalCount = page.totalCount ?? _totalCount;
        _loadingMore = false;
        _error = null;
      });
    } on AcademicNoticeException catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loadingMore = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loadingMore = false;
        _error = '加载更多失败，请稍后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final dark = colors.brightness == Brightness.dark;
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('教务公告')),
      body: SafeArea(
        top: false,
        bottom: false,
        child: WarmScrollEdgeFade(
          topHeight: 14,
          child: WarmPullToRefresh(
            topOffset: 8,
            onRefresh: _loadFirstPage,
            child: SingleChildScrollView(
              physics: const TautBouncingScrollPhysics.pullToRefresh(),
              padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_loading && _items.isEmpty)
                    WarmGroupedCard(
                      key: const ValueKey('notices-loading-state'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 34,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.2),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '正在加载教务处校园快讯…',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 13.5,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_error != null && _items.isEmpty)
                    WarmGroupedCard(
                      key: const ValueKey('notices-error-state'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 30,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.exclamationmark_circle,
                              size: 28,
                              color: muted.withValues(alpha: 0.78),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '暂时无法获取快讯',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                color: muted,
                              ),
                            ),
                            const SizedBox(height: 16),
                            PaperPressable(
                              key: const ValueKey('notices-retry-button'),
                              weight: PressWeight.light,
                              borderRadius: BorderRadius.circular(999),
                              onTap: _loadFirstPage,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: dark
                                      ? const Color(0xFFF5F4EF)
                                      : (warm ? WarmPaper.ink : colors.primary),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '重试',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: dark
                                        ? const Color(0xFF181816)
                                        : (warm
                                              ? WarmPaper.card
                                              : colors.onPrimary),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_items.isEmpty)
                    WarmGroupedCard(
                      key: const ValueKey('notices-empty-state'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 34,
                        ),
                        child: Text(
                          '暂无校园快讯',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 14,
                            color: muted,
                          ),
                        ),
                      ),
                    )
                  else ...[
                    if (_error != null) ...[
                      WarmGroupedCard(
                        key: const ValueKey('notices-inline-error'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                CupertinoIcons.exclamationmark_circle,
                                size: 16,
                                color: colors.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 12.5,
                                    color: colors.error,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _loadFirstPage,
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(44, 32),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    WarmGroupedCard(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < _items.length; i++) ...[
                            if (i > 0)
                              const WarmCardDivider(indent: 16, endIndent: 16),
                            WarmGroupRow(
                              key: ValueKey('campus-notice-${_items[i].id}'),
                              minHeight: 68,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              title: Text(
                                _items[i].title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  height: 1.38,
                                  color: ink,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  '${_items[i].department} · ${_items[i].date}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w400,
                                    color: muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              trailing: const WarmChevron(),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => AcademicNoticeDetailScreen(
                                    summary: _items[i],
                                    api: _api,
                                    urlLauncher: widget.urlLauncher,
                                    imageBuilder: widget.imageBuilder,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_nextPageUrl != null) ...[
                      const SizedBox(height: 12),
                      Center(
                        child: PaperPressable(
                          key: const ValueKey('notices-load-more'),
                          weight: PressWeight.light,
                          borderRadius: BorderRadius.circular(999),
                          onTap: _loadMore,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: dark
                                  ? const Color(0xFF262624)
                                  : (warm
                                        ? WarmPaper.groove
                                        : colors.surfaceContainerHighest),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: _loadingMore
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    '加载更多',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: ink,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 16),
                  Text(
                    _totalCount != null
                        ? '来源：教务处 · 校园快讯（共 $_totalCount 条）'
                        : '来源：教务处 · 校园快讯',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AcademicNoticeDetailScreen extends StatefulWidget {
  const AcademicNoticeDetailScreen({
    super.key,
    required this.summary,
    this.api,
    this.initialDetail,
    this.urlLauncher,
    this.imageBuilder,
  });

  final AcademicNoticeSummary summary;
  final AcademicNoticeApi? api;
  final AcademicNoticeDetail? initialDetail;
  final CampusUrlLauncher? urlLauncher;
  final Widget Function(BuildContext context, String url, String alt)?
  imageBuilder;

  @override
  State<AcademicNoticeDetailScreen> createState() =>
      _AcademicNoticeDetailScreenState();
}

class _AcademicNoticeDetailScreenState
    extends State<AcademicNoticeDetailScreen> {
  AcademicNoticeApi? _ownedApi;
  AcademicNoticeDetail? _detail;
  bool _loading = false;
  String? _error;

  AcademicNoticeApi get _effectiveApi =>
      widget.api ?? (_ownedApi ??= AcademicNoticeApi());

  @override
  void initState() {
    super.initState();
    _detail = widget.initialDetail;
    if (_detail == null) {
      _loadDetail();
    }
  }

  @override
  void dispose() {
    _ownedApi?.close();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _effectiveApi.fetchDetail(widget.summary);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
        _error = null;
      });
    } on AcademicNoticeException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '正文加载失败，请稍后重试';
      });
    }
  }

  void _openImageViewer(BuildContext context, String url) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (routeContext) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: const Text('查看图片'),
          ),
          body: Center(
            child: InteractiveViewer(
              maxScale: 4,
              child: widget.imageBuilder?.call(routeContext, url, '') ??
                  Image.network(
                    url,
                    headers: {'Referer': widget.summary.detailUrl},
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      CupertinoIcons.photo,
                      color: Colors.white54,
                      size: 40,
                    ),
                  ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final detail = _detail;
    final displaySummary = detail?.summary ?? widget.summary;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('快讯正文'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Semantics(
              button: true,
              label: '在浏览器中查看原文',
              child: PaperPressable(
                key: const ValueKey('notice-detail-open-external'),
                weight: PressWeight.light,
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  PaperHaptics.tap();
                  openCampusExternalUrl(
                    context,
                    displaySummary.detailUrl,
                    launcher: widget.urlLauncher,
                  );
                },
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(
                    child: Icon(
                      CupertinoIcons.arrow_up_right,
                      size: 19,
                      color: ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: WarmScrollEdgeFade(
          topHeight: 14,
          child: SingleChildScrollView(
            physics: const TautBouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SelectionArea(
                  child: WarmGroupedCard(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
                      child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          displaySummary.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            height: 1.38,
                            color: ink,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${displaySummary.department} · ${displaySummary.date}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w400,
                            color: muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Container(
                          height: 0.5,
                          margin: const EdgeInsets.symmetric(vertical: 16),
                          color: warmCardDividerColor(context),
                        ),
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 28),
                            child: Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                ),
                              ),
                            ),
                          )
                        else if (_error != null)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 8),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 13,
                                  color: muted,
                                ),
                              ),
                              const SizedBox(height: 12),
                              PaperPressable(
                                weight: PressWeight.light,
                                borderRadius: BorderRadius.circular(999),
                                onTap: _loadDetail,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    '重试',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: ink,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        else if (detail == null || detail.blocks.isEmpty)
                          Text(
                            '正文暂无内容，可点击右上角查看原文',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 14.5,
                              color: muted,
                            ),
                          )
                        else
                          for (var i = 0; i < detail.blocks.length; i++) ...[
                            if (i > 0) const SizedBox(height: 12),
                            switch (detail.blocks[i]) {
                              AcademicNoticeTextBlock(:final text) => Text(
                                text,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w400,
                                  height: 1.65,
                                  color: ink,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              AcademicNoticeImageBlock(
                                :final url,
                                :final alt,
                              ) =>
                                _InlineNoticeImage(
                                  url: url,
                                  alt: alt,
                                  refererUrl: displaySummary.detailUrl,
                                  imageBuilder: widget.imageBuilder,
                                  onTap: () => _openImageViewer(context, url),
                                  muted: muted,
                                ),
                            },
                          ],
                      ],
                    ),
                  ),
                ),
                ),
                if (detail != null && detail.attachments.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  WarmGroupedCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (
                          var i = 0;
                          i < detail.attachments.length;
                          i++
                        ) ...[
                          if (i > 0)
                            const WarmCardDivider(indent: 16, endIndent: 16),
                          WarmGroupRow(
                            key: ValueKey('notice-detail-attachment-$i'),
                            minHeight: 60,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            leading: WarmIconBadge(
                              icon: CupertinoIcons.doc_text,
                              background: Colors.transparent,
                              foreground: warm
                                  ? const Color(0xFF7A5C38)
                                  : (dark
                                        ? const Color(0xFFDFBA88)
                                        : colors.onPrimaryContainer),
                            ),
                            title: Text(
                              detail.attachments[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: ink,
                              ),
                            ),
                            subtitle: Text(
                              detail.attachments[i].sizeLabel.isNotEmpty
                                  ? '附件 · ${detail.attachments[i].sizeLabel}'
                                  : '点击在浏览器中打开附件',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                            trailing: const WarmChevron(),
                            onTap: () => openCampusExternalUrl(
                              context,
                              detail.attachments[i].url,
                              launcher: widget.urlLauncher,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  '来源：教务处 · 校园快讯',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineNoticeImage extends StatelessWidget {
  const _InlineNoticeImage({
    required this.url,
    required this.alt,
    required this.refererUrl,
    required this.onTap,
    required this.muted,
    this.imageBuilder,
  });

  final String url;
  final String alt;
  final String refererUrl;
  final VoidCallback onTap;
  final Color muted;
  final Widget Function(BuildContext context, String url, String alt)?
  imageBuilder;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final placeholderBg = dark ? const Color(0xFF232320) : WarmPaper.groove;

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: imageBuilder?.call(context, url, alt) ??
            Image.network(
              url,
              key: ValueKey('notice-inline-image-$url'),
              headers: {'Referer': refererUrl},
              fit: BoxFit.fitWidth,
              width: double.infinity,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Container(
                  height: 140,
                  color: placeholderBg,
                  alignment: Alignment.center,
                  child: const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              },
              errorBuilder: (_, _, _) => Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 20,
                ),
                color: placeholderBg,
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.photo,
                      size: 22,
                      color: muted.withValues(alpha: 0.7),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '图片加载失败，可点右上角查看原文',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
            ),
      ),
    );
  }
}
