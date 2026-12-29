import engine, { samples, version } from './engine.js';

const byId = id => document.getElementById(id);
byId('version').textContent = 'v' + version;
byId('version').href = 'https://github.com/Yh8848/moondrain/tree/v' + version;
const form = document.querySelector('form');
const historyInput = byId('history');
const incoming = byId('incoming');
const scenario = byId('scenario');
const protect = byId('protect');
const status = byId('status');
let report;

function lines(input) {
  const rows = input.value.replace(/^\uFEFF/, '').split(/\r\n?|\n/);
  if (rows.at(-1) === '') rows.pop();
  if (rows.length > 500) throw Error('每栏最多处理 500 行，请缩短输入。');
  return rows.map((message, index) => ({ line: index + 1, message }))
    .filter(row => row.message.trim());
}

function analyze() {
  const training = lines(historyInput);
  const queries = lines(incoming);
  if (!training.length) throw Error('请输入至少一条历史日志。');
  const model = protect.checked
    ? engine.configure(0.7, 2, 32, 1024, samples.settings)
    : engine.create(0.7, 2, 32, 1024);
  if (!model) throw Error('无法建立模型，请检查引擎配置。');
  for (const row of training) {
    if (!engine.learn(model, row.message)) throw Error(`历史日志第 ${row.line} 行超出输入限制。`);
  }
  const templates = JSON.parse(engine.summary(model));
  const matches = queries.map(row => {
    const result = engine.match_line(model, row.message);
    if (result && !result.startsWith('{')) throw Error(`新版本日志第 ${row.line} 行无法处理，请检查长度和分词。`);
    return { ...row, event: result ? JSON.parse(result) : null };
  });
  return { trained: training.length, protectStatus: protect.checked, templates, matches };
}

function element(tag, value, style) {
  const node = document.createElement(tag);
  node.textContent = value;
  if (style) node.className = style;
  return node;
}

function showTable(detail) {
  byId('matches').setAttribute('aria-pressed', String(detail));
  byId('templates').setAttribute('aria-pressed', String(!detail));
  const headers = detail ? ['匹配状态', '日志原文', '提取参数'] : ['模板 ID', '日志模板', '出现次数'];
  const head = element('tr', '');
  for (const title of headers) head.append(element('th', title));
  document.querySelector('thead').replaceChildren(head);
  const body = document.querySelector('tbody');
  body.replaceChildren();
  const addRow = (label, content, value, style) => {
    const row = element('tr', '');
    const first = element('td', '');
    first.append(element('span', label, style));
    row.append(first, element('td', content), element('td', value));
    body.append(row);
  };
  if (detail) {
    for (const { event, message } of report.matches) {
      const values = event?.parameters.map(p => p.value).join(' · ');
      addRow(event ? '命中 #' + event.cluster.id : '未知', message, values || '—', event ? 'hit' : 'miss');
    }
    if (!report.matches.length) {
      const cell = element('td', '在新版本日志栏输入内容，再运行分析即可查看匹配。');
      cell.colSpan = 3;
      body.insertRow().append(cell);
    }
  } else {
    for (const t of report.templates) addRow('#' + t.id, t.template, t.count, 'hit');
  }
}

function run() {
  byId('results').hidden = true;
  report = null;
  try {
    report = analyze();
    const { trained, matches, templates } = report;
    const hits = matches.filter(row => row.event).length;
    byId('summary').replaceChildren(...[
      ['训练行数', trained], ['学习模板', templates.length], ['已命中', hits], ['未知日志', matches.length - hits],
    ].map(([title, count]) => {
      const metric = element('div', title);
      metric.append(element('strong', count));
      return metric;
    }));
    showTable(matches.length > 0);
    status.textContent = '';
    byId('results').hidden = false;
  } catch (error) {
    status.textContent = error.message;
  }
}

function loadSample() {
  const orders = scenario.value === 'orders';
  const checkout = scenario.value === 'checkout';
  historyInput.value = orders ? samples.orders : checkout ? samples.checkout : '';
  incoming.value = orders ? samples.incoming : checkout
    ? 'checkout request REQ-107 503 took 450 ms\ncheckout request REQ-108 502 took 330 ms' : '';
  protect.checked = checkout;
  if (orders || checkout) run();
  else {
    invalidate();
    historyInput.focus();
  }
}

function invalidate() {
  report = null;
  byId('results').hidden = true;
  status.textContent = '输入已更新，运行分析查看结果。';
}

form.onsubmit = event => {
  event.preventDefault();
  run();
};
for (const field of [historyInput, incoming, protect]) field.oninput = invalidate;
scenario.onchange = loadSample;
byId('reset').onclick = loadSample;
byId('matches').onclick = () => showTable(true);
byId('templates').onclick = () => showTable(false);
byId('download').onclick = () => {
  const file = new Blob([JSON.stringify(report, null, 2)], { type: 'application/json' });
  const link = document.createElement('a');
  link.href = URL.createObjectURL(file);
  link.download = 'moondrain.json';
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 10000);
};
form.querySelector('button[type=submit]').disabled = false;
loadSample();
