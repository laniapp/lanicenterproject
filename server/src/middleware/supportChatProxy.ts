/**
 * Reverse-proxy Lani Center Support (Chatwoot CE on :3020).
 *
 * - support.lanicenter.com → desk + portal (Access-gated for /app)
 * - lanicenter.com → buyer widget APIs only (NO agent /app login)
 */
import type { IncomingMessage, ServerResponse } from 'http';
import http from 'http';
import type { Duplex } from 'stream';
import type { Request, Response, NextFunction } from 'express';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { ENV } from '../config/env.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const SUPPORT_SITE = path.join(__dirname, '../../support-site');
const SITE_PUBLIC = path.join(__dirname, '../../public/site');

/** Injected into Chatwoot /app HTML: SSE live draft + simplified nav. */
const TYPING_INJECT = `
<link rel="stylesheet" href="/css/lani-type.css?v=1"/>
<style id="lani-desk-theme">
  :root, .dark, html.dark {
    color-scheme: light;
    --background-color: 243 246 251;
    --surface-1: 255 255 255;
    --surface-2: 255 255 255;
    --surface-active: 239 246 255;
    --solid-1: 255 255 255;
    --solid-2: 255 255 255;
    --solid-3: 243 246 251;
    --solid-active: 239 246 255;
    --slate-1: 243 246 251;
    --slate-2: 239 246 255;
    --slate-3: 226 232 240;
    --slate-4: 226 232 240;
    --slate-11: 71 85 105;
    --slate-12: 15 23 42;
    --blue-9: 37 99 235;
    --blue-10: 29 78 216;
    --blue-11: 30 64 175;
    --blue-12: 30 58 138;
    --border-container: 226 232 240;
    --border-weak: 226 232 240;
    --text-blue: 30 64 175;
    --button-color: 255 255 255;
    --button-hover-color: 239 246 255;
  }
  html, body, #app {
    background: #f3f6fb !important;
    color: #0f172a;
    font-family: "NRT", "Peshang", "Ubuntu", "Nunito Sans", sans-serif !important;
  }
  .font-sans, button, input, textarea, select {
    font-family: "NRT", "Peshang", "Ubuntu", "Nunito Sans", sans-serif !important;
  }
  .bg-n-slate-3, .bg-n-slate-4 {
    background-color: #eff6ff !important;
    color: #1e3a8a !important;
    border-radius: 999px !important;
  }
  .rounded-full.bg-n-alpha-1 {
    background-color: #ffffff !important;
    color: #1e3a8a !important;
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.08);
  }
  .bg-n-brand, .bg-n-blue-9, .bg-woot-500 {
    background-color: #2563eb !important;
  }
  .text-n-brand, .text-n-blue-11, .text-woot-500 {
    color: #1d4ed8 !important;
  }
  button.bg-n-brand, a.bg-n-brand, .bg-n-brand {
    border-radius: 999px !important;
  }
  input:not([type="checkbox"]):not([type="radio"]), textarea, select, .ProseMirror {
    background: #ffffff !important;
    color: #000000 !important;
    border: 0 !important;
    border-radius: 999px !important;
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.08) !important;
    font-family: inherit !important;
  }
  textarea, .ProseMirror {
    border-radius: 20px !important;
  }
  button.bg-n-brand:disabled, button[disabled].bg-n-brand {
    opacity: 1 !important;
    background: rgba(37, 99, 235, 0.55) !important;
    color: #ffffff !important;
  }
  .rounded-xl, .rounded-2xl {
    border-radius: 28px !important;
  }
  aside, [class*="sidebar"] {
    background: #ffffff !important;
  }
  aside input, [class*="sidebar"] input, input[placeholder*="Search"] {
    background: #ffffff !important;
    color: #0f172a !important;
    border-radius: 999px !important;
    box-shadow: 0 8px 24px rgba(15, 23, 42, 0.06);
  }
  a.router-link-active, a[aria-current="page"] {
    background: #eff6ff !important;
    color: #1d4ed8 !important;
    border-radius: 12px !important;
  }
  aside.bg-n-background {
    background: #ffffff !important;
    border: 0 !important;
    border-radius: 28px !important;
    margin: 12px 0 12px 12px;
    height: calc(100% - 24px) !important;
    box-shadow: 0 24px 60px rgba(15, 23, 42, 0.08);
  }
  .bg-n-background {
    background-color: #f3f6fb !important;
  }
  a[href*="/search"] {
    background: #ffffff !important;
    color: #475569 !important;
    border-radius: 999px !important;
    outline: none !important;
    box-shadow: 0 8px 24px rgba(15, 23, 42, 0.06);
  }
  .bg-n-alpha-2 {
    background-color: #eff6ff !important;
  }
  a[href*="/reports"],
  a[href*="/campaigns"],
  a[href*="/portals"],
  a[href*="/settings"] {
    display: none !important;
  }
  #lani-quick {
    position: fixed;
    z-index: 40;
    top: 16px;
    bottom: 16px;
    inset-inline-end: 16px;
    width: min(300px, calc(100vw - 32px));
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 18px 16px;
    background: #fff;
    border-radius: 28px;
    box-shadow: 0 24px 60px rgba(15, 23, 42, 0.08);
    overflow: auto;
  }
  #lani-quick b { font-size: 18px; }
  #lani-quick input, #lani-conv-find {
    width: 100%;
    border: 0;
    background: #ffffff;
    color: #000;
    border-radius: 999px;
    padding: 10px 14px;
    font: inherit;
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.08);
  }
  #lani-conv-find {
    display: block;
    width: 100%;
    margin: 8px 0;
    box-sizing: border-box;
  }
  .lani-quick-item {
    display: block;
    width: 100%;
    text-align: start;
    border: 0;
    background: #eff6ff;
    color: #1e3a8a;
    border-radius: 16px;
    padding: 10px 12px;
    margin: 0 0 8px;
    font: inherit;
    font-weight: 700;
    cursor: pointer;
  }
  .lani-quick-empty { color: #475569; margin: 0; }
  main.bg-n-brand\/5,
  main[class*="bg-n-brand"] {
    background: #f3f6fb !important;
  }
  main section.bg-white,
  main section.dark\:bg-n-solid-2 {
    background: #ffffff !important;
    border-radius: 36px !important;
    box-shadow: 0 24px 60px rgba(15, 23, 42, 0.08) !important;
    border: 0 !important;
  }
  main input {
    background: #ffffff !important;
    color: #0f172a !important;
    border-radius: 16px !important;
    box-shadow: 0 8px 24px rgba(15, 23, 42, 0.06);
  }
  main button[type="submit"] {
    background: #2563eb !important;
    color: #ffffff !important;
    border-radius: 999px !important;
    font-weight: 800;
  }
</style>
<style id="lani-desk-simplify">
  a[href*="/campaigns"],
  a[href*="/reports"],
  a[href*="/portals"],
  a[href*="/captain"],
  a[href*="/mentions"],
  a[href*="/participating"],
  a[href*="/unattended"],
  a[href*="/agent_bots"],
  a[href*="/macros"],
  li:has(> a[href*="/campaigns"]),
  li:has(> a[href*="/reports"]),
  li:has(> a[href*="/portals"]),
  li:has(> a[href*="/captain"]),
  li:has(> a[href*="/mentions"]),
  li:has(> a[href*="/participating"]),
  li:has(> a[href*="/unattended"]) {
    display: none !important;
  }
  #lani-live-draft-strip {
    display: none;
    position: relative;
    inset: auto;
    left: auto;
    transform: none;
    bottom: auto;
    z-index: 5;
    box-sizing: border-box;
    width: 100%;
    max-width: none;
    margin: 0;
    padding: 10px 14px;
    border-radius: 0;
    background: #fff;
    border: 0;
    border-radius: 16px;
    box-shadow: 0 24px 60px rgba(15, 23, 42, 0.08);
    font-size: 14px;
    line-height: 1.45;
    color: #0f172a;
    white-space: pre-wrap;
    word-break: break-word;
    pointer-events: none;
  }
  #lani-live-draft-strip.on { display: block; }
  #lani-live-draft-strip .lbl {
    font-size: 11px;
    letter-spacing: .04em;
    text-transform: none;
    color: #1d4ed8;
    font-weight: 800;
    margin-bottom: 4px;
  }
  @media (max-width: 720px) {
    .conversations-list .conversation,
    [data-testid="conversation-list"] li {
      padding-top: 10px !important;
      padding-bottom: 10px !important;
    }
    #lani-live-draft-strip { font-size: 15px; }
  }
</style>
<script id="lani-live-draft-inject">
(function(){
  if (window.__laniLiveDraftV14) return;
  window.__laniLiveDraftV14 = true;
  var API = location.origin;
  var keys = [];
  var lastText = '';
  var lastConvPath = '';
  var es = null;

  // Only open conversation threads — never login / inbox / settings.
  function inConversation() {
    return /\\/accounts\\/\\d+\\/conversations\\/\\d+/.test(location.pathname || '');
  }

  function setKeys(list) {
    keys = [];
    (list || []).forEach(function(k){
      k = String(k || '').trim();
      if (k && k.length >= 3 && keys.indexOf(k) < 0) keys.push(k);
    });
  }

  function applyContact(contact) {
    if (!contact || !inConversation()) return;
    var attrs = contact.custom_attributes || {};
    setKeys([
      attrs.buyer_id, attrs.buyerId, attrs.order_id, attrs.orderId,
      contact.identifier,
      contact.phone_number, contact.phone,
      contact.id ? String(contact.id) : '',
      contact.id ? ('contact:' + contact.id) : ''
    ]);
  }

  window.addEventListener('message', function(ev){
    var msg = ev.data; if (!msg) return;
    var data = msg.data || msg;
    if (msg.event === 'appContext' || msg.type === 'appContext' || data.contact || data.conversation) {
      applyContact(data.contact || (data.conversation && data.conversation.meta && data.conversation.meta.sender));
    }
  });

  async function resolveFromConversation() {
    try {
      var m = location.pathname.match(/\\/accounts\\/(\\d+)\\/conversations\\/(\\d+)/);
      if (!m) {
        keys = [];
        lastConvPath = '';
        paint('', false);
        disconnectSse();
        return;
      }
      connectSse();
      if (m[0] === lastConvPath && keys.length) return;
      lastConvPath = m[0];
      var res = await fetch('/api/v1/accounts/' + m[1] + '/conversations/' + m[2], {
        credentials: 'same-origin',
        headers: { Accept: 'application/json' }
      });
      if (!res.ok) return;
      var j = await res.json();
      var meta = j.meta || {};
      applyContact(meta.sender || meta.contact || j.contact);
    } catch (e) {}
  }

  function replyHost() {
    return (
      document.querySelector('.reply-box') ||
      document.querySelector('[class*="reply-box"]') ||
      document.querySelector('[data-testid="conversation-reply"]') ||
      null
    );
  }

  function ensureStrip() {
    var n = document.getElementById('lani-live-draft-strip');
    var host = replyHost();
    if (!n) {
      n = document.createElement('div');
      n.id = 'lani-live-draft-strip';
      n.innerHTML = '<div class="lbl">● Buyer typing / کڕیار دەنووسێت</div><div class="txt"></div>';
    }
    // Sit directly above the Chatwoot reply composer in the open chat column.
    if (host && host.parentNode) {
      if (n.parentNode !== host.parentNode || n.nextSibling !== host) {
        host.parentNode.insertBefore(n, host);
      }
    } else if (!n.parentNode) {
      document.body.appendChild(n);
    }
    return n;
  }

  function paint(text, show) {
    // Recover strip in chat; only hard-block outside conversations.
    if (!inConversation()) {
      show = false;
      text = '';
    }
    if (!show || !text) {
      var existing = document.getElementById('lani-live-draft-strip');
      if (existing) {
        existing.classList.remove('on');
        var emptyBox = existing.querySelector('.txt');
        if (emptyBox) emptyBox.textContent = '';
      }
      lastText = '';
      return;
    }
    var strip = ensureStrip();
    var box = strip.querySelector('.txt');
    if (text === lastText && strip.classList.contains('on')) return;
    lastText = text;
    if (box) box.textContent = text;
    strip.classList.add('on');
  }

  function eventMatches(ev) {
    if (!inConversation()) return false;
    var pk = ev.keys || [];
    // Inside an open chat: keep prior match rules so the strip still paints
    // while contact keys are loading (login is already gated above).
    if (!pk.length) return !keys.length;
    if (!keys.length) return true;
    for (var i = 0; i < keys.length; i++) {
      if (pk.indexOf(keys[i]) >= 0) return true;
    }
    return false;
  }

  function onPayload(ev) {
    if (!ev || !inConversation()) return;
    if (ev.type === 'hello' && Array.isArray(ev.items)) {
      for (var i = 0; i < ev.items.length; i++) {
        if (eventMatches(ev.items[i]) && ev.items[i].active && ev.items[i].text) {
          paint(ev.items[i].text, true);
          return;
        }
      }
      return;
    }
    if (!eventMatches(ev)) return;
    if (ev.active && ev.text) paint(ev.text, true);
    else paint('', false);
  }

  function disconnectSse() {
    if (es) { try { es.close(); } catch (e) {} es = null; }
  }

  function connectSse() {
    if (!inConversation()) { disconnectSse(); return; }
    if (es && es.readyState !== 2) return;
    if (es) { try { es.close(); } catch (e) {} }
    try {
      es = new EventSource(API + '/api/support/live-draft/stream');
      es.onmessage = function(msg) {
        try { onPayload(JSON.parse(msg.data)); } catch (e) {}
      };
      es.onerror = function() {};
    } catch (e) {}
  }

  var ku = {
    'My Inbox': 'نامەکانی من',
    'Conversations': 'گفتوگۆکان',
    'All Conversations': 'ھەموو گفتوگۆکان',
    'Channels': 'کەناڵەکان',
    'Labels': 'نیشانەکان',
    'Contacts': 'پەیوەندییەکان',
    'Mine': 'ھی من',
    'Unassigned': 'بێ خاوەن',
    'All': 'ھەموو',
    'Open': 'کراوە',
    'Search': 'گەڕان',
    'Search...': 'گەڕان',
    'There are no active conversations in this group.': 'ھیچ گفتوگۆیەکی چالاک لەم گرووپەدا نییە.',
    'No customer messages yet.': 'ھیچ نامەیەکی کڕیار نییە.'
  };

  function kurdish() {
    var nodes = document.querySelectorAll('a, button, span, p, h1, h2, h3, label, div');
    for (var i = 0; i < nodes.length; i++) {
      var kids = nodes[i].childNodes;
      for (var j = 0; j < kids.length; j++) {
        var node = kids[j];
        if (node.nodeType !== 3) continue;
        var raw = node.nodeValue || '';
        var text = raw.trim();
        if (!ku[text]) continue;
        var lead = raw.indexOf(text);
        node.nodeValue = raw.slice(0, lead) + ku[text] + raw.slice(lead + text.length);
      }
    }
  }

  function accountId() {
    var parts = location.pathname.split('/');
    var i = parts.indexOf('accounts');
    return i >= 0 ? parts[i + 1] : '';
  }

  var replies = [];

  function insertReply(content) {
    var editor = document.querySelector('.ProseMirror') || document.querySelector('[contenteditable="true"]') || document.querySelector('textarea');
    if (!editor) return;
    editor.focus();
    if (editor.tagName === 'TEXTAREA') {
      editor.value = content;
      editor.dispatchEvent(new Event('input', { bubbles: true }));
      return;
    }
    document.execCommand('insertText', false, content);
  }

  function renderQuick() {
    var list = document.getElementById('lani-quick-list');
    var find = document.getElementById('lani-quick-find');
    if (!list || !find) return;
    var q = (find.value || '').toLowerCase();
    list.innerHTML = '';
    var shown = 0;
    replies.forEach(function(item) {
      var code = item.short_code || '';
      var content = item.content || '';
      var blob = (code + ' ' + content).toLowerCase();
      if (q && blob.indexOf(q) < 0) return;
      var btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'lani-quick-item';
      btn.textContent = code || content.slice(0, 48);
      btn.title = content;
      btn.addEventListener('click', function() { insertReply(content); });
      list.appendChild(btn);
      shown = shown + 1;
    });
    if (!shown) {
      var empty = document.createElement('p');
      empty.className = 'lani-quick-empty';
      empty.textContent = 'ھیچ وەڵامێکی خێرا نییە.';
      list.appendChild(empty);
    }
  }

  function ensureQuick() {
    var box = document.getElementById('lani-quick');
    if (!inConversation()) {
      if (box) box.style.setProperty('display', 'none', 'important');
      return;
    }
    if (!box) {
      box = document.createElement('aside');
      box.id = 'lani-quick';
      box.innerHTML = '<b>وەڵامی خێرا</b><input id="lani-quick-find" placeholder="گەڕان" /><div id="lani-quick-list"></div>';
      document.body.appendChild(box);
      box.querySelector('#lani-quick-find').addEventListener('input', renderQuick);
      renderQuick();
    }
    box.style.setProperty('display', 'flex', 'important');
  }

  function loadQuick() {
    var id = accountId();
    if (!id) return;
    fetch(API + '/api/v1/accounts/' + id + '/canned_responses', {
      credentials: 'same-origin',
      headers: { Accept: 'application/json' }
    }).then(function(res) { return res.json(); }).then(function(data) {
      var list = data;
      if (data && data.payload) list = data.payload;
      if (!list || !list.length) replies = [];
      else replies = list;
      renderQuick();
    }).catch(function() {});
  }

  function filterConvs() {
    var find = document.getElementById('lani-conv-find');
    if (!find) return;
    var q = (find.value || '').toLowerCase();
    document.querySelectorAll('a[href*="/conversations/"]').forEach(function(row) {
      var show = !q || (row.textContent || '').toLowerCase().indexOf(q) >= 0;
      row.style.setProperty('display', show ? '' : 'none', 'important');
    });
  }

  function ensureConvSearch() {
    if (document.getElementById('lani-conv-find')) return;
    var nodes = document.querySelectorAll('span, h1, h2, div');
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      if (el.children.length) continue;
      var text = (el.textContent || '').trim();
      if (text !== 'Conversations' && text !== 'گفتوگۆکان') continue;
      var row = el.closest('li') || el.parentElement;
      if (!row || row.querySelector('#lani-conv-find')) return;
      var input = document.createElement('input');
      input.id = 'lani-conv-find';
      input.placeholder = 'گەڕان لە گفتوگۆکان';
      input.addEventListener('input', filterConvs);
      row.insertBefore(input, row.children[1] || null);
      return;
    }
  }

  function styleLogin() {
    if (location.pathname.indexOf('/login') < 0) return;
    document.querySelectorAll('img').forEach(function(img) {
      var src = img.getAttribute('src') || '';
      if (src.indexOf('logo') < 0) return;
      img.src = '/brand/lani-wordmark.svg';
      img.style.height = '44px';
      img.style.width = 'auto';
    });
    document.querySelectorAll('input').forEach(function(input) {
      var ph = input.getAttribute('placeholder') || '';
      if (ph.indexOf('example@') === 0) input.setAttribute('placeholder', 'Email');
      if (ph === 'Password') input.setAttribute('placeholder', 'Password');
    });
  }

  function keepLight() {
    document.documentElement.classList.remove('dark');
    document.body.classList.remove('dark');
  }

  function hideNavJunk() {
    keepLight();
    var names = ['reports', 'campaigns', 'help center', 'captain', 'mentions', 'portals', 'agent bots', 'settings'];
    var bits = ['/reports', '/campaigns', '/portals', '/captain', '/mentions', '/agent_bots', '/settings'];
    document.querySelectorAll('a, button, span').forEach(function(el) {
      var raw = (el.textContent || '').toLowerCase();
      while (raw.indexOf('  ') >= 0) raw = raw.split('  ').join(' ');
      var text = raw.trim();
      var href = (el.getAttribute && el.getAttribute('href')) || '';
      var drop = names.indexOf(text) >= 0;
      if (!drop) {
        for (var i = 0; i < bits.length; i++) {
          if (href.indexOf(bits[i]) >= 0) drop = true;
        }
      }
      if (!drop) return;
      var row = el.closest('li') || el.closest('a') || el.parentElement;
      if (row && row !== document.body) row.style.setProperty('display', 'none', 'important');
    });
    document.querySelectorAll('p, span, h1, h2, h3, div').forEach(function(el) {
      if (el.children.length) return;
      var text = (el.textContent || '').trim();
      if (text.indexOf('Uh oh') === 0) {
        el.textContent = 'No customer messages yet.';
        var block = el.parentElement;
        if (block) {
          block.querySelectorAll('img, svg').forEach(function(pic) {
            pic.style.setProperty('display', 'none', 'important');
          });
        }
      }
      if (text === 'to open command menu' || text === 'to view keyboard shortcuts') {
        var box = el.parentElement;
        if (box) box.style.setProperty('display', 'none', 'important');
      }
    });
  }

  async function pollBackup() {
    await resolveFromConversation();
    if (!inConversation()) {
      paint('', false);
      return;
    }
    if (!keys.length) return;
    try {
      var res = await fetch(API + '/api/support/live-draft/' + encodeURIComponent(keys[0]), {
        headers: { Accept: 'application/json', 'X-Client': 'support-agent' }
      });
      var j = await res.json();
      if (j.active && j.text) paint(j.text, true);
      else if (!es || es.readyState === 2) paint('', false);
    } catch (e) {}
  }

  function onRoute() {
    lastConvPath = '';
    resolveFromConversation();
  }

  var _push = history.pushState;
  history.pushState = function() {
    _push.apply(this, arguments);
    onRoute();
  };
  var _replace = history.replaceState;
  history.replaceState = function() {
    _replace.apply(this, arguments);
    onRoute();
  };
  window.addEventListener('popstate', onRoute);

  resolveFromConversation();
  ensureQuick();
  styleLogin();
  loadQuick();
  hideNavJunk();
  kurdish();
  ensureConvSearch();
  setInterval(function(){ hideNavJunk(); kurdish(); ensureQuick(); ensureConvSearch(); styleLogin(); pollBackup(); }, 1200);
  setInterval(loadQuick, 30000);

  // Optional: browser notification when tab is backgrounded (PWA / Add to Home Screen).
  try {
    if (typeof Notification !== 'undefined' && Notification.permission === 'default') {
      Notification.requestPermission().catch(function(){});
    }
  } catch (e) {}
})();
</script>
`;

function supportUpstream(): { host: string; port: number } {
  try {
    const u = new URL(
      String(ENV.SUPPORT_CHAT_UPSTREAM || 'http://127.0.0.1:3020').trim() ||
        'http://127.0.0.1:3020'
    );
    return {
      host: u.hostname || '127.0.0.1',
      port: Number(u.port) || 3020
    };
  } catch {
    return { host: '127.0.0.1', port: 3020 };
  }
}

export function isSupportPublicHost(hostHeader: string | undefined): boolean {
  const host = String(hostHeader || '')
    .split(',')[0]
    .trim()
    .toLowerCase()
    .replace(/:\d+$/, '');
  if (!host) return false;
  if (host === 'support.lanicenter.com' || host.startsWith('support.')) return true;
  const configured = String(ENV.SUPPORT_CHAT_PUBLIC_HOST || '')
    .split(',')
    .map((s) => s.trim().toLowerCase())
    .filter(Boolean);
  return configured.includes(host);
}

function proxyHttp(
  req: IncomingMessage,
  res: ServerResponse,
  targetPath: string,
  opts?: { injectTyping?: boolean }
): void {
  const { host, port } = supportUpstream();
  const fwdHost = String(
    req.headers.host || ENV.SUPPORT_CHAT_PUBLIC_HOST || 'support.lanicenter.com'
  )
    .split(',')[0]
    .trim();
  const headers: Record<string, string | string[] | undefined> = {
    ...req.headers,
    host: `${host}:${port}`,
    'x-forwarded-host': fwdHost,
    'x-forwarded-proto': 'https'
  };

  const proxyReq = http.request(
    {
      hostname: host,
      port,
      path: targetPath,
      method: req.method,
      headers
    },
    (proxyRes) => {
      const ct = String(proxyRes.headers['content-type'] || '');
      const inject =
        opts?.injectTyping &&
        ct.includes('text/html') &&
        (targetPath.startsWith('/app') || targetPath === '/' || targetPath.startsWith('/app?'));

      if (!inject) {
        res.writeHead(proxyRes.statusCode || 502, proxyRes.headers);
        proxyRes.pipe(res);
        return;
      }

      const chunks: Buffer[] = [];
      proxyRes.on('data', (c) => chunks.push(Buffer.isBuffer(c) ? c : Buffer.from(c)));
      proxyRes.on('end', () => {
        let html = Buffer.concat(chunks).toString('utf8');
        if (html.includes('</body>') && !html.includes('lani-live-draft-inject')) {
          html = html.replace('</body>', `${TYPING_INJECT}</body>`);
        }
        const outHeaders = { ...proxyRes.headers };
        delete outHeaders['content-length'];
        delete outHeaders['content-encoding'];
        outHeaders['cache-control'] = 'no-store';
        res.writeHead(proxyRes.statusCode || 200, outHeaders);
        res.end(html);
      });
    }
  );
  proxyReq.on('error', (err) => {
    console.warn('[support-proxy]', err.message);
    if (res.headersSent) return;
    const pathOnly = String(targetPath || '').split('?')[0] || '/';
    const deskUnavailable = path.join(SUPPORT_SITE, 'desk-unavailable.html');
    if (
      (pathOnly === '/app' || pathOnly.startsWith('/app/')) &&
      fs.existsSync(deskUnavailable)
    ) {
      res.statusCode = 503;
      res.setHeader('Content-Type', 'text/html; charset=utf-8');
      res.setHeader('Cache-Control', 'no-store');
      fs.createReadStream(deskUnavailable).pipe(res);
      return;
    }
    res.statusCode = 502;
    res.end('support upstream unavailable');
  });
  req.pipe(proxyReq);
}

function tryServePortal(req: Request, res: Response): boolean {
  const p = req.path || '/';
  let file = '';
  if (p === '/' || p === '' || p === '/index.html') {
    file = path.join(SUPPORT_SITE, 'index.html');
  } else if (p === '/help' || p === '/help/') {
    file = path.join(SUPPORT_SITE, 'help.html');
  } else if (p.startsWith('/help/') && !p.includes('..')) {
    const slug = p.replace(/^\/help\//, '').replace(/\/$/, '') || 'index';
    file = path.join(SUPPORT_SITE, 'articles', `${slug}.html`);
  } else if ((p === '/css/support.css' || p.startsWith('/css/support.css?')) && !p.includes('..')) {
    file = path.join(SUPPORT_SITE, 'css', 'support.css');
  } else if ((p === '/js/support.js' || p.startsWith('/js/support.js?')) && !p.includes('..')) {
    file = path.join(SUPPORT_SITE, 'js', 'support.js');
  } else if (
    p === '/app/login' ||
    p === '/app/login/' ||
    p === '/app/auth' ||
    p.startsWith('/app/auth/')
  ) {
    file = path.join(SUPPORT_SITE, 'desk-login.html');
  } else if (p === '/css/lani-type.css' || p.startsWith('/css/lani-type.css?')) {
    file = path.join(SUPPORT_SITE, 'css', 'lani-type.css');
  } else if (p.startsWith('/fonts/') && !p.includes('..')) {
    file = path.join(SUPPORT_SITE, p.replace(/^\//, ''));
  } else if ((p === '/js/desk-login.js' || p.startsWith('/js/desk-login.js?')) && !p.includes('..')) {
    file = path.join(SUPPORT_SITE, 'js', 'desk-login.js');
  } else if (p.startsWith('/support-agent/') && !p.includes('..')) {
    const name = p.replace('/support-agent/', '').replace(/\/$/, '');
    file = path.join(SITE_PUBLIC, 'support-agent', name);
  } else if ((p.startsWith('/brand/') || p === '/favicon.png' || p === '/logo.png') && !p.includes('..')) {
    file = path.join(SITE_PUBLIC, p.replace(/^\//, ''));
  } else {
    return false;
  }
  if (!fs.existsSync(file) || !fs.statSync(file).isFile()) return false;
  if (file.endsWith('.html')) res.setHeader('Cache-Control', 'no-store');
  res.sendFile(file);
  return true;
}

/** support.* — portal pages first, then Chatwoot (with typing inject on /app). */
export function supportHostProxy(req: Request, res: Response, next: NextFunction) {
  if (!isSupportPublicHost(req.headers.host || req.hostname)) return next();
  const p = req.path || '/';
  // Lani bridge APIs must hit Express — never proxy to Chatwoot
  if (p.startsWith('/api/support')) return next();
  // Never let Chatwoot eat the Epic portal or agent helper pages
  if (
    p === '/' ||
    p === '/help' ||
    p.startsWith('/help/') ||
    p === '/css/support.css' ||
    p === '/js/support.js' ||
    p === '/app/login' ||
    p === '/app/login/' ||
    p === '/app/auth' ||
    p.startsWith('/app/auth/') ||
    p === '/js/desk-login.js' ||
    p === '/css/lani-type.css' ||
    p.startsWith('/fonts/') ||
    p.startsWith('/support-agent/') ||
    p.startsWith('/brand/') ||
    p === '/favicon.png' ||
    p === '/logo.png'
  ) {
    if (tryServePortal(req, res)) return;
  }
  const url = req.originalUrl || req.url || '/';
  const inject = p === '/app' || p.startsWith('/app/');
  proxyHttp(req, res, url, { injectTyping: inject });
}

/**
 * Buyer-only Chatwoot paths on app/api hosts — never the agent desk login.
 */
export function isBuyerWidgetPath(path: string): boolean {
  if (!path) return false;
  if (path === '/widget' || path.startsWith('/widget/')) return true;
  if (path.startsWith('/api/v1/widget')) return true;
  if (path.startsWith('/packs/') || path.startsWith('/vite/') || path.startsWith('/assets/')) {
    return true;
  }
  if (path.startsWith('/cable')) return true;
  if (path.startsWith('/brand-assets/')) return true;
  if (path.startsWith('/rails/active_storage')) return true;
  return false;
}

/** @deprecated use isBuyerWidgetPath — kept name for imports */
export function isSupportDeskPath(path: string): boolean {
  return isBuyerWidgetPath(path);
}

export function supportPathProxy(req: Request, res: Response, next: NextFunction) {
  if (isSupportPublicHost(req.headers.host || req.hostname)) return next();
  const pathName = req.path || '';
  // Explicitly kill public agent desk / draft tools on app.* (no HTML stub)
  if (
    pathName === '/app' ||
    pathName.startsWith('/app/') ||
    // Buyer live-chat page is /chat (sitePageMap). Keep /support 404 so agent desk
    // cannot leak onto the marketplace host.
    pathName.startsWith('/support-agent') ||
    pathName.startsWith('/super_admin') ||
    (pathName.startsWith('/api/v1/') && !pathName.startsWith('/api/v1/widget'))
  ) {
    return res.status(404).type('text/plain').send('Not Found');
  }
  // Legacy /support and /contact → the public contact page.
  if (pathName === '/support' || pathName === '/support/' || pathName === '/contact' || pathName === '/contact/') {
    const q = req.url?.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
    return res.redirect(302, `/chat${q}`);
  }
  if (!isBuyerWidgetPath(pathName)) return next();
  const url = req.originalUrl || req.url || '/';
  proxyHttp(req, res, url);
}

export function supportWsUpgrade(
  req: IncomingMessage,
  socket: Duplex,
  head: Buffer
): boolean {
  const pathName = String(req.url || '').split('?')[0];
  const hostOk = isSupportPublicHost(req.headers.host);
  const pathOk =
    pathName.startsWith('/cable') ||
    pathName.startsWith('/widget') ||
    (hostOk && pathName.startsWith('/app'));
  if (!hostOk && !pathOk) return false;
  // Block agent websocket upgrade on public app host
  if (!hostOk && pathName.startsWith('/app')) {
    socket.destroy();
    return true;
  }
  const { host, port } = supportUpstream();
  const fwdHost = String(req.headers.host || 'support.lanicenter.com')
    .split(',')[0]
    .trim();
  const headers: Record<string, string | string[] | undefined> = {
    ...req.headers,
    host: `${host}:${port}`,
    'x-forwarded-host': fwdHost,
    'x-forwarded-proto': 'https'
  };
  const proxyReq = http.request({
    hostname: host,
    port,
    path: req.url || '/',
    method: 'GET',
    headers
  });
  proxyReq.on('upgrade', (proxyRes, proxySocket, proxyHead) => {
    socket.write(
      `HTTP/1.1 101 Switching Protocols\r\n` +
        Object.keys(proxyRes.headers)
          .map((k) => `${k}: ${proxyRes.headers[k]}`)
          .join('\r\n') +
        '\r\n\r\n'
    );
    if (proxyHead?.length) socket.write(proxyHead);
    proxySocket.pipe(socket);
    socket.pipe(proxySocket);
  });
  proxyReq.on('error', (err) => {
    console.warn('[support-ws]', err.message);
    socket.destroy();
  });
  if (head?.length) proxyReq.write(head);
  proxyReq.end();
  return true;
}
