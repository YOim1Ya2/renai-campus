// Each poll selects one target. Kotlin owns the retry budget and dispatches the tap.
(function (action, allowEntry = true, allowAction = true, entryAttempt = 0, actionAttempt = 0) {
  if (!/^https?:$/.test(location.protocol)) return null;
  const info = {
    iframeCount: 0, hasEntryBtn: false, hasAcquireBtn: false, inDetail: false,
    pageSnippet: '', entryTags: '', tapSkipReason: 'none',
  };
  const OTHER_MENU = /扫码用水|浴室拥挤度|账单查询/;
  const ICON_SELECTOR = 'a[href],button,[role=button],[onclick],img,svg,canvas,[class*=icon],[class*=img]';
  const END_BUTTON_PATTERN = /^(立即结束|结束用水|结束使用|终止使用)$/;
  const END_CONFIRM_PATTERN = /^(确定|确认|确定结束|确认结束|继续结束|确认并结束|确定并结束|确认终止|结束用水|结束使用|结束|好的|是的|我知道了)$/;
  const ACQUIRE_PATTERN = /^(点击获取|获取用水码|获取水码|立即获取|再次获取|重新生成)$/;
  let menu = null;

  function isVisible(el, win) {
    if (!el || !el.getClientRects().length) return false;
    const style = win.getComputedStyle(el);
    if (style.display === 'none' || style.visibility !== 'visible') return false;
    if (parseFloat(style.opacity || '1') <= 0) return false;
    const rect = el.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) return false;
    const doc = el.ownerDocument;
    if (el !== doc.body && el !== doc.documentElement &&
        style.position !== 'fixed' && style.position !== 'sticky' && style.position !== 'contents' &&
        el.offsetParent === null) {
      return false;
    }
    let parent = el.parentElement;
    while (parent && parent !== doc.documentElement) {
      const pStyle = win.getComputedStyle(parent);
      if (pStyle.display === 'none' || pStyle.visibility === 'hidden' || parseFloat(pStyle.opacity || '1') <= 0) {
        return false;
      }
      parent = parent.parentElement;
    }
    return true;
  }

  function findLabel(body, pattern) {
    const win = body.ownerDocument.defaultView;
    const candidates = body.querySelectorAll('*');
    for (let i = candidates.length - 1; i >= 0; i--) {
      const el = candidates[i];
      const label = el.matches('input[type=button],input[type=submit]') ? el.value : el.textContent;
      if (!pattern.test((label || '').replace(/\s/g, '')) || !isVisible(el, win) ||
          el.closest('[hidden],:disabled,[aria-disabled=true],.disabled,[inert],[aria-hidden=true]')) continue;
      return el;
    }
    return null;
  }

  function resolveControl(el, body) {
    const win = body.ownerDocument.defaultView;
    let control = el.closest('button,a,[role=button],[onclick],input,label') || el;
    while (control && control !== body && win.getComputedStyle(control).pointerEvents === 'none') {
      control = control.parentElement;
    }
    if (!control || control === body || !isVisible(control, win)) return null;
    return control;
  }

  function button(body, pattern) {
    const win = body.ownerDocument.defaultView;
    const candidates = body.querySelectorAll('*');
    let fallbackControl = null;
    for (let i = candidates.length - 1; i >= 0; i--) {
      const el = candidates[i];
      const label = el.matches('input[type=button],input[type=submit]') ? el.value : el.textContent;
      if (!pattern.test((label || '').replace(/\s/g, '')) || !isVisible(el, win) ||
          el.closest('[hidden],:disabled,[aria-disabled=true],.disabled,[inert],[aria-hidden=true]')) continue;
      const control = resolveControl(el, body);
      if (!control) continue;
      if (!fallbackControl) fallbackControl = control;
      const rect = control.getBoundingClientRect();
      const hit = body.ownerDocument.elementFromPoint(rect.left + rect.width / 2, rect.top + rect.height / 2);
      if (hit && control.contains(hit)) return control;
    }
    return fallbackControl;
  }

  function findEntryTile(labelEl, body) {
    const doc = body.ownerDocument;
    const win = doc.defaultView;
    const bodyRect = body.getBoundingClientRect();
    const docEl = doc.documentElement;
    const pageArea = Math.max(
      bodyRect.width * bodyRect.height,
      docEl ? docEl.clientWidth * docEl.clientHeight : 0,
      (win.innerWidth || 0) * (win.innerHeight || 0),
    );
    let tile = labelEl;
    let parent = labelEl.parentElement;
    while (parent && parent !== body && parent !== docEl) {
      const text = (parent.innerText || parent.textContent || '').replace(/\s/g, '');
      if (!text.includes('用水码') || OTHER_MENU.test(text)) break;
      const rect = parent.getBoundingClientRect();
      if (pageArea > 0 && rect.width * rect.height >= pageArea * 0.45) break;
      tile = parent;
      parent = parent.parentElement;
    }
    return tile;
  }

  function findIconTarget(tile, labelEl, win) {
    let best = null;
    let bestArea = 0;
    let bestRank = 0;
    for (const node of tile.querySelectorAll(ICON_SELECTOR)) {
      if (node === labelEl || !isVisible(node, win) ||
          node.closest(':disabled,[aria-disabled=true],.disabled,[inert],[aria-hidden=true]')) continue;
      const rect = node.getBoundingClientRect();
      const area = rect.width * rect.height;
      // Prefer innermost media elements (img/svg/canvas) so clicks hit them and bubble to wrappers.
      const rank = node.matches('img,svg,canvas') ? 2 : 1;
      if (rank > bestRank || (rank === bestRank && area > bestArea)) {
        best = node;
        bestArea = area;
        bestRank = rank;
      }
    }
    return best;
  }

  function findEntryTarget(labelEl, body) {
    const win = body.ownerDocument.defaultView;
    const tile = findEntryTile(labelEl, body);
    const icon = findIconTarget(tile, labelEl, win);
    return {label: labelEl, tile, icon};
  }

  function tagSkeleton(root) {
    if (!root || !root.tagName) return '';
    function render(el, depth) {
      const tag = String(el.tagName || '').toUpperCase().replace(/[^A-Z]/g, '');
      if (!tag) return '';
      if (depth >= 4 || !el.children || !el.children.length) return tag;
      const parts = [];
      for (const child of el.children) {
        const sub = render(child, depth + 1);
        if (sub) parts.push(sub);
        if (parts.join('+').length >= 80) break;
      }
      return parts.length ? tag + '>' + parts.join('+') : tag;
    }
    return render(root, 0).slice(0, 80).replace(/[>+]+$/, '');
  }

  function dispatchSequence(control, x, y, win) {
    const doc = control.ownerDocument;
    const startHref = win.location.href;
    let changed = false;
    let navigated = false;
    const onLeave = () => { navigated = true; };
    win.addEventListener('pagehide', onLeave, {once: true});
    win.addEventListener('beforeunload', onLeave, {once: true});
    win.addEventListener('hashchange', onLeave, {once: true});
    const observer = win.MutationObserver
      ? new win.MutationObserver(() => { changed = true; })
      : null;
    if (observer && doc.body) {
      observer.observe(doc.body, {childList: true, subtree: true, attributes: true});
    }
    const pageX = x + (win.scrollX || 0);
    const pageY = y + (win.scrollY || 0);
    const screenX = (win.screenX || 0) + x;
    const screenY = (win.screenY || 0) + y;
    const init = {
      view: win, bubbles: true, cancelable: true,
      clientX: x, clientY: y, pageX, pageY, screenX, screenY,
    };
    let clickHandled = false;
    let clickDispatched = false;
    try {
      for (const type of ['touchstart', 'touchend', 'pointerdown', 'pointerup', 'click']) {
        if (!control.isConnected || navigated || changed || win.location.href !== startHref) break;
        let event;
        try {
          if (type.startsWith('touch')) {
            const point = new win.Touch({
              identifier: 1, target: control,
              clientX: x, clientY: y, pageX, pageY, screenX, screenY,
            });
            const touches = type === 'touchstart' ? [point] : [];
            event = new win.TouchEvent(type, {
              ...init, touches, targetTouches: touches, changedTouches: [point],
            });
          } else if (type.startsWith('pointer')) {
            event = new win.PointerEvent(type, {
              ...init, pointerType: 'touch', isPrimary: true, pointerId: 1,
            });
          } else {
            event = new win.MouseEvent(type, init);
          }
        } catch (_) {
          event = new win.Event(type, init);
        }
        control.dispatchEvent(event);
        if (type === 'click') clickDispatched = true;
        if (observer && observer.takeRecords().length) changed = true;
        if (type === 'click' && event.defaultPrevented) clickHandled = true;
      }
      if (!clickDispatched && control.isConnected && !navigated && !changed && !clickHandled &&
          win.location.href === startHref && typeof control.click === 'function') {
        control.click();
        if (observer && observer.takeRecords().length) changed = true;
      }
      return navigated || changed || clickHandled || clickDispatched || !control.isConnected || win.location.href !== startHref;
    } finally {
      if (observer) observer.disconnect();
      win.removeEventListener('pagehide', onLeave);
      win.removeEventListener('beforeunload', onLeave);
      win.removeEventListener('hashchange', onLeave);
    }
  }

  function fallback(targets, fallbackX, fallbackY) {
    const seen = new Set();
    for (const control of targets) {
      if (!control || seen.has(control) || !control.isConnected) continue;
      seen.add(control);
      const win = control.ownerDocument.defaultView;
      const rect = control.getBoundingClientRect();
      const x = rect.width > 0 ? rect.left + rect.width / 2 : fallbackX;
      const y = rect.height > 0 ? rect.top + rect.height / 2 : fallbackY;
      if (dispatchSequence(control, x, y, win)) break;
    }
  }

  function isBlockingOverlay(hit, control, win) {
    if (!hit || control.contains(hit) || hit.contains(control)) return false;
    const vw = win.innerWidth || hit.ownerDocument.documentElement.clientWidth || 0;
    const vh = win.innerHeight || hit.ownerDocument.documentElement.clientHeight || 0;
    if (vw <= 0 || vh <= 0) return false;
    let el = hit;
    while (el && el !== hit.ownerDocument.body && el !== hit.ownerDocument.documentElement) {
      const style = win.getComputedStyle(el);
      if (style.position === 'fixed' || style.position === 'absolute') {
        const rect = el.getBoundingClientRect();
        if (rect.width * rect.height >= vw * vh * 0.7 && !el.contains(control)) {
          return true;
        }
      }
      el = el.parentElement;
    }
    return false;
  }

  function tap(control, kind, state = {}, options = {}) {
    const now = performance.now();
    const lock = window.__renaiWaterClick;
    if (!(kind === 'entry' ? allowEntry : allowAction)) {
      info.tapSkipReason = 'disallowed';
      return state;
    }
    if (lock && lock.kind === kind && now - lock.time < 1600) {
      info.tapSkipReason = 'cooldown';
      return state;
    }
    const doc = control.ownerDocument;
    const win = doc.defaultView;
    control.scrollIntoView({block: 'nearest', inline: 'nearest'});
    let rect = control.getBoundingClientRect();
    if (!rect.width || !rect.height) {
      info.tapSkipReason = 'zero_rect';
      return state;
    }
    const vv = window.visualViewport;
    const vw = (vv && vv.width) || window.innerWidth || document.documentElement.clientWidth || 0;
    const vh = (vv && vv.height) || window.innerHeight || document.documentElement.clientHeight || 0;
    let x = rect.left + rect.width / 2;
    let y = rect.top + rect.height / 2;
    if (x < 0 || y < 0 || (vw > 0 && x >= vw) || (vh > 0 && y >= vh)) {
      control.scrollIntoView({block: 'center', inline: 'center'});
      rect = control.getBoundingClientRect();
      if (!rect.width || !rect.height) {
        info.tapSkipReason = 'zero_rect';
        return state;
      }
      x = rect.left + rect.width / 2;
      y = rect.top + rect.height / 2;
    }
    const localX = x, localY = y;
    const hitRoot = options.hitRoot || control;
    const fallbackTargets = options.fallbackTargets || [control];
    // Check each viewport including the parent page, so a blocking overlay cannot receive the tap.
    let target = control;
    let checkRoot = hitRoot;
    let preferFallback = false;
    for (;;) {
      const owner = target.ownerDocument;
      const frame = owner.defaultView.frameElement;
      const hit = owner.elementFromPoint(x, y);
      if (!checkRoot.contains(hit)) {
        if (hit && isBlockingOverlay(hit, checkRoot, owner.defaultView)) {
          info.tapSkipReason = 'hit_overlay';
          return state;
        }
        if (kind === 'entry') {
          info.tapSkipReason = hit ? 'hit_other' : 'hit_null';
          return state;
        }
        // For explicit user actions (acquire / reacquire / end), fall back to direct JS event dispatch
        // when the WebView hit-test misses (e.g. offscreen/transformed hidden WebView or wrapper node).
        info.tapSkipReason = hit ? 'hit_other' : 'hit_null';
        preferFallback = true;
        break;
      }
      if (!frame) break;
      const bounds = frame.getBoundingClientRect();
      x += bounds.left + frame.clientLeft;
      y += bounds.top + frame.clientTop;
      target = frame;
      checkRoot = frame;
    }
    if (vv) {
      x -= vv.offsetLeft || 0;
      y -= vv.offsetTop || 0;
    }
    window.__renaiWaterClick = {kind, time: now};
    // Dispatch once per candidate and let events bubble; stop immediately on navigation or DOM change.
    window.__renaiWaterFallback = expected => {
      if (expected !== kind || performance.now() - now > 1000) return;
      window.__renaiWaterFallback = null;
      fallback(fallbackTargets, localX, localY);
    };
    if (kind === 'end') {
      window.__renaiEnd = {
        previous: button(doc.body, END_CONFIRM_PATTERN) ||
          (document.body ? button(document.body, END_CONFIRM_PATTERN) : null),
        sourceBtn: control,
        time: now,
        confirmed: false,
        confirmAttempts: 0,
      };
    }
    const payload = {...state, status: 'need_tap', kind, x, y, vw, vh, dpr: window.devicePixelRatio || 1};
    if (preferFallback) payload.preferFallback = true;
    return payload;
  }

  function findEndConfirmButton(body, pending) {
    const win = body.ownerDocument.defaultView;
    const candidates = body.querySelectorAll('*');
    const dialogPattern = /结束|终止|取消|停止|关闭|释放|用水码|预约码|提示|确认|确定/;
    for (let i = candidates.length - 1; i >= 0; i--) {
      const el = candidates[i];
      const rawLabel = el.matches('input[type=button],input[type=submit]') ? el.value : el.textContent;
      const label = (rawLabel || '').replace(/\s/g, '');
      if (!END_CONFIRM_PATTERN.test(label) || /^立即结束$/.test(label) || !isVisible(el, win) ||
          el.closest('[hidden],:disabled,[aria-disabled=true],.disabled,[inert],[aria-hidden=true]')) continue;
      const yes = resolveControl(el, body);
      if (!yes) continue;
      if (pending && (yes === pending.previous || yes === pending.sourceBtn)) continue;
      const dialog = yes.closest(
        '[role=dialog],[role=alertdialog],dialog,[class*=dialog],[class*=modal],[class*=popup],[class*=confirm],[class*=message-box],[class*=msgbox],[class*=layer],[class*=alert]',
      );
      if (dialog && dialog !== body && dialog !== body.ownerDocument.documentElement) {
        const dialogText = (dialog.innerText || dialog.textContent || '').replace(/\s/g, '');
        if (dialogPattern.test(dialogText)) return yes;
      }
      let container = yes.parentElement;
      for (let depth = 0; depth < 6 && container && container !== body && container !== body.ownerDocument.documentElement; depth++) {
        const text = (container.innerText || container.textContent || '').replace(/\s/g, '');
        if (text.length <= 400 && dialogPattern.test(text)) return yes;
        container = container.parentElement;
      }
    }
    return null;
  }

  function confirmEndDialog(body) {
    const pending = window.__renaiEnd;
    if (!pending) return null;
    const elapsed = performance.now() - pending.time;
    if (elapsed >= 6000) return null;
    const yes = findEndConfirmButton(body, pending);
    if (!yes) return null;
    if (!pending.confirmed) {
      pending.confirmed = true;
      pending.confirmAttempts = 1;
      pending.time = performance.now();
      const win = yes.ownerDocument.defaultView;
      const rect = yes.getBoundingClientRect();
      const x = rect.width > 0 ? rect.left + rect.width / 2 : 0;
      const y = rect.height > 0 ? rect.top + rect.height / 2 : 0;
      dispatchSequence(yes, x, y, win);
      return {};
    }
    // If the confirm dialog is still open after the first JS click, request a native/fallback tap.
    if (allowAction && pending.confirmAttempts < 2 && elapsed >= 700) {
      pending.confirmAttempts++;
      pending.time = performance.now();
      return tap(yes, 'end_confirm');
    }
    return {};
  }

  function tapEntry(entry) {
    const first = entry.icon || entry.tile || entry.label;
    const alternate = first !== entry.label ? entry.label : (entry.tile !== first ? entry.tile : first);
    const chosen = entryAttempt >= 2 ? alternate : first;
    const fallbackTargets = [entry.icon, entry.label, entry.tile].filter(Boolean);
    return tap(chosen, 'entry', {}, {hitRoot: entry.tile, fallbackTargets});
  }

  function inspect(doc, insideDetail = false) {
    const body = doc.body;
    if (!body) return null;
    const text = body.innerText || '';
    const compact = text.replace(/\s/g, '');
    // Strip URLs and opaque values before crossing the bridge. Native code further
    // restricts the snippet to known UI phrases so personal names cannot be copied.
    const snippet = text.slice(0, 160).replace(/[0-9０-９]/g, '#').replace(/[^\u4e00-\u9fff#\s]+/g, '…');
    const entryLabel = findLabel(body, /^用水码$/);
    const entry = entryLabel ? findEntryTarget(entryLabel, body) : null;
    const acquire = button(body, ACQUIRE_PATTERN);
    info.hasEntryBtn = info.hasEntryBtn || !!entry;
    info.hasAcquireBtn = info.hasAcquireBtn || !!acquire;
    if (entry && !info.entryTags) info.entryTags = tagSkeleton(entry.tile);
    const frames = body.querySelectorAll('iframe');
    info.iframeCount += frames.length;
    if (/因权限问题或行为非法|您的访问被拒绝|访问被拒绝|禁止访问|403\s*forbidden/i.test(compact + doc.title)) {
      return {status: 'blocked', pageSnippet: snippet,
        message: '访问被防火墙拦截，请关闭 VPN 并切换国内网络后点击重试'};
    }
    if (/用户token为空|token(?:已)?(?:失效|过期|无效)/i.test(compact + doc.title)) {
      return {status: 'missing_auth', reason: 'token_expired', pageSnippet: snippet,
        message: '授权凭证已失效，请稍后重试或更换链接'};
    }
    if (/缺少必要参数|融合token/i.test(compact + doc.title)) {
      return {status: 'need_manual', reason: 'missing_auth', pageSnippet: snippet,
        message: '链接缺少融合凭证，请重新粘贴最初的一级入口链接'};
    }
    if (/登录已过期|请先登录|重新登录/.test(compact + doc.title)) {
      return {status: 'missing_auth', reason: 'missing_auth', pageSnippet: snippet};
    }
    if (/安全验证|人机验证/.test(compact)) {
      return {status: 'waiting', pageSnippet: snippet};
    }
    if (action === 'end') {
      const confirmResult = confirmEndDialog(body);
      if (confirmResult) return confirmResult;
    }
    if (!info.pageSnippet || entry || acquire) info.pageSnippet = snippet;
    const detail = /我的用水码|预约码/.test(compact) ||
      (/用水码/.test(compact + doc.title) && (acquire || /立即结束|重新获取/.test(compact))) ||
      (action === 'acquire' && !entry && !!acquire);
    if (detail || insideDetail) {
      info.inDetail = true;
      info.pageSnippet = snippet;
      const state = readDetail(body, text, compact, acquire);
      if (state) return state;
    }
    if (!detail && entry && !menu) {
      if (action === 'end' && (window.__renaiEnd || actionAttempt > 0)) {
        window.__renaiEnd = null;
        return {status: 'ready', prefix: ''};
      }
      menu = entry;
    }
    // A persistent outer menu or title may remain behind an iframe detail page.
    for (const frame of frames) {
      if (!frame.getClientRects().length || doc.defaultView.getComputedStyle(frame).visibility !== 'visible') continue;
      let child;
      try { child = frame.contentDocument; } catch (_) { continue; }
      if (!child) continue;
      const result = inspect(child, insideDetail || !!detail);
      if (result) return result;
    }
    if (!insideDetail && !detail && !entry && /我的用水码|预约码/.test(doc.title)) {
      return readDetail(body, text, compact, acquire);
    }
    return null;
  }

  function readDetail(body, text, compact, acquire) {
    const cooldown = compact.match(/重新获取[（(]?(\d+)[sS秒]/);
    const uses = text.match(/(?:剩余|可用|还可)\s*(?:可用|可使用|使用|连接)?\s*(?:设备(?:数量|数|台数)?|次数)\s*[:：]?\s*(\d{1,5})(?!\d)/)
      || compact.match(/(?:剩余|可用|还可|可同时在?)(?:可用|可使用|使用|连接)?[:：]?(\d{1,5})(?:台|次|个)/);
    const minutes = compact.match(/有效(?:时间|期)?[:：]?(\d+)分钟/);
    const multi = /多台设备|多设备/.test(compact);
    const validity = [minutes && '有效 ' + minutes[1] + ' 分钟', multi && '多设备可用'].filter(Boolean);

    // Keep number boundaries. In particular, never join the five-digit illustration
    // with a count or the 360-minute validity with another unrelated number.
    const cleaned = text
      .replace(/\d+\s*(?:分钟|台|次(?!数)|个)|重新获取\s*[（(]?\s*\d+\s*[sS秒]/g, '·')
      .replace(/(^|[^\d])\d(?=[.、:：]?(?:点击按钮|输入用水码))/g, '$1·')
      .replace(/(^|[^\d])12345(?!\d)/g, '$1·');
    const anchors = [];
    const anchorPattern = /我的用水码|预约码|有效时间|可用/g;
    let anchor;
    while ((anchor = anchorPattern.exec(cleaned)) !== null) anchors.push(anchor.index);
    const candidates = [];
    const codePattern = /(?:^|[^\d])\d(?:\s*\d){5}(?!\d)/g;
    const placeholder = /^(?:123456|654321|(\d)\1{5})$/;
    let match;
    while ((match = codePattern.exec(cleaned)) !== null) {
      const value = match[0].replace(/\D/g, '');
      if (!/^\d{6}$/.test(value) || placeholder.test(value)) continue;
      const start = match.index + match[0].search(/\d/);
      let distance = Infinity;
      for (const index of anchors) distance = Math.min(distance, Math.abs(start - index));
      candidates.push({value, distance, start});
    }
    candidates.sort((a, b) =>
      a.distance === b.distance ? a.start - b.start : a.distance - b.distance);
    let digits = candidates.length ? candidates[0].value : '';
    // Mixed block/inline layout can insert line breaks between arbitrary slots.
    if (!digits) {
      const groups = [];
      for (const group of body.querySelectorAll('*')) {
        if (group.childElementCount !== 6 || !group.getClientRects().length || !group.innerText) continue;
        const slots = Array.from(group.children, el => (el.innerText || '').trim());
        if (slots.every(slot => /^\d$/.test(slot)) &&
            group.innerText.replace(/\s/g, '') === slots.join('') &&
            !placeholder.test(slots.join(''))) groups.push(slots.join(''));
      }
      if (groups.length === 1) digits = groups[0];
    }
    const prefix = cleaned.match(/(?:^|\D)(\d{2})\s*[-—*]{4}/);
    const ready = Boolean(acquire || prefix || /用水码已结束|预约码已结束/.test(compact));
    const active = digits && (uses || minutes || /我的用水码|重新获取|立即结束/.test(compact)) ? {
      status: 'active', prefix: digits.slice(0, 2), suffix: digits.slice(2),
      remainingUses: uses ? Number(uses[1]) : null,
      validityText: validity.join(' · ') || null,
      cooldownSeconds: cooldown ? Number(cooldown[1]) : 0
    } : null;

    const endBtn = button(body, END_BUTTON_PATTERN);
    if (action === 'end' && (!ready || digits)) {
      const pending = window.__renaiEnd;
      if (pending) {
        const confirmResult = confirmEndDialog(body);
        if (confirmResult) return confirmResult;
        const elapsed = performance.now() - pending.time;
        // Once end was triggered and both the 6-digit code and the "立即结束" button are gone
        // (and no confirm dialog is visible), treat ending as complete instead of requiring hasAcquireBtn.
        if (!active && !digits && !endBtn && (elapsed >= (pending.confirmed ? 400 : 1000))) {
          window.__renaiEnd = null;
          return {status: 'ready', prefix: prefix ? prefix[1] : ''};
        }
        if (pending.confirmed ? elapsed < 2500 : elapsed < 1800) {
          return {};
        }
      } else if (actionAttempt > 0 && !active && !digits && !endBtn) {
        return {status: 'ready', prefix: prefix ? prefix[1] : ''};
      }
      if (endBtn) return tap(endBtn, 'end');
    }
    if (action === 'reacquire' && !(cooldown && Number(cooldown[1]))) {
      const again = button(body, /^重新获取([（(]?\d+[sS秒][）)]?)?$/);
      // Kotlin compares these digits with the previous code before authorizing a retry.
      if (again) return tap(again, 'reacquire', active || {});
    }
    if (active) return active;
    if (action === 'acquire') {
      const targetAcquire = acquire || (!(cooldown && Number(cooldown[1])) ? button(body, /^重新获取$/) : null);
      if (targetAcquire) {
        info.hasAcquireBtn = true;
        return tap(targetAcquire, 'acquire');
      }
    }
    if (ready) {
      window.__renaiEnd = null;
      return {status: 'ready', prefix: prefix ? prefix[1] : ''};
    }
    return null;
  }

  const result = inspect(document) || (menu && tapEntry(menu));
  return {status: 'waiting', ...info, ...result};
})
