// check_roles.js - Phase 11 live API RBAC verification (Member B).
// Logs in as EVERY Punjab Police demo account through the real Express API,
// checks /api/me/permissions, verifies allowed calls return HTTP 200 and forbidden
// calls return HTTP 403, then prints a PASS/FAIL summary table.
// Usage: node check_roles.js  (start server first: node server.js)
const BASE = process.env.API_BASE || 'http://localhost:3000/api';
const PASS = 'Pass@1234';

async function req(method, path, token, body) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = 'Bearer ' + token;
  const r = await fetch(BASE + path, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined
  });
  let data = null;
  try { data = await r.json(); } catch {}
  return { status: r.status, data };
}

async function login(username) {
  const r = await req('POST', '/login', null, { username, password: PASS });
  if (r.status !== 200 || !r.data?.token) {
    throw new Error(`Login failed for ${username}: HTTP ${r.status} ${JSON.stringify(r.data)}`);
  }
  return r.data;
}

const results = [];
function record(account, roleLabel, check, expected, actual, ok, detail = '') {
  results.push({ account, roleLabel, check, expected, actual, result: ok ? 'PASS' : 'FAIL', detail });
}

async function testAccount({ username, label, expectedPerms, allowGets = [], forbidGets = [], forbidPosts = [], expectPositions = 1 }) {
  try {
    const auth = await login(username);
    const tok = auth.token;

    // 1. /me/permissions check
    const mp = await req('GET', '/me/permissions', tok);
    const perms = new Set(mp.data?.permissions || []);
    const posCount = (mp.data?.positions || []).length;
    const missing = expectedPerms.filter(p => !perms.has(p));
    record(
      username, label, 'GET /me/permissions',
      `200 + ${expectedPerms.length} perms, >=${expectPositions} pos`,
      `${mp.status} (${perms.size} perms, ${posCount} pos)`,
      mp.status === 200 && missing.length === 0 && posCount >= expectPositions,
      missing.length ? `missing: ${missing.join(', ')}` : ''
    );

    // 2. Allowed GET endpoints -> 200
    for (const path of allowGets) {
      const r = await req('GET', path, tok);
      record(username, label, `ALLOW GET ${path}`, '200', String(r.status), r.status === 200, r.status !== 200 ? (r.data?.error || '') : '');
    }

    // 3. Forbidden GET endpoints -> 403
    for (const path of forbidGets) {
      const r = await req('GET', path, tok);
      record(username, label, `DENY  GET ${path}`, '403', String(r.status), r.status === 403, r.status !== 403 ? (r.data?.error || '') : '');
    }

    // 4. Forbidden POST endpoints -> 403
    for (const [path, body] of forbidPosts) {
      const r = await req('POST', path, tok, body || {});
      record(username, label, `DENY  POST ${path}`, '403', String(r.status), r.status === 403, r.status !== 403 ? (r.data?.error || '') : '');
    }
  } catch (e) {
    record(username, label, 'LOGIN / RUN', '200', 'ERR', false, e.message);
  }
}

(async () => {
  const accounts = [
    {
      username: 'fdo.gulberg', label: 'Front Desk (Constable)',
      expectedPerms: ['incident.report', 'incident.view_own'],
      allowGets: ['/dashboard', '/incidents'],
      forbidGets: ['/cases', '/custody', '/fir', '/analytics', '/hierarchy', '/audit', '/admin/users', '/leaves'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/officers/2/leave', { from_date: '2026-12-20', to_date: '2026-12-25', cover_officer_id: 3 }],
        ['/cases/1/evidence', { description: 'unauthorized' }]
      ]
    },
    {
      username: 'clerk.gulberg', label: 'Dual: Front Desk + Moharrir (HC)',
      expectPositions: 2,
      expectedPerms: ['incident.report', 'incident.view_own', 'register.daily', 'fir.record_register', 'property.record', 'fir.view'],
      allowGets: ['/dashboard', '/incidents', '/fir', '/register', '/property'],
      forbidGets: ['/cases', '/custody', '/audit', '/admin/users'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }]
      ]
    },
    {
      username: 'do.gulberg', label: 'Duty Officer (HC)',
      expectedPerms: ['incident.report', 'incident.forward_urgent', 'incident.view_today', 'shift.handover'],
      allowGets: ['/dashboard', '/incidents', '/handovers'],
      forbidGets: ['/cases', '/custody', '/fir', '/audit', '/admin/users'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Case Opened' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }]
      ]
    },
    {
      username: 'tariq.mahmood', label: 'SHO Gulberg (Inspector)',
      expectedPerms: ['incident.review', 'fir.register', 'case.assign', 'case.reassign', 'case.close', 'custody.supervise', 'station.read'],
      allowGets: ['/dashboard', '/incidents', '/cases', '/fir', '/custody', '/analytics', '/hotspots', '/officers', '/leaves'],
      forbidGets: ['/audit', '/admin/users'],
      forbidPosts: [
        ['/cases/1/diary', { update_note: 'SHO not IO' }],
        ['/cases/1/evidence', { description: 'SHO not IO' }],
        ['/cases/1/final-reports', { report_type: 'Untraced', summary: 'x' }],
        ['/final-reports/1/forward', {}],
        ['/final-reports/1/check', {}],
        ['/final-reports/1/approve', {}],
        ['/cases/2/teams', { officer_id: 18, team_role: 'Lead', sho_approved_by: 1, sp_approved_by: 5 }]
      ]
    },
    {
      username: 'ayesha.khan', label: 'IO Gulberg (SI)',
      expectedPerms: ['case.update_diary', 'statement.record', 'evidence.collect', 'summons.issue', 'suspect.identify', 'arrest.record', 'remand.apply', 'finalreport.prepare', 'hearing.record'],
      allowGets: ['/dashboard', '/cases', '/cases/1', '/summons', '/custody', '/court'],
      forbidGets: ['/incidents', '/analytics', '/hierarchy', '/audit', '/admin/users', '/leaves'],
      forbidPosts: [
        ['/incidents', { category_id: 1, area_id: 1, address: 'x' }],
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/officers/2/leave', { from_date: '2026-12-20', to_date: '2026-12-25', cover_officer_id: 3 }],
        ['/final-reports/1/forward', {}],
        ['/final-reports/1/check', {}]
      ]
    },
    {
      username: 'sana.malik', label: 'IO Model Town (Inspector)',
      expectedPerms: ['case.update_diary', 'finalreport.prepare', 'statement.record'],
      allowGets: ['/dashboard', '/cases', '/cases/4'],
      forbidGets: ['/audit', '/admin/users'],
      forbidPosts: [
        ['/incidents/9/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/4/assign', { officer_id: 7, assignment_type: 'Primary' }]
      ]
    },
    {
      username: 'custody.gulberg', label: 'Custody Duty Officer (HC)',
      expectedPerms: ['custody.record_entry', 'custody.record_exit', 'custody.record_production', 'custody.view_board'],
      allowGets: ['/dashboard', '/custody'],
      forbidGets: ['/cases', '/incidents', '/fir', '/analytics', '/audit', '/admin/users', '/leaves'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/custody/2/remand', { days: 2 }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/cases/1/evidence', { description: 'custody officer cannot collect' }]
      ]
    },
    {
      username: 'beat.gulberg', label: 'Beat Officer (Constable)',
      expectedPerms: ['beat.report', 'hotspots.area', 'analytics.area'],
      allowGets: ['/dashboard', '/beat-reports', '/hotspots', '/analytics'],
      forbidGets: ['/cases', '/incidents', '/custody', '/fir', '/audit', '/admin/users', '/leaves'],
      forbidPosts: [
        ['/incidents', { category_id: 1, area_id: 1, address: 'x' }],
        ['/cases/1/status', { new_status: 'On Hold', note: 'x' }],
        ['/cases/1/evidence', { description: 'beat officer cannot collect' }]
      ]
    },
    {
      username: 'bilal.ahmed', label: 'Evidence Custodian (SI)',
      expectedPerms: ['evidence.custody'],
      allowGets: ['/dashboard', '/evidence'],
      forbidGets: ['/cases', '/incidents', '/custody', '/audit', '/admin/users'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }]
      ]
    },
    {
      username: 'sdpo.gulberg', label: 'SDPO Gulberg Circle (ASP Ops)',
      expectedPerms: ['subdivision.read', 'workload.view', 'fir.view', 'analytics.subdivision', 'hotspots.subdivision'],
      allowGets: ['/dashboard', '/cases', '/cases/1/summary', '/incidents', '/fir', '/analytics', '/hotspots', '/officers', '/leaves'],
      forbidGets: ['/audit', '/admin/users', '/cases/1/statements', '/cases/1/bail', '/cases/1/links', '/cases/1/teams', '/cases/1/transfers', '/cases/1/graph', '/evidence', '/bail', '/summons', '/court', '/pfsa'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/cases/1/status', { new_status: 'Closed', note: 'x', closure_outcome: 'Solved' }],
        ['/final-reports/1/check', {}],
        ['/final-reports/1/approve', {}],
        ['/cases/2/teams', { officer_id: 18, team_role: 'Lead', sho_approved_by: 1, sp_approved_by: 72 }]
      ]
    },
    {
      username: 'sdpo.cantt', label: 'SDPO Barki Circle (DSP Ops)',
      expectedPerms: ['subdivision.read', 'workload.view', 'fir.view', 'analytics.subdivision', 'hotspots.subdivision'],
      allowGets: ['/dashboard', '/cases', '/incidents', '/fir', '/analytics', '/hotspots', '/officers', '/leaves'],
      forbidGets: ['/audit', '/admin/users', '/evidence', '/bail', '/summons', '/court', '/pfsa'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/final-reports/1/check', {}],
        ['/final-reports/1/approve', {}]
      ]
    },
    {
      username: 'adpp.lahore', label: 'Public Prosecutor (ADPP Lahore)',
      expectedPerms: ['prosecution.review', 'prosecution.file_court', 'district.read', 'fir.view'],
      allowGets: ['/dashboard', '/prosecution/queue', '/prosecutors', '/cases', '/fir'],
      forbidGets: ['/audit', '/admin/users'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/final-reports/1/forward', {}],
        ['/final-reports/1/check', {}],
        ['/final-reports/1/approve', {}]
      ]
    },
    {
      username: 'imran.sheikh', label: 'SP Investigation (SP)',
      expectedPerms: ['district.read', 'finalreport.review', 'finalreport.approve', 'team.create', 'case.reassign', 'case.close', 'analytics.district', 'hotspots.district'],
      allowGets: ['/dashboard', '/cases', '/incidents', '/fir', '/analytics', '/hotspots', '/officers'],
      forbidGets: ['/audit', '/admin/users'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/final-reports', { report_type: 'Untraced', summary: 'x' }]
      ]
    },
    {
      username: 'sp.operations', label: 'SP Operations (SP Ops)',
      expectedPerms: ['district.read', 'subdivision.read', 'workload.view', 'fir.view', 'analytics.district', 'hotspots.district'],
      allowGets: ['/dashboard', '/cases', '/cases/4/summary', '/analytics', '/hotspots'],
      forbidGets: ['/audit', '/admin/users', '/cases/4/statements', '/cases/4/bail', '/evidence', '/court', '/pfsa', '/report/evidence'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/cases/1/status', { new_status: 'Closed', note: 'x', closure_outcome: 'Solved' }],
        ['/final-reports/1/check', {}],
        ['/final-reports/1/approve', {}],
        ['/cases/2/teams', { officer_id: 18, team_role: 'Lead', sho_approved_by: 1, sp_approved_by: 56 }]
      ]
    },
    {
      username: 'ccpo.lahore', label: 'DPO / CPO (DIG, Read-Only)',
      expectedPerms: ['district.read', 'analytics.district', 'hotspots.district', 'workload.view', 'audit.view'],
      allowGets: ['/dashboard', '/cases', '/incidents', '/fir', '/analytics', '/hotspots', '/officers', '/audit', '/leaves'],
      forbidGets: ['/admin/users'],
      forbidPosts: [
        ['/incidents', { category_id: 1, area_id: 1, address: 'x' }],
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/cases/1/status', { new_status: 'Closed', note: 'x', closure_outcome: 'Solved' }],
        ['/final-reports/1/approve', {}],
        ['/officers/2/leave', { from_date: '2026-12-20', to_date: '2026-12-25', cover_officer_id: 3 }],
        ['/cases/1/evidence', { description: 'CPO read-only' }]
      ]
    },
    {
      username: 'nadia.hussain', label: 'Administrator',
      expectedPerms: ['admin.officers', 'admin.ranks', 'admin.designations', 'admin.stations', 'admin.subdivisions', 'admin.users', 'audit.view'],
      allowGets: ['/dashboard', '/admin/users', '/officer-designations', '/officers', '/audit'],
      forbidGets: ['/cases', '/incidents', '/custody'],
      forbidPosts: [
        ['/incidents', { category_id: 1, area_id: 1, address: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/cases/1/status', { new_status: 'Closed', note: 'x', closure_outcome: 'Solved' }],
        ['/officers/2/leave', { from_date: '2026-12-20', to_date: '2026-12-25', cover_officer_id: 3 }],
        ['/cases/1/evidence', { description: 'Admin cannot collect' }]
      ]
    },
    {
      username: 'zainab.iqbal', label: 'Auditor (Read-Only)',
      expectedPerms: ['district.read', 'audit.view', 'fir.view', 'analytics.district', 'hotspots.district'],
      allowGets: ['/dashboard', '/cases', '/incidents', '/fir', '/analytics', '/hotspots', '/officers', '/audit'],
      forbidGets: ['/admin/users'],
      forbidPosts: [
        ['/incidents', { category_id: 1, area_id: 1, address: 'x' }],
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/cases/1/status', { new_status: 'Closed', note: 'x', closure_outcome: 'Solved' }]
      ]
    },
    {
      username: 'igp.punjab', label: 'IGP Punjab (Province Read-Only)',
      expectedPerms: ['district.read', 'analytics.district', 'hotspots.district', 'workload.view', 'fir.view', 'audit.view'],
      allowGets: ['/dashboard', '/hierarchy', '/cases', '/analytics', '/hotspots', '/officers', '/audit'],
      forbidGets: ['/admin/users'],
      forbidPosts: [
        ['/incidents', { category_id: 1, area_id: 1, address: 'x' }],
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/final-reports/1/approve', {}]
      ]
    },
    {
      username: 'dig.ops.lahore', label: 'DIG Operations Lahore (Summary-Only)',
      expectedPerms: ['district.read', 'analytics.district', 'hotspots.district', 'workload.view', 'fir.view', 'audit.view'],
      allowGets: ['/dashboard', '/hierarchy', '/cases', '/cases/1/summary', '/analytics', '/hotspots', '/officers', '/audit'],
      forbidGets: ['/admin/users', '/cases/1/statements', '/cases/1/bail', '/evidence', '/court', '/pfsa', '/report/evidence'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/final-reports/1/approve', {}]
      ]
    },
    {
      username: 'dig.inv.lahore', label: 'DIG Investigation Lahore',
      expectedPerms: ['district.read', 'finalreport.review', 'finalreport.approve', 'case.reassign', 'team.create', 'analytics.district', 'hotspots.district', 'audit.view'],
      allowGets: ['/dashboard', '/hierarchy', '/cases', '/analytics', '/hotspots', '/officers', '/audit'],
      forbidGets: ['/admin/users'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/final-reports', { report_type: 'Untraced', summary: 'x' }]
      ]
    },
    {
      username: 'dsp.inv.modeltown', label: 'DSP Investigation Model Town',
      expectedPerms: ['subdivision.read', 'finalreport.review', 'case.reassign', 'workload.view', 'fir.view', 'analytics.subdivision', 'hotspots.subdivision'],
      allowGets: ['/dashboard', '/hierarchy', '/cases', '/fir', '/analytics', '/hotspots', '/officers'],
      forbidGets: ['/audit', '/admin/users'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/final-reports/1/approve', {}],
        ['/cases/2/teams', { officer_id: 18, team_role: 'Lead', sho_approved_by: 1, sp_approved_by: 5 }]
      ]
    },
    {
      username: 'ic.inv.gulberg', label: 'In-Charge Investigation Gulberg',
      expectedPerms: ['case.assign', 'case.reassign', 'case.status', 'case.close', 'finalreport.forward', 'workload.view', 'station.read', 'fir.view'],
      allowGets: ['/dashboard', '/hierarchy', '/cases', '/fir', '/analytics', '/hotspots', '/officers'],
      forbidGets: ['/audit', '/admin/users'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/final-reports/1/check', {}],
        ['/final-reports/1/approve', {}]
      ]
    },
    {
      username: 'ddpp.lahore', label: 'DDPP Lahore (District Prosecutor)',
      expectedPerms: ['prosecution.review', 'prosecution.file_court', 'prosecution.reassign', 'case.judicial_dispose', 'district.read', 'fir.view'],
      allowGets: ['/dashboard', '/prosecution/queue', '/prosecutors', '/cases', '/fir', '/court'],
      forbidGets: ['/admin/users', '/audit'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/final-reports/1/approve', {}]
      ]
    },
    {
      username: 'adpp.cantt', label: 'ADPP Cantt Div (Division Prosecutor)',
      expectedPerms: ['prosecution.review', 'prosecution.file_court', 'case.judicial_dispose', 'district.read', 'fir.view'],
      allowGets: ['/dashboard', '/prosecution/queue', '/prosecutors', '/cases', '/fir'],
      forbidGets: ['/admin/users', '/audit'],
      forbidPosts: [
        ['/incidents/13/review', { outcome: 'Invalid', reason: 'x' }],
        ['/cases/1/assign', { officer_id: 2, assignment_type: 'Primary' }],
        ['/final-reports/1/approve', {}]
      ]
    }
  ];

  for (const acc of accounts) {
    await testAccount(acc);
  }

  // ---- Security regression checks: unauthenticated report routes, RBAC on reports, IDOR on case sub-routes, IO assigned-case scoping ----
  const ORIGIN = BASE.replace(/\/api$/, '');
  for (const p of ['/api/reports', '/api/report/evidence', '/report/evidence', '/report/evidence/csv']) {
    const r = await fetch(ORIGIN + p);
    record('anonymous', 'Unauthenticated', `DENY  GET ${p}`, '401', String(r.status), r.status === 401);
  }

  const fdo = await login('fdo.gulberg');
  for (const p of ['/reports', '/report/evidence']) {
    const r = await req('GET', p, fdo.token);
    record('fdo.gulberg', 'Front Desk (Constable)', `DENY  GET ${p}`, '403', String(r.status), r.status === 403);
  }

  const sho = await login('tariq.mahmood'); // Station 1 (Gulberg); Case 6 is Station 3 (Anarkali)
  for (const p of ['/cases/6/bail', '/cases/6/statements', '/cases/6/links', '/cases/6/teams']) {
    const r = await req('GET', p, sho.token);
    record('tariq.mahmood', 'SHO Gulberg (IDOR Guard)', `SCOPE GET ${p}`, '404', String(r.status), r.status === 404);
  }
  const shoRep = await req('GET', '/report/workload?station_id=2', sho.token);
  const shoOnlySt1 = shoRep.status === 200 && Array.isArray(shoRep.data?.rows) &&
    shoRep.data.rows.every(x => x.station_name === 'Gulberg Police Station');
  record('tariq.mahmood', 'SHO Gulberg (Report Scope)', 'SCOPE GET /report/workload?station_id=2', '200 St1',
    `${shoRep.status} (${(shoRep.data?.rows || []).length} rows)`, shoOnlySt1);

  const shoLeaveOther = await req('POST', '/officers/6/leave', sho.token, { from_date: '2026-12-20', to_date: '2026-12-25', cover_officer_id: 7 });
  record('tariq.mahmood', 'SHO Gulberg (Leave Scope)', 'SCOPE POST /officers/6/leave', '403', String(shoLeaveOther.status), shoLeaveOther.status === 403);
  const shoEndOther = await req('POST', '/officers/6/leave/end', sho.token, {});
  record('tariq.mahmood', 'SHO Gulberg (Leave Scope)', 'SCOPE POST /officers/6/leave/end', '403', String(shoEndOther.status), shoEndOther.status === 403);

  const io = await login('ayesha.khan'); // Assigned to Cases 1 & 2; NOT Case 7 (Gulberg) or Case 6 (Anarkali)
  const ioCases = await req('GET', '/cases', io.token);
  const myIds = new Set((ioCases.data || []).map(c => c.case_id));
  const ioIdor = await req('GET', '/cases/7/statements', io.token);
  record('ayesha.khan', 'IO Gulberg (IDOR Guard)', 'SCOPE GET /cases/7/statements', '404', String(ioIdor.status), ioIdor.status === 404);
  const ioEvUnassigned = await req('POST', '/cases/7/evidence', io.token, { description: 'unassigned case test' });
  record('ayesha.khan', 'IO Gulberg (Evidence Guard)', 'ASSIGN POST /cases/7/evidence', '400', String(ioEvUnassigned.status), ioEvUnassigned.status === 400);
  for (const ep of ['/custody', '/court', '/evidence', '/bail']) {
    const r = await req('GET', ep, io.token);
    const scoped = r.status === 200 && Array.isArray(r.data) && r.data.every(row => myIds.has(row.case_id));
    record('ayesha.khan', 'IO Gulberg (Assigned Scope)', `SCOPE GET ${ep}`, '200 own', `${r.status} (${(r.data || []).length})`, scoped);
  }

  // Dual-wing sub-division scope guard: DSP Investigation Model Town (Circle 1) cannot read Case 1 (Gulberg, Circle 2)
  const dspInv = await login('dsp.inv.modeltown');
  const dspOut = await req('GET', '/cases/1/statements', dspInv.token);
  record('dsp.inv.modeltown', 'DSP Inv Model Town (Scope)', 'SCOPE GET /cases/1/statements', '404', String(dspOut.status), dspOut.status === 404);

  // Phase 1 Item 3: Operations command (SDPO Gulberg, SP_OPS Model Town Div, DIG_OPS) gets summary-only on GET /cases/:id (in-scope case; no names/statements/evidence/diary)
  for (const [opsUser, cid] of [['sdpo.gulberg', 1], ['sp.operations', 1], ['sp.operations', 4], ['dig.ops.lahore', 1]]) {
    const auth = await login(opsUser);
    const det = await req('GET', `/cases/${cid}`, auth.token);
    const isSummaryOnly = det.status === 200 && det.data?.summary_only === true && Boolean(det.data?.case?.case_id) &&
      !det.data.participants && !det.data.statements && !det.data.evidence && !det.data.updates && !det.data.case.primary_officer;
    record(opsUser, 'Operations Summary-Only', `SUMMARY GET /cases/${cid}`, 'summary', det.data?.summary_only ? 'summary' : String(det.status), isSummaryOnly);
  }

  // Official Lahore Directory Division/Circle scope guards:
  // SP Operations (Div 2 Model Town -> Gulberg & Model Town) CANNOT read Case 6 (Div 3 City, New Anarkali)
  const spOpsAuth = await login('sp.operations');
  const spOpsOut = await req('GET', '/cases/6/summary', spOpsAuth.token);
  record('sp.operations', 'SP Ops Div 2 (Scope)', 'SCOPE GET /cases/6/summary', '404', String(spOpsOut.status), spOpsOut.status === 404);

  // SDPO Barki Circle (Div 1 Cantt) CANNOT read Case 1 (Gulberg Circle, Model Town Div)
  const sdpoCanttAuth = await login('sdpo.cantt');
  const sdpoCanttOut = await req('GET', '/cases/1/summary', sdpoCanttAuth.token);
  record('sdpo.cantt', 'SDPO Cantt (Gulberg Out-Of-Scope)', 'SCOPE GET /cases/1/summary', '404', String(sdpoCanttOut.status), sdpoCanttOut.status === 404);

  // Division Prosecutor Scope: ADPP Cantt (Div 1) CANNOT read Case 1 (Gulberg, Model Town Div 2)
  const adppCanttAuth = await login('adpp.cantt');
  const adppCanttOut = await req('GET', '/cases/1', adppCanttAuth.token);
  record('adpp.cantt', 'ADPP Cantt Div (Scope Guard)', 'SCOPE GET /cases/1', '404', String(adppCanttOut.status), adppCanttOut.status === 404);

  // Phase 1 Item 5: Two Beat Officers in same station (Area 1 Gulberg vs Area 2 Garden Town) see strictly disjoint beat areas
  const b1 = await login('beat.gulberg');
  const b2 = await login('beat.gardentown');
  const [b1Dash, b2Dash, b1Hot, b2Hot, b1Br, b2Br, b1An, b2An] = await Promise.all([
    req('GET', '/dashboard', b1.token),
    req('GET', '/dashboard', b2.token),
    req('GET', '/hotspots', b1.token),
    req('GET', '/hotspots', b2.token),
    req('GET', '/beat-reports', b1.token),
    req('GET', '/beat-reports', b2.token),
    req('GET', '/analytics', b1.token),
    req('GET', '/analytics', b2.token)
  ]);
  const b1OnlyA1 = b1Dash.status === 200 && b1Hot.status === 200 && b1Br.status === 200 && b1An.status === 200 &&
    (b1Dash.data.beatAreaIncidents || []).length > 0 && (b1Dash.data.beatAreaIncidents || []).every(x => x.area_id === 1) &&
    (b1Hot.data.byArea || []).every(x => x.area_id === 1) &&
    (b1Br.data || []).length > 0 && (b1Br.data || []).every(x => x.area_id === 1);
  const b2OnlyA2 = b2Dash.status === 200 && b2Hot.status === 200 && b2Br.status === 200 && b2An.status === 200 &&
    (b2Dash.data.beatAreaIncidents || []).length > 0 && (b2Dash.data.beatAreaIncidents || []).every(x => x.area_id === 2) &&
    (b2Hot.data.byArea || []).every(x => x.area_id === 2) &&
    (b2Br.data || []).length > 0 && (b2Br.data || []).every(x => x.area_id === 2);
  record('beat.gulberg', 'Beat Area 1 (Gulberg)', 'BEAT SCOPE dash/hot/br/an', 'Area 1', b1OnlyA1 ? 'Area 1' : 'LEAK', b1OnlyA1);
  record('beat.gardentown', 'Beat Area 2 (Garden Town)', 'BEAT SCOPE dash/hot/br/an', 'Area 2', b2OnlyA2 ? 'Area 2' : 'LEAK', b2OnlyA2);

  // Print clean PASS/FAIL table
  const pad = (s, n) => String(s).slice(0, n).padEnd(n, ' ');
  console.log('\n' + pad('ACCOUNT', 16) + pad('POSITION', 32) + pad('CHECK', 38) + pad('EXP', 8) + pad('ACT', 8) + 'RESULT');
  console.log('-'.repeat(110));
  for (const r of results) {
    const expShort = r.expected.length > 7 ? 'OK' : r.expected;
    const actShort = r.actual.length > 7 ? (r.result === 'PASS' ? 'OK' : r.actual.slice(0, 7)) : r.actual;
    console.log(pad(r.account, 16) + pad(r.roleLabel, 32) + pad(r.check, 38) + pad(expShort, 8) + pad(actShort, 8) + r.result + (r.detail ? '  (' + r.detail + ')' : ''));
  }

  const passed = results.filter(r => r.result === 'PASS').length;
  const failed = results.filter(r => r.result === 'FAIL').length;
  console.log('-'.repeat(110));
  console.log(`SUMMARY: ${passed} PASS, ${failed} FAIL of ${results.length} total role checks across ${accounts.length} demo accounts.\n`);
  process.exit(failed > 0 ? 1 : 0);
})();
