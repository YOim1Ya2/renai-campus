// Evaluated in the main frame only. Return a small allowlist of values, never page text.
(function (action, allowEntry) {
  const body = document.body;
  if (!body || !/^https?:$/.test(location.protocol)) return null;
  const text = body.innerText || '';
  const compact = text.replace(/\s/g, '');
  const target = /我的用水码|预约码/.test(compact + document.title);
  const acquire = /^(点击获取|获取用水码|获取水码|立即获取)$/;
  const retry = /^重新获取(\d+[sS秒])?$/;
  const cooldown = compact.match(/重新获取(\d+)[sS秒]/);
  const visible = el => el.getClientRects().length && getComputedStyle(el).visibility === 'visible';
  function button(pattern) {
    // Prefer the innermost label. Its click also bubbles to Vue/React handlers.
    const candidates = body.querySelectorAll('button,a,[role=button],input[type=button],input[type=submit],div,span,p,li,label,strong,i,b');
    for (let i = candidates.length - 1; i >= 0; i--) {
      const el = candidates[i];
      const label = el.tagName === 'INPUT' ? el.value : el.textContent;
      if (pattern.test(label.replace(/\s/g, '')) && visible(el) &&
          !el.closest(':disabled,[aria-disabled=true],.disabled,[inert]') &&
          getComputedStyle(el).pointerEvents !== 'none') return el;
    }
    return null;
  }

  if (!target) {
    if (allowEntry && !action && compact.includes('生活用水')) {
      const entry = button(/^用水码$/);
      if (entry) {
        entry.click();
        return {entered: true};
      }
    }
    return null;
  }
  if (/登录已过期|请先登录|重新登录|安全验证|人机验证/.test(compact)) return null;
  if (action) {
    const patterns = {acquire, reacquire: retry, end: /^立即结束$/};
    if (action === 'reacquire' && cooldown && Number(cooldown[1])) return false;
    const control = button(patterns[action]);
    if (!control) return false;
    const confirm = /^(确定|确认)$/;
    const previous = action === 'end' && button(confirm);
    control.click();
    if (action === 'end') {
      // Only a newly shown confirmation belonging to the end operation.
      let attempts = 0;
      function confirmEnd() {
        const yes = button(confirm);
        if (yes && yes !== previous) {
          const dialog = yes.closest('[role=dialog],dialog,[class*=dialog],[class*=modal],[class*=popup]') || yes.parentElement.parentElement;
          if (dialog && (/结束|终止/.test(dialog.innerText) ||
              /^(取消)?(确定|确认)$/.test(dialog.innerText.replace(/\s/g, '')))) yes.click();
          return;
        }
        if (++attempts < 5) setTimeout(confirmEnd, 150);
      }
      setTimeout(confirmEnd, 120);
    }
    return true;
  }

  const uses = text.match(/可用\s*(\d+)\s*次/);
  const minutes = compact.match(/有效(?:时间|期)?[:：]?(\d+)分钟/);
  const multi = /多台设备|多设备/.test(compact);
  const validity = [minutes && '有效 ' + minutes[1] + ' 分钟', multi && '多设备可用'].filter(Boolean);
  const ended = button(acquire);
  // Remove count labels before matching, so a line break between two counts
  // cannot turn them into a code. Reject longer numbers and ambiguous pages.
  const cleaned = text.replace(/可用\s*\d+\s*次|\d+\s*分钟|重新获取\s*\d+\s*[sS秒]/g, '·');
  const codes = cleaned.match(/(?:^|[^0-9])\d{2}\s*\d{4}(?!\d)/g) || [];
  const digits = codes.length === 1 ? codes[0].replace(/\D/g, '') : '';
  const prefix = cleaned.match(/(?:^|\D)(\d{2})\s*[-—*]{4}/);
  if (ended || prefix || /用水码已结束|预约码已结束/.test(compact)) {
    return {status: 'ended', prefix: prefix ? prefix[1] : ''};
  }
  if (!digits || !(uses || minutes || /重新获取|立即结束/.test(compact))) return null;
  return {
    status: 'active', prefix: digits.slice(0, 2), suffix: digits.slice(2),
    remainingUses: uses ? Number(uses[1]) : null,
    validityText: validity.join(' · ') || null,
    cooldownSeconds: cooldown ? Number(cooldown[1]) : 0
  };
})
