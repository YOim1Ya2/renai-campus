import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../features/schedule/week_grid_layout.dart';
import '../theme/palette.dart';
import 'models/schedule_data.dart';
import 'schedule_transfer.dart';

/// Renders a crisp, high-resolution PNG image of a weekly (or full-term)
/// timetable directly via [ui.PictureRecorder] + [Canvas], matching the Warm
/// Paper / Dark Charcoal visual system with zero offscreen widget-tree hacks.
abstract final class ScheduleImageExporter {
  static const double _width = 1080.0;
  static const double _padH = 32.0;
  static const double _topPad = 48.0;
  static const double _headerHeight = 112.0;
  static const double _weekHeaderHeight = 82.0;
  static const double _axisWidth = 96.0;
  static const double _rowHeight = 136.0;
  static const double _footerHeight = 76.0;
  static const double _tileGap = 4.0;

  static Future<Uint8List> renderPng({
    required ScheduleTransferPayload payload,
    required List<ScheduleSlot> slots,
    required int week,
    SemesterCalendar? calendar,
    bool dark = false,
    AppPalette palette = AppPalette.standard,
  }) async {
    final weekCourses = payload.schedule.coursesFor(week: week);
    final showAllTerm =
        weekCourses.isEmpty && payload.schedule.courses.isNotEmpty;
    final courses = showAllTerm ? payload.schedule.courses : weekCourses;
    final blocks = CourseBlock.layout(courses);
    final rows = blocks.any((b) => b.end > 10) ? 12 : 10;
    final dates = showAllTerm ? null : calendar?.dates(week);

    final totalHeight =
        _topPad +
        _headerHeight +
        _weekHeaderHeight +
        rows * _rowHeight +
        _footerHeight;

    final paletteColors = palette.colors(
      dark ? ui.Brightness.dark : ui.Brightness.light,
    );
    final bgColor = paletteColors.paper;
    final cardColor = paletteColors.card;
    final inkColor = paletteColors.ink;
    final mutedColor = paletteColors.muted;
    final borderColor = dark
        ? const Color(0x18FFFFFF)
        : WarmPaper.border.withValues(alpha: 0.72);
    final breakBorderColor = dark
        ? const Color(0x28FFFFFF)
        : WarmPaper.ink.withValues(alpha: 0.14);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, _width, totalHeight),
    );

    // 1. Background canvas fill.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, _width, totalHeight),
      Paint()..color = bgColor,
    );

    // 2. Top title header.
    final titleText = showAllTerm ? '全学期课表' : '第 $week 周';
    final displayLabel =
        payload.label.trim().isEmpty || payload.label.trim() == '分享的课表'
        ? '仁爱校园课表'
        : payload.label.trim();
    final dateRangeText = dates != null && dates.length == 7
        ? ' · ${_mmdd(dates.first)}–${_mmdd(dates.last)}'
        : '';
    final subtitleText = '${payload.termLabel}$dateRangeText';

    _drawText(
      canvas,
      titleText,
      offset: const Offset(_padH, _topPad),
      maxWidth: _width - _padH * 2 - 260,
      style: TextStyle(
        fontSize: 48,
        fontWeight: FontWeight.w700,
        color: inkColor,
        height: 1.15,
      ),
    );
    _drawText(
      canvas,
      subtitleText,
      offset: const Offset(_padH, _topPad + 62),
      maxWidth: _width - _padH * 2,
      style: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w400,
        color: mutedColor,
        height: 1.25,
      ),
    );

    // Right-aligned owner label pill.
    final pillPainter = _layoutText(
      displayLabel,
      maxWidth: 320,
      maxLines: 1,
      style: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        color: inkColor,
      ),
    );
    final pillW = pillPainter.width + 32;
    final pillH = 44.0;
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(_width - _padH - pillW, _topPad + 8, pillW, pillH),
      const Radius.circular(22),
    );
    canvas.drawRRect(
      pillRect,
      Paint()..color = cardColor.withValues(alpha: dark ? 0.9 : 0.95),
    );
    canvas.drawRRect(
      pillRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    pillPainter.paint(
      canvas,
      Offset(
        pillRect.left + (pillW - pillPainter.width) / 2,
        pillRect.top + (pillH - pillPainter.height) / 2,
      ),
    );

    // 3. Main rounded card container for weekday header + grid.
    final gridTop = _topPad + _headerHeight;
    final gridLeft = _padH;
    final gridWidth = _width - _padH * 2;
    final gridCardHeight = _weekHeaderHeight + rows * _rowHeight;
    final gridRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(gridLeft, gridTop, gridWidth, gridCardHeight),
      const Radius.circular(28),
    );
    canvas.drawRRect(
      gridRRect,
      Paint()..color = cardColor.withValues(alpha: dark ? 0.72 : 0.85),
    );
    canvas.drawRRect(
      gridRRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    canvas.save();
    canvas.clipRRect(gridRRect);

    final colWidth = (gridWidth - _axisWidth) / 7;

    // 4. Weekday header row.
    if (dates != null && dates.isNotEmpty) {
      _drawCenteredText(
        canvas,
        '${dates.first.month}月',
        rect: Rect.fromLTWH(gridLeft, gridTop, _axisWidth, _weekHeaderHeight),
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: inkColor,
        ),
      );
    }
    for (var i = 0; i < 7; i++) {
      final colX = gridLeft + _axisWidth + i * colWidth;
      final label = ScheduleData.weekdayNames[i].substring(2);
      if (dates != null && i < dates.length) {
        _drawCenteredText(
          canvas,
          label,
          rect: Rect.fromLTWH(colX, gridTop + 12, colWidth, 28),
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: inkColor,
          ),
        );
        _drawCenteredText(
          canvas,
          '${dates[i].day}',
          rect: Rect.fromLTWH(colX, gridTop + 44, colWidth, 26),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w500,
            color: mutedColor,
          ),
        );
      } else {
        _drawCenteredText(
          canvas,
          '周$label',
          rect: Rect.fromLTWH(colX, gridTop, colWidth, _weekHeaderHeight),
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: inkColor,
          ),
        );
      }
    }

    final bodyTop = gridTop + _weekHeaderHeight;
    // Header bottom divider.
    canvas.drawLine(
      Offset(gridLeft, bodyTop),
      Offset(gridLeft + gridWidth, bodyTop),
      Paint()
        ..color = borderColor
        ..strokeWidth = 1.2,
    );

    // 5. Horizontal period grid lines + left period time axis.
    final linePaint = Paint()
      ..color = borderColor
      ..strokeWidth = 1.0;
    final breakPaint = Paint()
      ..color = breakBorderColor
      ..strokeWidth = 1.4;
    for (var n = 1; n <= rows; n++) {
      final rowY = bodyTop + (n - 1) * _rowHeight;
      final range = ScheduleSlot.rangeFor(slots, [n]);
      final times = range.split('-');

      _drawCenteredText(
        canvas,
        '$n',
        rect: Rect.fromLTWH(gridLeft, rowY + 26, _axisWidth, 30),
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: inkColor,
        ),
      );
      if (times.length == 2) {
        _drawCenteredText(
          canvas,
          '${times[0]}\n${times[1]}',
          rect: Rect.fromLTWH(gridLeft, rowY + 60, _axisWidth, 56),
          style: TextStyle(
            fontSize: 16,
            height: 1.3,
            fontWeight: FontWeight.w400,
            color: mutedColor,
          ),
        );
      }

      if (n < rows) {
        final y = bodyTop + n * _rowHeight;
        canvas.drawLine(
          Offset(gridLeft, y),
          Offset(gridLeft + gridWidth, y),
          (n == 4 || n == 8) ? breakPaint : linePaint,
        );
      }
    }

    // 6. Course blocks.
    for (final block in blocks) {
      final course = block.course;
      final colors =
          coursePalette.where((c) => c.stripe == course.colorValue).firstOrNull ??
          colorsForCourse(course.name);
      final accent = Color(dark ? colors.darkStripe : colors.stripe);
      final fill = Color.alphaBlend(
        accent.withValues(alpha: dark ? 0.24 : 0.14),
        cardColor,
      );
      final stroke = accent.withValues(alpha: dark ? 0.35 : 0.26);
      final titleColor = dark
          ? const Color(0xFFF5F4EF)
          : Color.lerp(accent, const Color(0xFF181816), 0.68)!;
      final subColor = dark
          ? Color.lerp(accent, const Color(0xFFF5F4EF), 0.42)!
          : Color.lerp(accent, const Color(0xFF181816), 0.42)!.withValues(
              alpha: 0.88,
            );

      final left =
          gridLeft +
          _axisWidth +
          (course.day - 1 + block.lane / block.lanes) * colWidth +
          _tileGap;
      final width = math.max(0.0, colWidth / block.lanes - _tileGap * 2);
      final top = bodyTop + (block.start - 1) * _rowHeight + _tileGap;
      final height =
          (block.end - block.start + 1) * _rowHeight - _tileGap * 2;
      if (width < 12 || height < 12) continue;

      final tileRect = Rect.fromLTWH(left, top, width, height);
      final tileRRect = RRect.fromRectAndRadius(
        tileRect,
        const Radius.circular(18),
      );
      canvas.drawRRect(tileRRect, Paint()..color = fill);
      canvas.drawRRect(
        tileRRect,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );

      // Left color stripe clipped to tile RRect.
      canvas.save();
      canvas.clipRRect(tileRRect);
      canvas.drawRect(
        Rect.fromLTWH(left, top, 6.0, height),
        Paint()..color = accent,
      );
      canvas.restore();

      // Text layout inside tile.
      final innerLeft = left + 12.0;
      final innerWidth = math.max(8.0, width - 18.0);
      final room = course.room.trim();
      final teacher = course.teacher.trim();
      final namePainter = _layoutText(
        course.name,
        maxWidth: innerWidth,
        maxLines: height >= 220 ? 4 : 3,
        align: TextAlign.center,
        style: TextStyle(
          fontSize: block.lanes > 1 ? 17 : 20,
          fontWeight: FontWeight.w700,
          color: titleColor,
          height: 1.22,
        ),
      );
      TextPainter? roomPainter;
      if (room.isNotEmpty) {
        roomPainter = _layoutText(
          '@$room',
          maxWidth: innerWidth,
          maxLines: 2,
          align: TextAlign.center,
          style: TextStyle(
            fontSize: block.lanes > 1 ? 15 : 17,
            fontWeight: FontWeight.w500,
            color: subColor,
            height: 1.2,
          ),
        );
      }
      TextPainter? teacherPainter;
      if (teacher.isNotEmpty && height >= 210 && block.lanes == 1) {
        teacherPainter = _layoutText(
          teacher,
          maxWidth: innerWidth,
          maxLines: 1,
          align: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: subColor.withValues(alpha: 0.85),
            height: 1.2,
          ),
        );
      }

      final gap = 6.0;
      var contentH = namePainter.height;
      final showRoom =
          roomPainter != null && contentH + gap + roomPainter.height <= height - 16;
      if (showRoom) contentH += gap + roomPainter.height;
      final showTeacher =
          showRoom &&
          teacherPainter != null &&
          contentH + 4 + teacherPainter.height <= height - 16;
      if (showTeacher) contentH += 4 + teacherPainter.height;

      var cursorY = top + (height - contentH) / 2;
      namePainter.paint(
        canvas,
        Offset(innerLeft + (innerWidth - namePainter.width) / 2, cursorY),
      );
      cursorY += namePainter.height;
      if (showRoom) {
        cursorY += gap;
        roomPainter.paint(
          canvas,
          Offset(innerLeft + (innerWidth - roomPainter.width) / 2, cursorY),
        );
        cursorY += roomPainter.height;
      }
      if (showTeacher) {
        cursorY += 4;
        teacherPainter.paint(
          canvas,
          Offset(
            innerLeft + (innerWidth - teacherPainter.width) / 2,
            cursorY,
          ),
        );
      }
    }

    if (blocks.isEmpty) {
      _drawCenteredText(
        canvas,
        '本周无排课',
        rect: Rect.fromLTWH(
          gridLeft + _axisWidth,
          bodyTop,
          gridWidth - _axisWidth,
          rows * _rowHeight,
        ),
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w500,
          color: mutedColor,
        ),
      );
    }

    canvas.restore();

    // 7. Footer stamp.
    _drawCenteredText(
      canvas,
      '仁爱校园 · ${payload.courseCount} 门排课',
      rect: Rect.fromLTWH(
        _padH,
        gridTop + gridCardHeight + 12,
        _width - _padH * 2,
        _footerHeight - 20,
      ),
      style: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w400,
        color: mutedColor.withValues(alpha: 0.78),
      ),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(_width.toInt(), totalHeight.toInt());
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('无法生成课表图片');
      }
      return byteData.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  static String _mmdd(DateTime date) =>
      '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

  static TextPainter _layoutText(
    String text, {
    required double maxWidth,
    required TextStyle style,
    int maxLines = 1,
    TextAlign align = TextAlign.left,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    return painter;
  }

  static void _drawText(
    Canvas canvas,
    String text, {
    required Offset offset,
    required double maxWidth,
    required TextStyle style,
  }) {
    _layoutText(text, maxWidth: maxWidth, style: style).paint(canvas, offset);
  }

  static void _drawCenteredText(
    Canvas canvas,
    String text, {
    required Rect rect,
    required TextStyle style,
  }) {
    final painter = _layoutText(
      text,
      maxWidth: rect.width,
      maxLines: 3,
      align: TextAlign.center,
      style: style,
    );
    painter.paint(
      canvas,
      Offset(
        rect.left + (rect.width - painter.width) / 2,
        rect.top + (rect.height - painter.height) / 2,
      ),
    );
  }
}
