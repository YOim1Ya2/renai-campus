import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import '../../theme/palette.dart';
import 'dot_matrix_loader.dart';
import 'paper_haptics.dart';
import 'portal_widgets.dart';

/// Lightweight top pull-to-refresh overlay designed to pair with
/// [TautBouncingScrollPhysics.pullToRefresh].
///
/// Fires a single [PaperHaptics.tick] when the user pulls past
/// [triggerDistance] and triggers [onRefresh] upon finger release without
/// double-vibrating or imposing Material's heavy opaque refresh disc.
class WarmPullToRefresh extends StatefulWidget {
  const WarmPullToRefresh({
    super.key,
    required this.child,
    required this.onRefresh,
    this.busy = false,
    this.topOffset = 8.0,
    this.triggerDistance = 56.0,
  });

  final Widget child;
  final Future<void> Function() onRefresh;
  final bool busy;
  final double topOffset;
  final double triggerDistance;

  @override
  State<WarmPullToRefresh> createState() => _WarmPullToRefreshState();
}

class _WarmPullToRefreshState extends State<WarmPullToRefresh> {
  double _pull = 0.0;
  bool _armed = false;
  bool _refreshing = false;

  bool _onNotification(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      final metrics = notification.metrics;
      final pull = (metrics.minScrollExtent - metrics.pixels).clamp(
        0.0,
        double.infinity,
      );
      final userDragging = notification.dragDetails != null;
      if (!userDragging && _armed && !_refreshing && !widget.busy) {
        _triggerRefresh();
        return false;
      }
      var nextArmed = _armed;
      if (userDragging && !_refreshing && !widget.busy) {
        if (!nextArmed && pull >= widget.triggerDistance) {
          nextArmed = true;
          PaperHaptics.tick();
        } else if (nextArmed && pull < widget.triggerDistance * 0.85) {
          nextArmed = false;
        }
      }
      if ((pull - _pull).abs() > 0.5 || nextArmed != _armed) {
        setState(() {
          _pull = pull;
          _armed = nextArmed;
        });
      }
    } else if (notification is UserScrollNotification &&
        notification.direction == ScrollDirection.idle) {
      if (_armed && !_refreshing && !widget.busy) {
        _triggerRefresh();
      }
    } else if (notification is ScrollEndNotification) {
      if (_armed && !_refreshing && !widget.busy) {
        _triggerRefresh();
      } else if (_pull != 0.0 || _armed) {
        setState(() {
          _pull = 0.0;
          _armed = false;
        });
      }
    }
    return false;
  }

  Future<void> _triggerRefresh() async {
    setState(() {
      _armed = false;
      _refreshing = true;
    });
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        setState(() {
          _refreshing = false;
          _pull = 0.0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _refreshing || _pull > 6.0;
    final progress = (_pull / widget.triggerDistance).clamp(0.0, 1.0);
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reduced = MediaQuery.disableAnimationsOf(context);

    final bg = dark
        ? const Color(0xF0222220)
        : (warm ? const Color(0xF5FCFBF8) : colors.surfaceContainerLowest);
    final border = dark
        ? const Color(0x1EFFFFFF)
        : (warm ? WarmPaper.hairline : colors.outlineVariant);
    final fg = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final activeFg = warm ? WarmPaper.ink : colors.onSurface;
    final label = _refreshing ? '正在刷新…' : (_armed ? '松手刷新' : '下拉刷新');
    final slideY = _refreshing ? 0.0 : -12.0 * (1.0 - progress);
    final opacity = _refreshing ? 1.0 : progress.clamp(0.0, 1.0);

    return NotificationListener<ScrollNotification>(
      onNotification: _onNotification,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          if (visible)
            Positioned(
              top: widget.topOffset,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: Center(
                    child: Transform.translate(
                      offset: Offset(0, slideY),
                      child: Opacity(
                        opacity: opacity,
                        child: DecoratedBox(
                          key: const ValueKey('pull-to-refresh-indicator'),
                          decoration: ShapeDecoration(
                            color: bg,
                            shape: RoundedSuperellipseBorder(
                              borderRadius: BorderRadius.circular(999),
                              side: BorderSide(color: border, width: 0.8),
                            ),
                            shadows: dark
                                ? null
                                : const [
                                    BoxShadow(
                                      color: Color(0x12181816),
                                      blurRadius: 10,
                                      offset: Offset(0, 3),
                                    ),
                                  ],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox.square(
                                  dimension: 14,
                                  child: Center(
                                    child: _refreshing
                                        ? DotMatrixLoader(
                                            size: 13,
                                            color: activeFg,
                                          )
                                        : AnimatedRotation(
                                            turns: _armed ? 0.5 : 0.0,
                                            duration: reduced
                                                ? Duration.zero
                                                : const Duration(
                                                    milliseconds: 160,
                                                  ),
                                            curve: Curves.easeOutCubic,
                                            child: Icon(
                                              CupertinoIcons.arrow_down,
                                              size: 14,
                                              color: _armed ? activeFg : fg,
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    height: 1.2,
                                    color: (_armed || _refreshing)
                                        ? activeFg
                                        : fg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
