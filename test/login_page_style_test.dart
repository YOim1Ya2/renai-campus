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
}
