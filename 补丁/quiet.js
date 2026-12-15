/* UI quiet patch v2: hide the "UNREGISTERED" badge and the trial/license UI.
   Loaded from window.html as a loose file, so the asar integrity check is untouched. */
(function () {
  var STYLE_ID = 'ty-quiet-style';
  var CSS = [
    '#uni-license-panel{display:none !important;visibility:hidden !important;opacity:0 !important;}',
    '.uni-license-panel{display:none !important;visibility:hidden !important;opacity:0 !important;}'
  ].join('');

  function log(msg) {
    try {
      var rn = window.reqnode || window.require;
      var fs = rn('fs');
      var path = rn('path');
      var dir = path.join(rn('process').env.APPDATA, 'Typora');
      fs.appendFileSync(path.join(dir, 'quiet.log'),
        '[' + new Date().toISOString().replace('T', ' ').slice(0, 19) + '] ' + msg + '\r\n');
    } catch (e) {}
  }

  function injectStyle() {
    if (document.getElementById(STYLE_ID)) return;
    var s = document.createElement('style');
    s.id = STYLE_ID;
    s.textContent = CSS;
    (document.head || document.documentElement).appendChild(s);
  }

  function visible(el) {
    try {
      var cs = getComputedStyle(el);
      return cs.display !== 'none' && cs.visibility !== 'hidden' && el.getBoundingClientRect().width > 0;
    } catch (e) { return false; }
  }

  function describe(el) {
    var w = 0, h = 0, cs = {};
    try { var b = el.getBoundingClientRect(); w = Math.round(b.width); h = Math.round(b.height); } catch (e) {}
    try { cs = getComputedStyle(el); } catch (e) {}
    return '<' + el.tagName.toLowerCase() +
      ' id="' + (el.id || '') + '" class="' + (el.className || '').toString().slice(0, 50) +
      '" display=' + (cs.display || '?') + ' vis=' + (cs.visibility || '?') +
      ' z=' + (cs.zIndex || '?') + ' ' + w + 'x' + h +
      ' text="' + (el.textContent || '').trim().slice(0, 40) + '">';
  }

  function isBadge(el) {
    var st = el.style;
    if (!st || st.position !== 'fixed' || st.bottom !== '2px') return false;
    var t = (el.textContent || '').trim();
    return t.indexOf('未激活') === 0 || t.indexOf('UNREGISTERED') === 0;
  }

  function forceHide(el, why) {
    try {
      el.style.setProperty('display', 'none', 'important');
      el.style.setProperty('visibility', 'hidden', 'important');
      if (visible(el)) {
        log('still visible after setProperty -> remove: ' + describe(el));
        if (el.parentNode) el.parentNode.removeChild(el);
        return;
      }
      if (!el.getAttribute('data-ty-quiet')) {
        el.setAttribute('data-ty-quiet', '1');
        log('hid ' + why + ': ' + describe(el));
      }
    } catch (e) {}
  }

  function sweep() {
    try {
      var sel = '#uni-license-panel,.uni-license-panel,[id*="licen"],[class*="licen"],[id*="trial"],[class*="trial"],[id*="trail"],[class*="trail"],[id*="welcome"],[class*="welcome"]';
      var nodes = document.querySelectorAll(sel);
      for (var i = 0; i < nodes.length; i++) {
        var n = nodes[i];
        if (n.id === STYLE_ID || n.tagName === 'SCRIPT') continue;
        if (n.id === 'about-content-license') continue;
        if (n.closest && n.closest('#about-dialog')) continue;
        forceHide(n, 'license/trial node');
      }
      var btns = document.querySelectorAll('div[role="button"]');
      for (var j = 0; j < btns.length; j++) {
        if (isBadge(btns[j])) {
          log('removed badge: ' + describe(btns[j]));
          if (btns[j].parentNode) btns[j].parentNode.removeChild(btns[j]);
        }
      }
    } catch (e) { log('sweep error: ' + (e && e.message)); }
  }

  function census(tag) {
    try {
      log('--- census ' + tag + ' href=' + location.href + ' ---');
      var kids = document.body ? document.body.children : [];
      var ids = [];
      for (var i = 0; i < kids.length; i++) {
        var k = kids[i];
        if (k.id || k.className) ids.push(k.tagName.toLowerCase() + '#' + (k.id || '-') + '.' + (k.className || '').toString().slice(0, 25));
      }
      log('body children: ' + ids.join(' | ').slice(0, 800));
      var wv = document.querySelectorAll('webview,iframe');
      for (var v = 0; v < wv.length; v++) {
        log('frame: ' + wv[v].tagName + ' src=' + (wv[v].src || '') + ' vis=' + visible(wv[v]));
      }
      var cand = document.querySelectorAll('[id*="licen"],[class*="licen"],[id*="trial"],[id*="trail"],[id*="welcome"]');
      log('license-ish nodes: ' + cand.length);
      for (var c = 0; c < cand.length; c++) log('  ' + describe(cand[c]));
      log('total elements: ' + document.querySelectorAll('body *').length);
    } catch (e) { log('census error: ' + (e && e.message)); }
  }

  function boot() {
    injectStyle();
    log('quiet.js v2 loaded, readyState=' + document.readyState);
    sweep();
    try {
      new MutationObserver(sweep).observe(document.documentElement, {
        childList: true, subtree: true, attributes: true, attributeFilter: ['style', 'class']
      });
    } catch (e) {}
    setInterval(sweep, 1000);
    setTimeout(function () { census('t+2.5s'); sweep(); }, 2500);
    setTimeout(function () { census('t+6s'); sweep(); }, 6000);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
