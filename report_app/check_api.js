// check_api.js - run while "node server.js" is running:  node check_api.js
// Logs in as DPO/CPO (district read-only oversight) and calls every read endpoint.
const base = 'http://localhost:' + (process.env.PORT || 3000) + '/api';
const get = async (p, t) => {
  const r = await fetch(base + p, { headers: t ? { Authorization: 'Bearer ' + t } : {} });
  let j = null; try { j = await r.json(); } catch { /* ignore */ }
  return { ok: r.ok, status: r.status, j };
};
(async () => {
  const login = await fetch(base + '/login', { method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'ccpo.lahore', password: 'Pass@1234' }) });
  const lj = await login.json();
  if (!login.ok) { console.log('LOGIN FAILED:', lj.error); console.log('Did you run build_all.sql?'); process.exit(1); }
  console.log('login ok as', lj.user.full_name, '(' + (lj.user.designation_name || lj.user.role_name) + ')');
  const t = lj.token;
  const cases = await get('/cases', t);
  const cid = cases.ok && cases.j.length ? cases.j[0].case_id : 1;
  let bad = 0;
  for (const p of [
    '/me', '/me/permissions', '/dashboard', '/hierarchy', '/analytics', '/hotspots', '/flags',
    '/incidents', '/fir', '/register', '/cases', '/cases/' + cid, '/summons',
    '/custody', '/bail', '/court', '/evidence', '/officers', '/audit',
    '/lookups', '/reports', '/report/workload',
    '/report/cases_by_status?status=Challan%20Submitted',
    '/report/cases_by_status?period=Day&reference_date=2026-06-15',
    '/report/cases_by_status?period=Week&reference_date=2026-06-17',
    '/report/cases_by_status?period=Bi-weekly&reference_date=2026-06-17',
    '/report/cases_by_status?period=Month&reference_date=2026-06-17',
    '/report/cases_by_status?period=Annual&reference_date=2026-06-17',
    '/report/cases_by_status?date_from=2026-06-01&date_to=2026-06-16',
    '/report/incidents_summary?period=Day&reference_date=2026-06-15',
    '/report/incidents_summary?period=Week&reference_date=2026-06-17',
    '/report/incidents_summary?period=Bi-weekly&reference_date=2026-06-17',
    '/report/incidents_summary?period=Month&reference_date=2026-06-17',
    '/report/incidents_summary?period=Annual&reference_date=2026-06-17',
    '/report/incidents_summary?date_from=2026-06-01&date_to=2026-06-16',
    '/report/evidence?period=Bi-weekly&reference_date=2026-11-30',
    '/report/evidence?date_from=2026-10-01&date_to=2026-10-16'
  ]) {
    const r = await get(p, t);
    let extraBad = false;
    let extraMsg = '';
    if (r.ok && p === '/hierarchy') {
      const divs = r.j?.divisions?.length || 0;
      const stns = r.j?.stations?.length || 0;
      if (divs !== 6 || stns !== 10) { extraBad = true; extraMsg = `expected 6 divisions & 10 stations, got ${divs}/${stns}`; }
    }
    if (r.ok && p === '/hotspots') {
      const stns = r.j?.stations?.length || 0;
      const divs = r.j?.divisions?.length || 0;
      if (stns !== 10 || divs !== 6) { extraBad = true; extraMsg = `expected 10 stations & 6 divisions in hotspots, got ${stns}/${divs}`; }
    }
    if (!r.ok || extraBad) bad++;
    console.log((r.ok && !extraBad ? 'OK    ' : 'FAIL  ') + p + (r.ok && !extraBad ? '' : '  ->  ' + (extraMsg || (r.status + ' ' + (r.j && r.j.error)))));
  }
  console.log(bad ? '\n' + bad + ' endpoint(s) failed.' : '\nAll endpoints work.');
  process.exit(bad ? 1 : 0);
})();
