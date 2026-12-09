require('dotenv').config();
const express = require('express');
const sql = require('mssql');

// To add a report: create reports/<name>.js and list it here.
const reports = {
  workload: require('./reports/workload'),
  evidence: require('./reports/evidence'),
  cases_by_status: require('./reports/cases_by_status')
};

const pool = new sql.ConnectionPool({
  server: process.env.DB_SERVER || 'localhost',
  port: Number(process.env.DB_PORT || 1433),
  database: process.env.DB_NAME || 'casevault',
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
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
    return `<label>${esc(f.label)} <input name="${f.name}" value="${esc(v)}"></label>`;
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
require('./api')(app, pool, connected);   // Phase 9: login and web API
const path = require('path');
// Serves the built React app (report_app/client/dist) when it exists
app.use(express.static(path.join(__dirname, 'client', 'dist')));

app.get('/api/reports', (req, res) =>
  res.json(Object.entries(reports).map(([name, r]) => ({ name, title: r.title }))));

app.get('/api/report/:name', async (req, res) => {
  const report = reports[req.params.name];
  if (!report) return res.status(404).json({ error: 'Unknown report.' });
  try {
    await connected;
    const rows = await report.run(pool, req.query);
    res.json({ title: report.title, filters: report.filters, rows });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

const analyticsQueries = {
  kpis: 'SELECT * FROM v_analytics_kpis',
  casesByStatus: 'SELECT status_name, case_count FROM v_analytics_cases_by_status ORDER BY sort_order',
  casesPerMonth: 'SELECT period_month, cases_opened FROM v_analytics_cases_per_month ORDER BY period_month',
  incidentsByCategory: 'SELECT category_name, incident_count FROM v_analytics_incidents_by_category ORDER BY incident_count DESC',
  evidenceByDisposition: 'SELECT disposition_status, item_count FROM v_analytics_evidence_by_disposition',
  casesByStation: 'SELECT station_name, open_cases, closed_cases FROM v_analytics_cases_by_station ORDER BY station_name',
  workload: 'SELECT full_name, primary_cases, support_cases, cover_cases FROM v_officer_workload WHERE open_cases > 0 ORDER BY open_cases DESC'
};

app.get('/api/analytics', async (req, res) => {
  try {
    await connected;
    const out = {};
    for (const [key, q] of Object.entries(analyticsQueries)) {
      out[key] = (await pool.request().query(q)).recordset;
    }
    out.kpis = out.kpis[0];
    res.json(out);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

app.get('/', (req, res) => res.send(page('CaseVault reports',
  `<h1>CaseVault reports</h1><ul>${Object.entries(reports)
    .map(([k, r]) => `<li><a href="/report/${k}">${esc(r.title)}</a></li>`).join('')}</ul>`)));

app.get('/report/:name', async (req, res) => {
  const report = reports[req.params.name];
  if (!report) return res.status(404).send(page('Not found', '<p>Unknown report.</p>'));
  try {
    await connected;
    const rows = await report.run(pool, req.query);
    res.send(page(report.title,
      `<h1>${esc(report.title)}</h1>${filterForm(req.params.name, report, req.query)}${table(rows)}<p><a href="/">All reports</a></p>`));
  } catch (e) {
    res.status(500).send(page('Error', `<p>${esc(e.message)}</p>`));
  }
});

app.get('/report/:name/csv', async (req, res) => {
  const report = reports[req.params.name];
  if (!report) return res.status(404).send('Unknown report');
  try {
    await connected;
    const rows = await report.run(pool, req.query);
    res.set('Content-Type', 'text/csv');
    res.set('Content-Disposition', `attachment; filename="${req.params.name}.csv"`);
    res.send(csv(rows));
  } catch (e) {
    res.status(500).send(e.message);
  }
});

app.listen(process.env.PORT || 3000, () => console.log('Reports on http://localhost:' + (process.env.PORT || 3000)));