// Each poll selects one target. Kotlin owns the retry budget and dispatches the tap.
(function (action, allowEntry = true, allowAction = true) {
  if (!/^https?:$/.test(location.protocol)) return null;
  const info = {iframeCount: 0, hasEntryBtn: false, hasAcquireBtn: false, pageSnippet: ''};
  let menu = null;

  function button(body, pattern) {
    const win = body.ownerDocument.defaultView;
    const candidates = body.querySelectorAll('*');
    for (let i = candidates.length - 1; i >= 0; i--) {
      const el = candidates[i];
      const label = el.matches('input[type=button],input[type=submit]') ? el.value : el.textContent;
      if (!pattern.test((label || '').replace(/\s/g, '')) || !el.getClientRects().length ||
          win.getComputedStyle(el).visibility !== 'visible' ||
          el.closest(':disabled,[aria-disabled=true],.disabled,[inert],[aria-hidden=true]')) continue;
      let control = el.closest('button,a,[role=button],[onclick],input,label') || el;
      while (control && control !== body && win.getComputedStyle(control).pointerEvents === 'none') {
        control = control.parentElement;
      }
      if (control && control !== body && control.getClientRects().length) return control;
    }
    return null;
  }

  function fallback(control, x, y) {
    const win = control.ownerDocument.defaultView;
    const init = {view: win, bubbles: true, cancelable: true, clientX: x, clientY: y};
    for (const type of ['touchstart', 'touchend', 'pointerdown', 'pointerup', 'click']) {
      if (!control.isConnected) break;
      let event;
      try {
        if (type.startsWith('touch')) {
          const point = new win.Touch({...init, identifier: 1, target: control});
          const touches = type === 'touchstart' ? [point] : [];
          event = new win.TouchEvent(type, {...init, touches, targetTouches: touches, changedTouches: [point]});
        } else if (type.startsWith('pointer')) {
          event = new win.PointerEvent(type, {...init, pointerType: 'touch', isPrimary: true, pointerId: 1});
        } else {
          event = new win.MouseEvent(type, init);
        }
      } catch (_) {
        event = new win.Event(type, init);
      }
      control.dispatchEvent(event);
    }
  }

  function tap(control, kind, state = {}) {
    const now = performance.now();
    const lock = window.__renaiWaterClick;
    if (!(kind === 'entry' ? allowEntry : allowAction) ||
        (lock && lock.kind === kind && now - lock.time < 2000)) return state;
    const doc = control.ownerDocument;
    const win = doc.defaultView;
    control.scrollIntoView({block: 'nearest', inline: 'nearest'});
    const rect = control.getBoundingClientRect();
    if (!rect.width || !rect.height) return state;
    let x = rect.left + rect.width / 2;
    let y = rect.top + rect.height / 2;
    const localX = x, localY = y;
    // Check each viewport including the parent page, so an overlay cannot receive the tap.
    let target = control;
    for (;;) {
      const owner = target.ownerDocument;
      const frame = owner.defaultView.frameElement;
      if (!target.contains(owner.elementFromPoint(x, y))) return state;
      if (!frame) break;
      const bounds = frame.getBoundingClientRect();
      x += bounds.left + frame.clientLeft;
      y += bounds.top + frame.clientTop;
      target = frame;
    }
    window.__renaiWaterClick = {kind, time: now};
    // Dispatch once on the same element and let events bubble to delegated handlers.
    window.__renaiWaterFallback = expected => {
      if (expected !== kind || !control.isConnected || performance.now() - now > 1000) return;
      window.__renaiWaterFallback = null;
      fallback(control, localX, localY);
    };
    if (kind === 'end') {
      win.__renaiEnd = {previous: button(doc.body, /^(确定|确认)$/), time: now};
    }
    return {...state, status: 'need_tap', kind, x, y, dpr: window.devicePixelRatio || 1};
  }

  function inspect(doc, insideDetail = false) {
    const body = doc.body;
    if (!body) return null;
    const text = body.innerText || '';
    const compact = text.replace(/\s/g, '');
    // Strip URLs and opaque values before crossing the bridge. Native code further
    // restricts the snippet to known UI phrases so personal names cannot be copied.
    const snippet = text.slice(0, 160).replace(/[0-9０-９]/g, '#').replace(/[^\u4e00-\u9fff#\s]+/g, '…');
    const entry = button(body, /^用水码$/);
    const acquire = button(body, /^(点击获取|获取用水码|获取水码|立即获取)$/);
    info.hasEntryBtn = info.hasEntryBtn || !!entry;
    info.hasAcquireBtn = info.hasAcquireBtn || !!acquire;
    const frames = body.querySelectorAll('iframe');
    info.iframeCount += frames.length;
    if (/缺少必要参数|融合token/i.test(compact + doc.title)) {
      return {status: 'need_manual', pageSnippet: snippet,
        message: '链接缺少融合凭证，请重新粘贴最初的一级入口链接'};
    }
    if (/登录已过期|请先登录|重新登录|安全验证|人机验证/.test(compact)) {
      return {status: 'waiting', pageSnippet: snippet};
    }
    if (!info.pageSnippet || entry || acquire) info.pageSnippet = snippet;
    const detail = /我的用水码|预约码/.test(compact) ||
      (/用水码/.test(compact + doc.title) && (acquire || /立即结束|重新获取/.test(compact)));
    if (detail || insideDetail) {
      info.pageSnippet = snippet;
      const state = readDetail(body, text, compact, acquire);
      if (state) return state;
    }
    if (!detail && entry && !menu) menu = entry;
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
    const ended = acquire || prefix || /用水码已结束|预约码已结束/.test(compact);
    const active = digits && (uses || minutes || /我的用水码|重新获取|立即结束/.test(compact)) ? {
      status: 'active', prefix: digits.slice(0, 2), suffix: digits.slice(2),
      remainingUses: uses ? Number(uses[1]) : null,
      validityText: validity.join(' · ') || null,
      cooldownSeconds: cooldown ? Number(cooldown[1]) : 0
    } : null;

    if (action === 'end' && (!ended || digits)) {
      const win = body.ownerDocument.defaultView;
      const pending = win.__renaiEnd;
      if (pending && performance.now() - pending.time < 2000) {
        const yes = button(body, /^(确定|确认)$/);
        if (yes && yes !== pending.previous) {
          const dialog = yes.closest('[role=dialog],dialog,[class*=dialog],[class*=modal],[class*=popup]') ||
            (yes.parentElement && yes.parentElement.parentElement);
          if (dialog && dialog !== body && /结束|终止/.test(dialog.innerText || '')) {
            win.__renaiEnd = null;
            yes.click();
          }
        }
        return {};
      }
      const end = button(body, /^立即结束$/);
      if (end) return tap(end, 'end');
    }
    if (action === 'reacquire' && !(cooldown && Number(cooldown[1]))) {
      const again = button(body, /^重新获取([（(]?\d+[sS秒][）)]?)?$/);
      // Kotlin compares these digits with the previous code before authorizing a retry.
      if (again) return tap(again, 'reacquire', active || {});
    }
    if (active) return active;
    if (acquire && (action === 'initial' || action === 'acquire')) return tap(acquire, 'acquire');
    if (ended) return {status: 'ended', prefix: prefix ? prefix[1] : ''};
    return null;
  }

  const result = inspect(document) || (menu && tap(menu, 'entry'));
  return {status: 'waiting', ...info, ...result};
})
