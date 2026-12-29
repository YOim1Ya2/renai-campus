import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/ui/actions.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_pull_to_refresh.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../theme/palette.dart';

class AcademicNoticeItem {
  const AcademicNoticeItem({
    required this.id,
    required this.title,
    required this.department,
    required this.date,
    required this.paragraphs,
    required this.attachmentName,
    required this.attachmentSize,
  });

  final String id;
  final String title;
  final String department;
  final String date;
  final List<String> paragraphs;
  final String attachmentName;
  final String attachmentSize;
}

const _previewNotices = <AcademicNoticeItem>[
  AcademicNoticeItem(
    id: 'final-exam-arrangement',
    title: '关于开展 2026-2027 学年第 1 学期期末考试安排核对的通知',
    department: '教务处考务科',
    date: '2026-12-26',
    paragraphs: [
      '各教学单位、全体在校本科生：',
      '本学期公共基础课及专业必修课期末考试日程已初步编排完成，请同学们及时登录教务系统或在本应用「考试安排」页面核对个人考试时间、考场楼栋与座位号。',
      '若存在同一时段两门课程考试冲突、漏排或考场信息异常情况，请于 12 月 31 日 16:00 前联系所在学院教学秘书汇总报教务处考务科处理。',
      '考试当日请务必携带本人有效身份证件及学生证（或校园一卡通），提前 15 分钟到达考场并自觉遵守考场纪律。',
    ],
    attachmentName: '2026-2027学年第一学期期末考试考场分布表.pdf',
    attachmentSize: '428 KB',
  ),
  AcademicNoticeItem(
    id: 'next-term-course-selection',
    title: '关于 2026-2027 学年第 2 学期本科生分阶段选课工作的通知',
    department: '教务处教学运行科',
    date: '2026-12-22',
    paragraphs: [
      '全体在校本科生：',
      '下学期选课工作将分为「预选」、「正选」与「补退选」三个阶段进行。第一阶段预选将于 2027 年 1 月 4 日 10:00 开启，至 1 月 7 日 17:00 结束。',
      '请同学们结合本专业培养方案与已修学分情况提前拟定选课清单；通识选修课每学期原则上限选 2 门，体育选项课须按年级批次在规定时间内完成填报。',
      '选课结束后请务必核实个人课表，未在教务系统完成正式选课手续者不得参加对应课程考核。',
    ],
    attachmentName: '2026-2027学年第2学期本科生选课操作指引.pdf',
    attachmentSize: '312 KB',
  ),
  AcademicNoticeItem(
    id: 'deferred-retake-application',
    title: '关于办理本学期期末缓考申请及下学期重修报名的说明',
    department: '教务处学籍科',
    date: '2026-12-18',
    paragraphs: [
      '因突发疾病、重大不可抗力等特殊原因确无法按时参加期末考试的学生，须在对应科目开考前通过教务系统提交缓考申请，并附二甲及以上医院诊断证明或相关佐证材料，经学院审批后报教务处备案。',
      '未提前办理缓考手续擅自缺考者，该课程成绩按「缺考」记，不予安排补考。',
      '下学期课程重修报名将于新学期第 2 周统一开放，具体跟班重修与单开班安排届时另行通知。',
    ],
    attachmentName: '天津仁爱学院本科生缓考申请审批表.docx',
    attachmentSize: '64 KB',
  ),
  AcademicNoticeItem(
    id: 'cet-exam-notice',
    title: '2026 年下半年全国大学英语四、六级考试（CET）考前温馨提示',
    department: '教务处考务科',
    date: '2026-12-10',
    paragraphs: [
      '本次全国大学英语四、六级考试将于本周末在 1教、2教、6教标准化考场举行。考生请提前通过报名网站打印纸质准考证并核对听力试音频率。',
      '请自备 2B 铅笔、黑色签字笔、橡皮及调频收音机（配足电池）；严禁将手机、智能手表及其他具备收发功能的电子设备带入座位。',
      '听力试音时间为考前一日 14:00–17:00，如遇调频干扰请及时向考务值班室反馈。',
    ],
    attachmentName: 'CET考场楼栋分布及听力调频说明.pdf',
    attachmentSize: '215 KB',
  ),
  AcademicNoticeItem(
    id: 'new-year-holiday-schedule',
    title: '关于 2027 年元旦放假期间教学安排调整的通知',
    department: '教务处',
    date: '2026-12-08',
    paragraphs: [
      '根据学校 2027 年元旦放假安排，1 月 1 日（周五）至 1 月 3 日（周日）放假调休，共 3 天。',
      '放假期间原安排的全校本科生课程（含实验实训环节）一律停课，不再统一安排补课；确需调整进度的课程，请任课教师通过教务系统履行调课手续并提前通知班级学生。',
      '1 月 4 日（周一）起正常按原课表行课。',
    ],
    attachmentName: '2027年元旦放假教学调整一览表.pdf',
    attachmentSize: '126 KB',
  ),
  AcademicNoticeItem(
    id: 'graduation-thesis-midterm',
    title: '关于开展 2027 届本科毕业论文（设计）开题与中期准备的通知',
    department: '教务处实践教学科',
    date: '2026-12-03',
    paragraphs: [
      '2027 届本科毕业生开题报告提交工作已进入收尾阶段，请尚未完成导师审核的同学尽快在毕业设计管理系统中完善开题材料。',
      '各学院应于寒假前完成选题审核与任务书下达，督促学生利用假期推进文献调研与方案设计，为下学期第 6 周中期检查做好准备。',
    ],
    attachmentName: '2027届本科毕业论文格式规范模板.docx',
    attachmentSize: '188 KB',
  ),
  AcademicNoticeItem(
    id: 'major-transfer-minor',
    title: '关于 2026 级本科生转专业及辅修专业预报名工作的预告',
    department: '教务处学籍科',
    date: '2026-11-28',
    paragraphs: [
      '为充分尊重学生专业志趣与个性化发展需求，学校拟于 2026-2027 学年第 2 学期初启动 2026 级本科生转专业及跨学院辅修专业报名工作。',
      '有意向的同学可提前查阅《本科生转专业实施办法》，重点关注目标专业对先修课程、平均学分绩点及考核方式的具体要求。',
    ],
    attachmentName: '天津仁爱学院本科生转专业计划名额汇总（参考）.pdf',
    attachmentSize: '304 KB',
  ),
];

class AcademicNoticesScreen extends StatelessWidget {
  const AcademicNoticesScreen({super.key});

  Future<void> _handleRefresh(BuildContext context) async {
    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (context.mounted) {
      showMessage(context, '当前为本地预览数据，待接入教务公告接口');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('教务公告')),
      body: SafeArea(
        top: false,
        bottom: false,
        child: WarmScrollEdgeFade(
          topHeight: 14,
          child: WarmPullToRefresh(
            topOffset: 8,
            onRefresh: () => _handleRefresh(context),
            child: SingleChildScrollView(
              physics: const TautBouncingScrollPhysics.pullToRefresh(),
              padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WarmGroupedCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < _previewNotices.length; i++) ...[
                          if (i > 0)
                            const WarmCardDivider(indent: 16, endIndent: 16),
                          WarmGroupRow(
                            key: ValueKey('campus-notice-${_previewNotices[i].id}'),
                            minHeight: 68,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            title: Text(
                              _previewNotices[i].title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                height: 1.38,
                                color: ink,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                '${_previewNotices[i].department} · ${_previewNotices[i].date}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                  color: muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            trailing: const WarmChevron(),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => AcademicNoticeDetailScreen(
                                  notice: _previewNotices[i],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '当前为本地预览数据，待接入教务公告接口',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AcademicNoticeDetailScreen extends StatelessWidget {
  const AcademicNoticeDetailScreen({super.key, required this.notice});

  final AcademicNoticeItem notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('公告正文'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Semantics(
              button: true,
              label: '在浏览器中查看原文',
              child: PaperPressable(
                key: const ValueKey('notice-detail-open-external'),
                weight: PressWeight.light,
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  PaperHaptics.tap();
                  showMessage(context, '当前为本地预览公告，接入教务接口后支持外部打开原文');
                },
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(
                    child: Icon(
                      CupertinoIcons.arrow_up_right,
                      size: 19,
                      color: ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: WarmScrollEdgeFade(
          topHeight: 14,
          child: SingleChildScrollView(
            physics: const TautBouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WarmGroupedCard(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          notice.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            height: 1.38,
                            color: ink,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${notice.department} · ${notice.date}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w400,
                            color: muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Container(
                          height: 0.5,
                          margin: const EdgeInsets.symmetric(vertical: 16),
                          color: warmCardDividerColor(context),
                        ),
                        for (var i = 0; i < notice.paragraphs.length; i++) ...[
                          if (i > 0) const SizedBox(height: 12),
                          Text(
                            notice.paragraphs[i],
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w400,
                              height: 1.65,
                              color: ink,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                WarmGroupedCard(
                  child: WarmGroupRow(
                    key: const ValueKey('notice-detail-attachment'),
                    minHeight: 60,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    leading: WarmIconBadge(
                      icon: CupertinoIcons.doc_text,
                      background: Colors.transparent,
                      foreground: warm
                          ? const Color(0xFF7A5C38)
                          : (dark
                                ? const Color(0xFFDFBA88)
                                : colors.onPrimaryContainer),
                    ),
                    title: Text(
                      notice.attachmentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    subtitle: Text(
                      '附件 · ${notice.attachmentSize}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    trailing: const WarmChevron(),
                    onTap: () => showMessage(
                      context,
                      '本地预览附件暂不支持下载，待接入教务接口',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '当前为本地预览数据，待接入教务公告接口',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
