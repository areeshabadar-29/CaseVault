require('dotenv').config();
const express = require('express');
const sql = require('mssql');

// To add a report: create reports/<name>.js and list it here.
const reports = {
  cases_by_status: require('./reports/cases_by_status'),
  incidents_summary: require('./reports/incidents_summary'),
  evidence: require('./reports/evidence'),
  workload: require('./reports/workload')
};

const pool = new sql.ConnectionPool({
  server: process.env.DB_SERVER || 'localhost',
  port: Number(process.env.DB_PORT || 1433),
  database: process.env.DB_NAME || 'casevault',
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  requestTimeout: 60000,
  pool: { max: 10, min: 2, idleTimeoutMillis: 30000 },
  options: { encrypt: true, trustServerCertificate: true }
});
const connected = pool.connect();

const esc = s => String(s ?? '').replace(/[&<>"']/g,
  c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const show = v => (v instanceof Date ? v.toISOString().slice(0, 10) : v);

const page = (title, body) => `<!doctype html><html><head><meta charset="utf-8">
<title>${esc(title)}</title><style>
body{font-family:sans-serif;margin:2rem}table{border-collapse:collapse}
td,th{border:1px solid #ccc;padding:4px 8px}th{background:#f0f0f0}
form{margin-bottom:1rem}label{margin-right:1rem}</style></head><body>${body}</body></html>`;

function filterForm(name, report, params) {
  const fields = report.filters.map(f => {
    const v = params[f.name] ?? '';
    if (f.type === 'select') {
      const opts = ['', ...f.options]
        .map(o => `<option value="${esc(o)}"${o === v ? ' selected' : ''}>${esc(o || 'All')}</option>`).join('');
      return `<label>${esc(f.label)} <select name="${f.name}">${opts}</select></label>`;
    }
    const inputType = f.type === 'date' ? 'date' : 'text';
    return `<label>${esc(f.label)} <input type="${inputType}" name="${f.name}" value="${esc(v)}"></label>`;
  }).join('');
  const qs = new URLSearchParams(params).toString();
  return `<form method="get">${fields}<button>Run</button> <a href="/report/${name}/csv?${qs}">Export CSV</a></form>`;
}

function table(rows) {
  if (!rows.length) return '<p>No rows.</p>';
  const cols = Object.keys(rows[0]);
  const head = cols.map(c => `<th>${esc(c)}</th>`).join('');
  const body = rows.map(r => `<tr>${cols.map(c => `<td>${esc(show(r[c]))}</td>`).join('')}</tr>`).join('');
  return `<table><tr>${head}</tr>${body}</table><p>${rows.length} row(s)</p>`;
}

function csv(rows) {
  if (!rows.length) return '';
  const cols = Object.keys(rows[0]);
  const cell = v => {
    let s = String(show(v) ?? '');
    if (/^[=+\-@]/.test(s)) s = "'" + s;           // stop spreadsheet formula injection
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return [cols.join(','), ...rows.map(r => cols.map(c => cell(r[c])).join(','))].join('\r\n');
}

const app = express();
const { requireAuth, canReports, runScopedReport } = require('./api')(app, pool, connected, reports);
const path = require('path');
// Serves the built React app (report_app/client/dist) when it exists
app.use(express.static(path.join(__dirname, 'client', 'dist')));

app.get('/', (req, res) => res.send(page('CaseVault reports',
  `<h1>CaseVault</h1><p>Sign in through the web application to view role-scoped reports.</p>`)));

app.get('/report/:name', requireAuth, canReports, async (req, res) => {
  try {
    await connected;
    const out = await runScopedReport(req, req.params.name, req.query);
    if (!out) return res.status(404).send(page('Not found', '<p>Unknown report.</p>'));
    res.send(page(out.report.title,
      `<h1>${esc(out.report.title)}</h1>${filterForm(req.params.name, out.report, req.query)}${table(out.rows)}`));
  } catch (e) {
    res.status(e.httpStatus || 500).send(page('Error', `<p>${esc(e.message)}</p>`));
  }
});

app.get('/report/:name/csv', requireAuth, canReports, async (req, res) => {
  try {
    await connected;
    const out = await runScopedReport(req, req.params.name, req.query);
    if (!out) return res.status(404).send('Unknown report');
    res.set('Content-Type', 'text/csv');
    res.set('Content-Disposition', `attachment; filename="${req.params.name}.csv"`);
    res.send(csv(out.rows));
  } catch (e) {
    res.status(e.httpStatus || 500).send(e.message);
  }
});

app.listen(process.env.PORT || 3000, () => console.log('Reports on http://localhost:' + (process.env.PORT || 3000)));