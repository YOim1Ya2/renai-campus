import 'package:flutter/material.dart';

import '../../data/tjrac_api.dart';
import '../../theme/palette.dart';
import '../app_state.dart';
import 'actions.dart';
import 'dot_matrix_loader.dart';
import 'paper_haptics.dart';
import 'paper_pressable.dart';

part 'today_card.dart';

class PortalPageHeader extends StatelessWidget {
  const PortalPageHeader({super.key, required this.title, required this.state, required this.refresh, this.subtitle, this.alignRefreshToTitle = false});
  final bool alignRefreshToTitle;
  final String title;
  final String? subtitle;
  final AppState state;
  final Future<void> Function() refresh;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.headlineSmall),
                  if (!alignRefreshToTitle && subtitle != null)
                    Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              key: ValueKey('refresh-$title'),
              tooltip: '刷新',
              onPressed: state.busy
                  ? null
                  : () {
                      PaperHaptics.tap();
                      runPortalAction(context, state, refresh);
                    },
              icon: state.busy
                  ? const DotMatrixLoader(size: 16)
                  : const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        if (alignRefreshToTitle && subtitle != null)
          Text(
            subtitle!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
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
