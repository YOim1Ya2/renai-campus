import 'package:webview_flutter/webview_flutter.dart';

/// Add only a stylesheet to the official login document. Never inspect
/// form elements, intercept events or wait for styling to finish navigation.
Future<void> stylePortalLogin(WebViewController web, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host != 'jwgl.tjrac.edu.cn' ||
      (uri.path != '/' && uri.path != '/xtgl/login_slogin.html')) {
    return;
  }
  try {
    await web.runJavaScript(_style);
  } catch (_) {
    // A blocked stylesheet or an intervening navigation leaves the page intact.
  }
}

// Check the live document too, in case the WebView navigated after the callback.
const _style = r'''
(() => {
  if (!['http://jwgl.tjrac.edu.cn', 'https://jwgl.tjrac.edu.cn'].includes(location.origin) ||
      !['/', '/xtgl/login_slogin.html'].includes(location.pathname) ||
      !document.head || document.getElementById('renai-paper')) return;
  const sheet = document.createElement('style');
  sheet.id = 'renai-paper';
  sheet.textContent = `
    body:has(form input[type="password"]) {
      background-color: #F6F5F0 !important;
    }
    form:has(input[type="password"]) :is(input[type="text"], input[type="password"],
      input[type="tel"], input[type="email"], input:not([type])) {
      color: #181816 !important;
      background-color: #FCFBF8 !important;
      border: 1px solid #E5E2D9 !important;
      border-radius: 14px !important;
      box-sizing: border-box;
    }
    form:has(input[type="password"]) input:focus {
      border-color: #181816 !important;
    }
    form:has(input[type="password"]) :is(button[type="submit"], input[type="submit"], #dl) {
      background: #181816 !important;
      color: #F6F5F0 !important;
      border: 1px solid #181816 !important;
      border-radius: 999px !important;
      width: 100% !important;
      box-sizing: border-box;
      min-height: 48px;
    }
  `;
  document.head.appendChild(sheet);
})();
''';
