import 'dart:async';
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
/// On Android when [AppUpdateInfo.apkDownloadUrls] is non-empty, offers in-app
/// download + SHA-256 verification + install with browser download fallback.
/// On iOS/other platforms or when no direct APK mirrors are provided, preserves
/// the original browser-redirect flow.
Future<AppUpdateDialogAction?> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateInfo info,
  required AppVersionInfo currentVersion,
  bool allowIgnore = false,
  AppUpdateService? service,
  AppUpdateUrlLauncher? launcher,
  AppUpdateDownloader? downloader,
}) async {
  final effectiveDownloader =
      downloader ?? service?.downloader ?? AppUpdateDownloader();
  final supportsInAppDownload =
      effectiveDownloader.isSupported && info.hasInAppDownloadUrls;
  final reduced = MediaQuery.disableAnimationsOf(context);
  final dismissible = ValueNotifier<bool>(true);

  AppUpdateDialogAction? action;
  try {
    action = await showGeneralDialog<AppUpdateDialogAction>(
      context: context,
      barrierDismissible: false,
      barrierLabel: '关闭版本更新提示',
      barrierColor: Colors.transparent,
      transitionDuration: reduced ? Duration.zero : _updateDialogEnterDuration,
      pageBuilder: (dialogContext, _, _) => _AppUpdateDialogCard(
        info: info,
        currentVersion: currentVersion,
        allowIgnore: allowIgnore,
        supportsInAppDownload: supportsInAppDownload,
        downloader: effectiveDownloader,
        dismissible: dismissible,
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
                  if (!dismissible.value) return;
                  if (ModalRoute.isCurrentOf(dialogContext) == true) {
                    Navigator.of(
                      dialogContext,
                    ).pop(AppUpdateDialogAction.later);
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
  } finally {
    dismissible.dispose();
  }

  if (action == AppUpdateDialogAction.ignore) {
    await (service ?? AppUpdateService()).ignoreBuildNumber(
      info.latestBuildNumber,
    );
  } else if (action == AppUpdateDialogAction.download && context.mounted) {
    await openAppUpdateDownloadUrl(context, info, launcher: launcher);
  }
  return action;
}

enum _InAppUpdatePhase {
  idle,
  downloading,
  verifying,
  needsPermission,
  installerLaunched,
  error,
}

class _AppUpdateDialogCard extends StatefulWidget {
  const _AppUpdateDialogCard({
    required this.info,
    required this.currentVersion,
    required this.allowIgnore,
    required this.supportsInAppDownload,
    required this.downloader,
    required this.dismissible,
  });

  final AppUpdateInfo info;
  final AppVersionInfo currentVersion;
  final bool allowIgnore;
  final bool supportsInAppDownload;
  final AppUpdateDownloader downloader;
  final ValueNotifier<bool> dismissible;

  @override
  State<_AppUpdateDialogCard> createState() => _AppUpdateDialogCardState();
}

class _AppUpdateDialogCardState extends State<_AppUpdateDialogCard>
    with WidgetsBindingObserver {
  _InAppUpdatePhase _phase = _InAppUpdatePhase.idle;
  AppUpdateDownloadProgress? _progress;
  AppUpdateCancelToken? _cancelToken;
  String? _downloadedApkPath;
  String? _errorMessage;
  String? _statusNotice;
  bool _checkingPermissionOnResume = false;
  bool _returnedWithoutPermission = false;

  bool get _isBusy =>
      _phase == _InAppUpdatePhase.downloading ||
      _phase == _InAppUpdatePhase.verifying;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelToken?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _phase == _InAppUpdatePhase.needsPermission &&
        _downloadedApkPath != null &&
        !_checkingPermissionOnResume) {
      unawaited(_recheckPermissionAndInstall());
    }
  }

  void _setPhase(_InAppUpdatePhase next) {
    _phase = next;
    widget.dismissible.value = !_isBusy;
  }

  Future<void> _startInAppDownload() async {
    if (_isBusy) return;
    final token = AppUpdateCancelToken();
    setState(() {
      _cancelToken = token;
      _errorMessage = null;
      _statusNotice = null;
      _returnedWithoutPermission = false;
      _progress = AppUpdateDownloadProgress(
        phase: AppUpdateDownloadPhase.downloading,
        receivedBytes: 0,
        totalBytes: widget.info.apkSizeBytes,
        sourceIndex: 0,
        sourceCount: widget.info.apkDownloadUrls.length,
      );
      _setPhase(_InAppUpdatePhase.downloading);
    });

    final result = await widget.downloader.download(
      widget.info,
      cancelToken: token,
      onProgress: (progress) {
        if (!mounted || token.isCancelled) return;
        setState(() {
          _progress = progress;
          _setPhase(
            progress.phase == AppUpdateDownloadPhase.verifying
                ? _InAppUpdatePhase.verifying
                : _InAppUpdatePhase.downloading,
          );
        });
      },
    );

    if (!mounted) return;
    _cancelToken = null;

    switch (result.outcome) {
      case AppUpdateDownloadOutcome.ready:
        final filePath = result.filePath;
        if (filePath == null || filePath.isEmpty) {
          setState(() {
            _errorMessage = '下载结果异常，请改用浏览器下载';
            _setPhase(_InAppUpdatePhase.error);
          });
          return;
        }
        _downloadedApkPath = filePath;
        await _checkPermissionAndInstall(filePath);
      case AppUpdateDownloadOutcome.cancelled:
        setState(() {
          _progress = null;
          _statusNotice = '已取消下载';
          _setPhase(_InAppUpdatePhase.idle);
        });
      case AppUpdateDownloadOutcome.unsupported:
      case AppUpdateDownloadOutcome.failed:
        setState(() {
          _progress = null;
          _errorMessage = result.errorMessage ?? '应用内下载失败，请改用浏览器下载';
          _setPhase(_InAppUpdatePhase.error);
        });
    }
  }

  void _cancelDownload() {
    _cancelToken?.cancel();
  }

  Future<void> _checkPermissionAndInstall(String filePath) async {
    final canInstall = await widget.downloader.canRequestPackageInstalls();
    if (!mounted) return;
    if (!canInstall) {
      setState(() {
        _returnedWithoutPermission = false;
        _setPhase(_InAppUpdatePhase.needsPermission);
      });
      return;
    }
    await _launchInstaller(filePath);
  }

  Future<void> _recheckPermissionAndInstall() async {
    final filePath = _downloadedApkPath;
    if (filePath == null) return;
    _checkingPermissionOnResume = true;
    try {
      final canInstall = await widget.downloader.canRequestPackageInstalls();
      if (!mounted) return;
      if (canInstall) {
        await _launchInstaller(filePath);
      } else {
        setState(() {
          _returnedWithoutPermission = true;
        });
      }
    } finally {
      _checkingPermissionOnResume = false;
    }
  }

  Future<void> _openUnknownSourcesSettings() async {
    final opened = await widget.downloader.openUnknownSourcesSettings();
    if (!mounted) return;
    if (!opened) {
      setState(() {
        _errorMessage = '无法打开系统安装权限设置，请改用浏览器下载';
        _setPhase(_InAppUpdatePhase.error);
      });
    }
  }

  Future<void> _launchInstaller(String filePath) async {
    final launched = await widget.downloader.installApk(filePath);
    if (!mounted) return;
    if (launched) {
      setState(() {
        _errorMessage = null;
        _setPhase(_InAppUpdatePhase.installerLaunched);
      });
    } else {
      setState(() {
        _errorMessage = '无法拉起系统安装器，请改用浏览器下载安装包';
        _setPhase(_InAppUpdatePhase.error);
      });
    }
  }

  String _buildMetaLine() {
    final parts = <String>[
      widget.info.updatedAt == null
          ? '当前版本 v${widget.currentVersion.versionName}'
          : '当前 v${widget.currentVersion.versionName}',
    ];
    if (widget.info.updatedAt != null) {
      parts.add(widget.info.updatedAt!);
    }
    final size = widget.info.apkSizeBytes;
    if (widget.supportsInAppDownload && size != null && size > 0) {
      parts.add(_formatBytes(size));
    }
    return parts.join(' · ');
  }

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
    final meta = _buildMetaLine();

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

    return PopScope(
      canPop: !_isBusy,
      child: Semantics(
        container: true,
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: true,
        label: '发现新版本 v${widget.info.latestVersion}',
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
                      '发现新版本 v${widget.info.latestVersion}',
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
                    ..._buildBody(
                      context: context,
                      dark: dark,
                      ink: ink,
                      secondary: secondary,
                      muted: muted,
                      primaryBg: primaryBg,
                      primaryFg: primaryFg,
                      primaryBorder: primaryBorder,
                      secondaryBg: secondaryBg,
                      secondaryFg: secondaryFg,
                      secondaryBorder: secondaryBorder,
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

  List<Widget> _buildBody({
    required BuildContext context,
    required bool dark,
    required Color ink,
    required Color secondary,
    required Color muted,
    required Color primaryBg,
    required Color primaryFg,
    required Color primaryBorder,
    required Color secondaryBg,
    required Color secondaryFg,
    required Color secondaryBorder,
  }) {
    switch (_phase) {
      case _InAppUpdatePhase.idle:
        return _buildIdleBody(
          context: context,
          secondary: secondary,
          muted: muted,
          primaryBg: primaryBg,
          primaryFg: primaryFg,
          primaryBorder: primaryBorder,
          secondaryBg: secondaryBg,
          secondaryFg: secondaryFg,
          secondaryBorder: secondaryBorder,
        );
      case _InAppUpdatePhase.downloading:
      case _InAppUpdatePhase.verifying:
        return _buildProgressBody(
          context: context,
          dark: dark,
          ink: ink,
          secondary: secondary,
          muted: muted,
          primaryBg: primaryBg,
          secondaryBg: secondaryBg,
          secondaryFg: secondaryFg,
          secondaryBorder: secondaryBorder,
        );
      case _InAppUpdatePhase.needsPermission:
        return _buildPermissionBody(
          context: context,
          dark: dark,
          ink: ink,
          secondary: secondary,
          muted: muted,
          primaryBg: primaryBg,
          primaryFg: primaryFg,
          primaryBorder: primaryBorder,
          secondaryBg: secondaryBg,
          secondaryFg: secondaryFg,
          secondaryBorder: secondaryBorder,
        );
      case _InAppUpdatePhase.installerLaunched:
        return _buildInstallerLaunchedBody(
          context: context,
          dark: dark,
          ink: ink,
          secondary: secondary,
          muted: muted,
          primaryBg: primaryBg,
          primaryFg: primaryFg,
          primaryBorder: primaryBorder,
          secondaryBg: secondaryBg,
          secondaryFg: secondaryFg,
          secondaryBorder: secondaryBorder,
        );
      case _InAppUpdatePhase.error:
        return _buildErrorBody(
          context: context,
          dark: dark,
          secondary: secondary,
          muted: muted,
          primaryBg: primaryBg,
          primaryFg: primaryFg,
          primaryBorder: primaryBorder,
          secondaryBg: secondaryBg,
          secondaryFg: secondaryFg,
          secondaryBorder: secondaryBorder,
        );
    }
  }

  List<Widget> _buildIdleBody({
    required BuildContext context,
    required Color secondary,
    required Color muted,
    required Color primaryBg,
    required Color primaryFg,
    required Color primaryBorder,
    required Color secondaryBg,
    required Color secondaryFg,
    required Color secondaryBorder,
  }) {
    final notes = widget.info.releaseNotes;
    return [
      if (notes.isNotEmpty) ...[
        const SizedBox(height: 14),
        for (var i = 0; i < notes.length; i++) ...[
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
                  notes[i],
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
          widget.supportsInAppDownload
              ? '包含问题修复与体验优化，可在应用内直接下载并覆盖更新。'
              : '包含问题修复与体验优化，可前往浏览器下载最新安装包。',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            height: 1.55,
            color: secondary,
          ),
        ),
      ],
      if (_statusNotice != null) ...[
        const SizedBox(height: 12),
        Text(
          _statusNotice!,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: muted,
          ),
        ),
      ],
      const SizedBox(height: 22),
      if (widget.supportsInAppDownload) ...[
        _UpdateActionButton(
          key: const ValueKey('app-update-in-app-download'),
          label: '立即更新（应用内下载）',
          background: primaryBg,
          foreground: primaryFg,
          border: primaryBorder,
          isPrimary: true,
          onPressed: _startInAppDownload,
        ),
        const SizedBox(height: 10),
        _UpdateActionButton(
          key: const ValueKey('app-update-later'),
          label: widget.allowIgnore ? '稍后再说' : '暂不更新',
          background: secondaryBg,
          foreground: secondaryFg,
          border: secondaryBorder,
          isPrimary: false,
          onPressed: () =>
              Navigator.of(context).pop(AppUpdateDialogAction.later),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            _SubtleTextAction(
              key: const ValueKey('app-update-browser-fallback'),
              label: '浏览器下载',
              color: secondary,
              onPressed: () =>
                  Navigator.of(context).pop(AppUpdateDialogAction.download),
            ),
            if (widget.allowIgnore) ...[
              Text('·', style: TextStyle(fontSize: 13, color: muted)),
              _SubtleTextAction(
                key: const ValueKey('app-update-ignore'),
                label: '忽略此版本',
                color: muted,
                onPressed: () =>
                    Navigator.of(context).pop(AppUpdateDialogAction.ignore),
              ),
            ],
          ],
        ),
      ] else ...[
        Row(
          children: [
            Expanded(
              child: _UpdateActionButton(
                key: const ValueKey('app-update-later'),
                label: widget.allowIgnore ? '稍后再说' : '暂不更新',
                background: secondaryBg,
                foreground: secondaryFg,
                border: secondaryBorder,
                isPrimary: false,
                onPressed: () =>
                    Navigator.of(context).pop(AppUpdateDialogAction.later),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _UpdateActionButton(
                key: const ValueKey('app-update-download'),
                label: widget.allowIgnore ? '前往下载' : '前往浏览器下载',
                background: primaryBg,
                foreground: primaryFg,
                border: primaryBorder,
                isPrimary: true,
                onPressed: () =>
                    Navigator.of(context).pop(AppUpdateDialogAction.download),
              ),
            ),
          ],
        ),
        if (widget.allowIgnore) ...[
          const SizedBox(height: 10),
          Center(
            child: _SubtleTextAction(
              key: const ValueKey('app-update-ignore'),
              label: '忽略此版本',
              color: muted,
              onPressed: () =>
                  Navigator.of(context).pop(AppUpdateDialogAction.ignore),
            ),
          ),
        ],
      ],
    ];
  }

  List<Widget> _buildProgressBody({
    required BuildContext context,
    required bool dark,
    required Color ink,
    required Color secondary,
    required Color muted,
    required Color primaryBg,
    required Color secondaryBg,
    required Color secondaryFg,
    required Color secondaryBorder,
  }) {
    final progress = _progress;
    final isVerifying = _phase == _InAppUpdatePhase.verifying;
    final fraction = isVerifying ? 1.0 : progress?.fraction;
    final percentText = isVerifying
        ? '100%'
        : (fraction != null ? '${(fraction * 100).round()}%' : '下载中');

    final String phaseLabel;
    if (isVerifying) {
      phaseLabel = '校验中...';
    } else if (progress != null &&
        progress.sourceCount > 1 &&
        progress.sourceIndex > 0) {
      phaseLabel =
          '正在通过备用源下载 (${progress.sourceIndex + 1}/${progress.sourceCount})';
    } else {
      phaseLabel = '正在下载安装包...';
    }

    final sizeLabel = _formatProgressBytes(
      receivedBytes: progress?.receivedBytes ?? 0,
      totalBytes: progress?.totalBytes,
      isVerifying: isVerifying,
    );

    final trackColor = dark ? const Color(0xFF31302C) : const Color(0xFFE7E2D7);
    final surfaceTint = dark
        ? const Color(0xFF262522)
        : const Color(0xFFF5F2EA);
    final disableMotion = MediaQuery.disableAnimationsOf(context);

    return [
      const SizedBox(height: 16),
      DecoratedBox(
        key: const ValueKey('app-update-progress-panel'),
        decoration: ShapeDecoration(
          color: surfaceTint,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: secondaryBorder, width: 0.7),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      phaseLabel,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                  ),
                  Text(
                    percentText,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 7,
                  child: fraction != null && !isVerifying
                      ? TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: fraction),
                          duration: disableMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 140),
                          curve: Curves.easeOutCubic,
                          builder: (_, value, _) => LinearProgressIndicator(
                            value: value,
                            backgroundColor: trackColor,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              primaryBg,
                            ),
                          ),
                        )
                      : LinearProgressIndicator(
                          value: disableMotion ? (isVerifying ? 1.0 : 0.4) : null,
                          backgroundColor: trackColor,
                          valueColor: AlwaysStoppedAnimation<Color>(primaryBg),
                        ),
                ),
              ),
              const SizedBox(height: 9),
              Text(
                sizeLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      _UpdateActionButton(
        key: const ValueKey('app-update-cancel'),
        label: '取消',
        background: secondaryBg,
        foreground: secondaryFg,
        border: secondaryBorder,
        isPrimary: false,
        onPressed: _cancelDownload,
      ),
    ];
  }

  List<Widget> _buildPermissionBody({
    required BuildContext context,
    required bool dark,
    required Color ink,
    required Color secondary,
    required Color muted,
    required Color primaryBg,
    required Color primaryFg,
    required Color primaryBorder,
    required Color secondaryBg,
    required Color secondaryFg,
    required Color secondaryBorder,
  }) {
    final panelBg = dark ? const Color(0xFF262522) : const Color(0xFFF5F2EA);
    return [
      const SizedBox(height: 16),
      DecoratedBox(
        key: const ValueKey('app-update-permission-panel'),
        decoration: ShapeDecoration(
          color: panelBg,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: secondaryBorder, width: 0.7),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '需开启「允许来自此来源的应用」',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '新版本安装包已下载并校验通过。请前往系统设置开启安装未知应用权限，开启后返回应用即可自动继续安装，无需重新下载。',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                  height: 1.55,
                  color: secondary,
                ),
              ),
              if (_returnedWithoutPermission) ...[
                const SizedBox(height: 8),
                Text(
                  '暂未检测到安装权限，请确认已开启后再返回。',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: dark
                        ? const Color(0xFFE8B474)
                        : const Color(0xFF9A5B13),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      _UpdateActionButton(
        key: const ValueKey('app-update-open-settings'),
        label: '去开启权限',
        background: primaryBg,
        foreground: primaryFg,
        border: primaryBorder,
        isPrimary: true,
        onPressed: _openUnknownSourcesSettings,
      ),
      const SizedBox(height: 10),
      _UpdateActionButton(
        key: const ValueKey('app-update-later'),
        label: '稍后再说',
        background: secondaryBg,
        foreground: secondaryFg,
        border: secondaryBorder,
        isPrimary: false,
        onPressed: () =>
            Navigator.of(context).pop(AppUpdateDialogAction.later),
      ),
      const SizedBox(height: 8),
      Center(
        child: _SubtleTextAction(
          key: const ValueKey('app-update-browser-fallback'),
          label: '浏览器下载',
          color: muted,
          onPressed: () =>
              Navigator.of(context).pop(AppUpdateDialogAction.download),
        ),
      ),
    ];
  }

  List<Widget> _buildInstallerLaunchedBody({
    required BuildContext context,
    required bool dark,
    required Color ink,
    required Color secondary,
    required Color muted,
    required Color primaryBg,
    required Color primaryFg,
    required Color primaryBorder,
    required Color secondaryBg,
    required Color secondaryFg,
    required Color secondaryBorder,
  }) {
    final panelBg = dark ? const Color(0xFF262522) : const Color(0xFFF5F2EA);
    return [
      const SizedBox(height: 16),
      DecoratedBox(
        key: const ValueKey('app-update-installer-panel'),
        decoration: ShapeDecoration(
          color: panelBg,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: secondaryBorder, width: 0.7),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '已拉起系统安装器',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '请按照系统提示完成覆盖安装；如未自动弹出安装界面，可点击下方按钮重新拉起。',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                  height: 1.55,
                  color: secondary,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      _UpdateActionButton(
        key: const ValueKey('app-update-reinstall'),
        label: '继续安装',
        background: primaryBg,
        foreground: primaryFg,
        border: primaryBorder,
        isPrimary: true,
        onPressed: () {
          final path = _downloadedApkPath;
          if (path != null) {
            unawaited(_launchInstaller(path));
          }
        },
      ),
      const SizedBox(height: 10),
      _UpdateActionButton(
        key: const ValueKey('app-update-later'),
        label: '关闭',
        background: secondaryBg,
        foreground: secondaryFg,
        border: secondaryBorder,
        isPrimary: false,
        onPressed: () =>
            Navigator.of(context).pop(AppUpdateDialogAction.later),
      ),
      const SizedBox(height: 8),
      Center(
        child: _SubtleTextAction(
          key: const ValueKey('app-update-browser-fallback'),
          label: '浏览器下载',
          color: muted,
          onPressed: () =>
              Navigator.of(context).pop(AppUpdateDialogAction.download),
        ),
      ),
    ];
  }

  List<Widget> _buildErrorBody({
    required BuildContext context,
    required bool dark,
    required Color secondary,
    required Color muted,
    required Color primaryBg,
    required Color primaryFg,
    required Color primaryBorder,
    required Color secondaryBg,
    required Color secondaryFg,
    required Color secondaryBorder,
  }) {
    final errorBg = dark ? const Color(0xFF2D2220) : const Color(0xFFFBF1EE);
    final errorBorder = dark
        ? const Color(0x40E07B67)
        : const Color(0x33C84B31);
    final errorText = dark ? const Color(0xFFF3B3A5) : const Color(0xFF9C3422);

    return [
      const SizedBox(height: 16),
      DecoratedBox(
        key: const ValueKey('app-update-error-panel'),
        decoration: ShapeDecoration(
          color: errorBg,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: errorBorder, width: 0.8),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Text(
            _errorMessage ?? '应用内更新失败，建议改用浏览器下载。',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              height: 1.5,
              color: errorText,
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      _UpdateActionButton(
        key: const ValueKey('app-update-browser-fallback'),
        label: '改用浏览器下载',
        background: primaryBg,
        foreground: primaryFg,
        border: primaryBorder,
        isPrimary: true,
        onPressed: () =>
            Navigator.of(context).pop(AppUpdateDialogAction.download),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _UpdateActionButton(
              key: const ValueKey('app-update-later'),
              label: widget.allowIgnore ? '稍后再说' : '暂不更新',
              background: secondaryBg,
              foreground: secondaryFg,
              border: secondaryBorder,
              isPrimary: false,
              onPressed: () =>
                  Navigator.of(context).pop(AppUpdateDialogAction.later),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _UpdateActionButton(
              key: const ValueKey('app-update-retry'),
              label: '重试下载',
              background: secondaryBg,
              foreground: secondaryFg,
              border: secondaryBorder,
              isPrimary: false,
              onPressed: _startInAppDownload,
            ),
          ),
        ],
      ),
    ];
  }
}

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '$bytes B';
}

String _formatProgressBytes({
  required int receivedBytes,
  required int? totalBytes,
  required bool isVerifying,
}) {
  if (isVerifying) {
    return receivedBytes > 0
        ? '已下载 ${_formatBytes(receivedBytes)} · 正在核验安装包完整性'
        : '正在核验安装包完整性';
  }
  if (totalBytes != null && totalBytes > 0) {
    if (totalBytes >= 1024 * 1024) {
      final receivedMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
      final totalMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
      return '$receivedMb / $totalMb MB';
    }
    return '${_formatBytes(receivedBytes)} / ${_formatBytes(totalBytes)}';
  }
  if (receivedBytes > 0) {
    return '已下载 ${_formatBytes(receivedBytes)}';
  }
  return '正在连接下载源...';
}

class _SubtleTextAction extends StatelessWidget {
  const _SubtleTextAction({
    super.key,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return PaperPressable(
      weight: PressWeight.light,
      borderRadius: BorderRadius.circular(10),
      haptic: false,
      onTap: () {
        PaperHaptics.tick();
        onPressed();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: color,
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
