import 'dart:convert';

enum JwxtLoginErrorKind { none, captcha, credentials, other }

/// 正方教务登录页（WebView）自动回填、验证码聚焦与错误状态识别辅助脚本。
///
/// 安全约束：
/// - 所有脚本严格限制仅在官方教务域名 `jwgl.tjrac.edu.cn` 登录路径下运行；
/// - 密码框回填前强制设为 `type = 'password'` 密文掩码，绝不自动明文展示；
/// - 兼容正方前端 `jquery.extends.contact-min.js` 对 `Array.prototype` 的污染，
///   仅使用普通索引循环，不依赖 `Array.prototype.find` / `Array.from`；
/// - 绝不通过 `console.log` 输出任何凭据。
abstract final class JwxtLoginAutofill {
  static const jsChannelName = 'RenaiJwxtForm';

  /// 将登录页可见的错误提示文案分类为验证码错误、账密错误或其他。
  static JwxtLoginErrorKind classifyError(String? rawMessage) {
    final text = rawMessage?.trim() ?? '';
    if (text.isEmpty) return JwxtLoginErrorKind.none;

    if (text.contains('验证码') ||
        text.contains('校验码') ||
        text.contains('图形码')) {
      return JwxtLoginErrorKind.captcha;
    }

    // 空输入提示不属于账密失效，避免误删已保存密码。
    final isBlankPrompt =
        (text.contains('请输入') || text.contains('不能为空')) &&
        !text.contains('不正确') &&
        !text.contains('错误') &&
        !text.contains('不存在') &&
        !text.contains('失效');
    if (isBlankPrompt) {
      return JwxtLoginErrorKind.other;
    }

    const credentialHints = [
      '用户名或密码',
      '账号或密码',
      '学号或密码',
      '密码不正确',
      '密码错误',
      '用户名不正确',
      '用户名错误',
      '用户名不存在',
      '用户不存在',
      '账号不存在',
      '账号错误',
      '学号不存在',
      '口令错误',
      '口令不正确',
      '认证失败',
    ];
    for (final hint in credentialHints) {
      if (text.contains(hint)) {
        return JwxtLoginErrorKind.credentials;
      }
    }
    return JwxtLoginErrorKind.other;
  }

  /// 将任意字符串安全编码为可直接嵌入 JS 代码的字符串字面量。
  static String encodeJsString(String value) => jsonEncode(
    value,
  ).replaceAll('\u2028', r'\u2028').replaceAll('\u2029', r'\u2029');

  /// 解析 `runJavaScriptReturningResult` 返回的字符串结果（兼容 Android WebView 双重 JSON 引号）。
  static String decodeJsStringResult(Object? result) {
    if (result == null) return '';
    if (result is String) {
      final trimmed = result.trim();
      if (trimmed.isEmpty || trimmed == 'null' || trimmed == 'undefined') {
        return '';
      }
      if (trimmed.startsWith('"') && trimmed.endsWith('"')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is String) return decoded.trim();
        } catch (_) {
          // Fall back to stripping outer quotes.
        }
      }
      return trimmed;
    }
    return '';
  }

  static const _originAndDomPrelude = r'''
  const origin = location.origin;
  const cleanPath = location.pathname.split(';')[0];
  if ((origin !== 'http://jwgl.tjrac.edu.cn' && origin !== 'https://jwgl.tjrac.edu.cn')
      || (cleanPath !== '/' && cleanPath !== '/xtgl/login_slogin.html')
      || !document.body) return '';

  const visible = node => {
    if (!(node instanceof Element) || node.type === 'hidden' || node.hidden) return false;
    const style = getComputedStyle(node);
    return style.display !== 'none' &&
        style.visibility !== 'hidden' &&
        node.getClientRects().length > 0;
  };
  const findVisible = (root, selector) => {
    const list = root.querySelectorAll(selector);
    for (let i = 0; i < list.length; i++) {
      if (visible(list[i])) return list[i];
    }
    return null;
  };
  const secretSelector = 'input#mm, input[name=mm], input[type=password]';
  const studentSelector = 'input#yhm, input[name=yhm], input[id*="yhm" i]';
  const codeSelector = 'input:not([type=hidden]):is(#yzm, [name=yzm], [id*="yzm" i], [placeholder*="验证码"])';
  const imageSelector = 'img#yzmPic, img[id*="yzm" i], img[src*="kaptcha" i], img[src*="yzm" i], img[alt*="验证码"]';
  const submitSelector = 'button#dl, input#dl, #dl, button[type=submit], input[type=submit]';
  const errorSelector = '#tips, .alert-danger, .tips, .error';

  const secret = findVisible(document, secretSelector);
  const form = (secret && secret.form) || document;
  const student = findVisible(form, studentSelector);
  const code = findVisible(form, codeSelector);
  const image = findVisible(form, imageSelector);
  const submit = findVisible(form, submitSelector);

  const setFieldValue = (field, value) => {
    if (!field) return;
    const proto = window.HTMLInputElement && window.HTMLInputElement.prototype;
    const desc = proto ? Object.getOwnPropertyDescriptor(proto, 'value') : null;
    if (desc && typeof desc.set === 'function') {
      desc.set.call(field, value);
    } else {
      field.value = value;
    }
    field.dispatchEvent(new Event('input', { bubbles: true }));
    field.dispatchEvent(new Event('change', { bubbles: true }));
  };

  const enforcePasswordMask = (field) => {
    if (!field) return;
    if (field.type !== 'password') {
      field.type = 'password';
    }
    if (field.parentElement) {
      const toggleBtn = field.parentElement.querySelector('[data-ra-tool=secret]');
      if (toggleBtn) {
        toggleBtn.setAttribute('aria-pressed', 'false');
        toggleBtn.setAttribute('aria-label', '显示密码');
      }
    }
  };

  const focusBypassingGuard = (field) => {
    if (!field || !visible(field)) return false;
    try {
      if (typeof field.scrollIntoView === 'function') {
        field.scrollIntoView({ block: 'center', behavior: 'instant' });
      }
      if (window.HTMLElement && window.HTMLElement.prototype && typeof window.HTMLElement.prototype.focus === 'function') {
        window.HTMLElement.prototype.focus.call(field);
      } else {
        field.focus();
      }
      if (typeof field.setSelectionRange === 'function' && field.type !== 'password') {
        const len = field.value ? field.value.length : 0;
        field.setSelectionRange(len, len);
      }
      return true;
    } catch (_) {
      return false;
    }
  };

  const refreshCaptchaImage = (force) => {
    if (!image) return false;
    const src = (image.getAttribute('src') || '').trim();
    const broken = !src || (image.complete && image.naturalWidth === 0);
    if (!force && !broken) return false;
    try {
      if (typeof window.refreshCode === 'function') {
        window.refreshCode();
        return true;
      }
    } catch (_) {}
    try {
      image.click();
      return true;
    } catch (_) {}
    return false;
  };

  const readVisibleError = () => {
    const nodes = document.querySelectorAll(errorSelector);
    for (let i = 0; i < nodes.length; i++) {
      const node = nodes[i];
      if (!visible(node)) continue;
      const text = (node.textContent || '').replace(/\s+/g, ' ').trim();
      if (text) return text;
    }
    return '';
  };
''';

  /// 幂等挂载登录表单监听与错误观察脚本，并返回当前可见的错误文案（无则空串）。
  static const String monitorAndReadErrorScript = '''
(() => {
$_originAndDomPrelude
  const post = (payload) => {
    try {
      const ch = window.$jsChannelName;
      if (ch && typeof ch.postMessage === 'function') {
        ch.postMessage(JSON.stringify(payload));
      }
    } catch (_) {}
  };

  const readCreds = () => ({
    studentId: student ? String(student.value || '') : '',
    password: secret ? String(secret.value || '') : '',
  });

  if (!window.__raJwxtCredMonitorInstalled) {
    window.__raJwxtCredMonitorInstalled = true;
    const onUserInput = () => {
      if (window.__raProgrammaticFill) return;
      const creds = readCreds();
      post({
        type: 'input',
        userEdited: true,
        studentId: creds.studentId,
        password: creds.password,
      });
    };
    if (student) {
      student.addEventListener('input', onUserInput, { passive: true });
      student.addEventListener('change', onUserInput, { passive: true });
    }
    if (secret) {
      secret.addEventListener('input', onUserInput, { passive: true });
      secret.addEventListener('change', onUserInput, { passive: true });
    }

    const emitSubmit = () => {
      const creds = readCreds();
      post({
        type: 'submit',
        studentId: creds.studentId,
        password: creds.password,
      });
    };
    if (submit) {
      submit.addEventListener('click', emitSubmit, { capture: true, passive: true });
    }
    if (form && form !== document) {
      form.addEventListener('submit', emitSubmit, { capture: true, passive: true });
    }
    document.addEventListener('keydown', (event) => {
      if (event && event.key === 'Enter') emitSubmit();
    }, { capture: true, passive: true });

    let lastErrorText = readVisibleError();
    if (typeof MutationObserver === 'function') {
      const observer = new MutationObserver(() => {
        const current = readVisibleError();
        if (current && current !== lastErrorText) {
          lastErrorText = current;
          post({ type: 'error', message: current });
        } else if (!current) {
          lastErrorText = '';
        }
      });
      const errNodes = document.querySelectorAll(errorSelector);
      for (let i = 0; i < errNodes.length; i++) {
        observer.observe(errNodes[i], {
          childList: true,
          characterData: true,
          subtree: true,
          attributes: true,
        });
      }
    }
  }
  return readVisibleError();
})()
''';

  /// 自动回填学号与密码（强制密码框密文掩码），按需确保验证码已拉取并将焦点切到验证码框。
  static String autofillScript({
    required String studentId,
    required String password,
    required bool focusCaptcha,
    bool ensureCaptchaLoaded = true,
  }) {
    final encodedId = encodeJsString(studentId);
    final encodedPwd = encodeJsString(password);
    return '''
(() => {
$_originAndDomPrelude
  if (!student || !secret) return 'missing_fields';
  window.__raProgrammaticFill = true;
  try {
    enforcePasswordMask(secret);
    setFieldValue(student, $encodedId);
    setFieldValue(secret, $encodedPwd);
    enforcePasswordMask(secret);
  } finally {
    window.__raProgrammaticFill = false;
  }
  if (${ensureCaptchaLoaded ? 'true' : 'false'}) {
    refreshCaptchaImage(false);
  }
  if (${focusCaptcha ? 'true' : 'false'} && code) {
    if (focusBypassingGuard(code)) return 'focused_captcha';
  }
  return code ? 'filled_with_captcha' : 'filled_no_captcha';
})()
''';
  }

  /// 欢迎屏退出进入登录页后，将焦点切到验证码框并确保验证码图已加载。
  static const String focusCaptchaScript = '''
(() => {
$_originAndDomPrelude
  refreshCaptchaImage(false);
  if (code && focusBypassingGuard(code)) return 'focused_captcha';
  return 'no_captcha';
})()
''';

  /// 验证码错误后的恢复脚本：保留学号与密码（密文掩码），清空验证码框、按需刷新验证码并保持焦点在验证码框。
  static String captchaErrorScript({
    required String studentId,
    required String password,
    required bool focusCaptcha,
    required bool refreshCaptcha,
  }) {
    final encodedId = encodeJsString(studentId);
    final encodedPwd = encodeJsString(password);
    return '''
(() => {
$_originAndDomPrelude
  window.__raProgrammaticFill = true;
  try {
    if (student && $encodedId) {
      setFieldValue(student, $encodedId);
    }
    if (secret && $encodedPwd) {
      enforcePasswordMask(secret);
      setFieldValue(secret, $encodedPwd);
      enforcePasswordMask(secret);
    } else if (secret) {
      enforcePasswordMask(secret);
    }
    if (code) {
      setFieldValue(code, '');
    }
  } finally {
    window.__raProgrammaticFill = false;
  }
  refreshCaptchaImage(${refreshCaptcha ? 'true' : 'false'});
  if (${focusCaptcha ? 'true' : 'false'} && code) {
    if (focusBypassingGuard(code)) return 'captcha_refocused';
  }
  return 'captcha_handled';
})()
''';
  }

  /// 账号或密码错误后的恢复脚本：保留学号，清空密码框（保持密文掩码），并将焦点切回密码框。
  static String credentialErrorScript({
    required String studentId,
    required bool focusPassword,
  }) {
    final encodedId = encodeJsString(studentId);
    return '''
(() => {
$_originAndDomPrelude
  window.__raProgrammaticFill = true;
  try {
    if (student && $encodedId) {
      setFieldValue(student, $encodedId);
    }
    if (secret) {
      enforcePasswordMask(secret);
      setFieldValue(secret, '');
      enforcePasswordMask(secret);
    }
    if (code) {
      setFieldValue(code, '');
    }
  } finally {
    window.__raProgrammaticFill = false;
  }
  if (${focusPassword ? 'true' : 'false'} && secret) {
    if (focusBypassingGuard(secret)) return 'password_refocused';
  }
  return 'credential_handled';
})()
''';
  }
}
