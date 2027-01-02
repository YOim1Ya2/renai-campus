import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/jwxt_credential_store.dart';
import '../data/tjrac_api.dart';
import '../data/tjrac_mapper.dart';
import '../data/tjrac_models.dart';
import '../theme/palette.dart';
import 'ambient_background.dart';
import 'course_edits.dart';
import 'exam_reminders.dart';
import 'models/course.dart';
import 'models/schedule_data.dart';
import 'schedule_transfer.dart';
import 'semester.dart';
import 'slots.dart';
import 'timetable_background.dart';
import 'ui/paper_haptics.dart';
import 'widgets/widget_data.dart';

enum AppThemeMode {
  system('跟随系统'),
  light('浅色'),
  dark('深色');

  const AppThemeMode(this.label);

  final String label;

  static AppThemeMode? lookup(String? key) =>
      values.where((item) => item.name == key).firstOrNull;
}

class AppState extends ChangeNotifier {
  AppState(
    this.prefs, {
    FlutterSecureStorage? secure,
    JwxtCredentialStore? credentialStore,
    TjracApi Function()? apiFactory,
    DateTime Function()? clock,
    WidgetPublisher? widgets,
  }) : _secure = secure ?? const FlutterSecureStorage(),
       _credentialStore = credentialStore ?? const JwxtCredentialStore(),
       _apiFactory = apiFactory ?? TjracApi.new,
       _clock = clock ?? DateTime.now,
       _widgets = widgets ?? const WidgetPublisher();

  static const cookieKey = 'tjrac_cookie_header_v1';
  static const scheduleCacheKey = 'tjrac.schedule.v1';
  static const editsPrefix = 'tjrac.courseEdits.v1.';
  static const reminderKey = 'tjrac.examReminder.v1';
  static const closedExamsKey = 'tjrac.closedExams.v1';
  static const calibrationPrefix = 'tjrac.weekStart.v1.';
  static const slotsKey = 'tjrac.slots.v1';
  static const paletteKey = 'app.palette.v1';
  static const darkModeKey = 'app.darkMode.v1';
  static const themeModeKey = 'app.themeMode.v1';
  static const reduceGlassKey = 'app.reduceGlass.v1';
  static const hapticStrengthKey = 'app.hapticStrength.v1';
  static const onboardingOverviewSeenKey = 'app.onboardingOverviewSeen.v1';
  static const ambientBackgroundKey = 'app.ambientBackground.v1';
  static const timetableBackgroundKey = 'timetable.background.v1';
  static const importedSchedulesKey = 'tjrac.importedSchedules.v1';
  static const _legacySecretKeys = ['academic_account', 'academic_password', 'jwgl_cookies'];

  final SharedPreferences prefs;
  final FlutterSecureStorage _secure;
  final JwxtCredentialStore _credentialStore;
  final TjracApi Function() _apiFactory;
  final DateTime Function() _clock;
  final WidgetPublisher _widgets;

  JwxtCredentialStore get credentialStore => _credentialStore;

  String? _cookieHeader;
  bool sessionExpired = false;
  ScheduleData? schedule;
  CacheMeta? scheduleMeta;
  List<GradeRecord> grades = const [];
  CacheMeta? gradeMeta;
  List<ExamRecord> exams = const [];
  CacheMeta? examMeta;
  bool remindersEnabled = true;
  int reminderDays = 7;
  final _closedExams = <String>{};
  List<UpcomingExam> _timedExams = const [];

  ExamReminder? upcomingExams(DateTime at) =>
      ExamReminder.upcoming(_timedExams, examMeta?.termKey, at);

  bool wasDismissed(String key) => _closedExams.contains(key);

  Future<bool> configureReminder(bool enabled, int days) async {
    if (![1, 3, 7].contains(days)) return false;
    final ok = await _writeLocal(
      reminderKey,
      jsonEncode({'enabled': enabled, 'days': days}),
    );
    if (ok) {
      remindersEnabled = enabled;
      reminderDays = days;
      notifyListeners();
    }
    return ok;
  }

  Future<bool> dismissExam(String key) async {
    final today = key.split(':').first;
    _closedExams.removeWhere((item) => !item.startsWith('$today:'));
    _closedExams.add(key);
    notifyListeners();
    return _writeLocal(closedExamsKey, jsonEncode(_closedExams.toList()));
  }

  void _loadReminderSettings() {
    remindersEnabled = true;
    reminderDays = 7;
    _closedExams.clear();
    try {
      final config = jsonDecode(prefs.getString(reminderKey) ?? '{}') as Map;
      if (config['enabled'] is bool) {
        remindersEnabled = config['enabled'] as bool;
      }
      final days = config['days'];
      if (days is int && [1, 3, 7].contains(days)) reminderDays = days;
    } catch (_) {
      // A damaged preference cannot invalidate the exam cache.
    }
    try {
      final stored =
          jsonDecode(prefs.getString(closedExamsKey) ?? '[]') as List;
      _closedExams.addAll(stored.whereType<String>());
    } catch (_) {
      // No reliable dismissal history.
    }
  }

  List<ScheduleSlot> slots = defaultTimetableSlots;
  TimetableBackgroundConfig timetableBackground =
      TimetableBackgroundConfig.none;
  AmbientBackgroundConfig ambientBackground = AmbientBackgroundConfig.defaults;
  List<ImportedSchedule> importedSchedules = const [];
  AppPalette palette = AppPalette.standard;
  AppThemeMode themeMode = AppThemeMode.system;
  bool get darkModeEnabled => themeMode == AppThemeMode.dark;
  bool reduceGlass = false;
  bool onboardingOverviewSeen = false;
  HapticStrength hapticStrength = HapticStrength.medium;
  int _busyCount = 0;
  bool get busy => _busyCount > 0;
  @visibleForTesting
  set busy(bool value) => _busyCount = value ? (_busyCount > 0 ? _busyCount : 1) : 0;

  DateTime now() => _clock();
  bool get hasSession => _cookieHeader != null && _cookieHeader!.isNotEmpty;
  bool get hasOfflineData =>
      schedule != null ||
      importedSchedules.isNotEmpty ||
      gradeMeta != null ||
      examMeta != null;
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
    timetableBackground = TimetableBackgroundConfig.decode(
      prefs.getString(timetableBackgroundKey),
    );
    ambientBackground = AmbientBackgroundConfig.decode(
      prefs.getString(ambientBackgroundKey),
    );
    _loadImportedSchedules();
    palette = AppPalette.lookup(prefs.getString(paletteKey)) ?? AppPalette.standard;
    final storedThemeMode = AppThemeMode.lookup(prefs.getString(themeModeKey));
    if (storedThemeMode != null) {
      themeMode = storedThemeMode;
    } else {
      final legacyDark = prefs.get(darkModeKey);
      if (legacyDark is bool) {
        themeMode = legacyDark ? AppThemeMode.dark : AppThemeMode.light;
      } else {
        themeMode = AppThemeMode.system;
      }
    }
    reduceGlass = prefs.get(reduceGlassKey) == true;
    onboardingOverviewSeen = prefs.get(onboardingOverviewSeenKey) == true;
    hapticStrength =
        HapticStrength.lookup(prefs.getString(hapticStrengthKey)) ??
        HapticStrength.medium;
    PaperHaptics.setStrength(hapticStrength);
    _readScheduleCache();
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
    _loadReminderSettings();
    exams = const [];
    examMeta = null;
    final examsRaw = prefs.get(examCacheKey);
    if (examsRaw is String) {
      try {
        final wrapper = jsonDecode(examsRaw) as Map<String, dynamic>;
        examMeta = CacheMeta.fromJson(Map<String, dynamic>.from(wrapper['meta'] as Map));
        exams = (wrapper['items'] as List).whereType<Map>().map((e) => ExamRecord.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) {
        exams = const [];
        examMeta = null;
      }
    }
    _timedExams = UpcomingExam.parse(exams);
    if (schedule != null) {
      unawaited(_publishSchedule());
    }
    notifyListeners();
  }

  String? _loadedSchedule;

  void _readScheduleCache() {
    _starts.clear();
    final scheduleRaw = prefs.getString(scheduleCacheKey);
    if (scheduleRaw != null) {
      try {
        final wrapper = jsonDecode(scheduleRaw) as Map<String, dynamic>;
        final raw = ScheduleData.fromJson(Map<String, dynamic>.from(wrapper['data'] as Map));
        scheduleMeta = CacheMeta.fromJson(Map<String, dynamic>.from(wrapper['meta'] as Map));
        // Slots may have been changed in a later update; display values follow
        // the user's current settings.
        _loadCourses(raw);
        _loadedSchedule = scheduleRaw;
      } catch (_) {
        _book = null;
        schedule = null;
        scheduleMeta = null;
      }
    }
  }

  // A background worker may have refreshed a different served semester.
  Future<void> resumeCalendar() async {
    if (!busy) {
      try {
        await prefs.reload();
        if (!busy && !_savingCourses &&
            _loadedSchedule != prefs.getString(scheduleCacheKey)) {
          _readScheduleCache();
        }
      } catch (_) {
        // The in-memory timetable is still available offline.
      }
    }
    await calendarTick();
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

  Future<T> _withApi<T>(Future<T> Function(TjracApi api) run) async {
    TjracApi? api;
    try {
      api = _api();
      return await run(api);
    } finally {
      api?.close();
    }
  }

  /// Runs a read-only Zhengfang query with the current session cookies without
  /// exposing the cookie header or interfering with timetable [busy] state.
  Future<T> runPortalQuery<T>(Future<T> Function(TjracApi api) run) async {
    try {
      final result = await _withApi(run);
      if (sessionExpired) {
        sessionExpired = false;
        notifyListeners();
      }
      return result;
    } on ScheduleSessionExpiredException {
      if (!sessionExpired) {
        sessionExpired = true;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    _busyCount++;
    if (_busyCount == 1) notifyListeners();
    try {
      final result = await run();
      sessionExpired = false;
      return result;
    } on ScheduleSessionExpiredException {
      sessionExpired = true;
      rethrow;
    } finally {
      _busyCount = _busyCount > 0 ? _busyCount - 1 : 0;
      notifyListeners();
    }
  }

  Future<void> refreshSchedule({Semester? term}) => _guard(() => _withApi((api) async {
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
    // A background isolate may have started before a local change.
    final meta = CacheMeta(termKey: served.key, termLabel: served.label, allTerms: false, notice: notice, fetchedAt: data.fetchedAt);
    final encoded = jsonEncode({'data': data.toJson(), 'meta': meta.toJson()});
    final saved = await _writeLocal(scheduleCacheKey, encoded);
    if (!saved) throw StateError('课表缓存未保存');
    await prefs.reload();
    slots = parseSlots(prefs.getString(slotsKey));
    _starts.clear();
    if (prefs.getString(scheduleCacheKey) == encoded) {
      scheduleMeta = meta;
      _loadCourses(data);
      _loadedSchedule = encoded;
    } else {
      _readScheduleCache();
    }
    await _publishSchedule();
  }));

  bool _scheduleIsEmpty(Map<String, dynamic> raw) {
    bool empty(Object? value) => value is! List || value.isEmpty;
    return empty(raw['kbList']) && empty(raw['sjkList']);
  }

  Future<void> refreshGrades({Semester? requested, bool allTerms = false}) => _guard(() => _withApi((api) async {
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
    final items = TjracMapper.toGrades(raw);
    final meta = CacheMeta(
      termKey: allTerms ? '' : served.key,
      termLabel: allTerms ? allTermsLabel : served.label,
      allTerms: allTerms,
      notice: notice,
      fetchedAt: now(),
    );
    if (!await _writeLocal(gradeCacheKey, encodeGradeCache(items, meta))) {
      throw StateError('成绩缓存未保存');
    }
    grades = items;
    gradeMeta = meta;
  }));

  Future<void> refreshExams({Semester? term}) => _guard(() => _withApi((api) async {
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
    final items = TjracMapper.toExams(raw);
    final meta = CacheMeta(termKey: served.key, termLabel: served.label, allTerms: false, notice: notice, fetchedAt: now());
    if (!await _writeLocal(examCacheKey, encodeExamCache(items, meta))) {
      throw StateError('考试缓存未保存');
    }
    exams = items;
    examMeta = meta;
    _timedExams = UpcomingExam.parse(items);
  }));

  static bool _isFallbackNotice(CacheMeta? meta) =>
      meta?.notice?.contains('当前学期暂未开放') == true;

  Future<void> refreshAll({bool preserveSelectedTerms = false}) async {
    _busyCount++;
    if (_busyCount == 1) notifyListeners();
    try {
      final scheduleTerm =
          preserveSelectedTerms && !_isFallbackNotice(scheduleMeta)
          ? Semester.fromKey(scheduleMeta?.termKey)
          : null;
      final gradesAllTerms =
          preserveSelectedTerms && gradeMeta?.allTerms == true;
      final gradesTerm =
          preserveSelectedTerms &&
              !gradesAllTerms &&
              !_isFallbackNotice(gradeMeta)
          ? Semester.fromKey(gradeMeta?.termKey)
          : null;
      final examsTerm = preserveSelectedTerms && !_isFallbackNotice(examMeta)
          ? Semester.fromKey(examMeta?.termKey)
          : null;

      Object? sessionError;
      Object? firstError;
      StackTrace? firstStack;

      Future<void> runTask(Future<void> Function() task) async {
        try {
          await task();
        } on ScheduleSessionExpiredException catch (e) {
          sessionError ??= e;
        } catch (e, st) {
          firstError ??= e;
          firstStack ??= st;
        }
      }

      await Future.wait([
        runTask(() => refreshSchedule(term: scheduleTerm)),
        runTask(
          () => refreshGrades(
            requested: gradesTerm,
            allTerms: gradesAllTerms,
          ),
        ),
        runTask(() => refreshExams(term: examsTerm)),
      ]);

      if (sessionError != null) {
        throw sessionError!;
      }
      if (firstError != null) {
        Error.throwWithStackTrace(firstError!, firstStack!);
      }
    } finally {
      _busyCount = _busyCount > 0 ? _busyCount - 1 : 0;
      notifyListeners();
    }
  }

  void acknowledgeExpiry() {
    sessionExpired = false;
    notifyListeners();
  }

  Future<void> clearSavedCredentials({bool clearRememberFlag = false}) async {
    await _credentialStore.clearCredentials(
      clearRememberFlag: clearRememberFlag,
    );
  }

  /// Prepares state before entering the login screen without destroying an
  /// existing session cookie prematurely (cancelling relogin keeps the current
  /// session intact until new cookies are saved).
  ///
  /// When [clearCredentials] is true (explicit account switching), locally
  /// encrypted credentials are cleared immediately to avoid cross-account
  /// autofill.
  Future<void> prepareForRelogin({bool clearCredentials = false}) async {
    if (clearCredentials) {
      unawaited(_credentialStore.clearCredentials());
    }
  }

  Future<void> clearSession({bool clearCache = false}) async {
    await _secure.delete(key: cookieKey);
    unawaited(
      _credentialStore.clearCredentials(clearRememberFlag: clearCache),
    );
    _cookieHeader = null;
    sessionExpired = false;
    if (clearCache) {
      _loadedSchedule = null;
      _book = null;
      schedule = null;
      scheduleMeta = null;
      grades = const [];
      gradeMeta = null;
      exams = const [];
      examMeta = null;
      _starts.clear();
      slots = defaultTimetableSlots;
      timetableBackground = TimetableBackgroundConfig.none;
      ambientBackground = AmbientBackgroundConfig.defaults;
      importedSchedules = const [];
      remindersEnabled = true;
      reminderDays = 7;
      palette = AppPalette.standard;
      themeMode = AppThemeMode.system;
      reduceGlass = false;
      hapticStrength = HapticStrength.medium;
      PaperHaptics.setStrength(hapticStrength);
      await prefs.remove(scheduleCacheKey);
      await prefs.remove(gradeCacheKey);
      _timedExams = const [];
      _closedExams.clear();
      await prefs.remove(examCacheKey);
      await prefs.remove(closedExamsKey);
      await prefs.remove(reminderKey);
      await prefs.remove(slotsKey);
      await prefs.remove(timetableBackgroundKey);
      await prefs.remove(ambientBackgroundKey);
      await prefs.remove(importedSchedulesKey);
      await prefs.remove(paletteKey);
      await prefs.remove(darkModeKey);
      await prefs.remove(themeModeKey);
      await prefs.remove(reduceGlassKey);
      await prefs.remove(hapticStrengthKey);
      for (final key in prefs.getKeys().where((k) => k.startsWith(calibrationPrefix) || k.startsWith(editsPrefix)).toList()) {
        await prefs.remove(key);
      }
      await _publishSchedule();
    }
    notifyListeners();
  }

  CourseBook? _book;
  bool _savingCourses = false;

  CourseBook? get courseBook {
    final term = scheduleMeta?.termKey;
    final data = schedule;
    if (term == null || term.isEmpty || data == null) return null;
    if (_book?.term != term) {
      _book = CourseBook.load(term, data, prefs.get('$editsPrefix$term'));
    }
    return _book;
  }

  void _loadCourses(ScheduleData raw) {
    final term = scheduleMeta!.termKey;
    _book = CourseBook.load(term, raw, prefs.get('$editsPrefix$term'));
    schedule = _withSlots(_book!);
  }

  // SharedPreferences updates its memory cache before a platform write.
  // Publish changes only after success and reload that cache on failure.
  Future<bool> _writeLocal(String key, String? value) async {
    try {
      final saved = value == null
          ? await prefs.remove(key)
          : await prefs.setString(key, value);
      if (saved) return true;
    } catch (_) {
      // The platform can signal failure by exception or by returning false.
    }
    try {
      await prefs.reload();
    } catch (_) {
      // Keep the last successfully rendered timetable.
    }
    return false;
  }

  // Only the local edit key is written here. A concurrent background refresh
  // owns the raw cache and may have changed the set of matching courses.
  Future<bool> saveCourses(CourseBook before, CourseBook after) async {
    if (busy || _savingCourses || before != courseBook ||
        before.term != after.term || before.raw != after.raw) {
      return false;
    }
    final key = '$editsPrefix${before.term}';
    _savingCourses = true;
    try {
      final saved = await _writeLocal(key, after.edits.isEmpty ? null : after.encode());
      if (!saved) return false;
      if (_book == before) {
        _book = after;
        schedule = _withSlots(after);
      }
      try {
        await prefs.reload();
        if (_book != null && _loadedSchedule != prefs.getString(scheduleCacheKey)) {
          _readScheduleCache();
        }
      } catch (_) {
        // Retry the background cache read at next resume.
      }
      await calendarTick();
      return true;
    } finally {
      _savingCourses = false;
    }
  }

  ScheduleData _withSlots(CourseBook book) {
    final data = book.raw;
    return ScheduleData(
      semester: data.semester,
      timeModeId: data.timeModeId,
      weekdays: data.weekdays,
      slots: slots,
      courses: book.project()
          .map((c) => c.copyWith(timeRange: ScheduleSlot.rangeFor(slots, c.sections)))
          .toList(growable: false),
      notes: data.notes,
      fetchedAt: data.fetchedAt,
      currentWeekHint: data.currentWeekHint,
      weekCount: book.maxWeek,
    );
  }

  // Never display an optimistic SharedPreferences write before it succeeds.
  final _starts = <String, DateTime?>{};

  DateTime? get calibratedStart {
    final key = scheduleMeta?.termKey;
    if (key == null || key.isEmpty) return null;
    return _starts.putIfAbsent(key, () =>
        SemesterCalendar.parseStart(prefs.get('$calibrationPrefix$key')));
  }

  SemesterCalendar? get calendar {
    final data = schedule;
    if (data == null) return null;
    final start = calibratedStart;
    if (start == null && data.semester.isEmpty) return null;
    return SemesterCalendar(start ?? SemesterCalendar.defaultStart(data.semester));
  }

  int weekFor(DateTime date) => calendar?.weekAt(date) ?? 1;

  bool inTerm(int week) => week >= 1 && week <= (schedule?.maxWeek ?? 0);

  List<Course>? lessonsOn(DateTime date) {
    final week = weekFor(date);
    if (schedule == null) return null;
    if (!inTerm(week)) return const [];
    return schedule!.coursesFor(week: week, day: date.weekday);
  }

  Future<void> _publishSchedule() => _widgets.publishSchedule(
    schedule, semesterStart: calendar?.start, now: now(),
  );

  Future<void> calendarTick() async {
    notifyListeners();
    if (schedule != null) await _publishSchedule();
  }

  Future<bool> setCurrentWeek(String termKey, int? week) async {
    if (busy || schedule == null || termKey.isEmpty ||
        scheduleMeta?.termKey != termKey || (week != null && !inTerm(week))) {
      return false;
    }
    final key = '$calibrationPrefix$termKey';
    _starts[termKey] = calibratedStart;
    final start = week == null ? null : SemesterCalendar.inferStart(now(), week);
    if (!await _writeLocal(key, start == null ? null : SemesterCalendar.dateKey(start))) {
      return false;
    }
    _starts[termKey] = start;
    await calendarTick();
    return true;
  }

  String timeRangeFor(Course course) => ScheduleSlot.rangeFor(slots, course.sections);

  Future<bool> updateSlot(int section, String start, String end) => _saveSlots([
    for (final s in slots)
      if (s.sections.first == section)
        ScheduleSlot(label: '第$section节', sections: [section], timeRange: '$start-$end')
      else
        s,
  ]);

  Future<bool> resetSlots() => _saveSlots(null);

  Future<bool> _saveSlots(List<ScheduleSlot>? next) async {
    final value = next == null ? null : jsonEncode(next.map((e) => e.toJson()).toList());
    if (!await _writeLocal(slotsKey, value)) return false;
    slots = next ?? defaultTimetableSlots;
    final current = courseBook;
    if (current != null) schedule = _withSlots(current);
    await calendarTick();
    return true;
  }

  void _loadImportedSchedules() {
    importedSchedules = const [];
    final raw = prefs.getString(importedSchedulesKey);
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final list = jsonDecode(raw) as List;
      final parsed = <ImportedSchedule>[];
      for (final item in list) {
        if (item is! Map) continue;
        try {
          parsed.add(
            ImportedSchedule.fromJson(Map<String, dynamic>.from(item)),
          );
        } catch (_) {
          // Skip only damaged imported entries.
        }
      }
      importedSchedules = List<ImportedSchedule>.unmodifiable(parsed);
    } catch (_) {
      importedSchedules = const [];
    }
  }

  Future<bool> setTimetableBackground(TimetableBackgroundConfig config) async {
    final normalized = config.hasImage
        ? config
        : TimetableBackgroundConfig.none;
    final ok = await _writeLocal(
      timetableBackgroundKey,
      normalized.hasImage ? normalized.encode() : null,
    );
    if (!ok) return false;
    timetableBackground = normalized;
    notifyListeners();
    return true;
  }

  Future<bool> clearTimetableBackground() =>
      setTimetableBackground(TimetableBackgroundConfig.none);

  ScheduleTransferPayload? buildExportPayload({
    String label = '',
    bool includeSlots = false,
    ImportedSchedule? imported,
  }) {
    if (imported != null) {
      final trimmed = label.trim();
      return ScheduleTransferCodec.buildPayload(
        schedule: imported.schedule,
        termKey: imported.termKey,
        termLabel: imported.termLabel,
        semesterStart: imported.semesterStart,
        label: trimmed.isEmpty ? imported.label : trimmed,
        includeSlots: includeSlots,
        now: now(),
      );
    }
    final data = schedule;
    if (data == null) return null;
    final term =
        selectedSemester ?? Semester.fromKey(data.semester) ?? defaultSemester;
    return ScheduleTransferCodec.buildPayload(
      schedule: data,
      termKey: scheduleMeta?.termKey.isNotEmpty == true
          ? scheduleMeta!.termKey
          : term.key,
      termLabel: scheduleMeta?.termLabel.isNotEmpty == true
          ? scheduleMeta!.termLabel
          : term.label,
      semesterStart: calibratedStart,
      label: label,
      includeSlots: includeSlots,
      now: now(),
    );
  }

  Future<bool> importScheduleAsCurrent(
    ScheduleTransferPayload payload, {
    bool importSlots = false,
    bool importCalibration = true,
  }) async {
    if (busy || _savingCourses) return false;
    var nextSlots = slots;
    if (importSlots &&
        payload.includeSlots &&
        payload.schedule.slots.length == defaultTimetableSlots.length) {
      final savedSlots = await _writeLocal(
        slotsKey,
        jsonEncode(payload.schedule.slots.map((e) => e.toJson()).toList()),
      );
      if (!savedSlots) return false;
      nextSlots = payload.schedule.slots;
    }

    final fetchedAt = now();
    final importedData = ScheduleData(
      semester: payload.termKey,
      timeModeId: payload.schedule.timeModeId.isNotEmpty
          ? payload.schedule.timeModeId
          : 'imported',
      weekdays: payload.schedule.weekdays.isNotEmpty
          ? payload.schedule.weekdays
          : ScheduleData.weekdayNames,
      slots: nextSlots,
      courses: payload.schedule.courses
          .map(
            (c) => c.copyWith(
              timeRange: ScheduleSlot.rangeFor(nextSlots, c.sections),
            ),
          )
          .toList(growable: false),
      notes: payload.schedule.notes,
      fetchedAt: fetchedAt,
      currentWeekHint: payload.schedule.currentWeekHint,
      weekCount: payload.schedule.maxWeek,
    );
    final meta = CacheMeta(
      termKey: payload.termKey,
      termLabel: payload.termLabel,
      allTerms: false,
      notice: '导入自「${payload.label}」',
      fetchedAt: fetchedAt,
    );
    final encoded = jsonEncode({
      'data': importedData.toJson(),
      'meta': meta.toJson(),
    });
    if (!await _writeLocal(scheduleCacheKey, encoded)) return false;
    // Clear stale local edits on the target term so the imported schedule is clean.
    await _writeLocal('$editsPrefix${payload.termKey}', null);
    if (importCalibration && payload.semesterStart != null) {
      final calSaved = await _writeLocal(
        '$calibrationPrefix${payload.termKey}',
        SemesterCalendar.dateKey(payload.semesterStart!),
      );
      if (calSaved) {
        _starts[payload.termKey] = payload.semesterStart;
      }
    }
    slots = nextSlots;
    scheduleMeta = meta;
    _loadCourses(importedData);
    _loadedSchedule = encoded;
    await calendarTick();
    return true;
  }

  Future<ImportedSchedule?> saveImportedSchedule(
    ScheduleTransferPayload payload, {
    String? customLabel,
  }) async {
    final entry = ImportedSchedule.fromPayload(
      payload,
      customLabel: customLabel,
      importedAt: now(),
    );
    final next = <ImportedSchedule>[
      entry,
      ...importedSchedules.take(19),
    ];
    final saved = await _writeLocal(
      importedSchedulesKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    if (!saved) return null;
    importedSchedules = List<ImportedSchedule>.unmodifiable(next);
    notifyListeners();
    return entry;
  }

  Future<bool> renameImportedSchedule(String id, String newLabel) async {
    final trimmed = newLabel.trim();
    if (trimmed.isEmpty) return false;
    final index = importedSchedules.indexWhere((item) => item.id == id);
    if (index < 0) return false;
    final next = [...importedSchedules];
    next[index] = next[index].copyWith(label: trimmed);
    final saved = await _writeLocal(
      importedSchedulesKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    if (!saved) return false;
    importedSchedules = List<ImportedSchedule>.unmodifiable(next);
    notifyListeners();
    return true;
  }

  Future<bool> deleteImportedSchedule(String id) async {
    final next = importedSchedules.where((item) => item.id != id).toList();
    if (next.length == importedSchedules.length) return false;
    final saved = await _writeLocal(
      importedSchedulesKey,
      next.isEmpty ? null : jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    if (!saved) return false;
    importedSchedules = List<ImportedSchedule>.unmodifiable(next);
    notifyListeners();
    return true;
  }

  Future<void> setPalette(AppPalette value) async {
    palette = value;
    await prefs.setString(paletteKey, value.name);
    notifyListeners();
  }

  Future<void> setThemeMode(AppThemeMode value) async {
    if (themeMode == value) return;
    themeMode = value;
    await prefs.setString(themeModeKey, value.name);
    notifyListeners();
    unawaited(_widgets.refreshWidget());
  }

  Future<void> setDarkMode(bool value) =>
      setThemeMode(value ? AppThemeMode.dark : AppThemeMode.light);

  Future<void> setReduceGlass(bool value) async {
    if (reduceGlass == value) return;
    reduceGlass = value;
    await prefs.setBool(reduceGlassKey, value);
    notifyListeners();
  }

  Future<bool> setAmbientBackground(AmbientBackgroundConfig value) async {
    if (ambientBackground == value) return true;
    final saved = await _writeLocal(ambientBackgroundKey, value.encode());
    if (!saved) return false;
    ambientBackground = value;
    notifyListeners();
    return true;
  }

  Future<void> markOnboardingOverviewSeen() async {
    if (onboardingOverviewSeen) return;
    onboardingOverviewSeen = true;
    await prefs.setBool(onboardingOverviewSeenKey, true);
    notifyListeners();
  }

  Future<void> setHapticStrength(HapticStrength value) async {
    hapticStrength = value;
    PaperHaptics.setStrength(value);
    await prefs.setString(hapticStrengthKey, value.name);
    notifyListeners();
  }

  Future<WidgetPinResult> requestPinSchedule() => _widgets.requestPinSchedule();

  Future<int> getScheduleWidgetCount() => _widgets.getScheduleWidgetCount();

  Future<bool> openAppDetailsSettings() => _widgets.openAppDetailsSettings();

  Future<void> refreshScheduleWidget() async {
    await _publishSchedule();
    await _widgets.refreshScheduleWidget();
  }

  Future<bool> pinSchedule() => _widgets.pinSchedule();
}
