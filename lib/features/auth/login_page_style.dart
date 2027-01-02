/// The controller receives a fixed status code, never any page content.
///
/// Positive codes indicate compatible styled layouts:
/// - `1`: compact form (student + password + submit)
/// - `2`: challenge form (compact form + captcha input/image)
///
/// Negative codes indicate diagnostic failure reasons:
/// - `-1`: unsupported origin, path, or missing DOM APIs
/// - `-2`: missing visible username input (`#yhm`)
/// - `-3`: missing or ambiguous visible password input (`#mm` / password)
/// - `-4`: missing visible submit button (`#dl` / submit)
/// - `-5`: unsupported third-party slider/iframe challenge
/// - `-6`: stylesheet injection failed or runtime error
/// - `-10`: transient layout not ready (`body` still `display:none` or 0×0 viewport)
enum LoginLayout {
  original,
  compact,
  challenge;

  static int? parseCode(Object? result) {
    if (result is int) return result;
    if (result is num) return result.toInt();
    if (result is String) {
      var trimmed = result.trim();
      if (trimmed.length >= 2 &&
          ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
              (trimmed.startsWith("'") && trimmed.endsWith("'")))) {
        trimmed = trimmed.substring(1, trimmed.length - 1).trim();
      }
      return int.tryParse(trimmed);
    }
    return null;
  }

  /// Whether a diagnostic failure code may succeed after a brief DOM-ready retry
  /// (e.g. Zhengfang V9 starts with `<body style="display: none;">` until
  /// `login.js` unhides it, or the native WebView is still laying out).
  static bool isRetryableCode(int? code) =>
      code == -10 || code == -2 || code == -3 || code == -4;

  static LoginLayout parse(Object? result) => switch (parseCode(result)) {
    1 => compact,
    2 => challenge,
    _ => original,
  };
}

abstract final class LoginPageStyle {
  static bool supports(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final cleanPath = uri.path.split(';').first;
    return (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host == 'jwgl.tjrac.edu.cn' &&
        uri.userInfo.isEmpty &&
        !uri.hasPort &&
        (cleanPath == '/' || cleanPath == '/xtgl/login_slogin.html');
  }

  /// Injects or clears static bottom scroll padding inside the WebView once
  /// keyboard insets settle, avoiding frame-by-frame PlatformView resizes.
  static String keyboardPaddingScript(double bottomPx) {
    final px = bottomPx.isFinite && bottomPx > 0 ? bottomPx.round() : 0;
    return '''
(() => {
  let pad = document.getElementById('renai-kb-pad');
  if ($px <= 0) {
    if (pad) pad.remove();
    return;
  }
  if (!pad) {
    pad = document.createElement('style');
    pad.id = 'renai-kb-pad';
    if (document.head) document.head.appendChild(pad);
  }
  pad.textContent = 'html, body { padding-bottom: ${px}px !important; }';
})()
''';
  }

  static const restore = r'''
(() => {
  const sheet = document.getElementById('renai-login-style');
  if (sheet) sheet.dispatchEvent(new Event('renai-restore'));
  return !document.getElementById('renai-login-style');
})()
''';

  /// Returns the compact login stylesheet script for light or dark mode.
  ///
  /// The original [apply] constant remains pinned to the light palette for
  /// backwards compatibility.
  static String script({bool dark = false}) {
    if (!dark) return apply;
    const startMarker = 'sheet.textContent = `';
    const endMarker = '  `;';
    final start = apply.indexOf(startMarker);
    final end = apply.indexOf(endMarker, start + startMarker.length);
    if (start < 0 || end < 0) return apply;
    return '${apply.substring(0, start + startMarker.length)}\n$_darkCss${apply.substring(end)}';
  }

  static const _darkCss = r'''
    html, body {
      background: #141413 !important; overflow-x: hidden !important;
      overscroll-behavior: contain; -webkit-text-size-adjust: 100%;
    }
    [data-ra-shell] {
      background: transparent !important; border: 0 !important;
      box-shadow: none !important; margin: 0 !important; padding: 0 !important;
      min-width: 0 !important; width: 100% !important; max-width: none !important;
      float: none !important; transform: none !important; position: static !important;
      height: auto !important; min-height: 0 !important; overflow: visible !important;
      box-sizing: border-box !important;
    }
    html[data-ra-shell] { background: #141413 !important; }
    form[data-ra-shell] {
      max-width: 568px !important; margin: 0 auto !important;
      padding: 12px 24px 20px !important; position: relative !important;
    }
    [data-ra-decoration] { display: none !important; }
    [data-ra-shell] .form-group { margin: 0 0 18px !important; padding: 0 !important; }
    [data-ra-shell] .input-group {
      width: 100% !important; min-width: 0 !important; position: relative !important;
      background: transparent !important; box-shadow: none !important; border: none !important;
    }
    input[data-ra-field] {
      width: 100% !important; min-width: 0 !important; height: 48px !important;
      background: #1F1F1D !important; border-radius: 12px !important;
      border: 1px solid rgba(255, 255, 255, 0.14) !important; box-sizing: border-box !important;
      padding: 0 14px !important; text-indent: 0 !important;
      color: #F5F4EF !important; caret-color: #F5F4EF !important;
      -webkit-text-fill-color: currentColor !important;
      font-size: 16px !important; line-height: normal !important;
      outline: 0 !important; box-shadow: none !important;
      scroll-margin: 14px;
    }
    input[data-ra-field]:focus {
      border: 1.5px solid rgba(245, 244, 239, 0.72) !important;
      box-shadow: inset 0 0 0 .5px rgba(245, 244, 239, 0.35) !important;
    }
    input[data-ra-field]::placeholder { opacity: 0 !important; }
    input[data-ra-action] { padding-right: 46px !important; }
    [data-ra-tool] {
      position: absolute; z-index: 6; width: 44px; height: 44px;
      border: none; padding: 0; background: transparent; color: #9E9B94;
      font-size: 14px; cursor: pointer;
    }
    [data-ra-tool=student] { font-size: 22px; }
    [data-ra-tool=secret]::before, [data-ra-tool=secret]::after {
      content: ''; position: absolute; top: 50%; left: 50%; transform: translate(-50%, -50%);
    }
    [data-ra-tool=secret]::before {
      width: 19px; height: 13px; border: 1.5px solid; border-radius: 70% 20%;
      transform: translate(-50%,-50%) rotate(45deg);
    }
    [data-ra-tool=secret]::after {
      width: 7px; height: 7px; border-radius: 50%; border: 1.5px solid;
    }
    [data-ra-tool=secret][aria-pressed=true]::after {
      background: currentColor;
    }
    [data-ra-field=student]:placeholder-shown ~ [data-ra-tool=student],
    [data-ra-tool][hidden], [data-ra-label][hidden] { display: none !important; }
    [data-ra-label] {
      position: absolute; z-index: 5; pointer-events: none; padding: 0 4px;
      background: #1F1F1D; color: #9E9B94; font-size: 16px; line-height: 18px;
      transform-origin: left center; transform: translateY(-50%);
      transition: transform 220ms cubic-bezier(.33,1,.68,1), color 220ms;
    }
    [data-ra-field=student]:is(:focus,:not(:placeholder-shown)) ~ [data-ra-label=student],
    [data-ra-field=secret]:is(:focus,:not(:placeholder-shown)) ~ [data-ra-label=secret],
    [data-ra-field=code]:is(:focus,:not(:placeholder-shown)) ~ [data-ra-label=code] {
      transform: translateY(calc(-50% - 24px)) scale(.78);
      color: #F5F4EF; font-weight: 500;
      background: linear-gradient(#141413 50%, #1F1F1D 50%);
    }
    :where([data-ra-pair]:not([hidden])) { display: flex; }
    [data-ra-pair] { align-items: center !important; gap: 10px; }
    [data-ra-shell] [data-ra-entry] {
      flex: 1 1 0 !important; min-width: 0 !important; width: auto !important;
      margin: 0 !important; padding: 0 !important; float: none !important;
    }
    [data-ra-shell] [data-ra-image-box] {
      position: static !important; flex: 0 0 auto !important;
      max-width: 44% !important; width: auto !important;
      margin: 0 !important; padding: 0 !important; float: none !important;
    }
    img[data-ra-picture] {
      position: static !important; height: 48px !important; width: auto !important;
      object-fit: contain !important; vertical-align: middle; max-width: 100%;
      box-sizing: border-box !important; margin: 0 !important;
      padding: 3px 6px !important;
      background: #F2F0EA !important; border: 1px solid rgba(255, 255, 255, 0.24) !important;
      border-radius: 12px !important;
    }
    [data-ra-submit] {
      background: #33322F !important; color: #F5F4EF !important; width: 100% !important;
      height: 48px !important; border-radius: 12px !important;
      border: 1px solid rgba(255, 255, 255, 0.22) !important;
      box-shadow: none !important; padding: 0 !important; font-size: 16px !important;
    }
    [data-ra-submit]:disabled {
      background: #242422 !important; color: #7C7972 !important;
      border-color: rgba(255, 255, 255, 0.08) !important;
    }
    button[data-ra-submit][aria-busy=true] {
      position: relative;
      color: transparent !important;
      background: #33322F !important;
    }
    button[data-ra-submit][aria-busy=true]::after {
      content: ''; position: absolute; inset: 0; margin: auto;
      width: 18px; height: 18px; border-radius: 50%;
      border: 2px solid #F5F4EF; border-right-color: transparent;
      animation: ra-spin .8s linear infinite;
    }
    @keyframes ra-spin { to { transform: rotate(360deg); } }
    :is(#tips, .alert-danger, .tips, .error):not(:empty) {
      color: #FFB4AB !important; background: #3D1F1B !important; border-radius: 10px;
      padding: 8px 12px; overflow-wrap: anywhere;
    }
    @media (prefers-reduced-motion: reduce) { [data-ra-label] { transition: none; } }
''';

  // Work on the visible university form in place. No cloned fields, extra
  // image requests, or replacement login handlers.
  // Note: Zhengfang's jquery.extends.contact-min.js monkey-patches
  // Array.prototype (including Array.prototype.find), so use plain indexed
  // loops and strict comparisons instead of Array.prototype helpers.
  static const apply = r'''
(() => {
  const origin = location.origin;
  const cleanPath = location.pathname.split(';')[0];
  if ((origin !== 'http://jwgl.tjrac.edu.cn' && origin !== 'https://jwgl.tjrac.edu.cn')
      || (cleanPath !== '/' && cleanPath !== '/xtgl/login_slogin.html')
      || !document.head || !document.body || !window.ResizeObserver) return -1;

  if (getComputedStyle(document.body).display === 'none'
      || window.innerWidth === 0 || window.innerHeight === 0) return -10;

  const visible = node => {
    if (!(node instanceof Element) || node.type === 'hidden' || node.hidden) return false;
    const style = getComputedStyle(node);
    return style.display !== 'none' &&
        style.visibility !== 'hidden' &&
        node.getClientRects().length > 0;
  };
  const find = (root, selector) => {
    const list = root.querySelectorAll(selector);
    for (let i = 0; i < list.length; i++) {
      if (visible(list[i])) return list[i];
    }
    return null;
  };
  if (find(document, '.geetest_panel, .nc-container, .slider-verify, iframe[src*="captcha" i]')) return -5;

  const secretSelector = 'input#mm, input[name=mm], input[type=password]';
  const secret = find(document, secretSelector);
  const form = secret && secret.form;
  if (!secret || !form) return -3;
  const student = find(form, 'input#yhm, input[name=yhm], input[id*="yhm" i]');
  if (!student || student === secret) return -2;
  let visibleSecretCount = 0;
  const secretNodes = form.querySelectorAll(secretSelector);
  for (let i = 0; i < secretNodes.length; i++) {
    const node = secretNodes[i];
    if (node !== student && visible(node)) visibleSecretCount++;
  }
  if (visibleSecretCount !== 1) return -3;
  const submit = find(form, 'button#dl, input#dl, #dl, button[type=submit], input[type=submit]');
  if (!submit) return -4;

  const codeSelector = 'input#yzm, input[name=yzm], input[id*="yzm" i], input[placeholder*="验证码"]';
  const imageSelector = 'img#yzmPic, img[id*="yzm" i], img[src*="kaptcha" i], img[src*="yzm" i], img[alt*="验证码"]';
  const layout = () => (find(form, codeSelector) || find(form, imageSelector)) ? 2 : 1;
  if (document.getElementById('renai-login-style')) return layout();

  const sheet = document.createElement('style');
  sheet.id = 'renai-login-style';
  sheet.textContent = `
    html, body {
      background: #F2F0EA !important; overflow-x: hidden !important;
      overscroll-behavior: contain; -webkit-text-size-adjust: 100%;
    }
    [data-ra-shell] {
      background: transparent !important; border: 0 !important;
      box-shadow: none !important; margin: 0 !important; padding: 0 !important;
      min-width: 0 !important; width: 100% !important; max-width: none !important;
      float: none !important; transform: none !important; position: static !important;
      height: auto !important; min-height: 0 !important; overflow: visible !important;
      box-sizing: border-box !important;
    }
    html[data-ra-shell] { background: #F2F0EA !important; }
    form[data-ra-shell] {
      max-width: 568px !important; margin: 0 auto !important;
      padding: 12px 24px 20px !important; position: relative !important;
    }
    [data-ra-decoration] { display: none !important; }
    [data-ra-shell] .form-group { margin: 0 0 18px !important; padding: 0 !important; }
    [data-ra-shell] .input-group {
      width: 100% !important; min-width: 0 !important; position: relative !important;
      background: transparent !important; box-shadow: none !important; border: none !important;
    }
    input[data-ra-field] {
      width: 100% !important; min-width: 0 !important; height: 48px !important;
      background: #FFFEFC !important; border-radius: 12px !important;
      border: 1px solid #E0DDD4 !important; box-sizing: border-box !important;
      padding: 0 14px !important; text-indent: 0 !important;
      color: #181816 !important; caret-color: #181816 !important;
      -webkit-text-fill-color: currentColor !important;
      font-size: 16px !important; line-height: normal !important;
      outline: 0 !important; box-shadow: none !important;
      scroll-margin: 14px;
    }
    input[data-ra-field]:focus {
      border: 1.5px solid #181816 !important;
      box-shadow: inset 0 0 0 .5px #181816 !important;
    }
    input[data-ra-field]::placeholder { opacity: 0 !important; }
    input[data-ra-action] { padding-right: 46px !important; }
    [data-ra-tool] {
      position: absolute; z-index: 6; width: 44px; height: 44px;
      border: none; padding: 0; background: transparent; color: #64615A;
      font-size: 14px; cursor: pointer;
    }
    [data-ra-tool=student] { font-size: 22px; }
    [data-ra-tool=secret]::before, [data-ra-tool=secret]::after {
      content: ''; position: absolute; top: 50%; left: 50%; transform: translate(-50%, -50%);
    }
    [data-ra-tool=secret]::before {
      width: 19px; height: 13px; border: 1.5px solid; border-radius: 70% 20%;
      transform: translate(-50%,-50%) rotate(45deg);
    }
    [data-ra-tool=secret]::after {
      width: 7px; height: 7px; border-radius: 50%; border: 1.5px solid;
    }
    [data-ra-tool=secret][aria-pressed=true]::after {
      background: currentColor;
    }
    [data-ra-field=student]:placeholder-shown ~ [data-ra-tool=student],
    [data-ra-tool][hidden], [data-ra-label][hidden] { display: none !important; }
    [data-ra-label] {
      position: absolute; z-index: 5; pointer-events: none; padding: 0 4px;
      background: #FFFEFC; color: #64615A; font-size: 16px; line-height: 18px;
      transform-origin: left center; transform: translateY(-50%);
      transition: transform 220ms cubic-bezier(.33,1,.68,1), color 220ms;
    }
    [data-ra-field=student]:is(:focus,:not(:placeholder-shown)) ~ [data-ra-label=student],
    [data-ra-field=secret]:is(:focus,:not(:placeholder-shown)) ~ [data-ra-label=secret],
    [data-ra-field=code]:is(:focus,:not(:placeholder-shown)) ~ [data-ra-label=code] {
      transform: translateY(calc(-50% - 24px)) scale(.78);
      color: #181816; font-weight: 500;
      background: linear-gradient(#F2F0EA 50%, #FFFEFC 50%);
    }
    :where([data-ra-pair]:not([hidden])) { display: flex; }
    [data-ra-pair] { align-items: center !important; gap: 10px; }
    [data-ra-shell] [data-ra-entry] {
      flex: 1 1 0 !important; min-width: 0 !important; width: auto !important;
      margin: 0 !important; padding: 0 !important; float: none !important;
    }
    [data-ra-shell] [data-ra-image-box] {
      position: static !important; flex: 0 0 auto !important;
      max-width: 44% !important; width: auto !important;
      margin: 0 !important; padding: 0 !important; float: none !important;
    }
    img[data-ra-picture] {
      position: static !important; height: 48px !important; width: auto !important;
      object-fit: contain !important; vertical-align: middle; max-width: 100%;
      box-sizing: border-box !important; margin: 0 !important;
      background: #FFFEFC; border: 1px solid #E0DDD4 !important; border-radius: 12px !important;
    }
    [data-ra-submit] {
      background: #181816 !important; color: #FFFEFC !important; width: 100% !important;
      height: 48px !important; border-radius: 12px !important; border: none !important;
      box-shadow: none !important; padding: 0 !important; font-size: 16px !important;
    }
    [data-ra-submit]:disabled { background: #E9E6DE !important; color: #64615A !important; }
    button[data-ra-submit][aria-busy=true] {
      position: relative;
      color: transparent !important;
      background: #181816 !important;
    }
    button[data-ra-submit][aria-busy=true]::after {
      content: ''; position: absolute; inset: 0; margin: auto;
      width: 18px; height: 18px; border-radius: 50%;
      border: 2px solid #FFFEFC; border-right-color: transparent;
      animation: ra-spin .8s linear infinite;
    }
    @keyframes ra-spin { to { transform: rotate(360deg); } }
    :is(#tips, .alert-danger, .tips, .error):not(:empty) {
      color: #C2410C !important; background: #FFF1E8 !important; border-radius: 10px;
      padding: 8px 12px; overflow-wrap: anywhere;
    }
    @media (prefers-reduced-motion: reduce) { [data-ra-label] { transition: none; } }
  `;
  document.head.appendChild(sheet);
  if (!sheet.sheet) { sheet.remove(); return -6; }
  const undo = [];
  const mark = (node, name, tag = '') => {
    const attr = 'data-ra-' + name;
    node.setAttribute(attr, tag);
    undo.push(() => node.removeAttribute(attr));
  };
  const viewport = document.querySelector('meta[name=viewport]');
  const meta = viewport || document.createElement('meta');
  const original = meta.content;
  const observer = new ResizeObserver(positionLabels);
  const labels = [];
  function positionLabels() {
    for (let i = 0; i < labels.length; i++) {
      const entry = labels[i];
      const field = entry[0];
      const label = entry[1];
      const tool = entry[2];
      label.hidden = !visible(field);
      if (tool) tool.hidden = label.hidden;
      if (label.hidden) continue;
      label.style.left = (field.offsetLeft + 10) + 'px';
      label.style.top = (field.offsetTop + field.offsetHeight / 2) + 'px';
      if (tool) {
        tool.style.left = (field.offsetLeft + field.offsetWidth - 46) + 'px';
        tool.style.top = (field.offsetTop + field.offsetHeight / 2 - 22) + 'px';
      }
    }
  }
  function addTool(field, name) {
    if (name === 'code' || field.readOnly || field.disabled ||
        field.parentElement.querySelector('.input-group-btn, .show-password, [aria-label="显示密码"]')) return;
    const tool = document.createElement('button');
    tool.type = 'button';
    tool.dataset.raTool = name;
    mark(field, 'action');
    if (name === 'student') {
      tool.textContent = '×';
      tool.setAttribute('aria-label', '清除学号');
      tool.onclick = () => {
        if (field.readOnly || field.disabled) return;
        field.value = '';
        field.focus();
        field.dispatchEvent(new Event('input', {bubbles:true}));
      };
    } else {
      const toggle = shown => {
        field.type = shown ? 'text' : 'password';
        tool.setAttribute('aria-label', shown ? '隐藏密码' : '显示密码');
        tool.setAttribute('aria-pressed', String(shown));
      };
      toggle(false);
      tool.onclick = () => toggle(field.type === 'password');
      const conceal = event => {
        if (event.relatedTarget !== field && event.relatedTarget !== tool) toggle(false);
      };
      field.addEventListener('blur', conceal);
      tool.addEventListener('blur', conceal);
      undo.push(() => {
        field.removeEventListener('blur', conceal);
        toggle(false);
      });
    }
    tool.onmousedown = event => event.preventDefault();
    field.parentElement.appendChild(tool);
    undo.push(() => tool.remove());
    return tool;
  }
  const decorate = (field, name, title) => {
    mark(field, 'field', name);
    if (name === 'student' && !field.hasAttribute('enterkeyhint')) {
      field.setAttribute('enterkeyhint', 'next');
      undo.push(() => field.removeAttribute('enterkeyhint'));
    }
    if (!field.hasAttribute('placeholder')) {
      field.setAttribute('placeholder', ' ');
      undo.push(() => field.removeAttribute('placeholder'));
    }
    const label = document.createElement('span');
    label.setAttribute('aria-hidden', 'true');
    label.dataset.raLabel = name;
    label.textContent = title;
    field.parentElement.appendChild(label);
    labels.push([field, label, addTool(field, name)]);
    observer.observe(field);
    undo.push(() => label.remove());
  };
  const restore = () => {
    observer.disconnect();
    for (let i = undo.length - 1; i >= 0; i--) undo[i]();
    if (viewport) meta.content = original;
    else meta.remove();
    sheet.remove();
  };
  sheet.addEventListener('renai-restore', restore, {once:true});
  try {
    meta.name = 'viewport';
    meta.content = 'width=device-width, initial-scale=1';
    if (!viewport) document.head.appendChild(meta);
    for (let node = form; node; node = node.parentElement) mark(node, 'shell');
    const interactive = 'a,button,input,select,textarea,[onclick],[role=button]';
    const decoNodes = document.querySelectorAll('.sl_log_top,.sl_log_lf,.sl_log_foot,.sl_log_footer,.footer,#footerID,.copyright,footer,.input-group-addon:first-child,.input-group-prepend:first-child,h5,.login-title');
    for (let i = 0; i < decoNodes.length; i++) {
      const node = decoNodes[i];
      if (node.matches('h5,.login-title') && node.textContent.trim() !== '用户登录') continue;
      if (node.matches(interactive) || node.querySelector(interactive + ',' + imageSelector)) continue;
      mark(node, 'decoration');
    }
    const initialSecretType = secret.type;
    if (secret.type !== 'password') {
      secret.type = 'password';
      undo.push(() => { secret.type = initialSecretType; });
    }
    decorate(student, 'student', '学号');
    decorate(secret, 'secret', '密码');
    mark(submit, 'submit');
    const code = form.querySelector('input:not([type=hidden]):is(#yzm,[name=yzm],[id*="yzm" i],[placeholder*="验证码"])');
    const image = form.querySelector(imageSelector);
    if (code) decorate(code, 'code', '验证码');
    if (image) mark(image, 'picture');
    if (code && image) {
      let row = code.parentElement;
      while (row && !row.contains(image)) row = row.parentElement;
      if (row && row !== form && !row.contains(secret) && !row.contains(student)) {
        mark(row, 'pair');
        for (let i = 0; i < row.children.length; i++) {
          const child = row.children[i];
          if (child.contains(code)) mark(child, 'entry');
          if (child.contains(image)) mark(child, 'image-box');
        }
      }
    }
    let userTouched = false;
    const unlockFocus = () => { userTouched = true; };
    window.addEventListener('pointerdown', unlockFocus, { capture: true, once: true, passive: true });
    window.addEventListener('touchstart', unlockFocus, { capture: true, once: true, passive: true });
    undo.push(() => {
      window.removeEventListener('pointerdown', unlockFocus, { capture: true });
      window.removeEventListener('touchstart', unlockFocus, { capture: true });
    });
    const formFields = form.querySelectorAll('input, textarea, select');
    for (let i = 0; i < formFields.length; i++) {
      const field = formFields[i];
      if (field.hasAttribute('autofocus')) {
        field.removeAttribute('autofocus');
        undo.push(() => field.setAttribute('autofocus', ''));
      }
      const origFocus = field.focus;
      field.focus = function(...args) {
        if (!userTouched) return;
        return origFocus.apply(this, args);
      };
      undo.push(() => {
        if (field.focus !== origFocus) delete field.focus;
      });
      if (document.activeElement === field) field.blur();
    }
    if (document.activeElement && typeof document.activeElement.blur === 'function') {
      document.activeElement.blur();
    }
    observer.observe(form);
    positionLabels();
    return layout();
  } catch (_) {
    restore();
    return -6;
  }
})()
''';
}
