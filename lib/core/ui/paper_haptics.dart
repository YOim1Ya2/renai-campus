import 'package:flutter/services.dart';

abstract final class PaperHaptics {
  static void tick() => HapticFeedback.selectionClick();
  static void tap() => HapticFeedback.lightImpact();
  static void confirm() => HapticFeedback.mediumImpact();
}
