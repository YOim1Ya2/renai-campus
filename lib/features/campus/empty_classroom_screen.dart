import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_pull_to_refresh.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../core/ui/warm_segmented_control.dart';
import '../../data/cookie_session.dart';
import '../../data/empty_classroom_api.dart';
import '../../data/empty_classroom_models.dart';
import '../../data/tjrac_api.dart';
import '../../theme/palette.dart';

class _PreviewClassroom {
  const _PreviewClassroom({
    required this.building,
    required this.floor,
    required this.roomNumber,
    required this.todayPeriods,
    required this.tomorrowPeriods,
  });

  final String building;
  final int floor;
  final String roomNumber;
  final Set<String> todayPeriods;
  final Set<String> tomorrowPeriods;

  bool isFree({required int dayOffset, required String period}) {
    final periods = dayOffset == 0 ? todayPeriods : tomorrowPeriods;
    return periods.contains(period);
  }
}

const _buildings = <String>['全部', '1教', '2教', '3教', '4教', '5教', '6教'];
const _periods = ClassroomPeriod.filterLabels;
const _tomorrowPeriods = <String>['1-2节', '3-4节', '5-6节', '7-8节', '晚间'];
const _weekdayLabels = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

const _previewClassrooms = <_PreviewClassroom>[
  // 1教
  _PreviewClassroom(
    building: '1教',
    floor: 1,
    roomNumber: '102',
    todayPeriods: {'现在空闲', '1-2节', '5-6节', '晚间'},
    tomorrowPeriods: {'现在空闲', '3-4节', '7-8节', '晚间'},
  ),
  _PreviewClassroom(
    building: '1教',
    floor: 1,
    roomNumber: '104',
    todayPeriods: {'现在空闲', '3-4节', '5-6节', '7-8节'},
    tomorrowPeriods: {'1-2节', '5-6节', '晚间'},
  ),
  _PreviewClassroom(
    building: '1教',
    floor: 1,
    roomNumber: '108',
    todayPeriods: {'1-2节', '7-8节', '晚间'},
    tomorrowPeriods: {'现在空闲', '1-2节', '3-4节'},
  ),
  _PreviewClassroom(
    building: '1教',
    floor: 2,
    roomNumber: '203',
    todayPeriods: {'现在空闲', '1-2节', '3-4节', '晚间'},
    tomorrowPeriods: {'现在空闲', '5-6节', '7-8节'},
  ),
  _PreviewClassroom(
    building: '1教',
    floor: 2,
    roomNumber: '205',
    todayPeriods: {'现在空闲', '5-6节', '7-8节'},
    tomorrowPeriods: {'1-2节', '3-4节', '晚间'},
  ),
  _PreviewClassroom(
    building: '1教',
    floor: 3,
    roomNumber: '301',
    todayPeriods: {'3-4节', '7-8节', '晚间'},
    tomorrowPeriods: {'现在空闲', '3-4节', '5-6节', '晚间'},
  ),

  // 2教
  _PreviewClassroom(
    building: '2教',
    floor: 1,
    roomNumber: '105',
    todayPeriods: {'现在空闲', '1-2节', '5-6节'},
    tomorrowPeriods: {'1-2节', '7-8节', '晚间'},
  ),
  _PreviewClassroom(
    building: '2教',
    floor: 2,
    roomNumber: '201',
    todayPeriods: {'现在空闲', '3-4节', '7-8节', '晚间'},
    tomorrowPeriods: {'现在空闲', '1-2节', '5-6节'},
  ),
  _PreviewClassroom(
    building: '2教',
    floor: 2,
    roomNumber: '204',
    todayPeriods: {'现在空闲', '1-2节', '7-8节'},
    tomorrowPeriods: {'现在空闲', '3-4节', '晚间'},
  ),
  _PreviewClassroom(
    building: '2教',
    floor: 3,
    roomNumber: '306',
    todayPeriods: {'5-6节', '晚间'},
    tomorrowPeriods: {'3-4节', '5-6节', '7-8节'},
  ),

  // 3教
  _PreviewClassroom(
    building: '3教',
    floor: 1,
    roomNumber: '101',
    todayPeriods: {'现在空闲', '3-4节', '5-6节'},
    tomorrowPeriods: {'现在空闲', '1-2节', '3-4节', '晚间'},
  ),
  _PreviewClassroom(
    building: '3教',
    floor: 2,
    roomNumber: '208',
    todayPeriods: {'现在空闲', '1-2节', '7-8节', '晚间'},
    tomorrowPeriods: {'5-6节', '7-8节'},
  ),
  _PreviewClassroom(
    building: '3教',
    floor: 3,
    roomNumber: '302',
    todayPeriods: {'3-4节', '5-6节', '晚间'},
    tomorrowPeriods: {'现在空闲', '1-2节', '7-8节'},
  ),

  // 4教
  _PreviewClassroom(
    building: '4教',
    floor: 2,
    roomNumber: '202',
    todayPeriods: {'现在空闲', '1-2节', '3-4节'},
    tomorrowPeriods: {'现在空闲', '5-6节', '晚间'},
  ),
  _PreviewClassroom(
    building: '4教',
    floor: 2,
    roomNumber: '206',
    todayPeriods: {'现在空闲', '5-6节', '7-8节', '晚间'},
    tomorrowPeriods: {'1-2节', '3-4节', '7-8节'},
  ),
  _PreviewClassroom(
    building: '4教',
    floor: 3,
    roomNumber: '304',
    todayPeriods: {'1-2节', '7-8节'},
    tomorrowPeriods: {'现在空闲', '3-4节', '5-6节'},
  ),

  // 5教（特意留空今日「晚间」以便体验空态）
  _PreviewClassroom(
    building: '5教',
    floor: 1,
    roomNumber: '106',
    todayPeriods: {'现在空闲', '1-2节', '5-6节'},
    tomorrowPeriods: {'现在空闲', '3-4节', '7-8节'},
  ),
  _PreviewClassroom(
    building: '5教',
    floor: 2,
    roomNumber: '209',
    todayPeriods: {'3-4节', '7-8节'},
    tomorrowPeriods: {'1-2节', '5-6节', '晚间'},
  ),
  _PreviewClassroom(
    building: '5教',
    floor: 3,
    roomNumber: '305',
    todayPeriods: {'现在空闲', '3-4节', '5-6节'},
    tomorrowPeriods: {'现在空闲', '1-2节', '晚间'},
  ),

  // 6教
  _PreviewClassroom(
    building: '6教',
    floor: 2,
    roomNumber: '204',
    todayPeriods: {'现在空闲', '1-2节', '3-4节', '晚间'},
    tomorrowPeriods: {'现在空闲', '5-6节', '7-8节'},
  ),
  _PreviewClassroom(
    building: '6教',
    floor: 4,
    roomNumber: '408',
    todayPeriods: {'现在空闲', '3-4节', '5-6节', '晚间'},
    tomorrowPeriods: {'1-2节', '3-4节', '7-8节', '晚间'},
  ),
  _PreviewClassroom(
    building: '6教',
    floor: 4,
    roomNumber: '410',
    todayPeriods: {'现在空闲', '1-2节', '7-8节', '晚间'},
    tomorrowPeriods: {'现在空闲', '1-2节', '5-6节'},
  ),
  _PreviewClassroom(
    building: '6教',
    floor: 4,
    roomNumber: '412',
    todayPeriods: {'现在空闲', '5-6节', '7-8节'},
    tomorrowPeriods: {'现在空闲', '3-4节', '晚间'},
  ),
];

typedef EmptyClassroomApiBuilder =
    EmptyClassroomApi Function(CookieSession session);

class EmptyClassroomScreen extends StatefulWidget {
  const EmptyClassroomScreen({
    super.key,
    this.state,
    this.apiBuilder,
  });

  /// When null, displays local preview data (kept for standalone UI tests).
  final AppState? state;
  final EmptyClassroomApiBuilder? apiBuilder;

  @override
  State<EmptyClassroomScreen> createState() => _EmptyClassroomScreenState();
}

class _EmptyClassroomScreenState extends State<EmptyClassroomScreen> {
  int _dayOffset = 0; // 0 = 今天, 1 = 明天
  String _selectedBuilding = '全部';
  String _selectedPeriod = '现在空闲';
  int? _manualWeek; // Manual override when user picks a week or outside term

  int _requestSeq = 0;
  bool _loading = false;
  bool _needsLogin = false;
  String? _error;
  String? _infoNotice;
  EmptyClassroomResult? _liveResult;

  bool get _isLive => widget.state != null;

  List<String> get _availablePeriods =>
      _dayOffset == 0 ? _periods : _tomorrowPeriods;

  int _maxSelectableWeek(AppState state) {
    final maxW = state.schedule?.maxWeek ?? 20;
    return maxW < 20 ? 20 : maxW.clamp(20, 30);
  }

  @override
  void initState() {
    super.initState();
    if (_isLive) {
      _loadLive();
    }
  }

  Future<void> _loadLive() async {
    final state = widget.state;
    if (state == null) return;
    final seq = ++_requestSeq;

    if (!state.hasSession) {
      if (mounted) {
        setState(() {
          _loading = false;
          _needsLogin = true;
          _error = null;
          _infoNotice = null;
          _liveResult = null;
        });
      }
      return;
    }

    final now = state.now();
    var effectiveDayOffset = _dayOffset;
    var effectivePeriodLabel = _selectedPeriod;
    String? notice;

    if (effectiveDayOffset == 1 && effectivePeriodLabel == '现在空闲') {
      effectivePeriodLabel = '1-2节';
      _selectedPeriod = '1-2节';
    }

    var resolved = resolveClassroomPeriod(
      ClassroomPeriod.fromLabel(effectivePeriodLabel),
      slots: state.slots,
      at: now,
    );
    if (effectiveDayOffset == 0 &&
        effectivePeriodLabel == '现在空闲' &&
        resolved.afterLastSlot) {
      effectiveDayOffset = 1;
      effectivePeriodLabel = '1-2节';
      _dayOffset = 1;
      _selectedPeriod = '1-2节';
      resolved = resolveClassroomPeriod(
        ClassroomPeriod.p12,
        slots: state.slots,
        at: now,
      );
      notice = '今日课程已结束，已为你切换至明日 1-2 节';
    }

    final targetDate = DateTime(
      now.year,
      now.month,
      now.day + effectiveDayOffset,
    );
    final rawWeek = state.weekFor(targetDate);
    final maxWeek = _maxSelectableWeek(state);
    final int week;
    if (_manualWeek != null) {
      week = _manualWeek!.clamp(1, maxWeek);
    } else if (rawWeek < 1 || rawWeek > 30) {
      week = 1;
      notice ??= '当前非教学周，已默认查询第 1 周，可点击周次切换';
    } else {
      week = rawWeek;
    }
    final weekday = targetDate.weekday;
    final term = state.selectedSemester ?? state.defaultSemester;

    if (mounted) {
      setState(() {
        _loading = true;
        _needsLogin = false;
        _error = null;
        _infoNotice = notice;
      });
    }

    try {
      // Query all teaching buildings (buildingCode: '') once per (week, day,
      // period) so switching buildings filters locally without redundant calls.
      final items = await state.runPortalQuery((api) {
        final roomApi =
            widget.apiBuilder?.call(api.session) ??
            EmptyClassroomApi(session: api.session, clock: state.now);
        return roomApi.fetchFreeRooms(
          EmptyClassroomQuery(
            term: term,
            week: week,
            weekday: weekday,
            sections: resolved.sections,
            buildingCode: '',
          ),
        );
      });
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _needsLogin = false;
        _error = null;
        _infoNotice = notice;
        _liveResult = EmptyClassroomResult(
          items: items,
          week: week,
          weekday: weekday,
          effectivePeriodLabel: resolved.periodLabel,
          fetchedAt: state.now(),
        );
      });
    } on ScheduleSessionExpiredException {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _needsLogin = true;
        _error = null;
        _liveResult = null;
      });
    } on ScheduleException catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _error = '查询空教室失败，请稍后重试';
      });
    }
  }

  Future<void> _goToLogin() async {
    final state = widget.state;
    if (state == null) return;
    final ok = await openPortalLogin(context, state, showBack: true);
    if (ok && mounted) {
      await _loadLive();
    }
  }

  Future<void> _pickWeek() async {
    final state = widget.state;
    if (state == null) return;
    final maxWeek = _maxSelectableWeek(state);
    final now = state.now();
    final targetDate = DateTime(now.year, now.month, now.day + _dayOffset);
    final autoWeek = state.weekFor(targetDate);
    final currentWeek = (_manualWeek ?? autoWeek).clamp(1, maxWeek);

    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '选择查询周次',
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var w = 1; w <= maxWeek; w++)
                      ChoiceChip(
                        key: ValueKey('empty-room-week-$w'),
                        label: Text('第$w周'),
                        selected: w == currentWeek,
                        selectedColor: colors.primaryContainer,
                        onSelected: (_) => Navigator.pop(sheetContext, w),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || picked == null) return;
    setState(() => _manualWeek = picked);
    await _loadLive();
  }

  void _onFilterChanged({int? dayOffset, String? building, String? period}) {
    final onlyBuildingChanged =
        dayOffset == null && period == null && building != null;
    setState(() {
      if (dayOffset != null) {
        _dayOffset = dayOffset;
        if (_dayOffset == 1 && _selectedPeriod == '现在空闲') {
          _selectedPeriod = '1-2节';
        }
      }
      if (building != null) _selectedBuilding = building;
      if (period != null) _selectedPeriod = period;
    });
    if (_isLive) {
      // If we already have the full-campus live result for this (week, day,
      // period), switching teaching building filters locally without a network
      // round-trip.
      if (onlyBuildingChanged && _liveResult != null && _error == null) {
        return;
      }
      _loadLive();
    }
  }

  Map<String, Map<int, List<EmptyClassroomItem>>> _filteredPreviewGroups() {
    final grouped = <String, Map<int, List<EmptyClassroomItem>>>{};
    for (final room in _previewClassrooms) {
      if (_selectedBuilding != '全部' && room.building != _selectedBuilding) {
        continue;
      }
      if (!room.isFree(dayOffset: _dayOffset, period: _selectedPeriod)) {
        continue;
      }
      final b = ClassroomBuilding.fromLabel(room.building);
      grouped
          .putIfAbsent(room.building, () => <int, List<EmptyClassroomItem>>{})
          .putIfAbsent(room.floor, () => <EmptyClassroomItem>[])
          .add(
            EmptyClassroomItem(
              id: '${b.code}-${room.roomNumber}',
              code: room.roomNumber,
              rawName: '${room.building}${room.roomNumber}',
              buildingCode: b.code,
              buildingLabel: room.building,
              floor: room.floor,
              roomNumber: room.roomNumber,
            ),
          );
    }
    return grouped;
  }

  Map<String, Map<int, List<EmptyClassroomItem>>> _filteredLiveGroups() {
    final result = _liveResult;
    if (result == null) return const {};
    final grouped = result.groupByBuildingAndFloor();
    if (_selectedBuilding == '全部') return grouped;
    final selected = grouped[_selectedBuilding];
    if (selected == null) return const {};
    return {_selectedBuilding: selected};
  }

  void _showRoomDetail(EmptyClassroomItem room) {
    final seatsText = room.seats != null && room.seats! > 0
        ? '${room.seats} 座'
        : '座位数未知';
    final categoryText = room.category.trim().isNotEmpty
        ? room.category.trim()
        : '教学教室';
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${room.buildingName.isNotEmpty ? room.buildingName : room.buildingLabel} ${room.roomNumber}',
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${room.floor} 楼 · $seatsText · $categoryText',
                style: Theme.of(sheetContext).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _headerSummary() {
    final dayLabel = _dayOffset == 0 ? '今天' : '明天';
    final live = _liveResult;
    if (!_isLive || live == null) {
      return '$dayLabel · $_selectedPeriod';
    }
    final weekday = _weekdayLabels[(live.weekday - 1).clamp(0, 6)];
    final periodText = _selectedPeriod == '现在空闲'
        ? '现在空闲（${live.effectivePeriodLabel}）'
        : _selectedPeriod == '晚间'
        ? '晚间（9-12节）'
        : _selectedPeriod;
    return '$dayLabel · $periodText · 第${live.week}周 $weekday';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final groups = _isLive ? _filteredLiveGroups() : _filteredPreviewGroups();
    var totalRooms = 0;
    for (final floors in groups.values) {
      for (final list in floors.values) {
        totalRooms += list.length;
      }
    }

    final pillBg = dark
        ? WarmSegmentedControl.darkGrooveColor
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final pillBorder = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm ? WarmPaper.border : colors.outlineVariant);

    final listView = ListView(
      physics: _isLive
          ? const TautBouncingScrollPhysics.pullToRefresh()
          : const TautBouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
      padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 24),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  key: const ValueKey('empty-room-week-picker'),
                  onTap: _isLive ? _pickWeek : null,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          _headerSummary(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: secondary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (_isLive && !_needsLogin) ...[
                        const SizedBox(width: 3),
                        Icon(
                          CupertinoIcons.chevron_down,
                          size: 12,
                          color: muted,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (!_isLive || (!_loading && !_needsLogin && _error == null))
                Text(
                  '共 $totalRooms 间空闲',
                  key: const ValueKey('empty-room-total-count'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
        if (_isLive && _loading && groups.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(2)),
              child: LinearProgressIndicator(
                key: ValueKey('empty-room-top-loading'),
                minHeight: 2.5,
              ),
            ),
          ),
        if (_isLive && _infoNotice != null && !_needsLogin)
          NoticeBanner(
            margin: const EdgeInsets.only(bottom: 10),
            text: _infoNotice!,
          ),
        if (_isLive && _error != null && groups.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: WarmGroupedCard(
              key: const ValueKey('empty-room-top-error'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      CupertinoIcons.exclamationmark_circle,
                      size: 16,
                      color: colors.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          color: colors.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadLive,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_isLive && _needsLogin)
          _StatusCard(
            key: const ValueKey('empty-room-login-state'),
            icon: CupertinoIcons.person_crop_circle,
            title: '请先登录教务系统',
            subtitle: '空教室数据来自教务系统，登录后即可实时查询',
            actionLabel: '去登录',
            actionKey: const ValueKey('empty-room-login-button'),
            onAction: _goToLogin,
            ink: ink,
            muted: muted,
          )
        else if (_isLive && _loading && groups.isEmpty)
          WarmGroupedCard(
            key: const ValueKey('empty-room-loading-state'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '正在查询空闲教室…',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (_isLive && _error != null && groups.isEmpty)
          _StatusCard(
            key: const ValueKey('empty-room-error-state'),
            icon: CupertinoIcons.exclamationmark_circle,
            title: '暂时无法获取空教室',
            subtitle: _error!,
            actionLabel: '重试',
            actionKey: const ValueKey('empty-room-retry-button'),
            onAction: _loadLive,
            ink: ink,
            muted: muted,
          )
        else if (groups.isEmpty)
          WarmGroupedCard(
            key: const ValueKey('empty-room-empty-state'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.square_grid_2x2,
                    size: 28,
                    color: muted.withValues(alpha: 0.7),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '当前时段暂无空闲教室',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '可切换教学楼或时间节次查看',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (final entry in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Text(
                    entry.key,
                    style: warmSectionTitleStyle(context)?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${entry.value.values.fold<int>(0, (sum, list) => sum + list.length)} 间',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            WarmGroupedCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < entry.value.length; i++) ...[
                    if (i > 0) const WarmCardDivider(indent: 16, endIndent: 16),
                    _FloorRoomRow(
                      floor: entry.value.keys.elementAt(i),
                      rooms: entry.value.values.elementAt(i),
                      ink: ink,
                      muted: muted,
                      pillBg: pillBg,
                      pillBorder: pillBorder,
                      onRoomTap: _isLive ? _showRoomDetail : null,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _isLive
                ? '数据来源：教务系统（1教–6教，晚间按 9–12 节查询）'
                : '当前为本地预览数据，待接入教务空教室接口',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: muted,
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('空教室查询')),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
              child: WarmSegmentedControl<int>(
                key: const ValueKey('empty-room-day-switch'),
                value: _dayOffset,
                onChanged: (v) => _onFilterChanged(dayOffset: v),
                options: const [
                  WarmSegmentOption(
                    value: 0,
                    label: '今天',
                    key: ValueKey('empty-room-day-0'),
                  ),
                  WarmSegmentOption(
                    value: 1,
                    label: '明天',
                    key: ValueKey('empty-room-day-1'),
                  ),
                ],
              ),
            ),
            _CapsuleFilterBar(
              items: _buildings,
              selected: _selectedBuilding,
              keyPrefix: 'empty-room-building',
              onSelected: (value) => _onFilterChanged(building: value),
            ),
            const SizedBox(height: 8),
            _CapsuleFilterBar(
              items: _availablePeriods,
              selected: _selectedPeriod,
              keyPrefix: 'empty-room-period',
              onSelected: (value) => _onFilterChanged(period: value),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: WarmScrollEdgeFade(
                topHeight: 14,
                child: _isLive
                    ? WarmPullToRefresh(
                        topOffset: 8,
                        onRefresh: _loadLive,
                        child: listView,
                      )
                    : listView,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.actionKey,
    required this.onAction,
    required this.ink,
    required this.muted,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final Key actionKey;
  final VoidCallback onAction;
  final Color ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final dark = colors.brightness == Brightness.dark;
    final btnBg = dark
        ? const Color(0xFFF5F4EF)
        : (warm ? WarmPaper.ink : colors.primary);
    final btnFg = dark
        ? const Color(0xFF181816)
        : (warm ? WarmPaper.card : colors.onPrimary);

    return WarmGroupedCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: muted.withValues(alpha: 0.78)),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: muted,
              ),
            ),
            const SizedBox(height: 16),
            PaperPressable(
              key: actionKey,
              weight: PressWeight.light,
              borderRadius: BorderRadius.circular(999),
              onTap: onAction,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: btnBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  actionLabel,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: btnFg,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CapsuleFilterBar extends StatelessWidget {
  const _CapsuleFilterBar({
    required this.items,
    required this.selected,
    required this.keyPrefix,
    required this.onSelected,
  });

  final List<String> items;
  final String selected;
  final String keyPrefix;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final isDarkNeutral =
        dark && HSLColor.fromColor(colors.primary).saturation < 0.15;

    final selectedBg = dark
        ? (isDarkNeutral ? const Color(0xFFF5F4EF) : colors.primary)
        : (warm ? WarmPaper.ink : colors.primary);
    final selectedFg = dark
        ? (isDarkNeutral ? const Color(0xFF181816) : colors.onPrimary)
        : (warm ? WarmPaper.card : colors.onPrimary);
    final unselectedBg = dark
        ? WarmSegmentedControl.darkGrooveColor
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final unselectedFg = dark
        ? const Color(0xFFB8B5AE)
        : (warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant);

    return SizedBox(
      height: 34,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const TautBouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            for (var index = 0; index < items.length; index++) ...[
              if (index > 0) const SizedBox(width: 8),
              Semantics(
                button: true,
                selected: items[index] == selected,
                label: items[index],
                child: PaperPressable(
                  key: ValueKey('$keyPrefix-${items[index]}'),
                  weight: PressWeight.light,
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    if (items[index] != selected) onSelected(items[index]);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: items[index] == selected
                          ? selectedBg
                          : unselectedBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      items[index],
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: items[index] == selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        height: 1.1,
                        color: items[index] == selected
                            ? selectedFg
                            : unselectedFg,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FloorRoomRow extends StatelessWidget {
  const _FloorRoomRow({
    required this.floor,
    required this.rooms,
    required this.ink,
    required this.muted,
    required this.pillBg,
    required this.pillBorder,
    this.onRoomTap,
  });

  final int floor;
  final List<EmptyClassroomItem> rooms;
  final Color ink;
  final Color muted;
  final Color pillBg;
  final Color pillBorder;
  final ValueChanged<EmptyClassroomItem>? onRoomTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '${floor}F',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final room in rooms)
                  GestureDetector(
                    onTap: onRoomTap == null ? null : () => onRoomTap!(room),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: pillBorder, width: 0.6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            room.roomNumber,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                              color: ink,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (room.seats != null && room.seats! > 0) ...[
                            const SizedBox(width: 4),
                            Text(
                              '${room.seats}座',
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                height: 1.15,
                                color: muted,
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}
