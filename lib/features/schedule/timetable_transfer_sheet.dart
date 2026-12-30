part of 'timetable_screen.dart';

typedef _TransferImportOutcome = ({
  bool replacedCurrent,
  ImportedSchedule? savedFriend,
  String label,
});

class _TimetableTransferSheet extends StatefulWidget {
  const _TimetableTransferSheet({
    required this.state,
    required this.toolsBridge,
    this.viewingImported,
    this.viewingWeek = 1,
    this.activeCalendar,
    this.initialTab = 0,
  });

  final AppState state;
  final TimetableToolsBridge toolsBridge;
  final ImportedSchedule? viewingImported;
  final int viewingWeek;
  final SemesterCalendar? activeCalendar;
  final int initialTab;

  @override
  State<_TimetableTransferSheet> createState() =>
      _TimetableTransferSheetState();
}

class _TimetableTransferSheetState extends State<_TimetableTransferSheet> {
  late int _tab = widget.initialTab;
  late final TextEditingController _exportLabelController =
      TextEditingController(
        text: widget.viewingImported?.label ?? '',
      );
  final TextEditingController _importInputController = TextEditingController();
  final TextEditingController _importLabelController = TextEditingController();

  bool _includeSlots = false;
  bool _busyAction = false;
  bool _copiedCode = false;
  Timer? _copiedResetTimer;
  ScheduleTransferPayload? _parsed;
  String? _parseError;
  late bool _replaceMine = widget.state.schedule == null;
  bool _importSlots = false;

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    _exportLabelController.dispose();
    _importInputController.dispose();
    _importLabelController.dispose();
    super.dispose();
  }

  ScheduleTransferPayload? _buildExportPayload() =>
      widget.state.buildExportPayload(
        label: _exportLabelController.text,
        includeSlots: _includeSlots,
        imported: widget.viewingImported,
      );

  Future<void> _copyShareCode() async {
    final payload = _buildExportPayload();
    if (payload == null) {
      showWarmOverlayToast(context, '暂无可导出的课表', success: false);
      return;
    }
    final code = ScheduleTransferCodec.encodeShareCode(payload);
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    PaperHaptics.confirm();
    _copiedResetTimer?.cancel();
    setState(() => _copiedCode = true);
    _copiedResetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copiedCode = false);
    });
    showWarmOverlayToast(context, '已复制课表口令，直接发给好友即可');
  }

  Future<void> _exportPngImage() async {
    if (_busyAction) return;
    final payload = _buildExportPayload();
    if (payload == null) {
      showWarmOverlayToast(context, '暂无可导出的课表', success: false);
      return;
    }
    if (!widget.toolsBridge.supportsNativeFileActions) {
      showWarmOverlayToast(context, '当前平台暂不支持保存图片到相册', success: false);
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    setState(() => _busyAction = true);
    try {
      final pngBytes = await ScheduleImageExporter.renderPng(
        payload: payload,
        slots: widget.state.slots,
        week: widget.viewingWeek,
        calendar: widget.activeCalendar,
        dark: isDark,
        palette: widget.state.palette,
      );
      final filename = ScheduleTransferCodec.suggestedFilename(
        payload,
        extension: 'png',
      );
      final saved = await widget.toolsBridge.saveScheduleImage(
        filename: filename,
        bytes: pngBytes,
      );
      if (!mounted) return;
      if (saved) {
        PaperHaptics.confirm();
        showWarmOverlayToast(
          context,
          '高清课表图已保存到相册',
          actionLabel: '去分享',
          duration: const Duration(milliseconds: 3500),
          onAction: () {
            unawaited(
              widget.toolsBridge.shareScheduleImage(
                filename: filename,
                bytes: pngBytes,
                subject: '${payload.label} · ${payload.termLabel}',
              ),
            );
          },
        );
      } else {
        showWarmOverlayToast(context, '图片保存失败，请重试', success: false);
      }
    } catch (_) {
      if (mounted) {
        showWarmOverlayToast(context, '生成课表图片失败，请重试', success: false);
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _exportCsvFile() async {
    if (_busyAction) return;
    final payload = _buildExportPayload();
    if (payload == null) {
      showWarmOverlayToast(context, '暂无可导出的课表', success: false);
      return;
    }
    if (!widget.toolsBridge.supportsNativeFileActions) {
      showWarmOverlayToast(context, '当前平台暂不支持导出表格文件', success: false);
      return;
    }
    setState(() => _busyAction = true);
    try {
      final csv = ScheduleTransferCodec.encodeCsv(
        payload,
        slots: widget.state.slots,
      );
      final saved = await widget.toolsBridge.exportScheduleFile(
        filename: ScheduleTransferCodec.suggestedFilename(
          payload,
          extension: 'csv',
        ),
        content: csv,
        mimeType: 'text/csv',
      );
      if (!mounted) return;
      if (saved) {
        PaperHaptics.confirm();
        showWarmOverlayToast(context, '课表表格 (CSV) 已导出');
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _shareToFriend() async {
    if (_busyAction) return;
    final payload = _buildExportPayload();
    if (payload == null) {
      showWarmOverlayToast(context, '暂无可导出的课表', success: false);
      return;
    }
    setState(() => _busyAction = true);
    try {
      if (widget.toolsBridge.supportsNativeFileActions) {
        final ok = await widget.toolsBridge.shareScheduleFile(
          filename: ScheduleTransferCodec.suggestedFilename(payload),
          content: ScheduleTransferCodec.encodeJson(payload),
          subject: '${payload.label} · ${payload.termLabel}',
        );
        if (!mounted) return;
        if (ok) {
          PaperHaptics.confirm();
          return;
        }
      }
      final code = ScheduleTransferCodec.encodeShareCode(payload);
      await Clipboard.setData(ClipboardData(text: code));
      if (!mounted) return;
      PaperHaptics.confirm();
      showWarmOverlayToast(context, '已复制课表口令，直接发给好友即可');
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _exportJsonFile() async {
    if (_busyAction) return;
    final payload = _buildExportPayload();
    if (payload == null) {
      showWarmOverlayToast(context, '暂无可导出的课表', success: false);
      return;
    }
    if (!widget.toolsBridge.supportsNativeFileActions) {
      await _copyShareCode();
      return;
    }
    setState(() => _busyAction = true);
    try {
      final saved = await widget.toolsBridge.exportScheduleFile(
        filename: ScheduleTransferCodec.suggestedFilename(payload),
        content: ScheduleTransferCodec.encodeJson(payload),
      );
      if (!mounted) return;
      if (saved) {
        PaperHaptics.confirm();
        showWarmOverlayToast(context, '课表 JSON 文件已导出');
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  void _parseRaw(String raw) {
    try {
      final payload = ScheduleTransferCodec.decode(
        raw,
        now: widget.state.now(),
      );
      setState(() {
        _parsed = payload;
        _parseError = null;
        _importLabelController.text = payload.label;
        _importSlots = false;
      });
      PaperHaptics.tick();
    } on FormatException catch (e) {
      setState(() {
        _parsed = null;
        _parseError = e.message;
      });
    } catch (_) {
      setState(() {
        _parsed = null;
        _parseError = '课表解析失败，请确认内容完整';
      });
    }
  }

  Future<void> _importFromClipboard() async {
    if (_busyAction) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      setState(() {
        _parsed = null;
        _parseError = '剪贴板为空，请先复制好友发来的课表口令';
      });
      return;
    }
    _importInputController.text = text;
    _parseRaw(text);
  }

  Future<void> _importFromFile() async {
    if (_busyAction) return;
    if (!widget.toolsBridge.supportsNativeFileActions) {
      showWarmOverlayToast(context, '当前平台请使用课表口令导入', success: false);
      return;
    }
    setState(() => _busyAction = true);
    try {
      final content = await widget.toolsBridge.pickScheduleFile();
      if (!mounted || content == null) return;
      _importInputController.text = content.length > 300
          ? '${content.substring(0, 300)}…'
          : content;
      _parseRaw(content);
    } on FormatException catch (e) {
      if (mounted) {
        setState(() {
          _parsed = null;
          _parseError = e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _confirmImport() async {
    final parsed = _parsed;
    if (parsed == null || _busyAction) return;
    final resolvedLabel = _importLabelController.text.trim().isEmpty
        ? parsed.label
        : _importLabelController.text.trim();
    final adjustedPayload = ScheduleTransferPayload(
      label: resolvedLabel,
      termKey: parsed.termKey,
      termLabel: parsed.termLabel,
      semesterStart: parsed.semesterStart,
      schedule: parsed.schedule,
      exportedAt: parsed.exportedAt,
      includeSlots: parsed.includeSlots,
    );

    setState(() => _busyAction = true);
    try {
      if (_replaceMine) {
        final ok = await widget.state.importScheduleAsCurrent(
          adjustedPayload,
          importSlots: _importSlots,
        );
        if (!mounted) return;
        if (!ok) {
          showWarmOverlayToast(context, '课表导入失败，请稍后重试', success: false);
          return;
        }
        PaperHaptics.confirm();
        Navigator.pop<_TransferImportOutcome>(context, (
          replacedCurrent: true,
          savedFriend: null,
          label: resolvedLabel,
        ));
      } else {
        final saved = await widget.state.saveImportedSchedule(
          adjustedPayload,
          customLabel: resolvedLabel,
        );
        if (!mounted) return;
        if (saved == null) {
          showWarmOverlayToast(context, '他人课表保存失败，请稍后重试', success: false);
          return;
        }
        PaperHaptics.confirm();
        Navigator.pop<_TransferImportOutcome>(context, (
          replacedCurrent: false,
          savedFriend: saved,
          label: saved.label,
        ));
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 2, 20, 14 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '课表导出与导入',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: tc.ink,
            ),
          ),
          const SizedBox(height: 12),
          WarmSegmentedControl<int>(
            value: _tab,
            height: 38,
            options: const [
              WarmSegmentOption(
                key: ValueKey('transfer-tab-export'),
                value: 0,
                label: '导出课表',
              ),
              WarmSegmentOption(
                key: ValueKey('transfer-tab-import'),
                value: 1,
                label: '导入他人课表',
              ),
            ],
            onChanged: (next) {
              PaperHaptics.tick();
              setState(() => _tab = next);
            },
          ),
          const SizedBox(height: 16),
          if (_tab == 0) _buildExportBody(tc) else _buildImportBody(tc),
        ],
      ),
    );
  }

  Widget _buildExportBody(_TtColors tc) {
    final payload = _buildExportPayload();
    if (payload == null) {
      return WarmGroupedCard(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(
                CupertinoIcons.calendar_badge_minus,
                size: 30,
                color: tc.muted,
              ),
              const SizedBox(height: 8),
              Text(
                '暂无可导出的课表',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: tc.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '请先登录教务同步本学期课表，或切换到「导入他人课表」导入好友的课表。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: tc.muted, height: 1.45),
              ),
            ],
          ),
        ),
      );
    }

    final sourceTitle = widget.viewingImported != null
        ? '导出「${widget.viewingImported!.label}」'
        : '导出「我的课表」';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WarmGroupedCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sourceTitle,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: tc.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${payload.termLabel} · ${payload.courseCount} 门排课 · 共 ${payload.maxWeek} 周',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: tc.muted,
                    fontFeatures: _figures,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('transfer-export-label'),
                  controller: _exportLabelController,
                  maxLength: 24,
                  decoration: const InputDecoration(
                    labelText: '课表名称（可选，对方导入时显示）',
                    hintText: '例如：小明的课表',
                    counterText: '',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '附带作息时间',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: tc.ink,
                        ),
                      ),
                    ),
                    WarmIosSwitch(
                      key: const ValueKey('transfer-include-slots'),
                      value: _includeSlots,
                      onChanged: (v) {
                        PaperHaptics.tick();
                        setState(() => _includeSlots = v);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const ValueKey('transfer-copy-code'),
          onPressed: _busyAction ? null : _copyShareCode,
          icon: Icon(
            _copiedCode
                ? CupertinoIcons.checkmark_alt
                : CupertinoIcons.doc_on_clipboard,
            size: 18,
          ),
          label: Text(_copiedCode ? '已复制课表口令' : '一键复制课表口令'),
        ),
        const SizedBox(height: 8),
        if (widget.toolsBridge.supportsNativeFileActions) ...[
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('transfer-export-image'),
                  onPressed: _busyAction ? null : _exportPngImage,
                  icon: const Icon(CupertinoIcons.photo, size: 17),
                  label: const Text('高清课表图'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('transfer-export-csv'),
                  onPressed: _busyAction ? null : _exportCsvFile,
                  icon: const Icon(CupertinoIcons.table, size: 17),
                  label: const Text('导出表格'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('transfer-share-file'),
                  onPressed: _busyAction ? null : _shareToFriend,
                  icon: const Icon(CupertinoIcons.share, size: 17),
                  label: const Text('分享给好友'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('transfer-export-file'),
                  onPressed: _busyAction ? null : _exportJsonFile,
                  icon: const Icon(CupertinoIcons.folder, size: 17),
                  label: const Text('导出 JSON'),
                ),
              ),
            ],
          ),
        ] else
          OutlinedButton.icon(
            key: const ValueKey('transfer-share-file'),
            onPressed: _busyAction ? null : _shareToFriend,
            icon: const Icon(CupertinoIcons.share, size: 17),
            label: const Text('分享给好友'),
          ),
      ],
    );
  }

  Widget _buildImportBody(_TtColors tc) {
    final danger = tc.dark ? const Color(0xFFFFB4AB) : const Color(0xFFA52E2A);
    final parsed = _parsed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: const ValueKey('transfer-import-clipboard'),
                onPressed: _busyAction ? null : _importFromClipboard,
                icon: const Icon(CupertinoIcons.doc_on_clipboard, size: 17),
                label: const Text('从剪贴板一键导入'),
              ),
            ),
            if (widget.toolsBridge.supportsNativeFileActions) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('transfer-import-file'),
                onPressed: _busyAction ? null : _importFromFile,
                icon: const Icon(CupertinoIcons.folder_open, size: 17),
                label: const Text('选文件'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('transfer-import-input'),
          controller: _importInputController,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: '或手动粘贴课表口令 / JSON 内容',
            hintText: '直接粘贴整段含中文的【仁爱校园课表】口令即可',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              key: const ValueKey('transfer-parse-input'),
              tooltip: '解析课表',
              icon: const Icon(CupertinoIcons.checkmark_circle),
              onPressed: () => _parseRaw(_importInputController.text),
            ),
          ),
          onSubmitted: _parseRaw,
        ),
        if (_parseError != null) ...[
          const SizedBox(height: 10),
          Container(
            key: const ValueKey('transfer-parse-error'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: ShapeDecoration(
              color: danger.withValues(alpha: tc.dark ? 0.16 : 0.08),
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: danger.withValues(alpha: 0.25)),
              ),
            ),
            child: Text(
              _parseError!,
              style: TextStyle(fontSize: 12.5, color: danger, height: 1.4),
            ),
          ),
        ],
        if (parsed != null) ...[
          const SizedBox(height: 14),
          WarmGroupedCard(
            key: const ValueKey('transfer-import-preview'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        CupertinoIcons.checkmark_seal_fill,
                        size: 18,
                        color: tc.green,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '解析成功 · 确认导入',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: tc.ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${parsed.termLabel} · ${parsed.courseCount} 门排课 · 共 ${parsed.maxWeek} 周'
                    '${parsed.semesterStart != null ? ' · 开学 ${SemesterCalendar.dateKey(parsed.semesterStart!)}' : ''}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: tc.muted,
                      fontFeatures: _figures,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('transfer-import-label'),
                    controller: _importLabelController,
                    maxLength: 24,
                    decoration: const InputDecoration(
                      labelText: '课表备注名',
                      hintText: '例如：室友 / 对象 / 同班课表',
                      counterText: '',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '导入方式',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: tc.muted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  WarmSegmentedControl<bool>(
                    value: _replaceMine,
                    height: 36,
                    options: const [
                      WarmSegmentOption(
                        key: ValueKey('transfer-mode-friend'),
                        value: false,
                        label: '存为他人课表',
                      ),
                      WarmSegmentOption(
                        key: ValueKey('transfer-mode-replace'),
                        value: true,
                        label: '设为我的课表',
                      ),
                    ],
                    onChanged: (v) {
                      PaperHaptics.tick();
                      setState(() => _replaceMine = v);
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _replaceMine
                        ? '将替换本地当前课表，并同步更新「今日」和桌面小组件（无需登录教务也能查看）。'
                        : '单独保存并可随时切换查看，不会覆盖你自己的课表、提醒和桌面小组件。',
                    style: TextStyle(
                      fontSize: 12,
                      color: tc.muted,
                      height: 1.4,
                    ),
                  ),
                  if (_replaceMine && parsed.includeSlots) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '同步导入对方的作息时间',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: tc.ink,
                            ),
                          ),
                        ),
                        WarmIosSwitch(
                          value: _importSlots,
                          onChanged: (v) {
                            PaperHaptics.tick();
                            setState(() => _importSlots = v);
                          },
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(
                    key: const ValueKey('transfer-confirm-import'),
                    onPressed: _busyAction ? null : _confirmImport,
                    child: Text(_replaceMine ? '确认设为我的课表' : '确认保存并查看'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ScheduleSwitcherSheet extends StatelessWidget {
  const _ScheduleSwitcherSheet({
    required this.state,
    required this.viewingImportedId,
    required this.onSelect,
    required this.onRename,
    required this.onDelete,
    required this.onImportNew,
  });

  final AppState state;
  final String? viewingImportedId;
  final ValueChanged<String?> onSelect;
  final Future<void> Function(ImportedSchedule item) onRename;
  final Future<void> Function(ImportedSchedule item) onDelete;
  final VoidCallback onImportNew;

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final colors = Theme.of(context).colorScheme;
    final items = state.importedSchedules;
    final ownSummary = state.schedule != null
        ? '${state.scheduleMeta?.termLabel ?? state.defaultSemester.label} · ${state.schedule!.courses.length} 门排课'
        : '尚未同步教务课表';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '切换课表',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: tc.ink,
                  ),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('switcher-import-new'),
                onPressed: onImportNew,
                icon: const Icon(CupertinoIcons.plus, size: 16),
                label: const Text('导入他人课表'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          WarmGroupedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WarmGroupRow(
                  key: const ValueKey('switcher-own-schedule'),
                  minHeight: 62,
                  leading: WarmIconBadge(
                    icon: CupertinoIcons.person_crop_circle,
                    background: Colors.transparent,
                    foreground: viewingImportedId == null
                        ? colors.primary
                        : tc.muted,
                  ),
                  title: Text(
                    '我的课表',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: tc.ink,
                    ),
                  ),
                  subtitle: Text(
                    ownSummary,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: tc.muted,
                      fontFeatures: _figures,
                    ),
                  ),
                  trailing: viewingImportedId == null
                      ? Icon(
                          CupertinoIcons.checkmark_alt,
                          size: 18,
                          color: colors.primary,
                        )
                      : null,
                  onTap: () => onSelect(null),
                ),
                for (final item in items) ...[
                  const WarmCardDivider(indent: 52, endIndent: 16),
                  WarmGroupRow(
                    key: ValueKey('switcher-imported-${item.id}'),
                    minHeight: 64,
                    leading: WarmIconBadge(
                      icon: CupertinoIcons.person_2,
                      background: Colors.transparent,
                      foreground: viewingImportedId == item.id
                          ? colors.primary
                          : tc.muted,
                    ),
                    title: Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: tc.ink,
                      ),
                    ),
                    subtitle: Text(
                      '${item.termLabel} · ${item.schedule.courses.length} 门排课',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: tc.muted,
                        fontFeatures: _figures,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (viewingImportedId == item.id)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              CupertinoIcons.checkmark_alt,
                              size: 18,
                              color: colors.primary,
                            ),
                          ),
                        IconButton(
                          key: ValueKey('switcher-rename-${item.id}'),
                          tooltip: '重命名',
                          icon: Icon(
                            CupertinoIcons.pencil,
                            size: 17,
                            color: tc.muted,
                          ),
                          onPressed: () => onRename(item),
                        ),
                        IconButton(
                          key: ValueKey('switcher-delete-${item.id}'),
                          tooltip: '删除',
                          icon: Icon(
                            CupertinoIcons.trash,
                            size: 17,
                            color: tc.dark
                                ? const Color(0xFFFFB4AB)
                                : const Color(0xFFA52E2A),
                          ),
                          onPressed: () => onDelete(item),
                        ),
                      ],
                    ),
                    onTap: () => onSelect(item.id),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
