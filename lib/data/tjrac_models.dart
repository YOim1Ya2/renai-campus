import 'dart:convert';

/// Plain value objects for the two endpoints that have no upstream model.
class GradeRecord {
  const GradeRecord({
    required this.courseCode,
    required this.courseName,
    required this.credit,
    required this.score,
    required this.gpa,
    required this.nature,
    required this.examType,
    required this.teacher,
    this.academicYear = '',
    this.semesterName = '',
  });

  final String courseCode;
  final String courseName;
  final String credit;
  final String score;
  final String gpa;
  final String nature;
  final String examType;
  final String teacher;
  final String academicYear;
  final String semesterName;

  bool get hasTermInfo =>
      academicYear.trim().isNotEmpty || semesterName.trim().isNotEmpty;

  String get termLabel {
    final year = academicYear.trim();
    final sem = semesterName.trim();
    if (year.isEmpty && sem.isEmpty) return '';
    final formattedSem = switch (sem) {
      '1' || '3' => '第 1 学期',
      '2' || '12' => '第 2 学期',
      '3学期' => '第 3 学期',
      _ => sem.isEmpty ? '' : (sem.contains('学期') ? sem : '第 $sem 学期'),
    };
    if (year.isEmpty) return formattedSem;
    if (formattedSem.isEmpty) return '$year 学年';
    return '$year 学年 · $formattedSem';
  }

  /// Descending-friendly sort key: higher academic year and semester sort first.
  int get termSortKey {
    final yearMatch = RegExp(r'(\d{4})').firstMatch(academicYear);
    final year = yearMatch == null ? 0 : (int.tryParse(yearMatch.group(1)!) ?? 0);
    final sem = semesterName.trim();
    final semRank = switch (sem) {
      '1' || '3' || '第一学期' || '第1学期' || '秋' => 1,
      '2' || '12' || '第二学期' || '第2学期' || '春' => 2,
      '16' || '第三学期' || '第3学期' || '夏' => 3,
      _ => int.tryParse(RegExp(r'\d+').firstMatch(sem)?.group(0) ?? '') ?? 0,
    };
    return year * 10 + semRank;
  }

  factory GradeRecord.fromPortal(Map<String, dynamic> json) {
    String text(String key) {
      final value = json[key];
      if (value == null) return '';
      return '$value'.trim();
    }

    final cj = text('cj');
    final bfzcj = text('bfzcj');
    return GradeRecord(
      courseCode: text('kch'),
      courseName: text('kcmc'),
      credit: text('xf'),
      score: cj.isNotEmpty ? cj : bfzcj,
      gpa: text('jd'),
      nature: text('kcxzmc'),
      examType: text('ksxz'),
      teacher: text('jsxm'),
      academicYear: text('xnmmc').isNotEmpty ? text('xnmmc') : text('xnm'),
      semesterName: text('xqmmc').isNotEmpty ? text('xqmmc') : text('xqm'),
    );
  }

  factory GradeRecord.fromJson(Map<String, dynamic> json) => GradeRecord(
    courseCode: '${json['kch'] ?? ''}',
    courseName: '${json['kcmc'] ?? json['courseName'] ?? ''}',
    credit: '${json['xf'] ?? json['credit'] ?? ''}',
    score: '${json['score'] ?? ''}',
    gpa: '${json['jd'] ?? json['gpa'] ?? ''}',
    nature: '${json['kcxzmc'] ?? json['nature'] ?? ''}',
    examType: '${json['ksxz'] ?? json['examType'] ?? ''}',
    teacher: '${json['jsxm'] ?? json['teacher'] ?? ''}',
    academicYear: '${json['xnmmc'] ?? json['academicYear'] ?? ''}',
    semesterName: '${json['xqmmc'] ?? json['semesterName'] ?? ''}',
  );

  Map<String, dynamic> toJson() => {
    'kch': courseCode,
    'kcmc': courseName,
    'xf': credit,
    'score': score,
    'jd': gpa,
    'kcxzmc': nature,
    'ksxz': examType,
    'jsxm': teacher,
    if (academicYear.isNotEmpty) 'xnmmc': academicYear,
    if (semesterName.isNotEmpty) 'xqmmc': semesterName,
  };
}

class ExamRecord {
  const ExamRecord({
    required this.name,
    required this.time,
    required this.courseName,
    required this.room,
    required this.seat,
    this.seatNo = '',
  });

  final String name;
  final String time;
  final String courseName;
  final String room;
  final String seat;
  final String seatNo;

  String get formattedSeatNo {
    final s = seatNo.trim();
    if (s.isEmpty) return '';
    return s.contains('座') ? s : '$s号座';
  }

  String get displayLocation {
    final r = room.trim();
    final s = seat.trim();
    final z = formattedSeatNo;
    final parts = <String>[
      if (r.isNotEmpty) r,
      if (s.isNotEmpty && s != r) s,
      if (z.isNotEmpty && z != s && z != r) z,
    ];
    return parts.join(' · ');
  }

  factory ExamRecord.fromPortal(Map<String, dynamic> json) {
    String text(String key) => json[key] == null ? '' : '${json[key]}'.trim();
    return ExamRecord(
      name: text('ksmc'),
      time: text('kssj'),
      courseName: text('kcmc'),
      room: text('cdmc'),
      seat: text('cdjc'),
      seatNo: text('zwh'),
    );
  }

  factory ExamRecord.fromJson(Map<String, dynamic> json) => ExamRecord(
    name: '${json['ksmc'] ?? json['name'] ?? ''}',
    time: '${json['kssj'] ?? json['time'] ?? ''}',
    courseName: '${json['kcmc'] ?? json['courseName'] ?? ''}',
    room: '${json['cdmc'] ?? json['room'] ?? ''}',
    seat: '${json['cdjc'] ?? json['seat'] ?? ''}',
    seatNo: '${json['zwh'] ?? json['seatNo'] ?? ''}',
  );

  Map<String, dynamic> toJson() => {
    'ksmc': name,
    'kssj': time,
    'kcmc': courseName,
    'cdmc': room,
    'cdjc': seat,
    if (seatNo.isNotEmpty) 'zwh': seatNo,
  };
}

class CacheMeta {
  const CacheMeta({
    required this.termKey,
    required this.termLabel,
    required this.allTerms,
    required this.notice,
    required this.fetchedAt,
  });

  final String termKey;
  final String termLabel;
  final bool allTerms;
  final String? notice;
  final DateTime fetchedAt;

  Map<String, dynamic> toJson() => {
    'termKey': termKey,
    'termLabel': termLabel,
    'allTerms': allTerms,
    if (notice != null) 'notice': notice,
    'fetchedAt': fetchedAt.toIso8601String(),
  };

  factory CacheMeta.fromJson(Map<String, dynamic> json) => CacheMeta(
    termKey: '${json['termKey'] ?? ''}',
    termLabel: '${json['termLabel'] ?? ''}',
    allTerms: json['allTerms'] == true,
    notice: json['notice'] is String ? json['notice'] as String : null,
    fetchedAt: DateTime.tryParse('${json['fetchedAt'] ?? ''}') ?? DateTime.now(),
  );
}

const String allTermsLabel = '全部学期';

String gradeCacheKey = 'tjrac.grades.v1';
String examCacheKey = 'tjrac.exams.v1';

String encodeGradeCache(List<GradeRecord> items, CacheMeta meta) =>
    jsonEncode({'items': items.map((e) => e.toJson()).toList(), 'meta': meta.toJson()});

String encodeExamCache(List<ExamRecord> items, CacheMeta meta) =>
    jsonEncode({'items': items.map((e) => e.toJson()).toList(), 'meta': meta.toJson()});
