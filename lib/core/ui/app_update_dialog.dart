import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/app_update_service.dart';
import '../../theme/palette.dart';
import 'actions.dart';
import 'paper_haptics.dart';
import 'paper_pressable.dart';
import 'reduced_glass.dart';
import 'warm_paper_dialog.dart';

typedef AppUpdateUrlLauncher = Future<bool> Function(Uri uri);

/// Optional test hook to intercept external browser launches for updates.
@visibleForTesting
AppUpdateUrlLauncher? debugAppUpdateUrlLauncherOverride;

Future<bool> defaultLaunchAppUpdateUrl(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

enum AppUpdateDialogAction { download, later, ignore }

const _updateDialogEnterDuration = Duration(milliseconds: 220);

/// Opens the update download URL in the system browser without `canLaunchUrl`
/// preflight or any in-app install permissions.
Future<bool> openAppUpdateDownloadUrl(
  BuildContext context,
  AppUpdateInfo info, {
  AppUpdateUrlLauncher? launcher,
}) async {
  var opened = false;
  try {
    final uri = info.downloadUri;
    if (uri.scheme.toLowerCase() == 'https' && uri.host.isNotEmpty) {
      final fn =
          launcher ??
          debugAppUpdateUrlLauncherOverride ??
          defaultLaunchAppUpdateUrl;
      opened = await fn(uri);
    }
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    showMessage(context, '暂时无法打开浏览器，请稍后再试');
  }
  return opened;
}

/// Shows a warm-paper update dialog matching the app's grouped/dialog tokens.
///
/// When [allowIgnore] is `true` (used by silent startup checks), an extra
/// subtle "忽略此版本" action is shown and persisted via [service].
Future<AppUpdateDialogAction?> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateInfo info,
  required AppVersionInfo currentVersion,
  bool allowIgnore = false,
  AppUpdateService? service,
  AppUpdateUrlLauncher? launcher,
}) async {
  final reduced = MediaQuery.disableAnimationsOf(context);
  final action = await showGeneralDialog<AppUpdateDialogAction>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭版本更新提示',
    barrierColor: Colors.transparent,
    transitionDuration: reduced ? Duration.zero : _updateDialogEnterDuration,
    pageBuilder: (dialogContext, _, _) => _AppUpdateDialogCard(
      info: info,
      currentVersion: currentVersion,
      allowIgnore: allowIgnore,
    ),
    transitionBuilder: (dialogContext, animation, _, child) {
      final disableMotion =
          reduced || MediaQuery.disableAnimationsOf(dialogContext);
      final reducedGlass = ReducedGlassScope.of(dialogContext);
      final dark = Theme.of(dialogContext).brightness == Brightness.dark;
      final double t;
      if (disableMotion) {
        t = 1.0;
      } else if (animation.status == AnimationStatus.reverse) {
        t = Curves.easeInCubic.transform(animation.value);
      } else {
        t = Curves.easeOutCubic.transform(animation.value);
      }

      final scrimColor = dark
          ? const Color(
              0xFF000000,
            ).withValues(alpha: (reducedGlass ? 0.56 : 0.46) * t)
          : const Color(
              0xFF181816,
            ).withValues(alpha: (reducedGlass ? 0.30 : 0.22) * t);
      final sigma = 4.0 * t;
      final skipBlur = disableMotion || reducedGlass || t <= 0.01;
      Widget backdrop = ColoredBox(color: scrimColor);
      if (!skipBlur) {
        backdrop = BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: backdrop,
        );
      }

      final scale = disableMotion ? 1.0 : lerpDouble(0.95, 1.0, t)!;
      final opacity = disableMotion ? 1.0 : t.clamp(0.0, 1.0);
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (ModalRoute.isCurrentOf(dialogContext) == true) {
                  Navigator.of(dialogContext).pop(AppUpdateDialogAction.later);
                }
              },
              child: backdrop,
            ),
          ),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 24,
                ),
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(scale: scale, child: child),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  if (action == AppUpdateDialogAction.ignore) {
    await (service ?? AppUpdateService()).ignoreBuildNumber(
      info.latestBuildNumber,
    );
  } else if (action == AppUpdateDialogAction.download && context.mounted) {
    await openAppUpdateDownloadUrl(context, info, launcher: launcher);
  }
  return action;
}

class _AppUpdateDialogCard extends StatelessWidget {
  const _AppUpdateDialogCard({
    required this.info,
    required this.currentVersion,
    required this.allowIgnore,
  });

  final AppUpdateInfo info;
  final AppVersionInfo currentVersion;
  final bool allowIgnore;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark
        ? WarmPaperFloatTokens.darkInk
        : WarmPaperFloatTokens.lightInk;
    final secondary = dark
        ? WarmPaperFloatTokens.darkSecondary
        : WarmPaperFloatTokens.lightSecondary;
    final muted = dark ? const Color(0xFF9E9B94) : WarmPaper.inkMuted;
    final meta = info.updatedAt == null
        ? '当前版本 v${currentVersion.versionName}'
        : '当前 v${currentVersion.versionName} · ${info.updatedAt}';

    final secondaryBg = dark
        ? const Color(0xFF2C2B28)
        : const Color(0xFFEFECE5);
    final secondaryFg = dark
        ? const Color(0xFFE4E0D8)
        : WarmPaperFloatTokens.lightSecondary;
    final secondaryBorder = dark ? const Color(0x1FFFFFFF) : WarmPaper.hairline;

    final primaryBg = dark
        ? const Color(0xFFE8E2D6)
        : WarmPaperFloatTokens.lightInk;
    final primaryFg = dark ? const Color(0xFF201F1B) : const Color(0xFFFCFBF8);
    final primaryBorder = dark ? const Color(0x33FFFFFF) : Colors.transparent;

    return Semantics(
      container: true,
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: '发现新版本 v${info.latestVersion}',
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: WarmPaperFloatSurface(
            key: const ValueKey('app-update-dialog-card'),
            radius: 28,
            blurSigma: 22,
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '发现新版本 v${info.latestVersion}',
                    style: TextStyle(
                      fontSize: 20.5,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      letterSpacing: -0.25,
                      color: ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    meta,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (info.releaseNotes.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    for (var i = 0; i < info.releaseNotes.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 8, right: 8),
                            child: SizedBox.square(
                              dimension: 4.5,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: muted,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              info.releaseNotes[i],
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                                height: 1.55,
                                color: secondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ] else ...[
                    const SizedBox(height: 12),
                    Text(
                      '包含问题修复与体验优化，可前往浏览器下载最新安装包。',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        height: 1.55,
                        color: secondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: _UpdateActionButton(
                          key: const ValueKey('app-update-later'),
                          label: allowIgnore ? '稍后再说' : '暂不更新',
                          background: secondaryBg,
                          foreground: secondaryFg,
                          border: secondaryBorder,
                          isPrimary: false,
                          onPressed: () => Navigator.of(
                            context,
                          ).pop(AppUpdateDialogAction.later),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _UpdateActionButton(
                          key: const ValueKey('app-update-download'),
                          label: allowIgnore ? '前往下载' : '前往浏览器下载',
                          background: primaryBg,
                          foreground: primaryFg,
                          border: primaryBorder,
                          isPrimary: true,
                          onPressed: () => Navigator.of(
                            context,
                          ).pop(AppUpdateDialogAction.download),
                        ),
                      ),
                    ],
                  ),
                  if (allowIgnore) ...[
                    const SizedBox(height: 10),
                    Center(
                      child: PaperPressable(
                        key: const ValueKey('app-update-ignore'),
                        weight: PressWeight.light,
                        borderRadius: BorderRadius.circular(10),
                        haptic: false,
                        onTap: () {
                          PaperHaptics.tick();
                          Navigator.of(
                            context,
                          ).pop(AppUpdateDialogAction.ignore);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Text(
                            '忽略此版本',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateActionButton extends StatelessWidget {
  const _UpdateActionButton({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    required this.border,
    required this.isPrimary,
    required this.onPressed,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color border;
  final bool isPrimary;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: PaperPressable(
        weight: PressWeight.medium,
        borderRadius: BorderRadius.circular(15),
        haptic: false,
        onTap: () {
          if (isPrimary) {
            PaperHaptics.confirm();
          } else {
            PaperHaptics.tick();
          }
          onPressed();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: background,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(15),
                side: BorderSide(color: border, width: 0.8),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: foreground,
                    ),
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
