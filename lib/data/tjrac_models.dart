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
  });

  final String courseCode;
  final String courseName;
  final String credit;
  final String score;
  final String gpa;
  final String nature;
  final String examType;
  final String teacher;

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
  };
}

class ExamRecord {
  const ExamRecord({
    required this.name,
    required this.time,
    required this.courseName,
    required this.room,
    required this.seat,
  });

  final String name;
  final String time;
  final String courseName;
  final String room;
  final String seat;

  factory ExamRecord.fromPortal(Map<String, dynamic> json) {
    String text(String key) => json[key] == null ? '' : '${json[key]}'.trim();
    return ExamRecord(
      name: text('ksmc'),
      time: text('kssj'),
      courseName: text('kcmc'),
      room: text('cdmc'),
      seat: text('cdjc'),
    );
  }

  factory ExamRecord.fromJson(Map<String, dynamic> json) => ExamRecord(
    name: '${json['ksmc'] ?? json['name'] ?? ''}',
    time: '${json['kssj'] ?? json['time'] ?? ''}',
    courseName: '${json['kcmc'] ?? json['courseName'] ?? ''}',
    room: '${json['cdmc'] ?? json['room'] ?? ''}',
    seat: '${json['cdjc'] ?? json['seat'] ?? ''}',
  );

  Map<String, dynamic> toJson() => {
    'ksmc': name,
    'kssj': time,
    'kcmc': courseName,
    'cdmc': room,
    'cdjc': seat,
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
