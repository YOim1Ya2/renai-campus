"""Run with python test/water_dom_test.py (Playwright and Chromium). No live requests."""
import shutil
import unittest
from pathlib import Path

from playwright.sync_api import sync_playwright

SCRIPT = (Path(__file__).resolve().parents[1] / "android/app/src/main/assets/water/dom.js").read_text()
DETAIL = "<h1>我的用水码</h1><p>有效时间360分钟</p><p>可以同时在多台设备上使用</p><p>示例 12345</p>"


class WaterDomTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.runner = sync_playwright().start()
        cls.browser = cls.runner.chromium.launch(executable_path=shutil.which("chromium"))

    @classmethod
    def tearDownClass(cls):
        cls.browser.close()
        cls.runner.stop()

    def setUp(self):
        self.page = self.browser.new_page(viewport={"width": 390, "height": 800})
        self.addCleanup(self.page.close)
        self.page.route("**/*", lambda route: route.fulfill(content_type="text/html", body="<body></body>"))
        self.page.goto("http://example.invalid/")
        self.page.evaluate("window.inspectWater = " + SCRIPT)

    def poll(self, action="initial", enter=True):
        return self.page.evaluate("args => inspectWater(...args)", [action, enter])

    def test_menu_then_acquire(self):
        self.page.set_content("""
            扫码用水 浴室拥挤度 账单查询
            <button onclick="throw Error()">查看用水码</button>
            <div role="button" onclick="sessionStorage.setItem('visits', Number(sessionStorage.visits || 0)+1)">
              <img><span style="pointer-events:none">用水码</span>
            </div>
            <button hidden>用水码</button>""")
        self.assertEqual(self.poll(), {"status": "entered"})
        self.assertIsNone(self.poll())
        self.assertIsNone(self.poll(enter=False))
        self.assertEqual(self.page.evaluate("sessionStorage.visits"), "1")
        self.page.evaluate("location.hash = 'detail'")
        self.page.set_content(DETAIL + '<button onclick="this.textContent=sessionStorage.visits">点击获取</button>')
        self.assertEqual(self.poll(enter=False), {"status": "clicked"})
        self.assertEqual(self.page.locator("button").inner_text(), "1")
        self.assertIsNone(self.poll("observe"))
        self.page.set_content(DETAIL + "<p>012345</p>剩余可用设备数：0")
        active = self.poll("observe")
        self.assertEqual((active["prefix"], active["suffix"], active["remainingUses"]), ("01", "2345", 0))

    def test_split_retry_and_end(self):
        slots = "".join(f"<div>{digit}</div>" for digit in "028451")
        self.page.set_content(DETAIL + f"<section>{slots}</section>" + """
            可用 <b>50</b> 次
            <button onclick="document.querySelector('section').innerText='029876'">重新获取</button>
            <button onclick="document.querySelector('dialog').showModal()">立即结束</button>
            <dialog>确定结束？<button onclick="document.body.innerHTML='我的用水码&lt;button&gt;点击获取&lt;/button&gt;'">确认</button></dialog>""")
        active = self.poll()
        self.assertEqual((active["prefix"], active["suffix"], active["remainingUses"]), ("02", "8451", 50))
        self.assertEqual(self.poll("reacquire"), {"status": "clicked"})
        self.assertEqual(self.poll("observe")["suffix"], "9876")
        self.assertEqual(self.poll("end"), {"status": "clicked"})
        self.page.get_by_text("点击获取").wait_for(timeout=2000)
        self.assertEqual(self.poll("observe")["status"], "ended")
        self.assertEqual(self.poll("acquire"), {"status": "clicked"})

    def test_mixed_layout_and_existing_code(self):
        self.page.set_content(DETAIL + """
            <section><span>0</span><span>5</span><div>8</div><span>7</span><span>6</span><span>4</span></section>
            剩余使用次数：8<button onclick="this.remove()">点击获取</button>""")
        active = self.poll()
        self.assertEqual((active["prefix"], active["suffix"], active["remainingUses"]), ("05", "8764", 8))
        self.assertEqual(self.page.locator("button").count(), 1)

    def test_auth_errors_preempt_clicks(self):
        for message in ["缺少必要参数", "融合 Token"]:
            self.page.set_content(DETAIL + message + "<button>点击获取</button>")
            self.assertEqual(
                self.poll(),
                {
                    "status": "need_manual",
                    "message": "链接缺少融合凭证，请重新粘贴最初的一级入口链接",
                },
            )

    def test_noise_and_cooldown(self):
        for noise in ["", "12345<br>1 台", "1234567", "360 分钟 360 分钟"]:
            self.page.set_content(DETAIL + noise)
            self.assertIsNone(self.poll())
        self.page.set_content(DETAIL + "<p>035791</p>剩余 2 台设备<button>重新获取（19秒）</button>")
        active = self.poll()
        self.assertEqual((active["remainingUses"], active["cooldownSeconds"]), (2, 19))
        self.assertIsNone(self.poll("reacquire"))

    def test_placeholder_and_instruction_digits_are_ignored(self):
        for placeholder in ["123456", "654321", "000000", "111111"]:
            self.page.set_content(DETAIL + f"<p>{placeholder}</p><p>可用 5 次</p>")
            self.assertIsNone(self.poll())
        self.page.set_content(
            DETAIL + "<p>1点击按钮 2输入用水码 示例 12345</p><p>023456</p><p>可用 5 次</p>"
        )
        active = self.poll()
        self.assertEqual((active["prefix"], active["suffix"]), ("02", "3456"))

    def test_nearest_non_placeholder_code_wins(self):
        self.page.set_content(
            DETAIL + "<p>023456</p><p>说明文字若干</p><p>我的用水码</p><p>098765</p><p>可用 5 次</p>"
        )
        active = self.poll()
        self.assertEqual((active["prefix"], active["suffix"]), ("09", "8765"))


if __name__ == "__main__":
    unittest.main()
