import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/tjrac_api.dart';
import '../app_state.dart';
import '../../features/auth/tjrac_login_screen.dart';
import 'warm_paper_dialog.dart';

int _portalActionDepth = 0;
int _portalExpiryPromptRevision = 0;

/// Emits after a manual refresh releases its active guard so passive UI can
/// re-evaluate without depending on the refresh future or full-shell rebuilds.
final ValueNotifier<int> portalActionActivity = ValueNotifier<int>(0);

/// True while a user-initiated refresh is awaiting its portal response or its
/// active expiry confirmation. Passive expiry hints stay out of its way.
bool get isPortalActionActive => _portalActionDepth > 0;

/// Changes whenever an active refresh shows (or replaces) the blocking expiry
/// confirmation, ending a passive-banner "later" mute for this session.
int get portalExpiryPromptRevision => _portalExpiryPromptRevision;

class _PortalActionToken {
  bool _released = false;

  void release() {
    if (_released) return;
    _released = true;
    _portalActionDepth--;
    portalActionActivity.value++;
  }
}

/// Runs a read-only portal action and reports non-expiry failures in one place.
/// Session expiry sets AppState.sessionExpired. Only a user-initiated refresh
/// failure opens the warm-paper relogin confirmation; passive expiry is handled
/// by the non-blocking shell banner.
Future<bool> runPortalAction(
  BuildContext context,
  AppState state,
  Future<void> Function() action, {
  String success = '已刷新',
}) async {
  _portalActionDepth++;
  final token = _PortalActionToken();
  var handedOffToPrompt = false;
  try {
    await action();
    if (context.mounted) showMessage(context, success);
    return true;
  } on ScheduleSessionExpiredException {
    _portalExpiryPromptRevision++;
    handedOffToPrompt = true;
    // Finish the refresh future immediately so pull-to-refresh spinners stop
    // while the confirmation is open. The token stays active until the prompt
    // is resolved, keeping the passive banner out of its way.
    unawaited(_resolveActiveExpiry(context, state, token));
    return false;
  } on ScheduleException catch (error) {
    if (context.mounted) showMessage(context, error.message);
    return false;
  } catch (_) {
    if (context.mounted) showMessage(context, '刷新失败，请稍后再试');
    return false;
  } finally {
    if (!handedOffToPrompt) token.release();
  }
}

Future<void> _resolveActiveExpiry(
  BuildContext context,
  AppState state,
  _PortalActionToken token,
) async {
  try {
    var relogin = false;
    if (context.mounted) {
      relogin = await showPortalExpiredConfirmCard(context);
    }
    if (relogin) {
      // The login route owns its own lifecycle, so release the active guard
      // before awaiting it.
      if (state.sessionExpired) state.acknowledgeExpiry();
      token.release();
      if (context.mounted) await openPortalLogin(context, state);
    } else if (context.mounted) {
      state.acknowledgeExpiry();
    } else if (state.sessionExpired) {
      state.acknowledgeExpiry();
    }
  } finally {
    token.release();
  }
}

void showMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Opens the official login page, then refreshes all three read-only caches.
/// When [clearSavedCredentials] is true (e.g. intentional account switch),
/// encrypted local credentials are cleared before entering the login page.
Future<bool> openPortalLogin(
  BuildContext context,
  AppState state, {
  bool showBack = true,
  bool clearSavedCredentials = false,
}) async {
  final navigator = Navigator.of(context);
  state.acknowledgeExpiry();
  await state.prepareForRelogin(clearCredentials: clearSavedCredentials);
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
    await state.refreshAll(preserveSelectedTerms: true);
  } on ScheduleSessionExpiredException {
    // Cache stays usable; passive expiry surfaces as the non-blocking hint.
  } on ScheduleException catch (error) {
    if (context.mounted) {
      showMessage(context, '部分数据刷新失败：${error.message}');
    }
  } catch (_) {
    if (context.mounted) {
      showMessage(context, '部分数据刷新失败，可下拉重试');
    }
  }
}
