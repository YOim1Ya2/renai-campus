import 'dart:convert';

import '../core/models/schedule_data.dart';

/// Default reference times. They cover twelve periods, including evening classes,
/// and every row can be adjusted on the settings page.
const defaultTimetableSlots = <ScheduleSlot>[
  ScheduleSlot(label: '第1节', sections: [1], timeRange: '08:20-09:05'),
  ScheduleSlot(label: '第2节', sections: [2], timeRange: '09:15-10:00'),
  ScheduleSlot(label: '第3节', sections: [3], timeRange: '10:20-11:05'),
  ScheduleSlot(label: '第4节', sections: [4], timeRange: '11:15-12:00'),
  ScheduleSlot(label: '第5节', sections: [5], timeRange: '14:00-14:45'),
  ScheduleSlot(label: '第6节', sections: [6], timeRange: '14:55-15:40'),
  ScheduleSlot(label: '第7节', sections: [7], timeRange: '16:00-16:45'),
  ScheduleSlot(label: '第8节', sections: [8], timeRange: '16:55-17:40'),
  ScheduleSlot(label: '第9节', sections: [9], timeRange: '18:30-19:15'),
  ScheduleSlot(label: '第10节', sections: [10], timeRange: '19:25-20:10'),
  ScheduleSlot(label: '第11节', sections: [11], timeRange: '20:20-21:05'),
  ScheduleSlot(label: '第12节', sections: [12], timeRange: '21:15-22:00'),
];

List<ScheduleSlot> parseSlots(Object? raw) {
  if (raw is! String || raw.isEmpty) return defaultTimetableSlots;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return defaultTimetableSlots;
    final result = <ScheduleSlot>[];
    for (final item in decoded) {
      if (item is Map) {
        final slot = ScheduleSlot.fromJson(Map<String, dynamic>.from(item));
        if (slot.sections.isNotEmpty && _validRange(slot.timeRange)) {
          result.add(slot);
        }
      }
    }
    final bySection = {for (final slot in result) slot.sections.first: slot};
    return [
      for (var i = 1; i <= 12; i++)
        bySection[i] ??
            defaultTimetableSlots.firstWhere((s) => s.sections.first == i),
    ];
  } catch (_) {
    return defaultTimetableSlots;
  }
}

bool _validRange(String value) =>
    RegExp(r'^\d{2}:\d{2}-\d{2}:\d{2}$').hasMatch(value);
