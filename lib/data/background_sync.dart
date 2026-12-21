import 'dart:io';
import 'dart:ui';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../core/app_state.dart';
import 'tjrac_api.dart';

const _taskName = 'tjrac.schedule.refresh';
const _uniqueName = 'tjrac.daily.schedule';

/// Daily background refresh: reuse only the stored browser cookie. If the
/// portal redirects/times out, the throw is swallowed and the last cache stays.
@pragma('vm:entry-point')
void backgroundCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    DartPluginRegistrant.ensureInitialized();
    if (task != _taskName) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs, secure: const FlutterSecureStorage());
      await state.load();
      if (!state.hasSession) return true;
      try {
        await state.refreshSchedule();
      } on ScheduleSessionExpiredException {
        // Silent background expiry: never clear cached data or prompt here.
      } catch (_) {
        // Keep the previous cache on network/portal errors.
      }
    } catch (_) {
      // Never let a background isolate crash the periodic task.
    }
    return true;
  });
}

Future<void> initBackgroundSync() async {
  if (!Platform.isAndroid) return;
  try {
    await Workmanager().initialize(backgroundCallbackDispatcher);
    await Workmanager().registerPeriodicTask(
      _uniqueName,
      _taskName,
      frequency: const Duration(hours: 24),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (_) {
    // Scheduling is best effort; foreground refresh remains available.
  }
}
