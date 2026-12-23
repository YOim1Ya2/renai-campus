import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_state.dart';
import '../../core/ui/portal_widgets.dart';
import '../exams/exam_screen.dart';
import '../grades/grades_screen.dart';

class CampusScreen extends StatelessWidget {
  const CampusScreen({super.key, required this.state});
  final AppState state;
  static const _channel = MethodChannel('newclass/native');
  static const payCodeUrl = 'pay.xiaofubao.com://school?pageId=payCode';

  Future<void> _openXiaofubao(BuildContext context) async {
    try {
      final result = await _channel.invokeMethod<String>('openXiaofubaoPayCode', {'url': payCodeUrl});
      if (!context.mounted) return;
      if (result == 'not_installed') {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('未安装易校园，请先安装并登录后再使用付款码')));
      } else if (result != 'ok') {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('暂时无法唤起易校园，请稍后重试')));
      }
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('当前设备不支持该入口')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget portalCard({required Key key, required IconData icon, required String title, required String subtitle, required VoidCallback? onTap}) => Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: key,
        enabled: onTap != null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: colors.onPrimaryContainer)),
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(subtitle),
        trailing: onTap == null ? const Chip(label: Text('后续开放')) : const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.paddingOf(context).bottom + 4),
        children: [
          Text('校园', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text('天津仁爱学院 · 常用服务入口', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 20),
          Text('教务查询', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          portalCard(key: const ValueKey('open-grades'), icon: Icons.assessment_outlined, title: '成绩查询', subtitle: state.gradeMeta == null ? '登录教务后查看各学期成绩' : '已缓存 ${state.grades.length} 条 · ${state.gradeMeta!.termLabel}', onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => GradesScreen(state: state)))),
          const SizedBox(height: 8),
          portalCard(key: const ValueKey('open-exams'), icon: Icons.event_note_outlined, title: '考试安排', subtitle: state.examMeta == null ? '查看考试时间、地点与说明' : '已缓存 ${state.exams.length} 条 · ${state.examMeta!.termLabel}', onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ExamScreen(state: state)))),
          const SizedBox(height: 22),
          Text('易校园', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          portalCard(key: const ValueKey('open-xiaofubao-paycode'), icon: Icons.qr_code_2_rounded, title: '付款码', subtitle: '唤起易校园付款码（需已安装并登录）', onTap: () => _openXiaofubao(context)),
          const SizedBox(height: 8),
          portalCard(key: const ValueKey('xiaofubao-water-placeholder'), icon: Icons.water_drop_outlined, title: '用水码', subtitle: '深链参数待后续阶段探明', onTap: null),
          const SizedBox(height: 8),
          portalCard(key: const ValueKey('xiaofubao-electricity-placeholder'), icon: Icons.electric_bolt_outlined, title: '电费', subtitle: '宿舍电费查询待后续阶段接入', onTap: null),
          const SizedBox(height: 24),
          const NoticeBanner(text: '教务查询均为只读：只读取课表、成绩和考试安排，不触发选课、退课、评教或改密。'),
        ],
      ),
    );
  }
}
