sealed class AcademicNoticeBlock {
  const AcademicNoticeBlock();
}

class AcademicNoticeTextBlock extends AcademicNoticeBlock {
  const AcademicNoticeTextBlock(this.text);

  final String text;
}

class AcademicNoticeImageBlock extends AcademicNoticeBlock {
  const AcademicNoticeImageBlock({required this.url, this.alt = ''});

  final String url;
  final String alt;
}

class AcademicNoticeAttachment {
  const AcademicNoticeAttachment({
    required this.name,
    required this.url,
    this.sizeLabel = '',
  });

  final String name;
  final String url;
  final String sizeLabel;
}

class AcademicNoticeSummary {
  const AcademicNoticeSummary({
    required this.id,
    required this.title,
    required this.department,
    required this.date,
    required this.detailUrl,
  });

  final String id;
  final String title;
  final String department;
  final String date;
  final String detailUrl;
}

class AcademicNoticeListPage {
  const AcademicNoticeListPage({
    required this.items,
    required this.fetchedAt,
    this.nextPageUrl,
    this.totalCount,
  });

  final List<AcademicNoticeSummary> items;
  final String? nextPageUrl;
  final int? totalCount;
  final DateTime fetchedAt;
}

class AcademicNoticeDetail {
  const AcademicNoticeDetail({
    required this.summary,
    required this.blocks,
    this.attachments = const [],
  });

  final AcademicNoticeSummary summary;
  final List<AcademicNoticeBlock> blocks;
  final List<AcademicNoticeAttachment> attachments;

  List<String> get paragraphs => blocks
      .whereType<AcademicNoticeTextBlock>()
      .map((b) => b.text)
      .toList(growable: false);

  List<String> get imageUrls => blocks
      .whereType<AcademicNoticeImageBlock>()
      .map((b) => b.url)
      .toList(growable: false);
}
