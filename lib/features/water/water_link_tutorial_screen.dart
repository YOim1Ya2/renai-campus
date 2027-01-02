// This project uses the SDK Material library and has no material_ui dependency.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoIcons;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/platform/external_app_launcher.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../theme/palette.dart';

enum WaterTutorialIllustration {
  stayOnWaterEntry,
  airplaneModeAndTap,
  errorPageCopyLink,
  returnAndSaveEncrypted,
}

/// Data model for each step in [WaterLinkTutorialScreen].
///
/// Reserves an optional [imageAssetPath] so any step can drop in a local image
/// asset later without changing page structure; defaults to zero-decode vector
/// mockups that adapt automatically to light/dark themes.
class WaterTutorialStep {
  const WaterTutorialStep({
    required this.number,
    required this.title,
    required this.description,
    required this.illustration,
    this.imageAssetPath,
  });

  final int number;
  final String title;
  final String description;
  final WaterTutorialIllustration illustration;
  final String? imageAssetPath;
}

const List<WaterTutorialStep> waterLinkTutorialSteps = [
  WaterTutorialStep(
    number: 1,
    title: '停在统一水控入口',
    description: '打开易校园，停留在能看到「统一水控」图标的应用页面，先不要点击。',
    illustration: WaterTutorialIllustration.stayOnWaterEntry,
  ),
  WaterTutorialStep(
    number: 2,
    title: '开启飞行模式并点击',
    description: '下拉控制中心开启「飞行模式」（彻底断网），随后立刻点击「统一水控」。',
    illustration: WaterTutorialIllustration.airplaneModeAndTap,
  ),
  WaterTutorialStep(
    number: 3,
    title: '报错页复制链接',
    description: '网页加载失败后，点右上角「···」菜单并选择「复制链接」，复制完成后关闭飞行模式。',
    illustration: WaterTutorialIllustration.errorPageCopyLink,
  ),
  WaterTutorialStep(
    number: 4,
    title: '返回仁爱校园粘贴保存',
    description: '切回仁爱校园粘贴保存，应用会自动转为加密长效入口，后续自动续期无需重复操作。',
    illustration: WaterTutorialIllustration.returnAndSaveEncrypted,
  ),
];

/// Secondary illustrated guide for obtaining a long-lived water-code link via
/// the 15-second airplane-mode copy flow.
class WaterLinkTutorialScreen extends StatelessWidget {
  const WaterLinkTutorialScreen({
    super.key,
    this.steps = waterLinkTutorialSteps,
  });

  final List<WaterTutorialStep> steps;

  Future<void> _openCampus(BuildContext context) async {
    PaperHaptics.tap();
    final result = await const MethodChannelExternalAppLauncher().launchPackage(
      yixiaoyuanPackageName,
    );
    if (result != LaunchResult.launched && context.mounted) {
      showMessage(context, '暂时无法打开易校园');
    }
  }

  void _returnToPaste(BuildContext context) {
    PaperHaptics.confirm();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final pageBg = dark
        ? colors.surface
        : (warm ? WarmPaper.paper : colors.surface);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final accent = dark ? const Color(0xFF5B9BFF) : const Color(0xFF356AC3);
    final barBg = dark
        ? colors.surfaceContainerLowest
        : (warm ? WarmPaper.card : colors.surfaceContainerLowest);
    final barBorder = dark
        ? const Color(0x1AFFFFFF)
        : (warm ? WarmPaper.border : colors.outlineVariant);

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        surfaceTintColor: Colors.transparent,
        title: const Text('长效水码获取教程'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPad = ((constraints.maxWidth - 720) / 2).clamp(
            20.0,
            double.infinity,
          );
          return ListView(
            physics: const TautBouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              horizontalPad,
              12,
              horizontalPad,
              24,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  '全程约 15 秒，免抓包、免无障碍；一次绑定即可自动续期。',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: muted,
                  ),
                ),
              ),
              for (var i = 0; i < steps.length; i++) ...[
                RepaintBoundary(
                  child: _TutorialStepCard(
                    step: steps[i],
                    accent: accent,
                    ink: ink,
                    muted: muted,
                    dark: dark,
                  ),
                ),
                if (i < steps.length - 1) const SizedBox(height: 14),
              ],
              const SizedBox(height: 14),
              RepaintBoundary(
                child: _TutorialNoteCard(
                  ink: ink,
                  muted: muted,
                  dark: dark,
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: barBg,
          border: Border(top: BorderSide(color: barBorder, width: 0.7)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Center(
              heightFactor: 1.0,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Row(
                  children: [
                    Expanded(
                      flex: 10,
                      child: _TutorialBottomButton(
                        key: const ValueKey('water-tutorial-open-campus'),
                        label: '去易校园操作',
                        secondary: true,
                        accent: accent,
                        dark: dark,
                        ink: ink,
                        borderColor: barBorder,
                        onTap: () => _openCampus(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 13,
                      child: _TutorialBottomButton(
                        key: const ValueKey('water-tutorial-return-paste'),
                        label: '我已复制，返回粘贴',
                        secondary: false,
                        accent: accent,
                        dark: dark,
                        ink: ink,
                        borderColor: barBorder,
                        onTap: () => _returnToPaste(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TutorialStepCard extends StatelessWidget {
  const _TutorialStepCard({
    required this.step,
    required this.accent,
    required this.ink,
    required this.muted,
    required this.dark,
  });

  final WaterTutorialStep step;
  final Color accent;
  final Color ink;
  final Color muted;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final badgeBg = accent.withValues(alpha: dark ? 0.22 : 0.12);
    return WarmGroupedCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: badgeBg,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: 24,
                    child: Center(
                      child: Text(
                        '${step.number}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    step.title,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: ink,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              step.description,
              style: TextStyle(
                fontSize: 13.5,
                color: muted,
                height: 1.48,
              ),
            ),
            const SizedBox(height: 12),
            if (step.imageAssetPath != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(step.imageAssetPath!, fit: BoxFit.cover),
              )
            else
              _TutorialMockupFrame(
                illustration: step.illustration,
                accent: accent,
                ink: ink,
                muted: muted,
                dark: dark,
              ),
          ],
        ),
      ),
    );
  }
}

class _TutorialNoteCard extends StatelessWidget {
  const _TutorialNoteCard({
    required this.ink,
    required this.muted,
    required this.dark,
  });

  final Color ink;
  final Color muted;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xFF1A1A18) : const Color(0xFFF6F3EC);
    final border = dark ? const Color(0x16FFFFFF) : WarmPaper.border;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: bg,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border, width: 0.7),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(CupertinoIcons.info_circle, size: 16, color: muted),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                '取码时建议关闭 VPN 或代理；水控链接包含个人账号标识，仅加密保存于本机，请勿分享给他人。',
                style: TextStyle(fontSize: 12.5, color: muted, height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TutorialBottomButton extends StatelessWidget {
  const _TutorialBottomButton({
    super.key,
    required this.label,
    required this.secondary,
    required this.accent,
    required this.dark,
    required this.ink,
    required this.borderColor,
    required this.onTap,
  });

  final String label;
  final bool secondary;
  final Color accent;
  final bool dark;
  final Color ink;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = secondary
        ? (dark ? const Color(0xFF262623) : WarmPaper.paper)
        : (dark ? const Color(0xFF23334B) : accent);
    final fg = secondary
        ? ink
        : (dark ? const Color(0xFF8AB8FF) : WarmPaper.card);
    final side = secondary
        ? BorderSide(color: borderColor, width: 0.85)
        : (dark
              ? const BorderSide(color: Color(0x595B9BFF), width: 0.85)
              : BorderSide.none);

    return PaperPressable(
      weight: PressWeight.light,
      borderRadius: BorderRadius.circular(15),
      haptic: false,
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: bg,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(15),
              side: side,
            ),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TutorialMockupFrame extends StatelessWidget {
  const _TutorialMockupFrame({
    required this.illustration,
    required this.accent,
    required this.ink,
    required this.muted,
    required this.dark,
  });

  final WaterTutorialIllustration illustration;
  final Color accent;
  final Color ink;
  final Color muted;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final canvasBg = dark ? const Color(0xFF171715) : const Color(0xFFF3F0E9);
    final surfaceBg = dark ? const Color(0xFF222220) : const Color(0xFFFCFBF8);
    final line = dark ? const Color(0x1CFFFFFF) : const Color(0x16181816);
    final warn = dark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final success = dark ? const Color(0xFF4ADE80) : const Color(0xFF2E6F40);

    final Widget inner = switch (illustration) {
      WaterTutorialIllustration.stayOnWaterEntry => _buildStep1(
        surfaceBg: surfaceBg,
        line: line,
        warn: warn,
      ),
      WaterTutorialIllustration.airplaneModeAndTap => _buildStep2(
        surfaceBg: surfaceBg,
        line: line,
        warn: warn,
      ),
      WaterTutorialIllustration.errorPageCopyLink => _buildStep3(
        surfaceBg: surfaceBg,
        line: line,
      ),
      WaterTutorialIllustration.returnAndSaveEncrypted => _buildStep4(
        surfaceBg: surfaceBg,
        line: line,
        success: success,
      ),
    };

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: canvasBg,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: line, width: 0.7),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: inner,
      ),
    );
  }

  Widget _buildStep1({
    required Color surfaceBg,
    required Color line,
    required Color warn,
  }) {
    Widget tile(IconData icon, String label, {bool highlighted = false}) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: ShapeDecoration(
            color: highlighted ? accent.withValues(alpha: dark ? 0.16 : 0.10) : surfaceBg,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: highlighted ? accent : line,
                width: highlighted ? 1.4 : 0.7,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: highlighted ? accent : muted),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
                    color: highlighted ? ink : muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '易校园 · 应用页',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
            const Spacer(),
            _TagPill(
              label: '先别点',
              fg: warn,
              bg: warn.withValues(alpha: dark ? 0.20 : 0.14),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            tile(CupertinoIcons.creditcard, '校园卡'),
            const SizedBox(width: 8),
            tile(CupertinoIcons.bolt, '宿舍电费'),
            const SizedBox(width: 8),
            tile(CupertinoIcons.drop_fill, '统一水控', highlighted: true),
            const SizedBox(width: 8),
            tile(CupertinoIcons.square_grid_2x2, '更多'),
          ],
        ),
      ],
    );
  }

  Widget _buildStep2({
    required Color surfaceBg,
    required Color line,
    required Color warn,
  }) {
    Widget ccTile(IconData icon, String label, {bool active = false}) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: ShapeDecoration(
            color: active ? warn.withValues(alpha: dark ? 0.24 : 0.16) : surfaceBg,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: active ? warn : line,
                width: active ? 1.3 : 0.7,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: active ? warn : muted),
              const SizedBox(width: 5),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? ink : muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ccTile(CupertinoIcons.airplane, '飞行模式 · 已开', active: true),
            const SizedBox(width: 8),
            ccTile(CupertinoIcons.wifi_slash, '网络已断开'),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(CupertinoIcons.arrow_down, size: 14, color: accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '断网后立刻点击「统一水控」',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep3({
    required Color surfaceBg,
    required Color line,
  }) {
    return Container(
      decoration: ShapeDecoration(
        color: surfaceBg,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: line, width: 0.7),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(CupertinoIcons.chevron_left, size: 14, color: muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '统一水控',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: ShapeDecoration(
                  color: accent.withValues(alpha: dark ? 0.22 : 0.12),
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: accent, width: 1.1),
                  ),
                ),
                child: Icon(CupertinoIcons.ellipsis, size: 14, color: accent),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(CupertinoIcons.wifi_exclamationmark, size: 16, color: muted),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '网页加载失败',
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: ShapeDecoration(
                  color: accent.withValues(alpha: dark ? 0.22 : 0.12),
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(color: accent, width: 1.1),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(CupertinoIcons.link, size: 13, color: accent),
                    const SizedBox(width: 5),
                    Text(
                      '复制链接',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '复制完成后即可关闭飞行模式',
            style: TextStyle(fontSize: 11, color: muted),
          ),
        ],
      ),
    );
  }

  Widget _buildStep4({
    required Color surfaceBg,
    required Color line,
    required Color success,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: ShapeDecoration(
            color: surfaceBg,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: line, width: 0.7),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Http://ykt.tjrac.edu.cn/uias/eschool/…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: muted),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '粘贴',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(CupertinoIcons.arrow_down, size: 13, color: success),
            const SizedBox(width: 6),
            _TagPill(
              icon: CupertinoIcons.lock_shield_fill,
              label: '已加密长效入口 · 自动续期',
              fg: success,
              bg: success.withValues(alpha: dark ? 0.20 : 0.12),
            ),
          ],
        ),
      ],
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({
    this.icon,
    required this.label,
    required this.fg,
    required this.bg,
  });

  final IconData? icon;
  final String label;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12.5, color: fg),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
