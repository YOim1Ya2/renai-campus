import 'package:flutter/material.dart';

import '../../core/platform/external_app_launcher.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../theme/palette.dart';

class YixiaoyuanShortcuts extends StatefulWidget {
  const YixiaoyuanShortcuts({
    super.key,
    this.today = false,
    this.launcher = const MethodChannelExternalAppLauncher(),
  });

  final bool today;
  final ExternalAppLauncher launcher;

  @override
  State<YixiaoyuanShortcuts> createState() => _YixiaoyuanShortcutsState();
}

class _YixiaoyuanShortcutsState extends State<YixiaoyuanShortcuts> {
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
          final warm = isWarmToday(context);
          final colors = Theme.of(context).colorScheme;
          final install = await showModalBottomSheet<bool>(
            context: context,
            backgroundColor: warm ? WarmPaper.card : colors.surface,
            showDragHandle: false,
            isScrollControlled: true,
            useSafeArea: true,
            shape: RoundedRectangleBorder(
              side: warm
                  ? const BorderSide(color: WarmPaper.border)
                  : BorderSide.none,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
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
    final codes = _Shortcut(
      title: '付款码',
      icon: Icons.qr_code_rounded,
      primary: true,
      today: widget.today,
      onTap: _open,
    );
    final power = _Shortcut(
      title: '宿舍电费',
      icon: Icons.bolt_rounded,
      primary: false,
      today: widget.today,
      onTap: _open,
    );
    final fontSize = MediaQuery.textScalerOf(context).scale(15);
    return LayoutBuilder(
      builder: (context, bounds) {
        final minimumCardWidth = 48 + 6 * fontSize;
        if (bounds.maxWidth < 2 * minimumCardWidth + 12) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [codes, const SizedBox(height: 12), power],
          );
        }
        final row = Row(
          crossAxisAlignment: widget.today
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.center,
          children: [
            Expanded(child: codes),
            const SizedBox(width: 12),
            Expanded(child: power),
          ],
        );
        return widget.today ? IntrinsicHeight(child: row) : row;
      },
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.title,
    required this.icon,
    required this.primary,
    required this.today,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final bool today;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final warm = isWarmToday(context);
    final colors = Theme.of(context).colorScheme;
    final foreground = primary
        ? (today || warm ? WarmPaper.card : colors.onPrimary)
        : (warm ? WarmPaper.ink : colors.onSurface);
    final secondary = primary
        ? (today || warm
              ? const Color(0xFFD7D4CB)
              : colors.onPrimary.withValues(alpha: 0.72))
        : (warm ? WarmPaper.inkMuted : colors.onSurfaceVariant);
    final content = Padding(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: today ? 12 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (today && !primary)
                CustomPaint(
                  size: const Size.square(26),
                  painter: _BoltOutline(foreground),
                )
              else
                Icon(icon, size: 26, color: foreground),
              const Spacer(),
              Icon(Icons.north_east_rounded, size: 16, color: secondary),
            ],
          ),
          SizedBox(height: today ? 6 : 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              height: 1.35,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ],
      ),
    );
    if (today) return TodayCard(payment: primary, onTap: onTap, child: content);
    final cardColor = primary
        ? (warm ? WarmPaper.ink : colors.primary)
        : (warm ? WarmPaper.card : colors.surfaceContainerLowest);
    final border = warm ? WarmPaper.border : colors.outlineVariant;
    return PaperPressable(
      weight: PressWeight.medium,
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Material(
        color: cardColor,
        shape: RoundedRectangleBorder(
          side: primary
              ? BorderSide.none
              : BorderSide(color: border, width: 0.85),
          borderRadius: BorderRadius.circular(18),
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}

// The Material bolt_outlined glyph has a solid fill.
class _BoltOutline extends CustomPainter {
  const _BoltOutline(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(15, 3)
      ..lineTo(5.5, 14)
      ..lineTo(12, 14)
      ..lineTo(10.5, 23)
      ..lineTo(20.5, 11)
      ..lineTo(14, 11)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.8,
    );
  }

  @override
  bool shouldRepaint(_BoltOutline oldDelegate) => color != oldDelegate.color;
}

class _InstallSheet extends StatelessWidget {
  const _InstallSheet();

  @override
  Widget build(BuildContext context) {
    final warm = isWarmToday(context);
    final colors = Theme.of(context).colorScheme;
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final surface = warm ? WarmPaper.card : colors.surface;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: warm
                      ? WarmPaper.inkMuted.withValues(alpha: 0.35)
                      : colors.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 20),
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
                backgroundColor: warm ? WarmPaper.ink : colors.primary,
                foregroundColor: warm ? surface : colors.onPrimary,
                minimumSize: const Size(0, 50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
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
      ),
    );
  }
}
