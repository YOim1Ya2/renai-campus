import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../theme/palette.dart';

OverlayEntry? _activeToastEntry;

void dismissWarmOverlayToast() {
  _activeToastEntry?.remove();
  _activeToastEntry = null;
}

/// Shows a floating top capsule toast on the root [Overlay] so feedback is
/// always visible above [WarmGlassSheet] and dialogs (never occluded behind
/// modal routes like [ScaffoldMessenger.showSnackBar]).
void showWarmOverlayToast(
  BuildContext context,
  String message, {
  bool success = true,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(milliseconds: 2400),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  dismissWarmOverlayToast();

  final dark = Theme.of(context).brightness == Brightness.dark;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _WarmOverlayToastBanner(
      message: message,
      dark: dark,
      success: success,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction == null
          ? null
          : () {
              if (_activeToastEntry == entry) dismissWarmOverlayToast();
              onAction();
            },
      onDismiss: () {
        if (_activeToastEntry == entry) dismissWarmOverlayToast();
      },
    ),
  );

  _activeToastEntry = entry;
  overlay.insert(entry);
}

class _WarmOverlayToastBanner extends StatefulWidget {
  const _WarmOverlayToastBanner({
    required this.message,
    required this.dark,
    required this.success,
    required this.duration,
    this.actionLabel,
    this.onAction,
    required this.onDismiss,
  });

  final String message;
  final bool dark;
  final bool success;
  final Duration duration;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;

  @override
  State<_WarmOverlayToastBanner> createState() =>
      _WarmOverlayToastBannerState();
}

class _WarmOverlayToastBannerState extends State<_WarmOverlayToastBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  )..forward();
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _dismissTimer = Timer(widget.duration, () {
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.viewPaddingOf(context).top;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final bg = widget.dark ? const Color(0xF5252523) : const Color(0xF7181816);
    const fg = Color(0xFFFCFBF8);
    final border = widget.dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.10);
    final iconColor = widget.success
        ? (widget.dark ? const Color(0xFF6FD4B0) : const Color(0xFF86EFAC))
        : (widget.dark ? const Color(0xFFF6C481) : WarmPaper.paper);

    final capsule = Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: DecoratedBox(
          key: const ValueKey('warm-overlay-toast'),
          decoration: ShapeDecoration(
            color: bg,
            shape: StadiumBorder(side: BorderSide(color: border, width: 0.8)),
            shadows: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.success
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.info_circle_fill,
                  size: 17,
                  color: iconColor,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    widget.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: fg,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                ),
                if (widget.actionLabel != null && widget.onAction != null) ...[
                  const SizedBox(width: 10),
                  GestureDetector(
                    key: const ValueKey('warm-overlay-toast-action'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onAction,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: ShapeDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        widget.actionLabel!,
                        style: const TextStyle(
                          color: fg,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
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
    );

    final animated = reduced
        ? capsule
        : FadeTransition(
            opacity: CurvedAnimation(
              parent: _controller,
              curve: Curves.easeOutCubic,
            ),
            child: SlideTransition(
              position:
                  Tween<Offset>(
                    begin: const Offset(0, -0.3),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: _controller,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
              child: capsule,
            ),
          );

    return Positioned(
      top: topPadding + 12,
      left: 16,
      right: 16,
      child: Align(alignment: Alignment.topCenter, child: animated),
    );
  }
}
