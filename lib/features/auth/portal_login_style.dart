import 'package:webview_flutter/webview_flutter.dart';

/// Limit styling to the official login document. No form values or events
/// are read, stored or forwarded.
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

// Recheck the document after navigation. Only mark existing presentation nodes:
// the original inputs, captcha image, controls and their handlers stay in place.
const _style = r'''
(() => {
  if (!['http://jwgl.tjrac.edu.cn', 'https://jwgl.tjrac.edu.cn'].includes(location.origin) ||
      !['/', '/xtgl/login_slogin.html'].includes(location.pathname) ||
      !document.head || document.getElementById('renai-paper')) return;
  const password = document.querySelector('form input[type="password"]');
  const form = password?.form;
  if (!form) return;

  const sheet = document.createElement('style');
  sheet.id = 'renai-paper';
  sheet.textContent = `
    html, body {
      overflow: hidden !important;
      overscroll-behavior: none !important;
      touch-action: pinch-zoom !important;
      scrollbar-width: none !important;
    }
    ::-webkit-scrollbar { display: none !important; }
    [data-paper-shell], [data-paper-form] {
      background: transparent !important;
      border: 0 !important;
      box-shadow: none !important;
      min-width: 0 !important;
      width: 100% !important;
      max-width: none !important;
      height: auto !important;
      min-height: 0 !important;
      padding: 0 !important;
      margin: 0 !important;
      float: none !important;
      position: static !important;
      transform: none !important;
      overflow: hidden !important;
      box-sizing: border-box !important;
    }
    [data-paper-decoration] { display: none !important; }
    [data-paper-form] .form-group {
      padding: 0 !important;
      margin: 0 0 12px !important;
    }
    [data-paper-form] .input-group {
      display: flex !important;
      align-items: center !important;
      background: transparent !important;
      border: none !important;
      box-shadow: none !important;
      width: 100% !important;
    }
    [data-paper-form] :is(input[type="text"], input[type="password"],
      input[type="tel"], input[type="email"], input:not([type]), input[id="yzm"]) {
      min-width: 0 !important;
      width: 100% !important;
      height: 48px !important;
      padding: 0 14px !important;
      color: #181816 !important;
      background: #FCFBF8 !important;
      border: 1px solid #E5E2D9 !important;
      border-radius: 14px !important;
      box-shadow: none !important;
      box-sizing: border-box !important;
    }
    [data-paper-form] input:focus {
      outline: none !important;
      border-color: #181816 !important;
    }
    [data-paper-form] [data-paper-code] {
      display: flex !important;
      align-items: center !important;
      gap: 10px !important;
    }
    [data-paper-form] [data-paper-code] > [data-paper-entry] {
      flex: 1 1 0 !important;
      min-width: 0 !important;
    }
    [data-paper-form] [data-paper-code] > [data-paper-image] {
      flex: 0 0 auto !important;
      width: auto !important;
      max-width: 45% !important;
      padding: 0 !important;
    }
    [data-paper-form] img[data-paper-captcha] {
      display: block !important;
      height: 48px !important;
      width: auto !important;
      max-width: 100%;
      object-fit: contain;
      border-radius: 10px !important;
      border: 1px solid #E5E2D9 !important;
      box-sizing: border-box !important;
      margin: 0 !important;
    }
    [data-paper-form] :is(button[type="submit"], input[type="submit"], #dl) {
      background: #181816 !important;
      color: #F6F5F0 !important;
      border: none !important;
      border-radius: 25px !important;
      width: 100% !important;
      height: 50px !important;
      box-sizing: border-box !important;
      padding: 0 !important;
      box-shadow: none !important;
    }
  `;
  document.head.appendChild(sheet);
  if (!sheet.sheet) return;

  const mark = (node, name) => node.setAttribute('data-paper-' + name, '');
  mark(form, 'form');
  for (let node = form.parentElement; node; node = node.parentElement) mark(node, 'shell');
  // Some versions put the white panel inside the form.
  for (const panel of form.querySelectorAll('.sl_log_rt,.login-panel,.login-box,.panel,.panel-body')) {
    if (panel.contains(password)) mark(panel, 'shell');
  }
  const controls = 'button, a, input, select, [onclick], [role=button]';
  for (const title of document.querySelectorAll('h1,h2,h3,h4,h5,h6,.login-title,.panel-title')) {
    if (!title.querySelector(controls) && title.textContent.trim() === '用户登录') {
      mark(title, 'decoration');
    }
  }
  for (const icon of form.querySelectorAll('.input-group-addon:first-child,.input-group-prepend:first-child')) {
    if (!icon.matches(controls) && !icon.querySelector(controls + ',[id*="yzm" i]')) {
      mark(icon, 'decoration');
    }
  }

  // The portal may wrap the two halves of a captcha in different grid columns.
  const code = form.querySelector('input#yzm,input[name="yzm"],input[id*="captcha" i],input[placeholder*="验证码"]');
  const picture = form.querySelector('img[id*="yzm" i],img[id*="captcha" i],img[src*="captcha" i],img[src*="kaptcha" i],img[alt*="验证码"],img[title*="验证码"]');
  if (picture) mark(picture, 'captcha');
  if (code && picture) {
    let row = code.parentElement;
    while (row && !row.contains(picture)) row = row.parentElement;
    if (row && row !== form && !row.querySelector('input[type="password"]')) {
      mark(row, 'code');
      for (const child of row.children) {
        if (child.contains(code)) mark(child, 'entry');
        if (child.contains(picture)) mark(child, 'image');
      }
    }
  }

  // Keep all controls reachable in a short viewport without scrolling or
  // moving focus. Observe only geometry, including validation message height.
  function fit() {
    const top = form.getBoundingClientRect().top;
    const room = Math.max(1, window.innerHeight - top);
    const scale = Math.min(1, room / Math.max(1, form.scrollHeight));
    form.style.setProperty('transform-origin', 'top center');
    form.style.setProperty('transform', 'scale(' + scale + ')', 'important');
  }
  fit();
  window.addEventListener('resize', fit);
  if (window.ResizeObserver) new ResizeObserver(fit).observe(form);
})();
''';
