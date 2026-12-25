import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/platform/external_app_launcher.dart';
import '../../core/ui/actions.dart';

const _paper = Color(0xFFFCFBF8);
const _ink = Color(0xFF181816);
const _muted = Color(0xFF6E6C66);
const _line = BorderSide(color: Color(0xFFE5E2D9));

class YixiaoyuanShortcuts extends StatefulWidget {
  const YixiaoyuanShortcuts({
    super.key,
    this.launcher = const MethodChannelExternalAppLauncher(),
  });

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
      unawaited(HapticFeedback.lightImpact());
      final launcher = widget.launcher;
      final result = await launcher.launchPackage(yixiaoyuanPackageName);
      if (!mounted) return;
      switch (result) {
        case LaunchResult.launched:
          return;
        case LaunchResult.failed:
          showMessage(context, '暂时无法打开易校园，请稍后重试');
        case LaunchResult.notInstalled:
          final install = await showModalBottomSheet<bool>(
            context: context,
            backgroundColor: _paper,
            isScrollControlled: true,
            useSafeArea: true,
            shape: const RoundedRectangleBorder(
              side: _line,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
      title: '用水码 / 付款码',
      icon: Icons.qr_code_rounded,
      primary: true,
      onTap: _open,
    );
    final power = _Shortcut(
      title: '宿舍电费',
      icon: Icons.bolt_rounded,
      primary: false,
      onTap: _open,
    );
    final fontSize = MediaQuery.textScalerOf(context).scale(15);
    return LayoutBuilder(
      builder: (context, bounds) {
        // Each label needs up to seven characters plus its horizontal insets.
        final minimumCardWidth = 32 + 7 * fontSize;
        if (bounds.maxWidth < 2 * minimumCardWidth + 12) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [codes, const SizedBox(height: 12), power],
          );
        }
        return Row(
          children: [
            Expanded(child: codes),
            const SizedBox(width: 12),
            Expanded(child: power),
          ],
        );
      },
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.title,
    required this.icon,
    required this.primary,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = primary ? _paper : _ink;
    final secondary = primary ? const Color(0xFFD7D4CB) : _muted;
    return Material(
      color: primary ? _ink : _paper,
      shape: RoundedRectangleBorder(
        side: primary ? BorderSide.none : _line,
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 26, color: foreground),
                  const Spacer(),
                  Icon(Icons.north_east_rounded, size: 16, color: secondary),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
              const SizedBox(height: 4),
              Text('易校园', style: TextStyle(color: secondary, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstallSheet extends StatelessWidget {
  const _InstallSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '未检测到易校园',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '用水码与宿舍电费需通过易校园使用',
              style: TextStyle(fontSize: 14, height: 1.5, color: _muted),
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _ink,
                foregroundColor: _paper,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('前往应用商店下载'),
            ),
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _muted),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('暂不安装'),
            ),
          ],
        ),
      ),
    );
  }
}
