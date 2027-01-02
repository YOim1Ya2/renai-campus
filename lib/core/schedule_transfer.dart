import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'models/course.dart';
import 'models/schedule_data.dart';
import 'semester.dart';
import 'slots.dart';

/// A portable snapshot of a timetable exported for sharing or backup.
class ScheduleTransferPayload {
  const ScheduleTransferPayload({
    required this.label,
    required this.termKey,
    required this.termLabel,
    required this.schedule,
    required this.exportedAt,
    this.semesterStart,
    this.includeSlots = false,
  });

  final String label;
  final String termKey;
  final String termLabel;
  final DateTime? semesterStart;
  final ScheduleData schedule;
  final DateTime exportedAt;
  final bool includeSlots;

  int get courseCount => schedule.courses.length;
  int get maxWeek => schedule.maxWeek;

  Map<String, dynamic> toJson() => {
    'format': ScheduleTransferCodec.formatId,
    'version': ScheduleTransferCodec.currentVersion,
    'exportedAt': exportedAt.toIso8601String(),
    'label': label,
    'termKey': termKey,
    'termLabel': termLabel,
    if (semesterStart != null)
      'semesterStart': SemesterCalendar.dateKey(semesterStart!),
    'includeSlots': includeSlots,
    'schedule': schedule.toJson(),
  };
}

/// An imported third-party timetable saved independently from the user's own
/// portal-synced schedule so users can view friends' schedules without
/// overwriting their own lessons, reminders, or desktop widgets.
class ImportedSchedule {
  const ImportedSchedule({
    required this.id,
    required this.label,
    required this.termKey,
    required this.termLabel,
    required this.schedule,
    required this.importedAt,
    this.semesterStart,
  });

  factory ImportedSchedule.fromPayload(
    ScheduleTransferPayload payload, {
    String? customLabel,
    DateTime? importedAt,
  }) {
    final random = Random.secure();
    final id =
        'imp-${base64Url.encode(List.generate(12, (_) => random.nextInt(256)))}';
    final resolvedLabel = (customLabel ?? payload.label).trim();
    return ImportedSchedule(
      id: id,
      label: resolvedLabel.isEmpty ? '他人课表' : resolvedLabel,
      termKey: payload.termKey,
      termLabel: payload.termLabel,
      semesterStart: payload.semesterStart,
      schedule: payload.schedule,
      importedAt: importedAt ?? DateTime.now(),
    );
  }

  final String id;
  final String label;
  final String termKey;
  final String termLabel;
  final DateTime? semesterStart;
  final ScheduleData schedule;
  final DateTime importedAt;

  SemesterCalendar get calendar {
    final start =
        semesterStart ??
        (schedule.semester.isNotEmpty
            ? SemesterCalendar.defaultStart(schedule.semester)
            : SemesterCalendar.defaultStart(termKey));
    return SemesterCalendar(start);
  }

  ImportedSchedule copyWith({
    String? label,
    DateTime? semesterStart,
    ScheduleData? schedule,
  }) => ImportedSchedule(
    id: id,
    label: label ?? this.label,
    termKey: termKey,
    termLabel: termLabel,
    semesterStart: semesterStart ?? this.semesterStart,
    schedule: schedule ?? this.schedule,
    importedAt: importedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'termKey': termKey,
    'termLabel': termLabel,
    if (semesterStart != null)
      'semesterStart': SemesterCalendar.dateKey(semesterStart!),
    'importedAt': importedAt.toIso8601String(),
    'schedule': schedule.toJson(),
  };

  factory ImportedSchedule.fromJson(Map<String, dynamic> json) {
    final id = '${json['id'] ?? ''}'.trim();
    if (id.isEmpty) throw const FormatException('缺少课表标识');
    final scheduleMap = json['schedule'];
    if (scheduleMap is! Map) throw const FormatException('缺少课表数据');
    final schedule = ScheduleData.fromJson(
      Map<String, dynamic>.from(scheduleMap),
    );
    final rawTermKey = '${json['termKey'] ?? schedule.semester}'.trim();
    final term = Semester.fromKey(rawTermKey);
    final label = '${json['label'] ?? ''}'.trim();
    final rawTermLabel = '${json['termLabel'] ?? ''}'.trim();
    return ImportedSchedule(
      id: id,
      label: label.isEmpty ? '他人课表' : label,
      termKey: term?.key ?? rawTermKey,
      termLabel: rawTermLabel.isNotEmpty
          ? rawTermLabel
          : (term?.label ?? (rawTermKey.isEmpty ? '导入课表' : rawTermKey)),
      semesterStart: SemesterCalendar.parseStart(json['semesterStart']),
      schedule: schedule,
      importedAt:
          DateTime.tryParse('${json['importedAt'] ?? ''}') ?? DateTime.now(),
    );
  }
}

/// Encodes and decodes timetables as compact Chinese-wrapped share codes
/// (`#仁爱课表2:...#`), legacy `RENAI_KB1:...` codes, or `.renai.json` files.
abstract final class ScheduleTransferCodec {
  static const formatId = 'renai_campus_schedule';
  static const currentVersion = 1;
  static const shareCodePrefix = '#仁爱课表2:';
  static const legacyShareCodePrefix = 'RENAI_KB1:';
  static const maxDecodedBytes = 2 * 1024 * 1024;
  static const maxCourses = 500;
  static const _binaryVersionV2 = 2;

  static final DateTime _epochDate = DateTime.utc(2020, 1, 1);
  static final _rawDeflate = ZLibCodec(raw: true, level: 9);

  static final _v2Pattern = RegExp(r'#仁爱课表2:([A-Za-z0-9\-_+/=]+)#?');
  static final _v1Pattern = RegExp(r'RENAI_KB1:([A-Za-z0-9\-_+/=]+)');

  /// Builds a clean export payload from a live [ScheduleData] instance,
  /// stripping internal local-edit identifiers so imported courses behave as
  /// fresh first-class records for the recipient.
  static ScheduleTransferPayload buildPayload({
    required ScheduleData schedule,
    required String termKey,
    required String termLabel,
    required DateTime now,
    String label = '',
    DateTime? semesterStart,
    bool includeSlots = false,
  }) {
    final cleanedCourses = [
      for (final course in schedule.courses)
        Course(
          name: course.name.trim(),
          teacher: course.teacher.trim(),
          room: course.room.trim(),
          day: course.day,
          sections: List<int>.unmodifiable([...course.sections]..sort()),
          weeks: List<int>.unmodifiable([...course.weeks]..sort()),
          rawWeeks: course.rawWeeks,
          rawPeriod: course.rawPeriod,
          flag: course.flag,
          timeLabel: course.timeLabel,
          timeRange: course.timeRange,
          note: course.note,
          colorValue: course.colorValue,
        ),
    ];
    final cleanedSchedule = ScheduleData(
      semester: schedule.semester.isNotEmpty ? schedule.semester : termKey,
      timeModeId: schedule.timeModeId,
      weekdays: schedule.weekdays.isNotEmpty
          ? schedule.weekdays
          : ScheduleData.weekdayNames,
      slots: includeSlots ? schedule.slots : const [],
      courses: cleanedCourses,
      notes: schedule.notes,
      fetchedAt: now,
      currentWeekHint: schedule.currentWeekHint,
      weekCount: schedule.maxWeek,
    );
    final trimmedLabel = label.trim();
    return ScheduleTransferPayload(
      label: trimmedLabel.isEmpty ? '分享的课表' : trimmedLabel,
      termKey: termKey,
      termLabel: termLabel,
      semesterStart: semesterStart,
      schedule: cleanedSchedule,
      exportedAt: now,
      includeSlots: includeSlots,
    );
  }

  /// Ultra-compact v2 binary + string-pool + bitmask + raw-deflate token only
  /// (`#仁爱课表2:...#`).
  static String encodeCompactToken(ScheduleTransferPayload payload) {
    final rawBytes = _encodeBinaryV2(payload);
    final compressed = _rawDeflate.encode(rawBytes);
    final encoded = base64Url.encode(compressed).replaceAll('=', '');
    return '$shareCodePrefix$encoded#';
  }

  /// Friendly Chinese share message wrapping the ultra-compact v2 token, ready
  /// to paste directly into WeChat/QQ.
  static String encodeShareCode(ScheduleTransferPayload payload) {
    final token = encodeCompactToken(payload);
    final displayLabel = payload.label.trim().isEmpty ||
            payload.label.trim() == '分享的课表'
        ? '我的课表'
        : payload.label.trim();
    final shortTerm = payload.termLabel
        .replaceAll(RegExp(r'\s*学年\s*[·•]\s*'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return '【仁爱校园课表】$displayLabel（$shortTerm · ${payload.courseCount}门课）\n'
        '复制整段打开「仁爱校园」→ 课表 → 导出/导入 → 一键导入\n'
        '$token';
  }

  /// Legacy v1 gzipped-JSON share code, kept visible for backward-compatibility
  /// tests.
  static String encodeLegacyV1ShareCode(ScheduleTransferPayload payload) {
    final jsonBytes = utf8.encode(jsonEncode(payload.toJson()));
    final compressed = gzip.encode(jsonBytes);
    final encoded = base64Url.encode(compressed).replaceAll('=', '');
    return '$legacyShareCodePrefix$encoded';
  }

  /// Pretty-printed JSON string for `.renai.json` file export.
  static String encodeJson(ScheduleTransferPayload payload) =>
      const JsonEncoder.withIndent('  ').convert(payload.toJson());

  /// RFC 4180 CSV with UTF-8 BOM so Excel / WPS opens Chinese text cleanly.
  static String encodeCsv(
    ScheduleTransferPayload payload, {
    required List<ScheduleSlot> slots,
  }) {
    final effectiveSlots = payload.includeSlots &&
            payload.schedule.slots.length == defaultTimetableSlots.length
        ? payload.schedule.slots
        : slots;
    final sorted = [...payload.schedule.courses]
      ..sort((a, b) {
        final byDay = a.day.compareTo(b.day);
        if (byDay != 0) return byDay;
        final bySection = a.startSection.compareTo(b.startSection);
        if (bySection != 0) return bySection;
        final aw = a.weeks.isEmpty ? 0 : a.weeks.first;
        final bw = b.weeks.isEmpty ? 0 : b.weeks.first;
        return aw.compareTo(bw);
      });

    final buf = StringBuffer('\uFEFF');
    buf.writeln('星期,节次,上课时间,课程名称,教室,教师,周次,备注');
    for (final c in sorted) {
      final weekday = (c.day >= 1 && c.day <= 7)
          ? ScheduleData.weekdayNames[c.day - 1]
          : '星期${c.day}';
      final time = ScheduleSlot.rangeFor(effectiveSlots, c.sections);
      final resolvedTime = time.isNotEmpty ? time : c.timeRange;
      final weeksLabel = formatWeeksLabel(c.weeks, rawWeeks: c.rawWeeks);
      final cells = [
        weekday,
        c.periodLabel,
        resolvedTime,
        c.name,
        c.room,
        c.teacher,
        weeksLabel,
        c.flag,
      ];
      buf.writeln(cells.map(_escapeCsvCell).join(','));
    }
    return buf.toString();
  }

  static String formatWeeksLabel(List<int> weeks, {String rawWeeks = ''}) {
    if (rawWeeks.trim().isNotEmpty) return rawWeeks.trim();
    if (weeks.isEmpty) return '每周';
    final sorted = [...weeks]..sort();
    if (sorted.length == 1) return '第${sorted.first}周';
    final first = sorted.first;
    final last = sorted.last;
    if (sorted.length == last - first + 1) {
      return '$first-$last周';
    }
    final allOdd = sorted.every((w) => w.isOdd);
    final allEven = sorted.every((w) => w.isEven);
    if ((allOdd || allEven) && sorted.length == ((last - first) ~/ 2) + 1) {
      return '$first-$last周(${allOdd ? '单' : '双'})';
    }
    return '第${sorted.join('、')}周';
  }

  static String _escapeCsvCell(String value) {
    final normalized = value.replaceAll('\r\n', ' ').replaceAll('\n', ' ');
    if (normalized.contains(',') ||
        normalized.contains('"') ||
        normalized.contains('\r')) {
      return '"${normalized.replaceAll('"', '""')}"';
    }
    return normalized;
  }

  /// Safe default filename for Android file saver / share sheet.
  static String suggestedFilename(
    ScheduleTransferPayload payload, {
    String extension = 'renai.json',
  }) {
    final safeTerm = payload.termKey.replaceAll(RegExp(r'[^0-9A-Za-z\-_]'), '');
    final safeLabel = payload.label
        .replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final stem = [
      if (safeLabel.isNotEmpty && safeLabel != '分享的课表') safeLabel,
      if (safeTerm.isNotEmpty) safeTerm,
      '课表',
    ].join('_');
    return '$stem.$extension';
  }

  /// Parses `#仁爱课表2:...#` (with or without Chinese wrapper text), legacy
  /// `RENAI_KB1:...` codes, `.renai.json` envelopes, or bare `ScheduleData` JSON.
  static ScheduleTransferPayload decode(String raw, {DateTime? now}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('内容为空，请粘贴课表口令或选择课表文件');
    }
    final clock = now ?? DateTime.now();

    final v2Match = _v2Pattern.firstMatch(trimmed);
    if (v2Match != null) {
      final token = v2Match.group(1)!;
      final List<int> compressed;
      try {
        compressed = base64Url.decode(base64Url.normalize(token));
      } catch (_) {
        throw const FormatException('课表口令不完整或已被损坏，请重新复制');
      }
      final List<int> rawBytes;
      try {
        rawBytes = _safeInflate(compressed, maxDecodedBytes, rawDeflate: true);
      } on FormatException {
        rethrow;
      } catch (_) {
        throw const FormatException('课表口令解压失败，请确认复制完整');
      }
      return _decodeBinaryV2(Uint8List.fromList(rawBytes), clock);
    }

    final v1Match = _v1Pattern.firstMatch(trimmed);
    if (v1Match != null) {
      final token = v1Match.group(1)!;
      final List<int> compressed;
      try {
        compressed = base64Url.decode(base64Url.normalize(token));
      } catch (_) {
        throw const FormatException('课表口令不完整或已被损坏，请重新复制');
      }
      final String jsonText;
      try {
        final decompressed = _safeInflate(
          compressed,
          maxDecodedBytes,
          rawDeflate: false,
        );
        jsonText = utf8.decode(decompressed);
      } on FormatException {
        rethrow;
      } catch (_) {
        throw const FormatException('课表口令解压失败，请确认复制完整');
      }
      return _parseJsonText(jsonText, clock);
    }

    if (utf8.encode(trimmed).length > maxDecodedBytes) {
      throw const FormatException('课表文件过大，无法导入');
    }
    return _parseJsonText(trimmed, clock);
  }

  // --- v2 compact binary encoder/decoder ---

  static Uint8List _encodeBinaryV2(ScheduleTransferPayload payload) {
    final out = BytesBuilder(copy: false);
    final term = Semester.fromKey(payload.termKey) ??
        Semester.fromDate(payload.exportedAt);

    final hasStart = payload.semesterStart != null;
    final hasSlots =
        payload.includeSlots &&
        payload.schedule.slots.length == defaultTimetableSlots.length;
    final labelText = payload.label.trim();
    final hasLabel = labelText.isNotEmpty && labelText != '分享的课表';

    final flags = (hasStart ? 1 : 0) | (hasSlots ? 2 : 0) | (hasLabel ? 4 : 0);
    out.addByte(_binaryVersionV2);
    out.addByte(flags);
    _writeVarint(out, (term.xnm - 2000).clamp(0, 255));
    out.addByte(term.isFirst ? 1 : 2);
    out.addByte(payload.maxWeek.clamp(1, 60));

    if (hasStart) {
      final start = payload.semesterStart!;
      final utc = DateTime.utc(start.year, start.month, start.day);
      final days = utc.difference(_epochDate).inDays;
      _writeVarint(out, days < 0 ? 0 : days);
    }
    if (hasLabel) {
      _writeString(out, labelText);
    }
    if (hasSlots) {
      out.addByte(payload.schedule.slots.length);
      for (final slot in payload.schedule.slots) {
        final (startMin, endMin) = _parseSlotRange(slot.timeRange);
        _writeVarint(out, startMin);
        _writeVarint(out, max(1, endMin - startMin));
      }
    }

    // Build deduplicated string pool for course names, teachers, rooms, flags.
    final pool = <String>[];
    final indexMap = <String, int>{};
    int intern(String raw) {
      final value = raw.trim();
      if (value.isEmpty) return 0;
      return indexMap.putIfAbsent(value, () {
        pool.add(value);
        return pool.length;
      });
    }

    final encodedCourses = <_PackedCourse>[];
    for (final c in payload.schedule.courses) {
      encodedCourses.add(
        _PackedCourse(
          nameIdx: intern(c.name),
          teacherIdx: intern(c.teacher),
          roomIdx: intern(c.room),
          flagIdx: intern(c.flag),
          day: c.day.clamp(1, 7),
          sectionsMask: _sectionsToMask(c.sections),
          weeksMask: _weeksToMask(c.weeks),
          colorValue: c.colorValue,
        ),
      );
    }

    _writeVarint(out, pool.length);
    for (final s in pool) {
      _writeString(out, s);
    }

    _writeVarint(out, encodedCourses.length);
    for (final c in encodedCourses) {
      final meta =
          (c.day & 0x07) |
          (c.teacherIdx > 0 ? 0x08 : 0) |
          (c.roomIdx > 0 ? 0x10 : 0) |
          (c.flagIdx > 0 ? 0x20 : 0) |
          (c.colorValue != null ? 0x40 : 0) |
          (c.weeksMask != 0 ? 0x80 : 0);
      out.addByte(meta);
      _writeVarint(out, c.nameIdx);
      _writeVarint(out, c.sectionsMask);
      if (c.teacherIdx > 0) _writeVarint(out, c.teacherIdx);
      if (c.roomIdx > 0) _writeVarint(out, c.roomIdx);
      if (c.flagIdx > 0) _writeVarint(out, c.flagIdx);
      if (c.weeksMask != 0) _writeVarint(out, c.weeksMask);
      if (c.colorValue != null) {
        final v = c.colorValue!;
        out.addByte((v >> 24) & 0xFF);
        out.addByte((v >> 16) & 0xFF);
        out.addByte((v >> 8) & 0xFF);
        out.addByte(v & 0xFF);
      }
    }

    return out.takeBytes();
  }

  static ScheduleTransferPayload _decodeBinaryV2(Uint8List bytes, DateTime now) {
    final reader = _ByteReader(bytes);
    final version = reader.readByte();
    if (version != _binaryVersionV2) {
      throw const FormatException('该课表口令版本不兼容，请先更新仁爱校园');
    }
    final flags = reader.readByte();
    final hasStart = (flags & 1) != 0;
    final hasSlots = (flags & 2) != 0;
    final hasLabel = (flags & 4) != 0;

    final yearOffset = reader.readVarint();
    final termHalf = reader.readByte();
    if (yearOffset < 0 || yearOffset > 255 || (termHalf != 1 && termHalf != 2)) {
      throw const FormatException('课表口令学期信息损坏');
    }
    final term = Semester(2000 + yearOffset, termHalf == 1 ? 3 : 12);
    final weekCount = reader.readByte();
    if (weekCount < 1 || weekCount > 60) {
      throw const FormatException('课表口令周次范围无效');
    }

    DateTime? semesterStart;
    if (hasStart) {
      final days = reader.readVarint();
      final utc = _epochDate.add(Duration(days: days));
      final candidate = DateTime(utc.year, utc.month, utc.day);
      if (candidate.weekday == DateTime.monday) {
        semesterStart = candidate;
      }
    }

    final label = hasLabel ? reader.readString().trim() : '分享的课表';

    var parsedSlots = defaultTimetableSlots;
    var includeSlots = false;
    if (hasSlots) {
      final slotCount = reader.readByte();
      if (slotCount == defaultTimetableSlots.length) {
        final list = <ScheduleSlot>[];
        for (var i = 1; i <= slotCount; i++) {
          final startMin = reader.readVarint();
          final durMin = reader.readVarint();
          final endMin = startMin + durMin;
          list.add(
            ScheduleSlot(
              label: '第$i节',
              sections: [i],
              timeRange: '${_formatMinutes(startMin)}-${_formatMinutes(endMin)}',
            ),
          );
        }
        parsedSlots = List<ScheduleSlot>.unmodifiable(list);
        includeSlots = true;
      } else {
        throw const FormatException('课表口令作息数据损坏');
      }
    }

    final poolCount = reader.readVarint();
    if (poolCount < 0 || poolCount > maxCourses * 4) {
      throw const FormatException('课表口令数据异常');
    }
    final pool = <String>[
      for (var i = 0; i < poolCount; i++) reader.readString(),
    ];
    String lookup(int idx) {
      if (idx == 0) return '';
      if (idx < 1 || idx > pool.length) {
        throw const FormatException('课表口令字符串索引损坏');
      }
      return pool[idx - 1];
    }

    final courseCount = reader.readVarint();
    if (courseCount < 0 || courseCount > maxCourses) {
      throw const FormatException('课程数量超出上限，无法导入');
    }
    final courses = <Course>[];
    for (var i = 0; i < courseCount; i++) {
      final meta = reader.readByte();
      final day = meta & 0x07;
      if (day < 1 || day > 7) {
        throw const FormatException('课表口令星期数值无效');
      }
      final name = lookup(reader.readVarint()).trim();
      if (name.isEmpty) {
        throw const FormatException('存在缺少名称的课程记录');
      }
      final sectionsMask = reader.readVarint();
      final sections = _maskToSections(sectionsMask);
      if (sections.isEmpty) {
        throw FormatException('课程「$name」缺少有效节次');
      }
      final teacher = (meta & 0x08) != 0 ? lookup(reader.readVarint()) : '';
      final room = (meta & 0x10) != 0 ? lookup(reader.readVarint()) : '';
      final flag = (meta & 0x20) != 0 ? lookup(reader.readVarint()) : '';
      final weeks = (meta & 0x80) != 0
          ? _maskToWeeks(reader.readVarint())
          : const <int>[];
      int? colorValue;
      if ((meta & 0x40) != 0) {
        final b0 = reader.readByte();
        final b1 = reader.readByte();
        final b2 = reader.readByte();
        final b3 = reader.readByte();
        colorValue = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3;
      }
      courses.add(
        Course(
          name: name,
          teacher: teacher,
          room: room,
          day: day,
          sections: sections,
          weeks: weeks,
          flag: flag,
          timeRange: ScheduleSlot.rangeFor(parsedSlots, sections),
          colorValue: colorValue,
        ),
      );
    }

    final schedule = ScheduleData(
      semester: term.key,
      timeModeId: 'imported',
      weekdays: ScheduleData.weekdayNames,
      slots: parsedSlots,
      courses: courses,
      notes: const [],
      fetchedAt: now,
      weekCount: weekCount,
    );
    return ScheduleTransferPayload(
      label: label.isEmpty ? '分享的课表' : label,
      termKey: term.key,
      termLabel: term.label,
      semesterStart: semesterStart,
      schedule: schedule,
      exportedAt: now,
      includeSlots: includeSlots,
    );
  }

  static void _writeVarint(BytesBuilder out, int value) {
    var v = value;
    while (v >= 0x80) {
      out.addByte((v & 0x7F) | 0x80);
      v = v >> 7;
    }
    out.addByte(v & 0x7F);
  }

  static void _writeString(BytesBuilder out, String value) {
    final encoded = utf8.encode(value);
    _writeVarint(out, encoded.length);
    out.add(encoded);
  }

  static int _sectionsToMask(List<int> sections) {
    var mask = 0;
    for (final s in sections) {
      if (s >= 1 && s <= 12) mask |= 1 << (s - 1);
    }
    return mask;
  }

  static List<int> _maskToSections(int mask) => List<int>.unmodifiable([
    for (var s = 1; s <= 12; s++)
      if ((mask & (1 << (s - 1))) != 0) s,
  ]);

  static int _weeksToMask(List<int> weeks) {
    var mask = 0;
    for (final w in weeks) {
      if (w >= 1 && w <= 60) mask |= 1 << (w - 1);
    }
    return mask;
  }

  static List<int> _maskToWeeks(int mask) => List<int>.unmodifiable([
    for (var w = 1; w <= 60; w++)
      if ((mask & (1 << (w - 1))) != 0) w,
  ]);

  static (int, int) _parseSlotRange(String range) {
    final parts = range.split('-');
    if (parts.length != 2) return (480, 525);
    int parseMin(String hhmm, int fallback) {
      final p = hhmm.trim().split(':');
      if (p.length != 2) return fallback;
      final h = int.tryParse(p[0]);
      final m = int.tryParse(p[1]);
      if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
        return fallback;
      }
      return h * 60 + m;
    }
    final start = parseMin(parts[0], 480);
    final end = parseMin(parts[1], start + 45);
    return (start, max(start + 1, end));
  }

  static String _formatMinutes(int total) {
    final clamped = total.clamp(0, 23 * 60 + 59);
    final h = (clamped ~/ 60).toString().padLeft(2, '0');
    final m = (clamped % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  static List<int> _safeInflate(
    List<int> bytes,
    int maxBytes, {
    required bool rawDeflate,
  }) {
    final out = <int>[];
    final sink = ByteConversionSink.withCallback((chunk) {
      if (out.length + chunk.length > maxBytes) {
        throw const FormatException('课表数据超出安全大小限制');
      }
      out.addAll(chunk);
    });
    final codec = rawDeflate ? _rawDeflate.decoder : gzip.decoder;
    final decoder = codec.startChunkedConversion(sink);
    decoder.add(bytes);
    decoder.close();
    return out;
  }

  static ScheduleTransferPayload _parseJsonText(String text, DateTime now) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      throw const FormatException('无法识别该课表内容，请确认是有效的课表口令或 JSON 文件');
    }
    if (decoded is! Map) {
      throw const FormatException('课表格式不正确');
    }
    final map = Map<String, dynamic>.from(decoded);

    // Support both the versioned transfer envelope and bare ScheduleData JSON.
    if (map.containsKey('schedule') && map['schedule'] is Map) {
      final format = map['format'];
      if (format != null && format != formatId) {
        throw const FormatException('不支持的课表格式标识');
      }
      final version = map['version'];
      if (version is num && version.toInt() > currentVersion) {
        throw const FormatException('该课表来自更高版本的应用，请先更新仁爱校园');
      }
      final scheduleMap = Map<String, dynamic>.from(map['schedule'] as Map);
      final rawSchedule = _parseAndValidateSchedule(scheduleMap, now);
      final rawTermKey = '${map['termKey'] ?? rawSchedule.semester}'.trim();
      final term =
          Semester.fromKey(rawTermKey) ??
          Semester.fromKey(rawSchedule.semester) ??
          Semester.fromDate(now);
      final rawTermLabel = '${map['termLabel'] ?? ''}'.trim();
      final label = '${map['label'] ?? ''}'.trim();
      final exportedAt =
          DateTime.tryParse('${map['exportedAt'] ?? ''}') ?? now;
      final semesterStart = SemesterCalendar.parseStart(map['semesterStart']);
      final includeSlots =
          map['includeSlots'] == true && rawSchedule.slots.isNotEmpty;
      final normalizedSchedule = ScheduleData(
        semester: rawSchedule.semester.isNotEmpty
            ? rawSchedule.semester
            : term.key,
        timeModeId: rawSchedule.timeModeId.isNotEmpty
            ? rawSchedule.timeModeId
            : 'imported',
        weekdays: rawSchedule.weekdays.isNotEmpty
            ? rawSchedule.weekdays
            : ScheduleData.weekdayNames,
        slots: includeSlots ? rawSchedule.slots : defaultTimetableSlots,
        courses: rawSchedule.courses,
        notes: rawSchedule.notes,
        fetchedAt: now,
        currentWeekHint: rawSchedule.currentWeekHint,
        weekCount: rawSchedule.maxWeek,
      );
      return ScheduleTransferPayload(
        label: label.isEmpty ? '分享的课表' : label,
        termKey: term.key,
        termLabel: rawTermLabel.isNotEmpty ? rawTermLabel : term.label,
        semesterStart: semesterStart,
        schedule: normalizedSchedule,
        exportedAt: exportedAt,
        includeSlots: includeSlots,
      );
    }

    if (map.containsKey('courses') && map['courses'] is List) {
      final rawSchedule = _parseAndValidateSchedule(map, now);
      final term =
          Semester.fromKey(rawSchedule.semester) ?? Semester.fromDate(now);
      final normalizedSchedule = ScheduleData(
        semester: rawSchedule.semester.isNotEmpty
            ? rawSchedule.semester
            : term.key,
        timeModeId: rawSchedule.timeModeId.isNotEmpty
            ? rawSchedule.timeModeId
            : 'imported',
        weekdays: rawSchedule.weekdays.isNotEmpty
            ? rawSchedule.weekdays
            : ScheduleData.weekdayNames,
        slots: rawSchedule.slots.isNotEmpty
            ? rawSchedule.slots
            : defaultTimetableSlots,
        courses: rawSchedule.courses,
        notes: rawSchedule.notes,
        fetchedAt: now,
        currentWeekHint: rawSchedule.currentWeekHint,
        weekCount: rawSchedule.maxWeek,
      );
      return ScheduleTransferPayload(
        label: '分享的课表',
        termKey: term.key,
        termLabel: term.label,
        schedule: normalizedSchedule,
        exportedAt: now,
        includeSlots: rawSchedule.slots.isNotEmpty,
      );
    }

    throw const FormatException('未在内容中找到课程列表，请确认课表数据完整');
  }

  static ScheduleData _parseAndValidateSchedule(
    Map<String, dynamic> map,
    DateTime now,
  ) {
    final rawCourses = map['courses'];
    if (rawCourses is! List) {
      throw const FormatException('缺少课程列表');
    }
    if (rawCourses.length > maxCourses) {
      throw const FormatException('课程数量超出上限，无法导入');
    }
    final validCourses = <Course>[];
    for (final entry in rawCourses) {
      if (entry is! Map) {
        throw const FormatException('存在格式损坏的课程记录');
      }
      final c = Course.fromJson(Map<String, dynamic>.from(entry));
      final name = c.name.trim();
      if (name.isEmpty) {
        throw const FormatException('存在缺少名称的课程记录');
      }
      if (c.day < 1 || c.day > 7) {
        throw FormatException('课程「$name」的星期数值无效');
      }
      final sections = ({...c.sections}..removeWhere((s) => s < 1 || s > 12))
          .toList()
        ..sort();
      if (sections.isEmpty) {
        throw FormatException('课程「$name」缺少有效节次');
      }
      final weeks = ({...c.weeks}..removeWhere((w) => w < 1 || w > 60)).toList()
        ..sort();
      validCourses.add(
        Course(
          name: name,
          teacher: c.teacher.trim(),
          room: c.room.trim(),
          day: c.day,
          sections: List<int>.unmodifiable(sections),
          weeks: List<int>.unmodifiable(weeks),
          rawWeeks: c.rawWeeks,
          rawPeriod: c.rawPeriod,
          flag: c.flag,
          timeLabel: c.timeLabel,
          timeRange: c.timeRange,
          note: c.note,
          colorValue: c.colorValue,
        ),
      );
    }

    final rawSlots = (map['slots'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => ScheduleSlot.fromJson(Map<String, dynamic>.from(e)))
        .where((s) => s.sections.isNotEmpty && s.timeRange.contains('-'))
        .toList(growable: false);

    final weekCount = (map['weekCount'] as num?)?.toInt() ?? 0;
    return ScheduleData(
      semester: '${map['semester'] ?? ''}'.trim(),
      timeModeId: '${map['timeModeId'] ?? ''}'.trim(),
      weekdays: (map['weekdays'] as List? ?? const [])
          .map((e) => '$e')
          .toList(growable: false),
      slots: rawSlots.length == defaultTimetableSlots.length
          ? rawSlots
          : const [],
      courses: validCourses,
      notes: (map['notes'] as List? ?? const [])
          .map((e) => '$e')
          .toList(growable: false),
      fetchedAt: now,
      currentWeekHint: (map['currentWeekHint'] as num?)?.toInt(),
      weekCount: weekCount.clamp(0, 60),
    );
  }
}

class _PackedCourse {
  const _PackedCourse({
    required this.nameIdx,
    required this.teacherIdx,
    required this.roomIdx,
    required this.flagIdx,
    required this.day,
    required this.sectionsMask,
    required this.weeksMask,
    required this.colorValue,
  });

  final int nameIdx;
  final int teacherIdx;
  final int roomIdx;
  final int flagIdx;
  final int day;
  final int sectionsMask;
  final int weeksMask;
  final int? colorValue;
}

class _ByteReader {
  _ByteReader(this.bytes);

  final Uint8List bytes;
  int _offset = 0;

  int readByte() {
    if (_offset >= bytes.length) {
      throw const FormatException('课表口令不完整，请确认复制完整');
    }
    return bytes[_offset++];
  }

  int readVarint() {
    var result = 0;
    var shift = 0;
    while (true) {
      if (shift > 60) {
        throw const FormatException('课表口令数据损坏');
      }
      final b = readByte();
      result |= (b & 0x7F) << shift;
      if ((b & 0x80) == 0) return result;
      shift += 7;
    }
  }

  String readString() {
    final len = readVarint();
    if (len < 0 || _offset + len > bytes.length) {
      throw const FormatException('课表口令不完整，请确认复制完整');
    }
    final slice = bytes.sublist(_offset, _offset + len);
    _offset += len;
    return utf8.decode(slice, allowMalformed: false);
  }
}
