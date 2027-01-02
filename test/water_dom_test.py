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
        self.page = self.browser.new_page(viewport={"width": 390, "height": 800}, device_scale_factor=2, has_touch=True)
        self.addCleanup(self.page.close)
        self.page.route("**/*", lambda route: route.fulfill(content_type="text/html", body="<body></body>"))
        self.page.goto("http://example.invalid/")
        self.page.evaluate("window.inspectWater = " + SCRIPT)

    def poll(self, action="initial", enter=True, allow_action=True, entry_attempt=0):
        return self.page.evaluate(
            "args => inspectWater(...args)", [action, enter, allow_action, entry_attempt]
        )

    def tap(self, kind, action="initial", enter=True, entry_attempt=0):
        event = self.poll(action, enter, entry_attempt=entry_attempt)
        self.assertEqual((event["status"], event["kind"], event["dpr"]), ("need_tap", kind, 2))
        self.assertEqual((event["vw"], event["vh"]), (390, 800))
        self.page.touchscreen.tap(event["x"], event["y"])
        return event

    def test_menu_then_acquire(self):
        self.page.set_content("""
            扫码用水 浴室拥挤度 账单查询
            <button onclick="throw Error()">查看用水码</button>
            <div role="button" onclick="sessionStorage.setItem('visits', Number(sessionStorage.visits || 0)+1)">
              <img><span style="pointer-events:none">用水码</span>
            </div>
            <button hidden>用水码</button>""")
        self.assertTrue(self.tap("entry")["hasEntryBtn"])
        self.assertEqual(self.poll()["status"], "waiting")
        self.assertEqual(self.poll(enter=False)["status"], "waiting")
        self.assertEqual(self.page.evaluate("sessionStorage.visits"), "1")
        self.page.evaluate("location.hash = 'detail'")
        self.page.set_content(DETAIL + '<button onclick="this.textContent=sessionStorage.visits">点击获取</button>')
        # Entering with no active code must stay in ready state and never auto-click acquire.
        ready = self.poll("initial", enter=False)
        self.assertEqual(ready["status"], "ready")
        self.assertTrue(ready["hasAcquireBtn"])
        self.assertEqual(self.page.locator("button").inner_text(), "点击获取")
        self.assertTrue(self.tap("acquire", action="acquire", enter=False)["hasAcquireBtn"])
        self.assertEqual(self.page.locator("button").inner_text(), "1")
        self.assertEqual(self.poll("observe")["status"], "waiting")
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
        self.tap("reacquire", "reacquire")
        self.assertEqual(self.poll("observe")["suffix"], "9876")
        self.tap("end", "end")
        self.poll("end", allow_action=False)
        self.page.get_by_text("点击获取").wait_for(timeout=2000)
        self.assertEqual(self.poll("end")["status"], "ready")
        self.assertEqual(self.poll("observe")["status"], "ready")
        self.tap("acquire", "acquire")

    def test_standby_then_acquire_skips_hidden_spa_nodes(self):
        self.page.set_content(
            DETAIL
            + """
            <div style="display:none"><button id="hiddenAcquire1">点击获取</button></div>
            <div style="visibility:hidden"><button id="hiddenAcquire2">点击获取</button></div>
            <div style="opacity:0"><button id="hiddenAcquire3">点击获取</button></div>
            <button style="display:none">重新获取</button>
            <button style="opacity:0">立即结束</button>
            <button id="realAcquire" onclick="window.acquired = (window.acquired || 0) + 1; document.body.insertAdjacentHTML('beforeend', '<p>041234</p><p>可用 9 次</p>')">点击获取</button>
            <button style="width:0;height:0;overflow:hidden;padding:0;border:0">点击获取</button>
            """
        )
        for standby_goal in ("initial", "idle", "observe"):
            standby = self.poll(standby_goal, enter=False)
            self.assertEqual(standby["status"], "ready")
            self.assertTrue(standby["hasAcquireBtn"])
        self.assertIsNone(self.page.evaluate("window.acquired || null"))
        btn_box = self.page.locator("#realAcquire").bounding_box()
        event = self.tap("acquire", action="acquire", enter=False)
        self.assertAlmostEqual(event["x"], btn_box["x"] + btn_box["width"] / 2, delta=1)
        self.assertAlmostEqual(event["y"], btn_box["y"] + btn_box["height"] / 2, delta=1)
        self.assertEqual(self.page.evaluate("window.acquired"), 1)
        active = self.poll("acquire", enter=False)
        self.assertEqual((active["status"], active["prefix"], active["suffix"], active["remainingUses"]), ("active", "04", "1234", 9))

    def test_acquire_offscreen_and_non_overlay_wrapper_fallback(self):
        self.page.set_content(
            DETAIL
            + """
            <div style="height:1400px"></div>
            <div style="position:relative;height:48px">
              <button id="realAcquire" style="width:160px;height:44px"
                onclick="window.acquiredByFallback = true">点击获取</button>
              <div style="position:absolute;inset:0;height:48px"></div>
            </div>
            """
        )
        standby = self.poll("idle", enter=False)
        self.assertEqual(standby["status"], "ready")
        self.assertTrue(standby["hasAcquireBtn"])
        event = self.poll("acquire", enter=False)
        self.assertEqual((event["status"], event["kind"]), ("need_tap", "acquire"))
        self.assertTrue(event.get("preferFallback"))
        self.page.evaluate("window.__renaiWaterFallback('acquire')")
        self.assertTrue(self.page.evaluate("window.acquiredByFallback"))

    def test_end_confirm_then_end_button_gone_without_acquire_button_returns_ready(self):
        self.page.set_content(
            DETAIL
            + """
            <p>028451</p>
            <p>剩余可用设备数：10</p>
            <button id="endBtn">立即结束</button>
            <div id="modalRoot"></div>
            """
        )
        self.page.evaluate("""() => {
          document.getElementById('endBtn').addEventListener('click', () => {
            document.getElementById('modalRoot').innerHTML =
              '<div class="modal-mask"><div class="modal-box"><p>确定结束本次用水吗？</p>' +
              '<button id="cancelEnd">取消</button>' +
              '<button id="confirmEnd">结束用水</button></div></div>';
            document.getElementById('confirmEnd').addEventListener('click', () => {
              document.body.innerHTML = '<h1>我的用水码</h1><p>当前暂无生效用水码</p>';
            });
          });
        }""")
        self.tap("end", "end")
        # Confirm modal appears and is clicked automatically; after code & "立即结束" disappear,
        # ending completes even without a visible "点击获取" button.
        self.poll("end", allow_action=False)
        self.page.get_by_text("当前暂无生效用水码").wait_for(timeout=2000)
        self.page.evaluate("window.__renaiEnd.time -= 500")
        result = self.poll("end", allow_action=False)
        self.assertEqual(result["status"], "ready")
        self.assertFalse(result["hasAcquireBtn"])

    def test_end_then_acquire_reentry_and_reacquire_fallback(self):
        self.page.set_content(
            DETAIL
            + """
            <p>028451</p>
            <p>剩余可用设备数：10</p>
            <button id="endBtn">立即结束</button>
            <div id="modalRoot"></div>
            """
        )
        self.page.evaluate("""() => {
          document.getElementById('endBtn').addEventListener('click', () => {
            document.body.innerHTML = '<h1>我的用水码</h1><p>已结束本次用水</p>';
          });
        }""")
        self.tap("end", "end")
        self.page.get_by_text("已结束本次用水").wait_for(timeout=2000)
        self.page.evaluate("window.__renaiEnd.time -= 1100")
        ended = self.poll("end", allow_action=False)
        self.assertEqual(ended["status"], "ready")
        # Entering acquire while the post-end page lacks an acquire button reports inDetail=True & waiting
        # so native soft-reset can reload the cached first-level entry.
        missing = self.poll("acquire", enter=False)
        self.assertIn(missing["status"], ("waiting", "ready"))
        self.assertFalse(missing["hasAcquireBtn"])
        self.assertTrue(missing["inDetail"])
        # If the post-end page instead exposes a visible non-cooldown "重新获取" button with no active code,
        # goal=acquire clicks it directly.
        self.page.set_content(
            DETAIL
            + '<button onclick="document.body.insertAdjacentHTML(\'beforeend\', \'<p>056789</p><p>可用 6 次</p>\')">重新获取</button>'
        )
        self.tap("acquire", action="acquire", enter=False)
        active = self.poll("acquire", enter=False)
        self.assertEqual((active["status"], active["prefix"], active["suffix"]), ("active", "05", "6789"))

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
            result = self.poll("acquire")
            self.assertEqual(result["status"], "need_manual")
            self.assertEqual(result["reason"], "missing_auth")
            self.assertEqual(result["message"], "链接缺少融合凭证，请重新粘贴最初的一级入口链接")
        for message in ["登录已过期", "请先登录", "重新登录", "用户token为空", "token已过期"]:
            self.page.set_content(DETAIL + message + "<button>点击获取</button>")
            result = self.poll("initial")
            self.assertEqual(result["status"], "missing_auth")
            self.assertIn(result["reason"], ("missing_auth", "token_expired"))
        for message in ["因权限问题或行为非法", "您的访问被拒绝", "访问被拒绝", "403 Forbidden"]:
            self.page.set_content(DETAIL + message + "<button>点击获取</button>")
            result = self.poll("initial")
            self.assertEqual(result["status"], "blocked")
            self.assertIn("VPN", result["message"])

    def test_nested_frames_coordinates_and_diagnostics(self):
        self.page.set_content("""
          <iframe sandbox srcdoc="<button>用水码</button>"></iframe>
          <iframe id="outer" style="margin-left:12px;border:3px solid;height:350px"></iframe>""")
        outer = self.page.frames[-1]
        outer.set_content('<iframe style="margin:20px;border:4px solid;width:220px"></iframe>')
        child = outer.child_frames[0]
        child.set_content("""生活用水<button onclick="this.textContent=event.isTrusted">用水码</button>""")
        bounds = child.locator("button").bounding_box()
        event = self.tap("entry")
        self.assertEqual(event["iframeCount"], 3)
        self.assertAlmostEqual(event["x"], bounds["x"] + bounds["width"] / 2, delta=1)
        self.assertAlmostEqual(event["y"], bounds["y"] + bounds["height"] / 2, delta=1)
        self.assertEqual(child.locator("button").inner_text(), "true")
        child.set_content(DETAIL + "<button>点击获取</button>")
        self.assertEqual(self.poll("initial")["status"], "ready")
        self.assertTrue(self.tap("acquire", "acquire")["hasAcquireBtn"])
        child.set_content(DETAIL + "<p>023456</p> " + "private" * 50)
        active = self.poll()
        self.assertEqual(active["status"], "active")
        self.assertIn("######", active["pageSnippet"])
        self.assertNotRegex(active["pageSnippet"], r"[0-9a-zA-Z]")
        self.assertLessEqual(len(active["pageSnippet"]), 160)

    def test_frame_below_outer_title_and_persistent_menu(self):
        self.page.set_content("<h1>我的用水码</h1><button>用水码</button><iframe></iframe>")
        child = self.page.frames[-1]
        child.set_content("<button>点击获取</button>")
        self.assertEqual(self.poll("initial")["status"], "ready")
        self.assertEqual(self.poll("acquire")["kind"], "acquire")
        child.set_content("<div>023456</div><button>重新获取</button>")
        active = self.poll()
        self.assertEqual(active["status"], "active")
        self.assertEqual(active["suffix"], "3456")

    def test_icon_and_label_menu_card_rotation_and_tags(self):
        self.page.set_content("""
            <div style="display:flex;gap:8px">
              <div id="other1">扫码用水</div>
              <div id="other2">浴室拥挤度</div>
              <div id="other3">账单查询</div>
              <div class="secret-card" id="card99">
                <div class="icon-wrap">
                  <img id="iconImg" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=" width="48" height="48">
                </div>
                <p id="labelText">用水码</p>
              </div>
            </div>""")
        self.page.evaluate("""() => {
          window.hits = [];
          document.getElementById('iconImg').addEventListener('click', () => hits.push('icon'));
          document.getElementById('labelText').addEventListener('click', () => hits.push('label'));
        }""")
        icon_box = self.page.locator("#iconImg").bounding_box()
        label_box = self.page.locator("#labelText").bounding_box()

        first = self.tap("entry", entry_attempt=0)
        self.assertEqual(first["entryTags"], "DIV>DIV>IMG+P")
        self.assertRegex(first["entryTags"], r"^[A-Z]+(?:[>+][A-Z]+)*$")
        self.assertAlmostEqual(first["x"], icon_box["x"] + icon_box["width"] / 2, delta=1)
        self.assertAlmostEqual(first["y"], icon_box["y"] + icon_box["height"] / 2, delta=1)
        self.assertEqual(self.page.evaluate("hits"), ["icon"])

        # Simulate retry 3 after cooldown: native tap rotates from icon to label.
        self.page.evaluate("window.__renaiWaterClick.time -= 1700")
        third = self.tap("entry", entry_attempt=2)
        self.assertAlmostEqual(third["x"], label_box["x"] + label_box["width"] / 2, delta=1)
        self.assertAlmostEqual(third["y"], label_box["y"] + label_box["height"] / 2, delta=1)
        self.assertEqual(self.page.evaluate("hits"), ["icon", "label"])

    def test_visual_viewport_offset_and_size(self):
        self.page.set_content("生活用水<button>用水码</button>")
        btn_box = self.page.locator("button").bounding_box()
        self.page.evaluate("""() => {
          Object.defineProperty(window, 'visualViewport', {
            configurable: true,
            value: {width: 300, height: 600, offsetLeft: 10, offsetTop: 20},
          });
        }""")
        event = self.poll()
        self.assertEqual((event["status"], event["vw"], event["vh"]), ("need_tap", 300, 600))
        self.assertAlmostEqual(event["x"], btn_box["x"] + btn_box["width"] / 2 - 10, delta=1)
        self.assertAlmostEqual(event["y"], btn_box["y"] + btn_box["height"] / 2 - 20, delta=1)

    def test_fallback_bubbles_once_and_respects_cooldown(self):
        self.page.set_content("生活用水<div><span>用水码</span></div>")
        self.page.evaluate("""() => {
          window.seen = [];
          window.hasPageCoords = true;
          for (const type of ['touchstart','touchend','pointerdown','pointerup','click']) {
            document.querySelector('div').addEventListener(type, e => {
              seen.push(e.type);
              if (type === 'click') {
                if (typeof e.pageX !== 'number' || typeof e.pageY !== 'number') window.hasPageCoords = false;
                if (typeof e.screenX !== 'number' || typeof e.screenY !== 'number') window.hasPageCoords = false;
                e.preventDefault();
              }
            });
          }
        }""")
        self.assertEqual(self.poll(enter=False)["status"], "waiting")
        self.assertEqual(self.poll()["kind"], "entry")
        self.page.evaluate("window.__renaiWaterFallback('entry')")
        self.assertEqual(self.page.evaluate("seen"), ["touchstart","touchend","pointerdown","pointerup","click"])
        self.assertTrue(self.page.evaluate("hasPageCoords"))
        self.assertEqual(self.poll()["status"], "waiting")
        self.page.evaluate("window.__renaiWaterClick.time -= 1700")
        self.assertEqual(self.poll()["kind"], "entry")
        self.page.set_content(DETAIL + '<button>点击获取</button>')
        self.assertEqual(self.poll("initial")["status"], "ready")
        self.assertEqual(self.poll("acquire", allow_action=False)["status"], "waiting")
        self.assertEqual(self.poll("acquire")["kind"], "acquire")
        self.assertEqual(self.poll("acquire")["status"], "waiting")
        self.page.evaluate("window.__renaiWaterClick.time -= 1700")
        self.assertEqual(self.poll("acquire")["kind"], "acquire")

    def test_safety_and_null_label(self):
        self.page.set_content("生活用水<button>用水码</button><span></span>")
        self.page.evaluate("Object.defineProperty(document.querySelector('span'), 'textContent', {value:null})")
        self.assertEqual(self.poll()["kind"], "entry")
        self.page.set_content(DETAIL + "<button>点击获取</button><div style='position:fixed;inset:0'></div>")
        self.assertEqual(self.poll("acquire")["status"], "waiting")
        self.page.set_content(DETAIL + "安全验证<button>点击获取</button>")
        self.assertEqual(self.poll()["status"], "waiting")

    def test_end_confirm_custom_modal_transitions_to_ready(self):
        self.page.set_content(
            DETAIL
            + """
            <p>028451</p>
            <p>剩余可用设备数：10</p>
            <button id="endBtn">立即结束</button>
            <div id="modalRoot"></div>
            """
        )
        self.page.evaluate("""() => {
          document.getElementById('endBtn').addEventListener('click', () => {
            document.getElementById('modalRoot').innerHTML =
              '<div class="van-dialog"><div>确认结束当前用水码？</div>' +
              '<div role="button" id="confirmEnd">确定结束</div></div>';
            document.getElementById('confirmEnd').addEventListener('click', () => {
              document.body.innerHTML = '<h1>我的用水码</h1><button>点击获取</button>';
            });
          });
        }""")
        self.tap("end", "end")
        self.poll("end", allow_action=False)
        self.page.get_by_text("点击获取").wait_for(timeout=2000)
        self.assertEqual(self.poll("end")["status"], "ready")

    def test_end_confirm_classless_modal_transitions_to_ready(self):
        self.page.set_content(
            DETAIL
            + """
            <p>028451</p>
            <p>剩余可用设备数：10</p>
            <button id="endBtn">立即结束</button>
            <div id="overlay"></div>
            """
        )
        self.page.evaluate("""() => {
          document.getElementById('endBtn').addEventListener('click', () => {
            document.getElementById('overlay').innerHTML =
              '<div class="mask"><div class="box"><p>确定要结束本次用水吗？</p>' +
              '<div class="btns"><div><span>再想想</span></div>' +
              '<div><span id="okBtn">确定</span></div></div></div></div>';
            document.getElementById('okBtn').addEventListener('click', () => {
              document.body.innerHTML = '<h1>我的用水码</h1><button>点击获取</button>';
            });
          });
        }""")
        self.tap("end", "end")
        self.poll("end", allow_action=False)
        self.page.get_by_text("点击获取").wait_for(timeout=2000)
        self.assertEqual(self.poll("end")["status"], "ready")

    def test_noise_and_cooldown(self):
        for noise in ["", "12345<br>1 台", "1234567", "360 分钟 360 分钟"]:
            self.page.set_content(DETAIL + noise)
            self.assertEqual(self.poll()["status"], "waiting")
        self.page.set_content(DETAIL + "<p>035791</p>剩余 2 台设备<button>重新获取（19秒）</button>")
        active = self.poll()
        self.assertEqual((active["remainingUses"], active["cooldownSeconds"]), (2, 19))
        self.assertEqual(self.poll("reacquire")["status"], "active")

    def test_placeholder_and_instruction_digits_are_ignored(self):
        for placeholder in ["123456", "654321", "000000", "111111"]:
            self.page.set_content(DETAIL + f"<p>{placeholder}</p><p>可用 5 次</p>")
            self.assertEqual(self.poll()["status"], "waiting")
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
