import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../core/ui/warm_segmented_control.dart';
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
const _periods = <String>['现在空闲', '1-2节', '3-4节', '5-6节', '7-8节', '晚间'];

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

class EmptyClassroomScreen extends StatefulWidget {
  const EmptyClassroomScreen({super.key});

  @override
  State<EmptyClassroomScreen> createState() => _EmptyClassroomScreenState();
}

class _EmptyClassroomScreenState extends State<EmptyClassroomScreen> {
  int _dayOffset = 0; // 0 = 今天, 1 = 明天
  String _selectedBuilding = '全部';
  String _selectedPeriod = '现在空闲';

  Map<String, Map<int, List<String>>> _filteredGroups() {
    final grouped = <String, Map<int, List<String>>>{};
    for (final room in _previewClassrooms) {
      if (_selectedBuilding != '全部' && room.building != _selectedBuilding) {
        continue;
      }
      if (!room.isFree(dayOffset: _dayOffset, period: _selectedPeriod)) {
        continue;
      }
      grouped
          .putIfAbsent(room.building, () => <int, List<String>>{})
          .putIfAbsent(room.floor, () => <String>[])
          .add(room.roomNumber);
    }
    return grouped;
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

    final groups = _filteredGroups();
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
                onChanged: (v) => setState(() => _dayOffset = v),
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
              onSelected: (value) => setState(() => _selectedBuilding = value),
            ),
            const SizedBox(height: 8),
            _CapsuleFilterBar(
              items: _periods,
              selected: _selectedPeriod,
              keyPrefix: 'empty-room-period',
              onSelected: (value) => setState(() => _selectedPeriod = value),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: WarmScrollEdgeFade(
                topHeight: 14,
                child: ListView(
                  physics: const TautBouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 24),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Text(
                            _dayOffset == 0 ? '今天 · $_selectedPeriod' : '明天 · $_selectedPeriod',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: secondary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          const Spacer(),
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
                    if (groups.isEmpty)
                      WarmGroupedCard(
                        key: const ValueKey('empty-room-empty-state'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 34,
                          ),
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
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${entry.value.values.fold<int>(0, (sum, list) => sum + list.length)} 间',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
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
                                if (i > 0)
                                  const WarmCardDivider(
                                    indent: 16,
                                    endIndent: 16,
                                  ),
                                _FloorRoomRow(
                                  floor: entry.value.keys.elementAt(i),
                                  rooms: entry.value.values.elementAt(i),
                                  ink: ink,
                                  muted: muted,
                                  pillBg: pillBg,
                                  pillBorder: pillBorder,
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
                        '当前为本地预览数据，待接入教务空教室接口',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: muted,
                        ),
                      ),
                    ),
                  ],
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
  });

  final int floor;
  final List<String> rooms;
  final Color ink;
  final Color muted;
  final Color pillBg;
  final Color pillBorder;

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
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: pillBorder, width: 0.6),
                    ),
                    child: Text(
                      room,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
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
