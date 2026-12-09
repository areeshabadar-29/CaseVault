// check_api.js - run while "node server.js" is running:  node check_api.js
// Logs in and calls every read endpoint, so a wrong column name shows up as one clear line.
const base = 'http://localhost:' + (process.env.PORT || 3000) + '/api';
const get = async (p, t) => {
  const r = await fetch(base + p, { headers: t ? { Authorization: 'Bearer ' + t } : {} });
  let j = null; try { j = await r.json(); } catch { /* ignore */ }
  return { ok: r.ok, status: r.status, j };
};
(async () => {
  const login = await fetch(base + '/login', { method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'tariq.mahmood', password: 'Pass@1234' }) });
  const lj = await login.json();
  if (!login.ok) { console.log('LOGIN FAILED:', lj.error); console.log('Did you run sql/03_logic/procedures_app_b.sql and sql/05_security/grants_app_b.sql?'); process.exit(1); }
  console.log('login ok as', lj.user.full_name, '(' + lj.user.role_name + ')');
  const t = lj.token;
  const cases = await get('/cases', t);
  const cid = cases.ok && cases.j.length ? cases.j[0].case_id : 1;
  let bad = 0;
  for (const p of ['/me', '/dashboard', '/incidents', '/fir', '/register', '/cases', '/cases/' + cid, '/summons', '/custody', '/court', '/evidence', '/officers', '/audit', '/lookups', '/reports', '/report/workload']) {
    const r = await get(p, t);
    if (!r.ok) bad++;
    console.log((r.ok ? 'OK    ' : 'FAIL  ') + p + (r.ok ? '' : '  ->  ' + r.status + ' ' + (r.j && r.j.error)));
  }
  console.log(bad ? '\n' + bad + ' endpoint(s) failed. Paste this output to Claude.' : '\nAll endpoints work.');
})();
