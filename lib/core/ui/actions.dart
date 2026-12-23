import 'package:flutter/material.dart';

import '../../data/tjrac_api.dart';
import '../app_state.dart';
import '../../features/auth/tjrac_login_screen.dart';

/// Runs a read-only portal action and reports non-expiry failures in one place.
/// Session expiry sets AppState.sessionExpired; the shell then opens the login UI.
Future<bool> runPortalAction(
  BuildContext context,
  AppState state,
  Future<void> Function() action, {
  String success = '已刷新',
}) async {
  try {
    await action();
    if (context.mounted) showMessage(context, success);
    return true;
  } on ScheduleException catch (error) {
    if (context.mounted) showMessage(context, error.message);
    return false;
  } catch (_) {
    if (context.mounted) showMessage(context, '刷新失败，请稍后再试');
    return false;
  }
}

void showMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Opens the official login page, then refreshes all three read-only caches.
/// No credential ever passes through this function.
Future<bool> openPortalLogin(
  BuildContext context,
  AppState state, {
  bool showBack = false,
}) async {
  final navigator = Navigator.of(context);
  state.acknowledgeExpiry();
  await state.clearSession();
  if (!context.mounted) return false;
  final ok = await navigator.push<bool>(
    MaterialPageRoute(
      builder: (_) => TjracLoginScreen(state: state, showBack: showBack),
    ),
  );
  if (ok != true) return false;
  if (!context.mounted) return true;
  await refreshAfterLogin(context, state);
  return true;
}

Future<void> refreshAfterLogin(BuildContext context, AppState state) async {
  showMessage(context, '已获取教务会话，正在刷新课表、成绩和考试…');
  try {
    await state.refreshAll();
  } on ScheduleException {
    // Cache stays usable; an expiry flag will bring up the relogin prompt.
  } catch (_) {}
}
