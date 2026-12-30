import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ui/actions.dart';

const campusJwxtUrl = 'http://jwgl.tjrac.edu.cn/xtgl/login_slogin.html';
const campusOfficialWebsiteUrl = 'https://www.tjrac.edu.cn/';
const campusExternalLinkErrorMessage = '暂时无法打开外部链接，请稍后重试';

typedef CampusUrlLauncher = Future<bool> Function(Uri uri);

/// Optional test hook allowing widget tests to intercept external browser
/// launches without altering production call sites.
@visibleForTesting
CampusUrlLauncher? debugCampusUrlLauncherOverride;

Future<bool> defaultLaunchCampusUrl(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Directly delegates to the external browser without a prior `canLaunchUrl`
/// check (which can return false negatives on Android 11+ without `<queries>`).
Future<bool> openCampusExternalUrl(
  BuildContext context,
  String rawUrl, {
  CampusUrlLauncher? launcher,
}) async {
  var opened = false;
  try {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty) {
      final fn =
          launcher ?? debugCampusUrlLauncherOverride ?? defaultLaunchCampusUrl;
      opened = await fn(uri);
    }
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    showMessage(context, campusExternalLinkErrorMessage);
  }
  return opened;
}
