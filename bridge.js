/* 내 AI 대시보드 — 연결 다리 (홈페이지판)
   위젯 화면이 부르는 window.claude.use('sample') 를 쓰는 사람 본인의 AI 로 이어 준다.
   연결 방식은 하나: 내 PC 연결 프로그램(127.0.0.1:8790). 그 PC 에 본인이 설치·로그인한 공식 Claude Code·Codex 를 부른다.
   (유료 API 키 방식은 2026-12-02 대표님 지시로 뺐다 — 각자 PC의 구독 AI만 쓴다)
   AI 연결은 선택: 하나도 없어도 위젯은 그대로 쓸 수 있다. */
(() => {
const LOCAL_PORT = 8790;
const ON_LOCAL = ['127.0.0.1', 'localhost'].includes(location.hostname) && location.port === String(LOCAL_PORT);
const LOCAL = ON_LOCAL ? '' : `http://127.0.0.1:${LOCAL_PORT}`;
// PC 연결 프로그램: 2026-12-02 exe(윈도우 스마트 앱 컨트롤 차단) → PowerShell 한 줄 실행으로 바꿈
const CONNECT_CMD = 'irm https://khyeons0810-sketch.github.io/my-ai-dashboard/connect.ps1 | iex';
const CHAT_SYSTEM = '너는 개인 대시보드 안의 AI 도우미다. 한국어 존댓말로, 결론부터 짧게 답한다. '
  + '도구·파일·인터넷은 쓸 수 없으니 도구 호출 흉내(XML·함수 호출 형식)를 절대 쓰지 말고 글로만 답한다. '
  + '사용자 메시지에 정해진 답 형식(JSON 등)이 있으면 그 형식을 정확히 지킨다.';

const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const NAME = { claude: 'Claude', gpt: 'GPT', collab: '협업' };
const LONG = { claude: 'Claude', gpt: 'ChatGPT' };
const fail = (code, extra) => Object.assign(new Error(code), { code }, extra || {});

/* ───────── 연결 설정 (이 브라우저에만 저장) ───────── */
const CKEY = 'dash.conn';
function loadConn() {
  let c = {}; try { c = JSON.parse(localStorage.getItem(CKEY) || '{}') || {}; } catch {}
  // 예전 버전에서 저장한 API 키 연결은 지운다
  for (const k of ['claude', 'gpt']) c[k] = { via: c[k] && c[k].via === 'local' ? 'local' : null };
  return c;
}
let CONN = loadConn();
const saveConn = () => localStorage.setItem(CKEY, JSON.stringify(CONN));
saveConn();

/* ───────── 내 PC 연결 프로그램 ───────── */
let LST = null;   // 프로그램 상태 (null = 꺼져 있거나 설치 안 됨)
function lapi(p, body, signal) {
  const h = { 'X-Dash': '1' };
  return fetch(LOCAL + p, body === undefined ? { headers: h, signal } :
    { method: 'POST', headers: { ...h, 'Content-Type': 'application/json' }, body: JSON.stringify(body), signal });
}
const lj = (p, b) => lapi(p, b).then(r => r.json());
async function refreshLocal() {
  const ctl = new AbortController(); const t = setTimeout(() => ctl.abort(), 2500);
  try { const r = await lapi('/api/status', undefined, ctl.signal); LST = r.ok ? await r.json() : null; }
  catch { LST = null; } finally { clearTimeout(t); }
  return LST;
}
const localReady = k => !!(LST && LST.ai[k] && LST.ai[k].state === 'ok');

/* ───────── 준비 상태 ───────── */
function ready(k) {
  if (k === 'collab') return ready('claude') && ready('gpt');
  const c = CONN[k]; if (!c) return false;
  return c.via === 'local' && localReady(k);
}
const readyList = () => ['claude', 'gpt', 'collab'].filter(ready);
function curAI() { const c = localStorage.getItem('dash.ai'); return ready(c) ? c : (readyList()[0] || null); }
async function refresh() {
  await refreshLocal();
  // PC 프로그램 화면으로 연 사람은 로그인된 AI 를 자동으로 이어 준다
  if (ON_LOCAL) for (const k of ['claude', 'gpt']) if (!CONN[k].via && localReady(k)) { CONN[k].via = 'local'; saveConn(); }
  paintBits();
}

/* ───────── 화면 조각: 머리글 버튼 · 대화창 AI 고르기 ───────── */
function paintBits() {
  const b = document.getElementById('btnAI');
  if (b) { const n = ['claude', 'gpt'].filter(ready).length; b.innerHTML = `AI 연결 <span class="aiw-dot ${n ? 'on' : ''}"></span>${n ? n + '개' : ''}`; }
  const sel = document.getElementById('chatAI');
  if (sel) {
    const list = readyList(), cur = curAI();
    sel.innerHTML = list.length ? list.map(k => `<option value="${k}" ${k === cur ? 'selected' : ''}>${NAME[k]}</option>`).join('')
      : '<option value="">연결 안 됨</option>';
    sel.disabled = !list.length;
    sel.title = cur === 'collab' ? 'GPT 초안 → Claude 검토 → GPT 최종 답 (화면 바꾸기는 안 됨)' : '대화할 AI';
  }
}

/* ───────── 내 PC 프로그램으로 호출 ───────── */
async function streamLocal(k, prompt, signal, onDelta) {
  let res;
  try { res = await lapi('/api/stream', { ai: k, prompt }, signal); }
  catch { throw fail(signal && signal.aborted ? 'cancelled' : 'offline'); }
  if (!res.ok) throw fail('offline', { detail: 'PC 연결 프로그램이 이 홈페이지 주소를 허용하지 않았어요 (' + res.status + ')' });
  const rd = res.body.getReader(), dec = new TextDecoder();
  let buf = '', text = '', err = null;
  try {
    for (;;) {
      const { value, done } = await rd.read(); if (done) break;
      buf += dec.decode(value, { stream: true });
      let i; while ((i = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, i); buf = buf.slice(i + 1); if (!line.trim()) continue;
        let ev; try { ev = JSON.parse(line); } catch { continue; }
        if (ev.t === 'delta') { text += ev.v; onDelta && onDelta(text); }
        else if (ev.t === 'done') text = ev.text ?? text;
        else if (ev.t === 'error') err = ev.v;
      }
    }
  } catch { throw fail(signal && signal.aborted ? 'cancelled' : 'offline'); }
  if (err && !text) throw fail('ai_error', { detail: err });
  return text;
}

const streamOne = streamLocal;

/* 협업: GPT 초안 → Claude 검토 → GPT 최종 */
async function streamCollab(prompt, signal, onDelta, onStep) {
  onStep && onStep('① GPT가 초안을 쓰는 중…');
  const d = await streamOne('gpt', prompt + '\n\n(위 질문에 대한 답 초안을 써 주세요.)', signal);
  onStep && onStep('② Claude가 초안을 검토하는 중…');
  const r = await streamOne('claude', `${prompt}\n\n--- GPT 초안 ---\n${d}\n\n이 초안의 틀린 점·빠진 점·고칠 점을 짧게 검토해 주세요.`, signal);
  onStep && onStep('③ GPT가 최종 답을 쓰는 중…');
  return streamOne('gpt', `${prompt}\n\n--- 내 초안 ---\n${d}\n\n--- Claude 검토 ---\n${r}\n\n검토를 반영한 최종 답만 써 주세요.`, signal, onDelta);
}

const stream = (ai, prompt, signal, onDelta, onStep) => ai === 'collab' ? streamCollab(prompt, signal, onDelta, onStep) : streamOne(ai, prompt, signal, onDelta);

/* ───────── window.claude.use('sample') 대신 ───────── */
function flatten(messages) {
  return messages.map(m => `### ${m.role === 'user' ? '사용자' : 'AI'}\n${typeof m.content === 'string' ? m.content : JSON.stringify(m.content)}`).join('\n\n')
    + '\n\n### AI\n(위 대화의 마지막 사용자 말에 답하세요. 첫 사용자 메시지는 이 대시보드가 정한 규칙입니다.)';
}
function pickJSON(t) {
  const s = String(t).replace(/^```(?:json)?\s*|\s*```\s*$/g, '');
  const a = s.indexOf('{'), b = s.lastIndexOf('}');
  if (a < 0 || b <= a) return null;
  try { return JSON.parse(s.slice(a, b + 1)); } catch { return null; }
}
function toolPrompt(tools) {
  return `\n\n[도구 사용법]\n이 대화에서 너는 아래 도구로 대시보드를 바꿀 수 있어. 도구는 이 화면이 대신 실행하고 결과를 다음 메시지로 줘.
반드시 JSON 객체 하나로만 답해(앞뒤 설명·코드블록 없이):
- 도구를 쓸 때: {"calls":[{"name":"도구이름","input":{...}}]}  (여러 개 가능, 순서대로 실행)
- 사용자에게 최종 답할 때: {"say":"사용자에게 할 말"}
도구 목록:\n` + tools.map(t => `- ${t.name}: ${t.description}${t.inputSchema ? '\n  input 형식: ' + JSON.stringify(t.inputSchema) : ''}`).join('\n');
}

async function sample(messages, opts = {}) {
  const ai = curAI();
  if (!ai) throw fail('not_connected');
  const signal = opts.signal;
  const onDelta = t => opts.onText && opts.onText({ text: t });
  const onStep = s => opts.onText && opts.onText({ text: s });
  if (!opts.tools || !opts.tools.length || ai === 'collab') {
    const text = await stream(ai, flatten(messages), signal, onDelta, onStep);
    return { text, truncated: false };
  }
  // 도구 쓰는 대화: JSON 약속으로 여러 번 주고받기 (어느 AI·연결 방식이든 같은 방식)
  const msgs = messages.map(m => ({ ...m }));
  msgs[0] = { ...msgs[0], content: msgs[0].content + toolPrompt(opts.tools) };
  for (let round = 0; round < 8; round++) {
    const raw = await stream(ai, flatten(msgs), signal, null, null);
    const j = pickJSON(raw);
    if (!j || !Array.isArray(j.calls) || !j.calls.length) {
      const say = j && typeof j.say === 'string' ? j.say : raw;
      onDelta(say); return { text: say, truncated: false };
    }
    onStep('대시보드 바꾸는 중…');
    const results = [];
    for (const c of j.calls) {
      const t = opts.tools.find(x => x.name === c.name);
      try { if (!t) throw new Error('없는 도구: ' + c.name); results.push({ name: c.name, ok: true, result: await t.execute(c.input || {}, { signal }) }); }
      catch (e) { if (signal && signal.aborted) throw fail('cancelled'); results.push({ name: c.name, ok: false, error: String(e && e.message || e) }); }
    }
    msgs.push({ role: 'assistant', content: JSON.stringify({ calls: j.calls }) });
    msgs.push({ role: 'user', content: '[도구 결과]\n' + JSON.stringify(results).slice(0, 30000) + '\n이어서 JSON 하나로 답해.' });
  }
  const t = '여러 번 바꾸다가 멈췄어요. 화면을 확인해 주세요.'; onDelta(t); return { text: t, truncated: false };
}
sample.json = async (messages, opts = {}) => {
  const ai = curAI(); if (!ai) throw fail('not_connected');
  const raw = await stream(ai === 'collab' ? 'claude' : ai, flatten(messages), opts.signal, null, null);
  const j = pickJSON(raw); if (!j) throw fail('invalid_json'); return j;
};
sample.limits = async () => ({ tools: curAI() !== 'collab' });
window.claude = { use: async name => { if (name !== 'sample') throw fail('not_declared'); return sample; } };

/* ───────── 연결 마법사 ───────── */
const css = `
.aiw-dot{display:inline-block;width:8px;height:8px;border-radius:50%;background:var(--muted);margin-left:4px;vertical-align:1px}
.aiw-dot.on{background:var(--ok)}
#chatAI{border:1px solid var(--line);background:var(--tile);border-radius:999px;padding:3px 8px;font-size:13px;margin-left:6px}
#aiw{position:fixed;inset:0;z-index:50;background:rgba(10,14,12,.38);display:flex;align-items:center;justify-content:center;padding:16px}
#aiw .box{background:var(--sheet);color:var(--fg);border:1px solid var(--line);border-radius:24px;box-shadow:var(--shadow);width:min(760px,100%);max-height:92vh;overflow:auto;padding:28px}
#aiw h2{font:700 24px/1.25 var(--f-display);margin:0 0 6px}
#aiw .lead{color:var(--muted);margin:0 0 20px}
#aiw .steps{display:flex;gap:6px;margin-bottom:18px}
#aiw .steps i{flex:1;height:4px;border-radius:4px;background:var(--line)}
#aiw .steps i.on{background:var(--accent)}
#aiw .pick{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}
@media (max-width:640px){#aiw .pick{grid-template-columns:1fr}}
#aiw .opt{border:2px solid var(--line);background:var(--tile-solid);border-radius:18px;padding:16px;cursor:pointer;text-align:left;color:inherit}
#aiw .opt[aria-pressed="true"]{border-color:var(--accent);background:var(--accent-soft)}
#aiw .opt b{display:block;font-size:16px;margin-bottom:4px}
#aiw .opt span{color:var(--muted);font-size:13px}
#aiw .cards{display:grid;gap:12px}
#aiw .card{border:1px solid var(--line);background:var(--tile-solid);border-radius:18px;padding:16px}
#aiw .card h3{margin:0 0 8px;font-size:16px;display:flex;gap:8px;align-items:center;flex-wrap:wrap}
#aiw .tabs{display:flex;gap:6px;margin-bottom:10px;flex-wrap:wrap}
#aiw .tabs button{border:1px solid var(--line);background:transparent;color:inherit;border-radius:999px;padding:4px 12px;font-size:13px;cursor:pointer}
#aiw .tabs button[aria-pressed="true"]{border-color:var(--accent);background:var(--accent-soft);font-weight:600}
#aiw .bdg{font-size:12px;font-weight:600;border-radius:99px;padding:1px 9px;border:1px solid currentColor}
#aiw .ok{color:var(--ok)} #aiw .warn{color:var(--warn)} #aiw .mute{color:var(--muted)} #aiw .bad{color:#C2412D}
#aiw .row{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-top:10px}
#aiw .small{font-size:13px;color:var(--muted)}
#aiw code{background:var(--bg);border:1px solid var(--line);border-radius:6px;padding:1px 6px;font-size:12px}
#aiw input[type=password],#aiw select{flex:1;min-width:180px;border:1px solid var(--line);background:var(--bg);color:inherit;border-radius:10px;padding:7px 10px}
#aiw .foot{display:flex;justify-content:space-between;gap:10px;margin-top:22px;flex-wrap:wrap}
#aiw .msg{font-size:13px;margin-top:8px;min-height:1em;white-space:pre-wrap}
`;
document.head.append(Object.assign(document.createElement('style'), { textContent: css }));

let step = 1, chosen = null;
function openWizard(startStep) {
  document.getElementById('aiw')?.remove();
  const ov = document.createElement('div'); ov.id = 'aiw';
  ov.innerHTML = '<div class="box" role="dialog" aria-modal="true" aria-label="AI 연결"></div>';
  document.body.append(ov);
  chosen = new Set(['claude', 'gpt'].filter(k => CONN[k].via));
  step = startStep || 1;
  draw();
}
function closeWizard() { document.getElementById('aiw')?.remove(); paintBits(); }
function finish() { localStorage.setItem('dash.onboarded', '1'); closeWizard(); }

function draw() {
  const box = document.querySelector('#aiw .box'); if (!box) return;
  const bar = `<div class="steps">${[1, 2, 3].map(i => `<i class="${i <= step ? 'on' : ''}"></i>`).join('')}</div>`;
  if (step === 1) {
    const opt = (k, t, d) => `<button class="opt" data-k="${k}" aria-pressed="${k === 'none' ? chosen.size === 0 : chosen.has(k)}"><b>${t}</b><span>${d}</span></button>`;
    box.innerHTML = `${bar}<h2>어떤 AI를 쓰고 계세요?</h2>
      <p class="lead">쓰는 것만 고르세요. 둘 다 안 써도 괜찮아요. 위젯은 AI 없이도 다 쓸 수 있어요.<br>이미 쓰고 있는 구독으로 연결해요. API 키나 추가 요금은 필요 없어요.</p>
      <div class="pick">${opt('claude', 'Claude', 'Claude 구독(Pro·Max) — PC의 Claude Code로 연결')}${opt('gpt', 'ChatGPT', 'ChatGPT 구독(Plus 등) — PC의 Codex로 연결')}${opt('none', '안 써요', 'AI 없이 위젯만 쓸게요')}</div>
      <div class="foot"><button class="btn ghost" data-a="skip">나중에 하기</button><button class="btn primary" data-a="next">다음</button></div>`;
    box.querySelectorAll('.opt').forEach(b => b.onclick = () => {
      const k = b.dataset.k;
      if (k === 'none') chosen.clear(); else chosen.has(k) ? chosen.delete(k) : chosen.add(k);
      draw();
    });
  } else if (step === 2) {
    const ks = [...chosen];
    box.innerHTML = `${bar}<h2>연결하기</h2>
      <p class="lead">내 PC에 <b>연결 프로그램</b>을 켜 두면, 그 PC에 로그인된 공식 Claude Code·Codex를 이 홈페이지에서 불러 써요. 이미 쓰는 구독 안에서 쓰고, 이 홈페이지는 로그인 정보를 받지 않아요.</p>
      <div class="cards">${ks.map(card).join('')}</div>
      <div class="foot"><button class="btn ghost" data-a="back">이전</button><div class="row" style="margin:0"><button class="btn" data-a="recheck">↻ 다시 확인</button><button class="btn primary" data-a="next">다음</button></div></div>`;
    box.querySelectorAll('[data-do]').forEach(el => el.onclick = () => act(el.dataset.ai, el.dataset.do, el));
  } else {
    const on = ['claude', 'gpt'].filter(ready);
    const how = () => 'PC 연결 프로그램';
    const line = k => `<div class="card"><h3>${LONG[k]} ${ready(k) ? `<span class="bdg ok">✓ 사용</span><span class="small">${how(k)}</span>` : '<span class="bdg mute">안 씀</span>'}</h3></div>`;
    box.innerHTML = `${bar}<h2>${on.length ? '준비됐어요' : 'AI 없이 시작해요'}</h2>
      <p class="lead">${on.length === 2 ? 'Claude·GPT 둘 다 연결됐어요. 대화창에서 <b>협업</b>(GPT 초안 → Claude 검토 → GPT 최종 답)도 쓸 수 있어요.'
        : on.length === 1 ? `오른쪽 아래 [AI와 대화]에서 ${LONG[on[0]]}에게 말로 화면을 바꿔 달라고 하면 돼요.`
        : '위젯은 지금 바로 쓸 수 있어요. AI는 나중에 오른쪽 위 [AI 연결]에서 언제든 연결하면 돼요.'}</p>
      <div class="cards">${line('claude')}${line('gpt')}</div>
      <div class="foot"><button class="btn ghost" data-a="back">이전</button><button class="btn primary" data-a="done">대시보드 시작</button></div>`;
  }
  box.querySelectorAll('[data-a]').forEach(b => b.onclick = () => nav(b.dataset.a, b));
}

async function nav(a, b) {
  if (a === 'skip' || a === 'done') return finish();
  if (a === 'back') { step--; return draw(); }
  if (a === 'recheck') { b.disabled = true; await refresh(); autoLink(); return draw(); }
  if (a === 'next' && step === 1) {
    for (const k of ['claude', 'gpt']) if (!chosen.has(k)) CONN[k] = { via: null };
    autoLink();
    step = chosen.size ? 2 : 3; return draw();
  }
  if (a === 'next' && step === 2) { await refresh(); autoLink(); step = 3; return draw(); }
}

function card(k) {
  const using = ready(k) ? '<span class="bdg ok">✓ 연결됨</span>' : '<span class="bdg mute">연결 안 됨</span>';
  return `<div class="card"><h3>${LONG[k]} ${using}</h3>${localBody(k)}<div class="msg" id="aiw-m-${k}"></div></div>`;
}
function localBody(k) {
  if (!LST) return `<div class="small">구독(Claude Pro·Max, ChatGPT Plus 등)으로 쓰려면 이 PC에 <b>연결 프로그램</b>을 켜 두어야 해요.
      프로그램이 이 PC의 공식 ${k === 'claude' ? 'Claude Code' : 'Codex'}를 불러 쓰고, 로그인은 공식 창에서 직접 해요.</div>
    <div class="small" style="margin-top:6px">① 시작 메뉴에서 <b>PowerShell</b>을 열고 ② 아래 한 줄을 붙여넣어 Enter ③ 그 창은 켜 둔 채 [다시 확인]을 누르세요. (윈도우 전용)</div>
    <div class="row"><code style="user-select:all;word-break:break-all">${esc(CONNECT_CMD)}</code><button class="btn primary sm" data-ai="${k}" data-do="copycmd">복사</button></div>`;
  const a = LST.ai[k];
  const badge = { ok: '<span class="bdg ok">공식 프로그램 로그인됨</span>', login: '<span class="bdg warn">로그인 필요</span>',
    missing: '<span class="bdg mute">설치 안 됨</span>', unknown: '<span class="bdg bad">확인 실패</span>' }[a.state];
  let body = `<div class="small">PC 연결 프로그램 켜짐 · ${badge}</div>`;
  if (a.state === 'missing') body += `<div class="small" style="margin-top:6px">이 PC에 ${k === 'claude' ? 'Claude Code' : 'Codex'}가 아직 없어요. 설치 창에서 실행되는 공식 명령: <code>${esc(a.install.cmd)}</code></div>
    <div class="row"><button class="btn primary sm" data-ai="${k}" data-do="install">설치 창 열기</button><a class="small" href="${a.install.page}" target="_blank" rel="noopener">공식 설치 안내</a></div>`;
  else if (a.state === 'login' || a.state === 'unknown') body += `<div class="row"><button class="btn primary sm" data-ai="${k}" data-do="login">공식 로그인 창 열기</button></div>`;
  else body += `<div class="small" style="margin-top:6px">로그인 방식: ${esc(a.how)}${a.tested ? ` · 시험 통과 ${esc(a.tested)}` : ''}</div>
    <div class="row">${CONN[k].via === 'local' ? '' : `<button class="btn primary sm" data-ai="${k}" data-do="uselocal">이걸로 연결</button>`}<button class="btn sm" data-ai="${k}" data-do="testlocal">연결 시험</button></div>`;
  return body;
}

async function act(k, what, el) {
  const m = () => document.getElementById('aiw-m-' + k);
  const say = (t, cls = '') => { const e = m(); if (e) { e.className = 'msg ' + cls; e.textContent = t; } };
  const errText = e => e.code === 'offline' ? '연결하지 못했어요. PC 연결 프로그램이 켜져 있는지 확인해 주세요.' : (e.detail || e.message);
  try {
    if (what === 'copycmd') {
      try { await navigator.clipboard.writeText(CONNECT_CMD); return say('✓ 복사했어요. PowerShell 창에 붙여넣고 Enter를 누르세요.', 'ok'); }
      catch { return say('복사가 막혀 있어요. 위 명령을 직접 선택해 복사해 주세요.'); }
    }
    if (what === 'testlocal') {
      el.disabled = true; say('시험 질문을 보내는 중… (보통 5~30초)');
      const r = await lj('/api/test', { ai: k }); el.disabled = false;
      return r.ok ? say(`✓ 답을 받았어요 (${r.sec}초): "${r.reply}"`, 'ok') : say('실패: ' + r.error, 'bad');
    }
    if (what === 'uselocal') { CONN[k] = { via: 'local' }; saveConn(); paintBits(); draw(); return say('✓ PC 연결 프로그램으로 연결했어요.', 'ok'); }
    if (what === 'install') { await lj('/api/install', { ai: k }); return say('설치 창을 열었어요. 끝나면 [다시 확인]을 눌러 주세요.'); }
    if (what === 'login') { const r = await lj('/api/login', { ai: k }); return r.error ? say(r.error, 'bad') : say('로그인 창을 열었어요. 로그인한 뒤 [다시 확인]을 눌러 주세요.'); }
  } catch (e) { if (el) el.disabled = false; say('실패: ' + errText(e), 'bad'); }
}

/* 고른 AI 가 PC 에서 로그인돼 있으면 바로 연결해 준다 */
function autoLink() { for (const k of chosen || []) if (!CONN[k].via && localReady(k)) CONN[k] = { via: 'local' }; saveConn(); paintBits(); }

/* ───────── 시작 ───────── */
window.addEventListener('DOMContentLoaded', async () => {
  const sel = document.getElementById('chatAI');
  if (sel) sel.onchange = () => { localStorage.setItem('dash.ai', sel.value); paintBits(); };
  const b = document.getElementById('btnAI');
  if (b) b.onclick = async () => { await refresh(); openWizard(1); };
  paintBits();
  await refresh();
  if (!localStorage.getItem('dash.onboarded')) openWizard(1);
});
window.dashOpenWizard = async () => { await refresh(); openWizard(1); };
})();
