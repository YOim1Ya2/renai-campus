import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/features/auth/login_page_style.dart';

void main() {
  test('only the campus portal login locations support compact styling', () {
    for (final url in [
      'http://jwgl.tjrac.edu.cn/',
      'https://jwgl.tjrac.edu.cn/xtgl/login_slogin.html?language=zh_CN',
    ]) {
      expect(LoginPageStyle.supports(url), isTrue);
    }
    for (final url in [
      'https://jwgl.tjrac.edu.cn/xtgl/index_initMenu.html',
      'https://jwgl.tjrac.edu.cn/xtgl/changePassword.html',
      'https://jwgl.tjrac.edu.cn.example.invalid/',
      'https://jwgl.tjrac.edu.cn:8443/',
      'https://example.invalid@jwgl.tjrac.edu.cn/',
      'about:blank',
      'invalid',
    ]) {
      expect(LoginPageStyle.supports(url), isFalse);
    }
  });

  test('only compact and challenge status codes enable the styled page', () {
    for (final code in [1, '1']) {
      expect(LoginLayout.parse(code), LoginLayout.compact);
    }
    for (final code in [2, '2']) {
      expect(LoginLayout.parse(code), LoginLayout.challenge);
    }
    for (final code in [null, false, 0, 3, '', 'unknown']) {
      expect(LoginLayout.parse(code), LoginLayout.original);
    }
  });

  test('apply remains pinned to light mode and script(dark: true) adapts colors', () {
    expect(LoginPageStyle.script(), LoginPageStyle.apply);
    expect(LoginPageStyle.script(dark: false), LoginPageStyle.apply);
    expect(LoginPageStyle.apply, contains('background: #F6F5F0 !important;'));
    expect(LoginPageStyle.apply, contains('background: #FCFBF8 !important;'));
    expect(LoginPageStyle.apply, contains('background: #181816 !important;'));

    final dark = LoginPageStyle.script(dark: true);
    expect(dark, contains('background: #141413 !important;'));
    expect(dark, contains('background: #1F1F1D !important;'));
    expect(dark, contains('color: #F5F4EF !important;'));
    expect(dark, contains('background: #33322F !important;'));
    expect(dark, contains('renai-restore'));

    // Captcha image keeps a soft light backing pad in dark mode for legibility.
    final pictureRule = RegExp(r'img\[data-ra-picture\]\s*\{([^}]+)\}')
        .firstMatch(dark);
    expect(pictureRule, isNotNull);
    expect(pictureRule!.group(1), contains('background: #F6F5F0 !important;'));
    expect(pictureRule.group(1), contains('padding: 3px 6px !important;'));
  });
}
