import 'package:flutter/widgets.dart';

import '../platform/assist_bridge.dart';
import 'actions.dart';

const assistPaper = Color(0xFFF7F5F0);
const assistCard = Color(0xFFFDFBF7);
const assistInk = Color(0xFF1B1A18);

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
