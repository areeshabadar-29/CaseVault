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
    '/me', '/me/permissions', '/dashboard', '/analytics', '/hotspots', '/flags',
    '/incidents', '/fir', '/register', '/cases', '/cases/' + cid, '/summons',
    '/custody', '/bail', '/court', '/evidence', '/officers', '/audit',
    '/lookups', '/reports', '/report/workload', '/report/cases_by_status?status=Challan%20Submitted'
  ]) {
    const r = await get(p, t);
    if (!r.ok) bad++;
    console.log((r.ok ? 'OK    ' : 'FAIL  ') + p + (r.ok ? '' : '  ->  ' + r.status + ' ' + (r.j && r.j.error)));
  }
  console.log(bad ? '\n' + bad + ' endpoint(s) failed.' : '\nAll endpoints work.');
  process.exit(bad ? 1 : 0);
})();
