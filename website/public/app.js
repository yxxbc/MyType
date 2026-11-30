const copy = document.getElementById('copy');
const cmd = document.getElementById('install-cmd');

if (copy && cmd) {
  copy.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(cmd.textContent.trim());
      copy.textContent = '已复制';
      copy.classList.add('done');
      setTimeout(() => {
        copy.textContent = '复制';
        copy.classList.remove('done');
      }, 1600);
    } catch {
      const range = document.createRange();
      range.selectNodeContents(cmd);
      const selection = window.getSelection();
      selection.removeAllRanges();
      selection.addRange(range);
    }
  });
}

// ---------- 版本号和更新记录 ----------

const esc = (value) => String(value ?? '').replace(/[&<>"']/g, (ch) => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
}[ch]));

const formatDate = (value) => {
  if (!value) return '';
  const [year, month, day] = String(value).split('-');
  if (!year || !month || !day) return value;
  return `${year} 年 ${Number(month)} 月 ${Number(day)} 日`;
};

async function loadManifest() {
  try {
    const response = await fetch('/releases/latest.json', { cache: 'no-cache' });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    return await response.json();
  } catch {
    return null;
  }
}

function releasesOf(data) {
  if (Array.isArray(data?.releases) && data.releases.length) return data.releases;
  return data?.version ? [data] : [];
}

function applyVersions(data) {
  if (!data?.version) return;
  document.querySelectorAll('[data-version]').forEach((node) => {
    node.textContent = `v${data.version}`;
  });
}

function changelogList(items) {
  if (!Array.isArray(items) || !items.length) return '';
  return `<ul class="release-notes">${items.map((item) => `<li>${esc(item)}</li>`).join('')}</ul>`;
}

function releaseHead(release, latest) {
  return `
    <div class="release-head">
      <span class="release-version">v${esc(release.version)}</span>
      <time datetime="${esc(release.date)}">${esc(formatDate(release.date))}</time>
      ${latest ? '<span class="release-badge">最新</span>' : ''}
    </div>`;
}

function renderHomeChangelog(data) {
  const box = document.getElementById('latest-changelog');
  if (!box) return;
  const releases = releasesOf(data);
  if (!releases.length) {
    box.innerHTML = '<p class="muted-note">暂时读不到更新记录，可以去 <a href="https://github.com/yxxbc/MyType/releases" target="_blank" rel="noopener">GitHub Releases</a> 看看。</p>';
    return;
  }
  const [latest, ...older] = releases;
  box.innerHTML = `
    <article class="release-card latest">
      ${releaseHead(latest, true)}
      ${changelogList(latest.changelog)}
      <a class="release-link" href="/changelog">查看完整更新记录 →</a>
    </article>
    ${older.length ? `<div class="release-history">${older.slice(0, 6).map((release) =>
      `<a href="/changelog#v${esc(release.version)}">v${esc(release.version)} · ${esc(formatDate(release.date))}</a>`
    ).join('')}</div>` : ''}`;
}

function renderChangelogPage(data) {
  const box = document.getElementById('changelog-list');
  if (!box) return;
  const releases = releasesOf(data);
  if (!releases.length) {
    box.innerHTML = '<p class="muted-note">暂时读不到更新记录，可以去 <a href="https://github.com/yxxbc/MyType/releases" target="_blank" rel="noopener">GitHub Releases</a> 看看。</p>';
    return;
  }
  box.innerHTML = releases.map((release, index) => `
    <article class="timeline-item" id="v${esc(release.version)}">
      <span class="timeline-dot" aria-hidden="true"></span>
      <div class="timeline-card">
        ${releaseHead(release, index === 0)}
        ${changelogList(release.changelog)}
        <a class="release-link" href="${esc(release.downloadUrl || `/dl/${release.tag}/`)}">下载 v${esc(release.version)}</a>
      </div>
    </article>`).join('');
}

loadManifest().then((data) => {
  if (!data) return;
  applyVersions(data);
  renderHomeChangelog(data);
  renderChangelogPage(data);
});

// ---------- 网页里的输入演示 ----------

const DEMO_DICT = [
  { p: 'nihao', c: ['你好', '拟好', '泥壕'] },
  { p: 'ni', c: ['你', '呢', '泥', '拟', '逆'] },
  { p: 'hao', c: ['好', '号', '浩', '豪', '耗'] },
  { p: 'wo', c: ['我', '握', '窝', '卧'] },
  { p: 'women', c: ['我们', '我门'] },
  { p: 'de', c: ['的', '得', '地', '德'] },
  { p: 'shi', c: ['是', '时', '事', '使', '十'] },
  { p: 'zhongguo', c: ['中国', '种过', '忠果'] },
  { p: 'jintian', c: ['今天', '金田', '津甜'] },
  { p: 'tianqi', c: ['天气', '天启', '田七'] },
  { p: 'dazi', c: ['打字', '搭子', '大字'] },
  { p: 'shurufa', c: ['输入法', '输入发'] },
  { p: 'mytype', c: ['MyType'] },
  { p: 'zaijian', c: ['再见', '在见'] },
  { p: 'xiexie', c: ['谢谢', '些些'] },
  { p: 'wanshang', c: ['晚上', '万上'] },
  { p: 'mingtian', c: ['明天', '明填'] },
  { p: 'pinyin', c: ['拼音', '拼因'] },
  { p: 'shurukuang', c: ['输入框', '输入筐'] },
];

function lookupCandidates(buffer) {
  const query = buffer.toLowerCase().replace(/[^a-z]/g, '');
  if (!query) return [];
  const exact = [];
  const prefix = [];
  for (const entry of DEMO_DICT) {
    if (entry.p === query) exact.push(entry);
    else if (entry.p.startsWith(query)) prefix.push(entry);
  }
  prefix.sort((a, b) => a.p.length - b.p.length);
  const seen = new Set();
  const candidates = [];
  for (const entry of [...exact, ...prefix]) {
    for (const text of entry.c) {
      if (seen.has(text)) continue;
      seen.add(text);
      candidates.push({ text });
      if (candidates.length === 5) return candidates;
    }
  }
  return candidates;
}

function setupDemo() {
  const editor = document.getElementById('demo-editor');
  const input = document.getElementById('demo-input');
  const text = document.getElementById('demo-text');
  const preedit = document.getElementById('demo-preedit');
  const bar = document.getElementById('demo-candidates');
  const reset = document.getElementById('demo-reset');
  if (!editor || !input || !text || !preedit || !bar) return;

  const state = { committed: '', buffer: '', selected: 0, candidates: [] };

  function candidatesFor(buffer) {
    const found = lookupCandidates(buffer);
    if (found.length) return found;
    return buffer ? [{ text: buffer, raw: true }] : [];
  }

  function render() {
    text.textContent = state.committed;
    preedit.textContent = state.buffer;
    editor.classList.toggle('composing', Boolean(state.buffer));
    editor.classList.toggle('empty', !state.committed && !state.buffer);

    state.candidates = candidatesFor(state.buffer);
    if (!state.buffer || !state.candidates.length) {
      bar.hidden = true;
      bar.innerHTML = '';
      return;
    }
    state.selected = Math.min(state.selected, state.candidates.length - 1);
    bar.hidden = false;
    bar.innerHTML = state.candidates.map((candidate, index) => `
      <button class="candidate${index === state.selected ? ' selected' : ''}${candidate.raw ? ' raw' : ''}"
              type="button" role="option" aria-selected="${index === state.selected}"
              data-index="${index}">
        <span class="candidate-num">${index + 1}</span>
        <span class="candidate-text">${esc(candidate.text)}</span>
      </button>`).join('');
  }

  function commit(index) {
    const candidate = state.candidates[index];
    if (!candidate) return;
    state.committed += candidate.text;
    if (!/\s$/.test(state.committed)) state.committed += ' ';
    state.buffer = '';
    state.selected = 0;
    input.value = '';
    render();
  }

  function focusInput() {
    input.focus({ preventScroll: true });
  }

  input.addEventListener('focus', () => editor.classList.add('is-focused'));
  input.addEventListener('blur', () => editor.classList.remove('is-focused'));
  editor.addEventListener('click', focusInput);

  bar.addEventListener('mousedown', (event) => event.preventDefault());
  bar.addEventListener('click', (event) => {
    const button = event.target.closest('.candidate');
    if (!button) return;
    commit(Number(button.dataset.index));
    focusInput();
  });

  input.addEventListener('keydown', (event) => {
    if (event.metaKey || event.ctrlKey || event.altKey) return;
    const key = event.key;

    if (/^[a-zA-Z]$/.test(key)) {
      event.preventDefault();
      state.buffer += key.toLowerCase();
      state.selected = 0;
      render();
      return;
    }

    if (key === ' ' || key === "'") {
      event.preventDefault();
      if (state.buffer) commit(state.selected);
      else state.committed += ' ';
      render();
      return;
    }

    if (key === 'Backspace') {
      event.preventDefault();
      if (state.buffer) {
        state.buffer = state.buffer.slice(0, -1);
        state.selected = 0;
      } else {
        state.committed = state.committed.slice(0, -1);
      }
      render();
      return;
    }

    if (key === 'Escape') {
      event.preventDefault();
      state.buffer = '';
      render();
      return;
    }

    if (key === 'ArrowLeft' || key === 'ArrowRight') {
      if (!state.buffer || !state.candidates.length) return;
      event.preventDefault();
      const delta = key === 'ArrowRight' ? 1 : -1;
      state.selected = (state.selected + delta + state.candidates.length) % state.candidates.length;
      render();
      return;
    }

    if (/^[1-9]$/.test(key) && state.buffer) {
      event.preventDefault();
      const index = Number(key) - 1;
      if (index < state.candidates.length) commit(index);
      return;
    }

    if (key === 'Enter') {
      event.preventDefault();
      if (state.buffer) commit(state.selected);
      else state.committed += '\n';
      render();
    }
  });

  // 手机软键盘走 input 事件：把字母并进拼音缓冲，隐藏输入框自己不留内容。
  input.addEventListener('input', () => {
    const value = input.value.toLowerCase();
    if (!value) {
      if (state.buffer) state.buffer = state.buffer.slice(0, -1);
      render();
      return;
    }
    const letters = value.replace(/[^a-z]/g, '');
    if (letters) {
      state.buffer += letters;
      state.selected = 0;
    }
    input.value = '';
    render();
  });

  reset?.addEventListener('click', () => {
    state.committed = '';
    state.buffer = '';
    state.selected = 0;
    input.value = '';
    render();
    focusInput();
  });

  render();
}

setupDemo();
