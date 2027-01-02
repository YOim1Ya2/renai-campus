import '../core/models/schedule_data.dart';
import '../core/semester.dart';

/// Verified teaching building codes from jwgl.tjrac.edu.cn/cdjy/cdjy_cxKxcdlb.html.
/// Deliberately excludes 7教 (0007), labs (1001-1005), and non-teaching venues.
class ClassroomBuilding {
  const ClassroomBuilding({
    required this.code,
    required this.label,
    required this.portalName,
  });

  final String code;
  final String label;
  final String portalName;

  static const all = ClassroomBuilding(code: '', label: '全部', portalName: '全部');

  static const teachingBuildings = <ClassroomBuilding>[
    ClassroomBuilding(code: '0001', label: '1教', portalName: '第一教学楼'),
    ClassroomBuilding(code: '0002', label: '2教', portalName: '第二教学楼'),
    ClassroomBuilding(code: '0003', label: '3教', portalName: '第三教学楼'),
    ClassroomBuilding(code: '0004', label: '4教', portalName: '第四教学楼'),
    ClassroomBuilding(code: '0005', label: '5教', portalName: '第五教学楼'),
    ClassroomBuilding(code: '0006', label: '6教', portalName: '第六教学楼'),
  ];

  static const filterOptions = <ClassroomBuilding>[all, ...teachingBuildings];

  static final Map<String, ClassroomBuilding> _byCode = {
    for (final b in teachingBuildings) b.code: b,
  };

  static final Map<String, ClassroomBuilding> _byLabel = {
    for (final b in filterOptions) b.label: b,
  };

  static ClassroomBuilding? fromCode(String code) => _byCode[code.trim()];

  static ClassroomBuilding fromLabel(String label) =>
      _byLabel[label.trim()] ?? all;

  static bool isAllowedCode(String code) => _byCode.containsKey(code.trim());
}

/// Period filters displayed on EmptyClassroomScreen.
///
/// Verified Zhengfang bitmask: bit (section - 1). Noon slots (午1/午2) do not
/// shift sections 5-12: 1-2=3, 3-4=12, 5-6=48, 7-8=192, 9-10=768, 9-12=3840.
enum ClassroomPeriod {
  now('现在空闲', <int>[]),
  p12('1-2节', <int>[1, 2]),
  p34('3-4节', <int>[3, 4]),
  p56('5-6节', <int>[5, 6]),
  p78('7-8节', <int>[7, 8]),
  evening('晚间', <int>[9, 10, 11, 12]);

  const ClassroomPeriod(this.label, this.sections);

  final String label;
  final List<int> sections;

  static const filterLabels = <String>[
    '现在空闲',
    '1-2节',
    '3-4节',
    '5-6节',
    '7-8节',
    '晚间',
  ];

  static ClassroomPeriod fromLabel(String label) =>
      values.where((p) => p.label == label).firstOrNull ?? ClassroomPeriod.now;
}

class ResolvedClassroomPeriod {
  const ResolvedClassroomPeriod({
    required this.sections,
    required this.periodLabel,
    required this.jcdMask,
    this.afterLastSlot = false,
  });

  final List<int> sections;
  final String periodLabel;
  final int jcdMask;
  final bool afterLastSlot;
}

int zcdMaskForWeek(int week) {
  if (week < 1 || week > 30) return 0;
  return 1 << (week - 1);
}

int jcdMaskForSections(Iterable<int> sections) {
  var mask = 0;
  for (final s in sections) {
    if (s >= 1 && s <= 12) mask |= 1 << (s - 1);
  }
  return mask;
}

int? _parseTimeMinutes(String hhmm) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
  if (match == null) return null;
  final h = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  if (h < 0 || h > 23 || m < 0 || m > 59) return null;
  return h * 60 + m;
}

List<int> _remainingBlockSectionsFor(int section) {
  final clamped = section.clamp(1, 12);
  // 2-section blocks: 1-2, 3-4, 5-6, 7-8, 9-10, 11-12.
  // Query from the current section through the end of its 2-section block so
  // rooms that just finished class in the previous section are not hidden.
  final blockEnd = clamped.isOdd ? clamped + 1 : clamped;
  return [for (var s = clamped; s <= blockEnd && s <= 12; s++) s];
}

String _labelForSections(List<int> sections) {
  if (sections.isEmpty) return '1-2节';
  if (sections.length == 1) return '第${sections.first}节';
  return '${sections.first}-${sections.last}节';
}

ResolvedClassroomPeriod resolveClassroomPeriod(
  ClassroomPeriod period, {
  required List<ScheduleSlot> slots,
  required DateTime at,
}) {
  if (period != ClassroomPeriod.now) {
    final label = period == ClassroomPeriod.evening ? '9-12节' : period.label;
    return ResolvedClassroomPeriod(
      sections: period.sections,
      periodLabel: label,
      jcdMask: jcdMaskForSections(period.sections),
    );
  }

  final nowMinutes = at.hour * 60 + at.minute;
  final ordered = [...slots]
    ..removeWhere((s) => s.sections.isEmpty)
    ..sort((a, b) => a.sections.first.compareTo(b.sections.first));

  for (final slot in ordered) {
    final parts = slot.timeRange.split('-');
    if (parts.length != 2) continue;
    final start = _parseTimeMinutes(parts[0]);
    final end = _parseTimeMinutes(parts[1]);
    if (start == null || end == null) continue;
    if (nowMinutes < end) {
      final sections = _remainingBlockSectionsFor(slot.sections.first);
      return ResolvedClassroomPeriod(
        sections: sections,
        periodLabel: _labelForSections(sections),
        jcdMask: jcdMaskForSections(sections),
      );
    }
  }

  // Past the end of the last class of the day: fall back to 1-2节 with flag.
  const fallbackSections = <int>[1, 2];
  return ResolvedClassroomPeriod(
    sections: fallbackSections,
    periodLabel: '1-2节',
    jcdMask: jcdMaskForSections(fallbackSections),
    afterLastSlot: true,
  );
}

class EmptyClassroomQuery {
  const EmptyClassroomQuery({
    required this.term,
    required this.week,
    required this.weekday,
    required this.sections,
    this.buildingCode = '',
    this.campusId = '1',
  });

  final Semester term;
  final int week;
  final int weekday;
  final List<int> sections;
  final String buildingCode;
  final String campusId;

  int get zcd => zcdMaskForWeek(week);
  int get jcd => jcdMaskForSections(sections);
}

class EmptyClassroomItem {
  const EmptyClassroomItem({
    required this.id,
    required this.code,
    required this.rawName,
    required this.buildingCode,
    required this.buildingLabel,
    required this.floor,
    required this.roomNumber,
    this.seats,
    this.category = '',
    this.buildingName = '',
  });

  final String id;
  final String code;
  final String rawName;
  final String buildingCode;
  final String buildingLabel;
  final int floor;
  final String roomNumber;
  final int? seats;
  final String category;
  final String buildingName;

  /// Parses a portal row from items[]. Returns null for non-1~6教 entries.
  static EmptyClassroomItem? fromPortal(Map<String, dynamic> json) {
    String text(String key) => json[key] == null ? '' : '${json[key]}'.trim();
    final lh = text('lh');
    final building = ClassroomBuilding.fromCode(lh);
    if (building == null) return null;

    final rawName = text('cdmc');
    final code = text('cdbh');
    final id = text('cd_id');
    final roomNumber = _extractRoomNumber(rawName, code: code, id: id);
    final floor = _extractFloor(text('lch'), roomNumber);
    final seats = int.tryParse(text('zws'));

    return EmptyClassroomItem(
      id: id,
      code: code,
      rawName: rawName.isNotEmpty ? rawName : roomNumber,
      buildingCode: building.code,
      buildingLabel: building.label,
      floor: floor,
      roomNumber: roomNumber,
      seats: seats,
      category: text('cdlbmc'),
      buildingName: text('jxlmc').isNotEmpty
          ? text('jxlmc')
          : building.portalName,
    );
  }

  static String _extractRoomNumber(
    String rawName, {
    required String code,
    required String id,
  }) {
    var cleaned = rawName.trim();
    cleaned = cleaned.replaceFirst(RegExp(r'^\d+\s*教学楼[-_\s]*'), '');
    cleaned = cleaned.replaceFirst(
      RegExp(r'^第[一二三四五六七八九十]+教学楼[-_\s]*'),
      '',
    );
    cleaned = cleaned.trim();
    if (cleaned.isNotEmpty) return cleaned;
    if (rawName.trim().isNotEmpty) return rawName.trim();
    final strippedCode = code.replaceFirst(RegExp(r'^#'), '').trim();
    if (strippedCode.isNotEmpty) return strippedCode;
    return id;
  }

  static int _extractFloor(String rawFloor, String roomNumber) {
    final parsed = int.tryParse(rawFloor.trim());
    if (parsed != null && parsed > 0) return parsed;
    final match = RegExp(r'(\d)\d{2}').firstMatch(roomNumber);
    if (match != null) return int.parse(match.group(1)!);
    return 1;
  }
}

class EmptyClassroomResult {
  const EmptyClassroomResult({
    required this.items,
    required this.week,
    required this.weekday,
    required this.effectivePeriodLabel,
    required this.fetchedAt,
  });

  final List<EmptyClassroomItem> items;
  final int week;
  final int weekday;
  final String effectivePeriodLabel;
  final DateTime fetchedAt;

  int get totalCount => items.length;

  Map<String, Map<int, List<EmptyClassroomItem>>> groupByBuildingAndFloor() {
    final grouped = <String, Map<int, List<EmptyClassroomItem>>>{};
    for (final building in ClassroomBuilding.teachingBuildings) {
      final matching = items
          .where((item) => item.buildingCode == building.code)
          .toList();
      if (matching.isEmpty) continue;
      final floorMap = <int, List<EmptyClassroomItem>>{};
      for (final item in matching) {
        floorMap
            .putIfAbsent(item.floor, () => <EmptyClassroomItem>[])
            .add(item);
      }
      final sortedFloors = floorMap.keys.toList()..sort();
      grouped[building.label] = {
        for (final floor in sortedFloors)
          floor: floorMap[floor]!
            ..sort((a, b) => _compareRooms(a.roomNumber, b.roomNumber)),
      };
    }
    return grouped;
  }

  static int _compareRooms(String a, String b) {
    final na = int.tryParse(a);
    final nb = int.tryParse(b);
    if (na != null && nb != null) return na.compareTo(nb);
    return a.compareTo(b);
  }
}
