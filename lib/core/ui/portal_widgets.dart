import 'package:flutter/material.dart';

import '../../data/tjrac_api.dart';
import '../app_state.dart';
import 'actions.dart';

class PortalPageHeader extends StatelessWidget {
  const PortalPageHeader({super.key, required this.title, required this.state, required this.refresh, this.subtitle});
  final String title;
  final String? subtitle;
  final AppState state;
  final Future<void> Function() refresh;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              if (subtitle != null) Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        IconButton(
          key: ValueKey('refresh-$title'),
          tooltip: '刷新',
          onPressed: state.busy ? null : () => runPortalAction(context, state, refresh),
          icon: state.busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
  );
}

class NoticeBanner extends StatelessWidget {
  const NoticeBanner({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: colors.secondaryContainer, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: colors.onSecondaryContainer),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: colors.onSecondaryContainer))),
        ],
      ),
    );
  }
}

class PracticeNoticeBanner extends StatefulWidget {
  const PracticeNoticeBanner({super.key, required this.notes});
  final List<String> notes;

  @override
  State<PracticeNoticeBanner> createState() => _PracticeNoticeBannerState();
}

class _PracticeNoticeBannerState extends State<PracticeNoticeBanner> {
  static const _prefix = '实践教学：';
  bool _expanded = false;

  List<String> _normalizedItems() {
    final result = <String>[];
    for (final raw in widget.notes) {
      var text = raw.trim();
      if (text.startsWith(_prefix)) {
        text = text.substring(_prefix.length).trim();
      }
      if (text.isNotEmpty) {
        result.add(text);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final items = _normalizedItems();
    if (items.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final dividerColor = colors.outlineVariant;
    final itemStyle = TextStyle(
      color: colors.onSurfaceVariant,
      fontSize: 13,
      height: 1.35,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Material(
        color: colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: const ValueKey('practice-banner-toggle'),
              onTap: () => setState(() => _expanded = !_expanded),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 18, color: colors.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '实践教学 · ${items.length} 门',
                          style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w600),
                        ),
                      ),
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeInOut,
                        child: Icon(Icons.expand_more_rounded, size: 20, color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Divider(height: 1, thickness: 1, color: dividerColor),
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0) Divider(height: 1, thickness: 1, indent: 14, endIndent: 14, color: dividerColor),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Text(items[i], style: itemStyle),
                          ),
                        ],
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class LoginHint extends StatelessWidget {
  const LoginHint({super.key, required this.state, this.message = '登录教务后即可查看'});
  final AppState state;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.school_outlined, size: 48, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('login-button'),
            onPressed: () => openPortalLogin(context, state),
            icon: const Icon(Icons.login_rounded),
            label: const Text('登录教务'),
          ),
        ],
      ),
    ),
  );
}

class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.icon, required this.title, this.detail});
  final IconData icon;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 10),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (detail != null) ...[const SizedBox(height: 6), Text(detail!, textAlign: TextAlign.center)],
        ],
      ),
    ),
  );
}

String cachedHint(DateTime? time) {
  if (time == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '缓存于 ${time.year}-${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
}

typedef PortalExpired = ScheduleSessionExpiredException;
