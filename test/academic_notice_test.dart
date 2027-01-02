import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:renai_campus/data/academic_notice_api.dart';
import 'package:renai_campus/data/academic_notice_models.dart';

const _sampleListHtml = '''
<ul>
  <li>
    <a href="info/1021/6809.htm" target="_blank" title="【喜报】我校4门课程入选天津市人工智能示范课">【喜报】我校4门课程入选天津市人工智能示范课</a>
    2026-12-29
  </li>
  <li>
    <a href="info/1021/6599.htm" target="_blank" title="我校召开重大事故隐患排查部署会">我校召开重大事故隐患排查部署会</a>
    2026-09-03
  </li>
  <li>
    <a href="info/1021/6619.htm" target="_blank" title="新学期实验室安全督导检查">新学期实验室安全督导检查</a>
    2026-09-01
  </li>
</ul>
<div class="pb_sys_common">
  <span class="p_t">共99条</span>
  <span class="p_pages">
    <span class="p_no_d">1</span>
    <span class="p_no"><a href="xykx/6.htm">2</a></span>
    <span class="p_next p_fun"><a href="xykx/6.htm">下页</a></span>
  </span>
</div>
''';

const _sampleDetailHtml = '''
<form name="_newscontent_fromname">
<div class="conth1">【喜报】我校4门课程入选天津市人工智能示范课</div>
<div class="conthsj">日期： 2026-12-29  &nbsp; &nbsp; &nbsp;信息来源：
       &nbsp; &nbsp; &nbsp;点击数:<script>_showDynClicks("wbnews", 2007550362, 6799)</script><span id="dynclicks_wbnews_6799_774">12</span></div>
<div id="vsb_content" class="concon article-p"><div class="v_news_content">
<p style="text-indent:43px"><span style="font-size:21px">近日，天津市教委印发通知，我校&ldquo;人工智能<span lang="EN-US">+</span>&rdquo;4门课程入选。</span></p>
<p style="text-align:center"><span lang="EN-US"><img width="283" height="404" src="/__local/7/4B/33/688E7E605A72CF09B753A7820AE_0A483239_4029.jpg" class="img_vsb_content"></span></p>
<p style="text-align:center"><img src="/__local/4/B9/CB/96283451346713D4EEF9049D6AC_B9EFB3A1_35D4.jpg" alt="课程名单"></p>
<p>学校将以此为契机，持续扩面推进示范课建设。</p>
<p><br></p>
</div></div>
</form>
''';

void main() {
  test('parses VSB list HTML, preserves order, and resolves pagination', () {
    final page = AcademicNoticeApi.parseListHtml(
      _sampleListHtml,
      pageUrl: AcademicNoticeApi.defaultListUrl,
      fetchedAt: DateTime(2026, 12, 29),
    );
    expect(page.totalCount, 99);
    expect(page.nextPageUrl, 'https://www.tjrac.edu.cn/jwc/xykx/6.htm');
    expect(page.items, hasLength(3));
    expect(page.items[0].id, '1021-6809');
    expect(page.items[0].date, '2026-12-29');
    expect(page.items[0].department, '教务处');
    expect(
      page.items[0].detailUrl,
      'https://www.tjrac.edu.cn/jwc/info/1021/6809.htm',
    );
    // Preserves non-monotonic server order (6599 before 6619).
    expect(page.items[1].id, '1021-6599');
    expect(page.items[2].id, '1021-6619');
  });

  test('resolves ../info links on nested pagination pages', () {
    final html = '''
    <ul><li><a href="../info/1021/5500.htm" title="旧快讯">旧快讯</a>2026-01-15</li></ul>
    <span class="p_next p_fun"><a href="5.htm">下页</a></span>
    ''';
    final page = AcademicNoticeApi.parseListHtml(
      html,
      pageUrl: 'https://www.tjrac.edu.cn/jwc/xykx/6.htm',
    );
    expect(
      page.items.single.detailUrl,
      'https://www.tjrac.edu.cn/jwc/info/1021/5500.htm',
    );
    expect(page.nextPageUrl, 'https://www.tjrac.edu.cn/jwc/xykx/5.htm');
  });

  test('parses detail HTML into ordered text and inline image blocks', () {
    const summary = AcademicNoticeSummary(
      id: '1021-6809',
      title: '旧标题',
      department: '教务处',
      date: '2026-12-29',
      detailUrl: 'https://www.tjrac.edu.cn/jwc/info/1021/6809.htm',
    );
    final detail = AcademicNoticeApi.parseDetailHtml(
      _sampleDetailHtml,
      summary: summary,
    );
    expect(detail.summary.title, '【喜报】我校4门课程入选天津市人工智能示范课');
    expect(detail.summary.department, '教务处');
    expect(detail.blocks, hasLength(4));
    expect(detail.blocks[0], isA<AcademicNoticeTextBlock>());
    expect(
      (detail.blocks[0] as AcademicNoticeTextBlock).text,
      '近日，天津市教委印发通知，我校“人工智能+”4门课程入选。',
    );
    expect(detail.blocks[1], isA<AcademicNoticeImageBlock>());
    expect(
      (detail.blocks[1] as AcademicNoticeImageBlock).url,
      'https://www.tjrac.edu.cn/__local/7/4B/33/688E7E605A72CF09B753A7820AE_0A483239_4029.jpg',
    );
    expect(detail.blocks[2], isA<AcademicNoticeImageBlock>());
    expect(
      (detail.blocks[2] as AcademicNoticeImageBlock).alt,
      '课程名单',
    );
    expect(detail.blocks[3], isA<AcademicNoticeTextBlock>());
    expect(detail.attachments, isEmpty);
  });

  test('refuses sending requests to non-official hosts', () async {
    final api = AcademicNoticeApi(
      client: MockClient((_) async => http.Response('nope', 200)),
    );
    await expectLater(
      api.fetchList(pageUrl: 'http://jwgl.tjrac.edu.cn/jwc/xykx.htm'),
      throwsA(isA<AcademicNoticeException>()),
    );
    await expectLater(
      api.fetchList(pageUrl: 'https://example.com/jwc/xykx.htm'),
      throwsA(isA<AcademicNoticeException>()),
    );
  });

  test('preserves tables, lists, headings, nested divs, safe entities, and scoped attachments', () {
    const html = '''
    <header><a href="/nav/guide.pdf">导航无关附件</a></header>
    <form name="_newscontent_fromname">
      <div class="conth1">期末调课与考试安排</div>
      <div id="vsb_content"><div class="v_news_content">
        <h2>一、调课说明</h2>
        <div><p>请各位同学注意以下调整（合法实体&#65;与越界实体&#99999999;、&#xD800;）。</p></div>
        <table>
          <tr><th>课程</th><th>时间</th><th>地点</th></tr>
          <tr><td>高等数学</td><td>第16周周一</td><td>一教101</td></tr>
        </table>
        <ul>
          <li>携带学生证</li>
          <li>提前15分钟入场</li>
        </ul>
        <ol>
          <li>确认考场</li>
          <li>按座就座</li>
        </ol>
        <p>教务处</p>
      </div></div>
      <ul>
        <li><a href="/system/_content/download.jsp?urltype=news.DownloadAttachUrl&id=1">考试安排表.xlsx</a></li>
        <li><a href="javascript:download('bad.pdf')">恶意脚本附件.pdf</a></li>
      </ul>
    </form>
    ''';
    const summary = AcademicNoticeSummary(
      id: '1021-9001',
      title: '期末调课与考试安排',
      department: '教务处',
      date: '2026-12-30',
      detailUrl: 'https://www.tjrac.edu.cn/jwc/info/1021/9001.htm',
    );
    final detail = AcademicNoticeApi.parseDetailHtml(html, summary: summary);
    final texts = detail.blocks
        .whereType<AcademicNoticeTextBlock>()
        .map((b) => b.text)
        .toList();

    expect(texts, contains('一、调课说明'));
    expect(
      texts.any((t) => t.contains('合法实体A') && t.contains('&#99999999;')),
      isTrue,
    );
    expect(
      texts.any(
        (t) =>
            t.contains('课程 | 时间 | 地点') &&
            t.contains('高等数学 | 第16周周一 | 一教101'),
      ),
      isTrue,
    );
    expect(
      texts.any((t) => t.contains('• 携带学生证') && t.contains('• 提前15分钟入场')),
      isTrue,
    );
    expect(
      texts.any((t) => t.contains('1. 确认考场') && t.contains('2. 按座就座')),
      isTrue,
    );
    expect(texts, contains('教务处'));

    expect(detail.attachments, hasLength(1));
    expect(detail.attachments.single.name, '考试安排表.xlsx');
    expect(
      detail.attachments.single.url,
      startsWith('https://www.tjrac.edu.cn/'),
    );
  });
}
