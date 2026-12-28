import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../app_state.dart';
import 'actions.dart';
import 'paper_haptics.dart';
import 'paper_pressable.dart';
import 'warm_paper_dialog.dart';

/// Hosts the passive-expiry hint inside the home shell's outer stack.
///
/// Only this small host rebuilds for banner animations; the persistent tabs,
/// dock and page scaffold are never wrapped or re-laid out by the hint.
class PortalExpiredBannerHost extends StatefulWidget {
  const PortalExpiredBannerHost({super.key, required this.state});

  final AppState state;
  static const transitionDuration = Duration(milliseconds: 240);

  @override
  State<PortalExpiredBannerHost> createState() =>
      _PortalExpiredBannerHostState();
}

class _PortalExpiredBannerHostState extends State<PortalExpiredBannerHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late bool _hadSession;
  late int _seenPromptRevision;
  bool _visible = false;
  bool _mutedForSession = false;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _hadSession = widget.state.hasSession;
    _seenPromptRevision = portalExpiryPromptRevision;
    _controller = AnimationController(
      vsync: this,
      duration: PortalExpiredBannerHost.transitionDuration,
    );
    widget.state.addListener(_handleStateChanged);
    portalActionActivity.addListener(_handleStateChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncVisibility();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced == _reducedMotion) return;
    _reducedMotion = reduced;
    if (_visible) {
      _controller.value = 1.0;
    } else if (_controller.status == AnimationStatus.reverse) {
      _controller.value = 0.0;
    }
  }

  @override
  void didUpdateWidget(PortalExpiredBannerHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state == widget.state) return;
    oldWidget.state.removeListener(_handleStateChanged);
    widget.state.addListener(_handleStateChanged);
    _hadSession = widget.state.hasSession;
    _seenPromptRevision = portalExpiryPromptRevision;
    _mutedForSession = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncVisibility();
    });
  }

  @override
  void dispose() {
    widget.state.removeListener(_handleStateChanged);
    portalActionActivity.removeListener(_handleStateChanged);
    _controller.dispose();
    super.dispose();
  }

  void _handleStateChanged() {
    if (mounted) _syncVisibility();
  }

  void _syncVisibility() {
    final state = widget.state;
    final revision = portalExpiryPromptRevision;
    if (revision != _seenPromptRevision) {
      _seenPromptRevision = revision;
      _mutedForSession = false;
    }
    if (_hadSession != state.hasSession) {
      if (!_hadSession && state.hasSession) _mutedForSession = false;
      _hadSession = state.hasSession;
    }

    final next =
        state.sessionExpired && !isPortalActionActive && !_mutedForSession;
    if (next == _visible) {
      if (_visible && _reducedMotion && _controller.value != 1.0) {
        _controller.value = 1.0;
      }
      return;
    }
    _visible = next;
    if (_visible) {
      if (_reducedMotion) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    } else if (_reducedMotion) {
      _controller.value = 0.0;
    } else {
      _controller.reverse();
    }
    if (mounted) setState(() {});
  }

  void _dismissForSession() {
    if (!_visible) return;
    _mutedForSession = true;
    _syncVisibility();
    widget.state.acknowledgeExpiry();
  }

  void _goToLogin() {
    if (!_visible) return;
    _visible = false;
    if (_reducedMotion) {
      _controller.value = 0.0;
    } else {
      _controller.reverse();
    }
    if (mounted) setState(() {});
    unawaited(openPortalLogin(context, widget.state));
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedBuilder(
          animation: _controller,
          child: PortalExpiredBanner(
            onGoToLogin: _goToLogin,
            onDismiss: _dismissForSession,
          ),
          builder: (context, child) {
            final raw = _controller.value.clamp(0.0, 1.0);
            if (!_visible && raw <= 0.001) {
              return const SizedBox.shrink();
            }
            final t = _controller.status == AnimationStatus.reverse
                ? Curves.easeInCubic.transform(raw)
                : Curves.easeOutCubic.transform(raw);
            return Positioned(
              top: topInset + 8,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_visible,
                child: ExcludeSemantics(
                  excluding: !_visible,
                  child: Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, -10 * (1 - t)),
                      child: child,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Non-blocking warm-paper hint for a passively detected expired session.
class PortalExpiredBanner extends StatelessWidget {
  const PortalExpiredBanner({
    super.key,
    required this.onGoToLogin,
    required this.onDismiss,
  });

  static const copy = '教务登录已过期，当前可继续离线查看课表';

  final VoidCallback onGoToLogin;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark
        ? WarmPaperFloatTokens.darkInk
        : WarmPaperFloatTokens.lightInk;
    final muted = dark ? const Color(0xFFCBC6BC) : WarmPaper.inkSecondary;
    final accent = dark ? const Color(0xFFF0A662) : const Color(0xFFC2410C);
    final capsuleFg = dark ? const Color(0xFFFFD5AD) : const Color(0xFF9A3412);
    final capsuleBg = Color.alphaBlend(
      accent.withValues(alpha: dark ? 0.16 : 0.11),
      dark
          ? WarmPaperFloatTokens.darkReduced
          : WarmPaperFloatTokens.lightReduced,
    );

    return Material(
      type: MaterialType.transparency,
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: WarmPaperFloatSurface(
                key: const ValueKey('portal-expired-banner'),
                radius: 19,
                blurSigma: 18,
                shadowBlur: 24,
                shadowOffset: const Offset(0, 8),
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: 3,
                      child: ColoredBox(
                        key: const ValueKey('portal-expired-banner-accent'),
                        color: accent,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 9, 6, 9),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              copy,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                height: 1.38,
                                color: ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 34),
                            child: PaperPressable(
                              key: const ValueKey(
                                'portal-expired-banner-login',
                              ),
                              weight: PressWeight.light,
                              borderRadius: BorderRadius.circular(11),
                              haptic: false,
                              onTap: () {
                                PaperHaptics.tap();
                                onGoToLogin();
                              },
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: capsuleBg,
                                  shape: RoundedSuperellipseBorder(
                                    borderRadius: BorderRadius.circular(11),
                                    side: BorderSide(
                                      color: capsuleFg.withValues(
                                        alpha: dark ? 0.28 : 0.16,
                                      ),
                                      width: 0.7,
                                    ),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '去登录',
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          height: 1.2,
                                          color: capsuleFg,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Icon(
                                        CupertinoIcons.chevron_right,
                                        size: 16,
                                        color: capsuleFg,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Semantics(
                            button: true,
                            label: '关闭提示',
                            child: PaperPressable(
                              key: const ValueKey(
                                'portal-expired-banner-close',
                              ),
                              weight: PressWeight.light,
                              borderRadius: BorderRadius.circular(19),
                              haptic: false,
                              onTap: () {
                                PaperHaptics.tick();
                                onDismiss();
                              },
                              child: SizedBox.square(
                                dimension: 40,
                                child: Center(
                                  child: Icon(
                                    CupertinoIcons.xmark,
                                    size: 18,
                                    color: muted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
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
