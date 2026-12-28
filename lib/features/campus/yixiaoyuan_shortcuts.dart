import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/platform/external_app_launcher.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/warm_glass_sheet.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../theme/palette.dart';

/// Single honest external-app row embedded in CampusScreen's "外部校园应用"
/// grouped card, reusing the original 易校园 launch and install-sheet flow.
class YixiaoyuanExternalRow extends StatefulWidget {
  const YixiaoyuanExternalRow({
    super.key,
    this.rowKey = const ValueKey('campus-yixiaoyuan'),
    this.launcher = const MethodChannelExternalAppLauncher(),
  });

  final Key? rowKey;
  final ExternalAppLauncher launcher;

  @override
  State<YixiaoyuanExternalRow> createState() => _YixiaoyuanExternalRowState();
}

class _YixiaoyuanExternalRowState extends State<YixiaoyuanExternalRow> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      final launcher = widget.launcher;
      final result = await launcher.launchPackage(yixiaoyuanPackageName);
      if (!mounted) return;
      switch (result) {
        case LaunchResult.launched:
          return;
        case LaunchResult.failed:
          showMessage(context, '暂时无法打开易校园，请稍后重试');
        case LaunchResult.notInstalled:
          final install = await showWarmGlassSheet<bool>(
            context: context,
            barrierLabel: '关闭安装提示',
            semanticLabel: '未检测到易校园',
            builder: (_) => const _InstallSheet(),
          );
          if (!mounted || install != true) return;
          final opened = await launcher.openAppMarket(yixiaoyuanPackageName);
          if (mounted && !opened) {
            showMessage(context, '请手动在应用商店搜索“易校园”下载');
          }
      }
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);

    final rowTitleStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: 15.5,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: warm ? WarmPaper.ink : colors.onSurface,
    );
    final rowSubtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      color: warm ? WarmPaper.inkMuted : colors.onSurfaceVariant,
    );
    final arrowColor = dark
        ? colors.onSurfaceVariant.withValues(alpha: 0.35)
        : (warm
              ? WarmPaper.inkMuted.withValues(alpha: 0.38)
              : colors.onSurfaceVariant.withValues(alpha: 0.38));

    return WarmGroupRow(
      key: widget.rowKey,
      minHeight: 70,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      leading: WarmIconBadge(
        icon: CupertinoIcons.qrcode,
        background: warm
            ? const Color(0xFFF4EEE2)
            : (dark ? const Color(0xFF30281F) : colors.primaryContainer),
        foreground: warm
            ? const Color(0xFF9A6B2F)
            : (dark ? const Color(0xFFE6BE84) : colors.onPrimaryContainer),
      ),
      title: Text('易校园', style: rowTitleStyle),
      subtitle: Text('付款码 · 宿舍电费', style: rowSubtitleStyle),
      trailing: Icon(
        CupertinoIcons.arrow_up_right,
        size: 15,
        color: arrowColor,
      ),
      onTap: _open,
    );
  }
}

class _InstallSheet extends StatelessWidget {
  const _InstallSheet();

  @override
  Widget build(BuildContext context) {
    final warm = isWarmToday(context);
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final isDarkNeutral =
        dark && HSLColor.fromColor(colors.primary).saturation < 0.15;
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final surface = warm ? WarmPaper.card : colors.surface;
    final primaryBg = isDarkNeutral
        ? const Color(0xFF30302D)
        : (warm ? WarmPaper.ink : colors.primary);
    final primaryFg = isDarkNeutral
        ? colors.onSurface
        : (warm ? surface : colors.onPrimary);
    final primarySide = isDarkNeutral
        ? const BorderSide(color: Color(0x2BFFFFFF), width: 0.85)
        : BorderSide.none;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '未检测到易校园',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '付款码与宿舍电费需通过易校园使用',
            style: TextStyle(fontSize: 14, height: 1.5, color: muted),
          ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: primaryBg,
              foregroundColor: primaryFg,
              side: primarySide,
              minimumSize: const Size(0, 50),
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('前往应用商店下载'),
          ),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: muted),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('暂不安装'),
          ),
        ],
      ),
    );
  }
}
