/// Semester encoding used by the TJC RAC Zhengfang portal.
///
/// The portal uses xnm=2026 for 2026-2027, xqm=3 for term 1 and xqm=12 for term 2.
class Semester {
  const Semester(this.xnm, this.xqm);

  final int xnm;
  final int xqm;

  bool get isFirst => xqm == 3;
  bool get isSecond => xqm == 12;
  String get key => '$xnm-${xnm + 1}-${isFirst ? 1 : 2}';
  String get label => '$xnm-${xnm + 1} 学年 · ${isFirst ? '第1学期' : '第2学期'}';
  int get sortKey => xnm * 10 + xqm;

  static Semester fromDate(DateTime date) {
    if (date.month >= 9) return Semester(date.year, 3);
    if (date.month == 1) return Semester(date.year - 1, 3);
    return Semester(date.year - 1, 12);
  }

  Semester get previous {
    if (isFirst) return Semester(xnm - 1, 12);
    return Semester(xnm, 3);
  }

  Semester get next {
    if (isFirst) return Semester(xnm, 12);
    return Semester(xnm + 1, 3);
  }

  static List<Semester> choices(DateTime now) {
    final current = fromDate(now);
    final result = <Semester>[];
    var cursor = current.next;
    for (var i = 0; i < 5; i++) {
      result.add(cursor);
      cursor = cursor.next;
    }
    cursor = current;
    for (var i = 0; i < 7; i++) {
      result.add(cursor);
      cursor = cursor.previous;
    }
    result.sort((a, b) => b.sortKey.compareTo(a.sortKey));
    return result;
  }

  static Semester? fromKey(String? key) {
    final match = RegExp(r'^(\d{4})-(\d{4})-([12])$').firstMatch(key ?? '');
    if (match == null) return null;
    final xnm = int.parse(match.group(1)!);
    return Semester(xnm, match.group(3) == '1' ? 3 : 12);
  }

  @override
  bool operator ==(Object other) =>
      other is Semester && other.xnm == xnm && other.xqm == xqm;

  @override
  int get hashCode => Object.hash(xnm, xqm);

  @override
  String toString() => key;
}
