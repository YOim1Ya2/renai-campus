import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/tjrac_api.dart';
import '../data/tjrac_mapper.dart';
import '../data/tjrac_models.dart';
import '../theme/palette.dart';
import 'models/course.dart';
import 'models/schedule_data.dart';
import 'semester.dart';
import 'slots.dart';
import 'widgets/widget_data.dart';

class AppState extends ChangeNotifier {
  AppState(
    this.prefs, {
    FlutterSecureStorage? secure,
    TjracApi Function()? apiFactory,
    DateTime Function()? clock,
    WidgetPublisher? widgets,
  }) : _secure = secure ?? const FlutterSecureStorage(),
       _apiFactory = apiFactory ?? TjracApi.new,
       _clock = clock ?? DateTime.now,
       _widgets = widgets ?? const WidgetPublisher();

  static const cookieKey = 'tjrac_cookie_header_v1';
  static const scheduleCacheKey = 'tjrac.schedule.v1';
  static const slotsKey = 'tjrac.slots.v1';
  static const paletteKey = 'app.palette.v1';
  static const _legacySecretKeys = ['academic_account', 'academic_password', 'jwgl_cookies'];

  final SharedPreferences prefs;
  final FlutterSecureStorage _secure;
  final TjracApi Function() _apiFactory;
  final DateTime Function() _clock;
  final WidgetPublisher _widgets;

  String? _cookieHeader;
  bool sessionExpired = false;
  ScheduleData? schedule;
  CacheMeta? scheduleMeta;
  List<GradeRecord> grades = const [];
  CacheMeta? gradeMeta;
  List<ExamRecord> exams = const [];
  CacheMeta? examMeta;
  List<ScheduleSlot> slots = defaultTimetableSlots;
  AppPalette palette = AppPalette.standard;
  bool busy = false;

  DateTime now() => _clock();
  bool get hasSession => _cookieHeader != null && _cookieHeader!.isNotEmpty;
  bool get isConfigured => true;
  int get currentWeek => weekFor(now());
  Semester get defaultSemester => Semester.fromDate(now());
  List<Semester> get semesterChoices => Semester.choices(now());

  Semester? get selectedSemester => Semester.fromKey(scheduleMeta?.termKey);

  Future<void> load() async {
    try {
      // Explicitly remove secrets stored by the upstream build. New builds only
      // keep the browser-issued cookie pair, never account or password.
      for (final key in _legacySecretKeys) {
        await _secure.delete(key: key);
      }
      final raw = await _secure.read(key: cookieKey);
      _cookieHeader = _canonicalCookies(raw);
    } catch (_) {
      _cookieHeader = null;
    }
    slots = parseSlots(prefs.getString(slotsKey));
    palette = AppPalette.lookup(prefs.getString(paletteKey)) ?? AppPalette.standard;
    final scheduleRaw = prefs.getString(scheduleCacheKey);
    if (scheduleRaw != null) {
      try {
        final wrapper = jsonDecode(scheduleRaw) as Map<String, dynamic>;
        schedule = ScheduleData.fromJson(Map<String, dynamic>.from(wrapper['data'] as Map));
        scheduleMeta = CacheMeta.fromJson(Map<String, dynamic>.from(wrapper['meta'] as Map));
        // Slots may have been changed in a later update; display values follow
        // the user's current settings.
        schedule = _withSlots(schedule!);
      } catch (_) {
        schedule = null;
        scheduleMeta = null;
      }
    }
    final gradesRaw = prefs.getString(gradeCacheKey);
    if (gradesRaw != null) {
      try {
        final wrapper = jsonDecode(gradesRaw) as Map<String, dynamic>;
        gradeMeta = CacheMeta.fromJson(Map<String, dynamic>.from(wrapper['meta'] as Map));
        grades = (wrapper['items'] as List).whereType<Map>().map((e) => GradeRecord.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) {
        grades = const [];
        gradeMeta = null;
      }
    }
    final examsRaw = prefs.getString(examCacheKey);
    if (examsRaw != null) {
      try {
        final wrapper = jsonDecode(examsRaw) as Map<String, dynamic>;
        examMeta = CacheMeta.fromJson(Map<String, dynamic>.from(wrapper['meta'] as Map));
        exams = (wrapper['items'] as List).whereType<Map>().map((e) => ExamRecord.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) {
        exams = const [];
        examMeta = null;
      }
    }
    notifyListeners();
  }

  static String? _canonicalCookies(String? raw) {
    if (raw == null) return null;
    final values = <String, String>{};
    for (final part in raw.split(';')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      final name = part.substring(0, i).trim();
      final value = part.substring(i + 1).trim();
      if (value.isEmpty) continue;
      if (name == 'JSESSIONID' || name == 'route') values[name] = value;
    }
    final id = values['JSESSIONID'];
    final route = values['route'];
    if (id == null || route == null) return null;
    return 'JSESSIONID=$id; route=$route';
  }

  static bool hasBothCookies(String? raw) => _canonicalCookies(raw) != null;

  /// Stores the CookieManager snapshot after the user finishes official login.
  /// Returns false when either JSESSIONID or route is absent.
  Future<bool> saveSessionCookies(String raw) async {
    final canonical = _canonicalCookies(raw);
    if (canonical == null) return false;
    await _secure.write(key: cookieKey, value: canonical);
    _cookieHeader = canonical;
    sessionExpired = false;
    notifyListeners();
    return true;
  }

  TjracApi _api() {
    final api = _apiFactory();
    if (!api.loadCookies(_cookieHeader ?? '')) {
      throw const ScheduleSessionExpiredException();
    }
    return api;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      final result = await run();
      sessionExpired = false;
      return result;
    } on ScheduleSessionExpiredException {
      sessionExpired = true;
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshSchedule({Semester? term}) => _guard(() async {
    busy = true;
    notifyListeners();
    final api = _api();
    final isDefault = term == null;
    var served = term ?? defaultSemester;
    String? notice;
    var raw = await api.fetchSchedule(served);
    var data = TjracMapper.toSchedule(raw, term: served, fetchedAt: now(), slots: slots);
    if (isDefault && _scheduleIsEmpty(raw)) {
      final previous = served.previous;
      raw = await api.fetchSchedule(previous);
      served = previous;
      data = TjracMapper.toSchedule(raw, term: served, fetchedAt: now(), slots: slots);
      notice = '当前学期暂未开放，已自动显示上一学期';
    } else if (!isDefault && data.courses.isEmpty) {
      notice = '该学期暂无课表';
    }
    schedule = _withSlots(data);
    scheduleMeta = CacheMeta(termKey: served.key, termLabel: served.label, allTerms: false, notice: notice, fetchedAt: data.fetchedAt);
    await prefs.setString(scheduleCacheKey, jsonEncode({'data': schedule!.toJson(), 'meta': scheduleMeta!.toJson()}));
    await _widgets.publishSchedule(schedule!);
    busy = false;
    notifyListeners();
  }).whenComplete(() => busy = false);

  bool _scheduleIsEmpty(Map<String, dynamic> raw) {
    bool empty(Object? value) => value is! List || value.isEmpty;
    return empty(raw['kbList']) && empty(raw['sjkList']);
  }

  Future<void> refreshGrades({Semester? requested, bool allTerms = false}) => _guard(() async {
    busy = true;
    notifyListeners();
    final api = _api();
    final isDefault = requested == null && !allTerms;
    var served = requested ?? defaultSemester;
    String? notice;
    var raw = allTerms ? await api.fetchGrades(null) : await api.fetchGrades(served);
    if (!allTerms && raw.isEmpty && isDefault) {
      final previous = served.previous;
      raw = await api.fetchGrades(previous);
      served = previous;
      notice = '当前学期暂未开放，已自动显示上一学期';
    } else if (!allTerms && raw.isEmpty) {
      notice = '该学期暂无成绩记录';
    }
    grades = TjracMapper.toGrades(raw);
    gradeMeta = CacheMeta(
      termKey: allTerms ? '' : served.key,
      termLabel: allTerms ? allTermsLabel : served.label,
      allTerms: allTerms,
      notice: notice,
      fetchedAt: now(),
    );
    await prefs.setString(gradeCacheKey, encodeGradeCache(grades, gradeMeta!));
    busy = false;
    notifyListeners();
  }).whenComplete(() => busy = false);

  Future<void> refreshExams({Semester? term}) => _guard(() async {
    busy = true;
    notifyListeners();
    final api = _api();
    final isDefault = term == null;
    var served = term ?? defaultSemester;
    String? notice;
    var raw = await api.fetchExams(served);
    if (raw.isEmpty && isDefault) {
      final previous = served.previous;
      raw = await api.fetchExams(previous);
      served = previous;
      notice = '当前学期暂未开放，已自动显示上一学期';
    } else if (!isDefault && raw.isEmpty) {
      notice = '该学期暂无考试安排';
    }
    exams = TjracMapper.toExams(raw);
    examMeta = CacheMeta(termKey: served.key, termLabel: served.label, allTerms: false, notice: notice, fetchedAt: now());
    await prefs.setString(examCacheKey, encodeExamCache(exams, examMeta!));
    busy = false;
    notifyListeners();
  }).whenComplete(() => busy = false);

  Future<void> refreshAll() async {
    await refreshSchedule();
    await refreshGrades();
    await refreshExams();
  }

  void acknowledgeExpiry() {
    sessionExpired = false;
    notifyListeners();
  }

  Future<void> clearSession({bool clearCache = false}) async {
    await _secure.delete(key: cookieKey);
    _cookieHeader = null;
    sessionExpired = false;
    if (clearCache) {
      schedule = null;
      scheduleMeta = null;
      grades = const [];
      gradeMeta = null;
      exams = const [];
      examMeta = null;
      await prefs.remove(scheduleCacheKey);
      await prefs.remove(gradeCacheKey);
      await prefs.remove(examCacheKey);
    }
    notifyListeners();
  }

  ScheduleData _withSlots(ScheduleData data) => ScheduleData(
    semester: data.semester,
    timeModeId: data.timeModeId,
    weekdays: data.weekdays,
    slots: slots,
    courses: data.courses
        .map((c) => c.copyWith(timeRange: ScheduleSlot.rangeFor(slots, c.sections)))
        .toList(growable: false),
    notes: data.notes,
    fetchedAt: data.fetchedAt,
    currentWeekHint: data.currentWeekHint,
    weekCount: data.weekCount,
  );

  int weekFor(DateTime date) {
    final data = schedule;
    if (data == null || data.semester.isEmpty) return 1;
    final start = SemesterCalendar.defaultStart(data.semester);
    final week = SemesterCalendar.weekForDate(date, start);
    if (week < 1) return 1;
    if (week > data.maxWeek) return data.maxWeek;
    return week;
  }

  String timeRangeFor(Course course) => ScheduleSlot.rangeFor(slots, course.sections);

  Future<void> updateSlot(int section, String start, String end) async {
    slots = [
      for (final s in slots)
        if (s.sections.first == section)
          ScheduleSlot(label: '第$section节', sections: [section], timeRange: '$start-$end')
        else
          s,
    ];
    await prefs.setString(slotsKey, jsonEncode(slots.map((e) => e.toJson()).toList()));
    final current = schedule;
    if (current != null) {
      schedule = _withSlots(current);
      if (scheduleMeta != null) {
        await prefs.setString(scheduleCacheKey, jsonEncode({'data': schedule!.toJson(), 'meta': scheduleMeta!.toJson()}));
      }
      await _widgets.publishSchedule(schedule!);
    }
    notifyListeners();
  }

  Future<void> resetSlots() async {
    slots = defaultTimetableSlots;
    await prefs.remove(slotsKey);
    final current = schedule;
    if (current != null) {
      schedule = _withSlots(current);
      await _widgets.publishSchedule(schedule!);
    }
    notifyListeners();
  }

  Future<void> setPalette(AppPalette value) async {
    palette = value;
    await prefs.setString(paletteKey, value.name);
    notifyListeners();
  }

  Future<bool> pinSchedule() => _widgets.pinSchedule();
}
