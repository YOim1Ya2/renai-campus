import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/features/auth/login_page_style.dart';

void main() {
  test('only the campus portal login locations support compact styling', () {
    for (final url in [
      'http://jwgl.tjrac.edu.cn/',
      'http://jwgl.tjrac.edu.cn/;jsessionid=E302451B0965049F',
      'https://jwgl.tjrac.edu.cn/xtgl/login_slogin.html?language=zh_CN',
      'http://jwgl.tjrac.edu.cn/xtgl/login_slogin.html;jsessionid=ABC123?language=zh_CN',
    ]) {
      expect(LoginPageStyle.supports(url), isTrue, reason: url);
    }
    for (final url in [
      'https://jwgl.tjrac.edu.cn/xtgl/index_initMenu.html',
      'https://jwgl.tjrac.edu.cn/xtgl/index_initMenu.html;jsessionid=ABC123',
      'https://jwgl.tjrac.edu.cn/xtgl/changePassword.html',
      'https://jwgl.tjrac.edu.cn.example.invalid/',
      'https://jwgl.tjrac.edu.cn:8443/',
      'https://example.invalid@jwgl.tjrac.edu.cn/',
      'about:blank',
      'invalid',
    ]) {
      expect(LoginPageStyle.supports(url), isFalse, reason: url);
    }
  });

  test('status code parsing supports Android WebView numeric and quoted outputs', () {
    for (final code in [1, 1.0, '1', '"1"', " '1' "]) {
      expect(LoginLayout.parse(code), LoginLayout.compact, reason: '$code');
      expect(LoginLayout.parseCode(code), 1, reason: '$code');
    }
    for (final code in [2, 2.0, '2', '"2"']) {
      expect(LoginLayout.parse(code), LoginLayout.challenge, reason: '$code');
      expect(LoginLayout.parseCode(code), 2, reason: '$code');
    }
    for (final code in [null, false, 0, -1, -5, -10, 3, '', 'unknown']) {
      expect(LoginLayout.parse(code), LoginLayout.original, reason: '$code');
    }

    // Retryable diagnostic codes cover transient hidden body / async DOM init.
    expect(LoginLayout.isRetryableCode(-10), isTrue);
    expect(LoginLayout.isRetryableCode(-2), isTrue);
    expect(LoginLayout.isRetryableCode(-3), isTrue);
    expect(LoginLayout.isRetryableCode(-4), isTrue);
    expect(LoginLayout.isRetryableCode(-1), isFalse);
    expect(LoginLayout.isRetryableCode(-5), isFalse);
    expect(LoginLayout.isRetryableCode(-6), isFalse);
    expect(LoginLayout.isRetryableCode(0), isFalse);
    expect(LoginLayout.isRetryableCode(null), isFalse);
  });

  test('apply matches real Zhengfang V9 DOM structure, hidden body, and focus guard', () {
    // Real Zhengfang V9 login snippet captured from jwgl.tjrac.edu.cn.
    const zhengfangSnippet = '''
      <body style="background:#fafafa; display: none;">
        <form action="/xtgl/login_slogin.html" method="post">
          <input type="password" style="display: none;" autocomplete="off"/>
          <input type="text" class="form-control" name="yhm" id="yhm" placeholder="用户名">
          <input type="password" name="mm" id="hidMm" style="display:none">
          <input type="text" class="form-control" name="mm" id="mm" placeholder="密码" onfocus="this.type='password'">
          <input type="password" style="display:none;">
          <input name="yzm" type="text" id="yzm" placeholder="验证码">
          <img id="yzmPic" name="yzmPic" onclick="javascript:refreshCode();" />
          <button type="button" class="btn btn-primary btn-block" id="dl">登 录</button>
        </form>
        <div id="footerID" class="footer"></div>
      </body>
    ''';
    expect(zhengfangSnippet, contains('display: none;'));
    expect(zhengfangSnippet, contains('id="mm"'));
    expect(zhengfangSnippet, contains('id="hidMm"'));
    expect(zhengfangSnippet, contains('id="dl"'));
    expect(zhengfangSnippet, contains('id="yzmPic"'));

    expect(LoginPageStyle.apply, contains("location.pathname.split(';')[0]"));
    expect(
      LoginPageStyle.apply,
      contains("getComputedStyle(document.body).display === 'none'"),
    );
    expect(
      LoginPageStyle.apply,
      contains(
        'window.innerWidth === 0 || window.innerHeight === 0) return -10;',
      ),
    );
    expect(
      LoginPageStyle.apply,
      contains(
        "const secretSelector = 'input#mm, input[name=mm], input[type=password]'",
      ),
    );
    expect(LoginPageStyle.apply, contains('node instanceof Element'));
    expect(LoginPageStyle.apply, contains("style.display !== 'none'"));
    expect(LoginPageStyle.apply, contains('visibleSecretCount !== 1'));
    // Guard against Zhengfang's jquery.extends.contact-min.js monkey-patching Array.prototype.find.
    expect(LoginPageStyle.apply, isNot(contains('Array.from(')));
    expect(LoginPageStyle.apply, isNot(contains('.find(visible)')));
    expect(
      LoginPageStyle.apply,
      contains(
        "button#dl, input#dl, #dl, button[type=submit], input[type=submit]",
      ),
    );
    expect(LoginPageStyle.apply, contains("secret.type = 'password'"));
    expect(LoginPageStyle.apply, contains('.footer,#footerID'));
    expect(
      LoginPageStyle.apply,
      contains('[data-ra-shell] [data-ra-image-box]'),
    );
    // Anti-autofocus guard intercepts scripted .focus() before real touch.
    expect(LoginPageStyle.apply, contains("removeAttribute('autofocus')"));
    expect(LoginPageStyle.apply, contains("'pointerdown'"));
    expect(LoginPageStyle.apply, contains("'touchstart'"));
    expect(LoginPageStyle.apply, contains('if (!userTouched) return;'));
    expect(LoginPageStyle.apply, contains('.blur()'));
  });

  test('apply remains pinned to light mode and script(dark: true) adapts colors', () {
    expect(LoginPageStyle.script(), LoginPageStyle.apply);
    expect(LoginPageStyle.script(dark: false), LoginPageStyle.apply);
    expect(LoginPageStyle.apply, contains('background: #F2F0EA !important;'));
    expect(LoginPageStyle.apply, contains('background: #FFFEFC !important;'));
    expect(LoginPageStyle.apply, contains('color: #64615A;'));
    expect(
      LoginPageStyle.apply,
      contains('border: 1px solid #E0DDD4 !important;'),
    );
    expect(LoginPageStyle.apply, contains('background: #181816 !important;'));

    final dark = LoginPageStyle.script(dark: true);
    expect(dark, contains('background: #141413 !important;'));
    expect(dark, contains('background: #1F1F1D !important;'));
    expect(dark, contains('color: #F5F4EF !important;'));
    expect(dark, contains('background: #33322F !important;'));
    expect(dark, contains('renai-restore'));
    expect(dark, contains('visibleSecretCount !== 1'));
    expect(dark, isNot(contains('.find(visible)')));
    expect(dark, contains('[data-ra-shell] [data-ra-image-box]'));

    // Captcha image keeps a soft light backing pad in dark mode for legibility.
    final pictureRule = RegExp(r'img\[data-ra-picture\]\s*\{([^}]+)\}')
        .firstMatch(dark);
    expect(pictureRule, isNotNull);
    expect(pictureRule!.group(1), contains('background: #F2F0EA !important;'));
    expect(pictureRule.group(1), contains('padding: 3px 6px !important;'));
  });

  test(
    'keyboardPaddingScript injects and removes static WebView scroll pad',
    () {
    final open = LoginPageStyle.keyboardPaddingScript(320.4);
    expect(open, contains('renai-kb-pad'));
    expect(open, contains('padding-bottom: 320px !important;'));

    final closed = LoginPageStyle.keyboardPaddingScript(0);
    expect(closed, contains('renai-kb-pad'));
    expect(closed, contains('if (pad) pad.remove();'));
    },
  );
}
