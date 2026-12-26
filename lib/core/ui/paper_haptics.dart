import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum HapticStrength {
  off('关闭'),
  soft('轻柔'),
  medium('适中'),
  strong('强劲');

  const HapticStrength(this.label);

  final String label;

  static HapticStrength? lookup(String? key) =>
      values.where((item) => item.name == key).firstOrNull;
}

abstract final class PaperHaptics {
  static final ValueNotifier<HapticStrength> strength =
      ValueNotifier<HapticStrength>(HapticStrength.medium);

  static void setStrength(HapticStrength value) {
    strength.value = value;
  }

  static void tick() {
    switch (strength.value) {
      case HapticStrength.off:
      case HapticStrength.soft:
        return;
      case HapticStrength.medium:
      case HapticStrength.strong:
        HapticFeedback.selectionClick();
    }
  }

  static void tap() => _playTap(strength.value);

  static void confirm() {
    switch (strength.value) {
      case HapticStrength.off:
        return;
      case HapticStrength.soft:
        HapticFeedback.selectionClick();
      case HapticStrength.medium:
        HapticFeedback.lightImpact();
      case HapticStrength.strong:
        HapticFeedback.mediumImpact();
    }
  }

  static void preview(HapticStrength level) => _playTap(level);

  static void _playTap(HapticStrength level) {
    switch (level) {
      case HapticStrength.off:
        return;
      case HapticStrength.soft:
      case HapticStrength.medium:
        HapticFeedback.selectionClick();
      case HapticStrength.strong:
        HapticFeedback.lightImpact();
    }
  }
}
