import 'package:flutter/widgets.dart';

import '../../theme/palette.dart';
import '../platform/assist_bridge.dart';
import 'actions.dart';

// Kept exported for compatibility with protected callers (e.g. water_code_action.dart),
// harmonized with WarmPaper tokens.
const assistPaper = WarmPaper.paper;
const assistCard = WarmPaper.card;
const assistInk = WarmPaper.ink;

Future<void> openAssistSettings(
  BuildContext context,
  AssistBridge bridge, {
  required bool details,
}) async {
  try {
    final opened = await (details
        ? bridge.openAppDetailsSettings()
        : bridge.openAccessibilitySettings());
    if (!opened && context.mounted) showMessage(context, '请手动进入系统设置');
  } on AssistException catch (e) {
    if (context.mounted) showMessage(context, e.message);
  }
}
