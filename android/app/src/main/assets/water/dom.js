// Evaluated in the main frame only. Return a small allowlist, never page text or URLs.
(function (action, allowEntry) {
  const body = document.body;
  if (!body || !/^https?:$/.test(location.protocol)) return null;
  const text = body.innerText || '';
  const compact = text.replace(/\s/g, '');
  if (/缺少必要参数|融合token/i.test(compact + document.title)) {
    return {
      status: 'need_manual',
      message: '链接缺少融合凭证，请重新粘贴最初的一级入口链接',
    };
  }
  if (/登录已过期|请先登录|重新登录|安全验证|人机验证/.test(compact)) return null;

  function buttonInfo(pattern) {
    const candidates = body.querySelectorAll('*');
    for (let i = candidates.length - 1; i >= 0; i--) {
      const el = candidates[i];
      const label = el.matches('input[type=button],input[type=submit]') ? el.value : el.textContent;
      if (!pattern.test(label.replace(/\s/g, '')) || !el.getClientRects().length ||
          getComputedStyle(el).visibility !== 'visible' ||
          el.closest(':disabled,[aria-disabled=true],.disabled,[inert],[aria-hidden=true]')) continue;
      // Native buttons, links and delegated SPA handlers can wrap the exact label.
      let control = el.closest('button,a,[role=button],[onclick],input,label') || el;
      while (control && control !== body && getComputedStyle(control).pointerEvents === 'none') {
        control = control.parentElement;
      }
      if (control && control !== body && typeof control.click === 'function') {
        return {control, label: el};
      }
    }
    return null;
  }

  function button(pattern) {
    const found = buttonInfo(pattern);
    return found ? found.control : null;
  }

  function click(control, key) {
    if (!control) return null;
    const now = performance.now();
    const lock = window.__renaiWaterClick;
    if (lock && lock.key === key && now - lock.time < 1500) return null;
    window.__renaiWaterClick = {key, time: now};
    control.click();
    return {status: key === 'entry' ? 'entered' : 'clicked'};
  }

  if (!/我的用水码|预约码/.test(compact)) {
    if (compact.includes('生活用水') || /扫码用水|浴室拥挤度|账单查询/.test(compact)) {
      const entry = buttonInfo(/^用水码$/);
      if (entry) {
        if (!allowEntry) return null;
        const result = click(entry.control, 'entry');
        if (!result) return null;
        const direct = entry.label.closest('button,a,[role=button],[onclick],input,label');
        const parent = entry.label.parentElement;
        if (!direct && entry.control === entry.label && parent && parent !== body) {
          parent.click();
        }
        return result;
      }
    }
    if (!/我的用水码|预约码/.test(document.title)) return null;
  }

  const acquire = button(/^(点击获取|获取用水码|获取水码|立即获取)$/);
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

  if (action === 'end' && (!ended || digits)) {
    const confirm = /^(确定|确认)$/;
    const previous = button(confirm);
    const result = click(button(/^立即结束$/), 'end');
    if (!result) return null;
    // Only a newly shown confirmation belonging to the end operation.
    let attempts = 0;
    function confirmEnd() {
      const yes = button(confirm);
      if (yes && yes !== previous) {
        const dialog = yes.closest('[role=dialog],dialog,[class*=dialog],[class*=modal],[class*=popup]') || yes.parentElement.parentElement;
        if (dialog && /结束|终止/.test(dialog.innerText)) yes.click();
        return;
      }
      if (++attempts < 5) setTimeout(confirmEnd, 150);
    }
    setTimeout(confirmEnd, 120);
    return result;
  }
  if (action === 'reacquire') {
    if (cooldown && Number(cooldown[1])) return null;
    return click(button(/^重新获取([（(]?\d+[sS秒][）)]?)?$/), 'reacquire');
  }
  if (digits && (uses || minutes || /我的用水码|重新获取|立即结束/.test(compact))) {
    return {
      status: 'active', prefix: digits.slice(0, 2), suffix: digits.slice(2),
      remainingUses: uses ? Number(uses[1]) : null,
      validityText: validity.join(' · ') || null,
      cooldownSeconds: cooldown ? Number(cooldown[1]) : 0
    };
  }
  if (acquire && (action === 'initial' || action === 'acquire')) return click(acquire, 'acquire');
  if (ended) return {status: 'ended', prefix: prefix ? prefix[1] : ''};
  return null;
})
