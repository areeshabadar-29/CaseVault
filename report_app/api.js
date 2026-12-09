// api.js - CaseVault web API (Phase 9, Member B).
// Login uses sp_app_login. Every action calls a stored procedure, so the database rules stay in charge.
const crypto = require('crypto');
const sql = require('mssql');
const express = require('express');

module.exports = function mountApi(app, pool, connected) {
  const SECRET = process.env.SESSION_SECRET || crypto.randomBytes(32).toString('hex');
  const WRITER_ROLES = [2, 3];                 // Station Commander, Investigating Officer
  const router = express.Router();
  router.use(express.json());

  // ---- session token: base64(payload).hmac ----
  const sign = p => {
    const b = Buffer.from(JSON.stringify(p)).toString('base64url');
    return b + '.' + crypto.createHmac('sha256', SECRET).update(b).digest('base64url');
  };
  const verify = t => {
    const [b, s] = String(t || '').split('.');
    if (!b || !s) return null;
    const good = crypto.createHmac('sha256', SECRET).update(b).digest('base64url');
    if (s.length !== good.length || !crypto.timingSafeEqual(Buffer.from(s), Buffer.from(good))) return null;
    const p = JSON.parse(Buffer.from(b, 'base64url').toString());
    return p.exp > Date.now() ? p : null;
  };

  // ---- helpers ----
  const rows = async (text, params = {}) => {
    await connected;
    const r = pool.request();
    for (const [k, v] of Object.entries(params)) r.input(k, v);
    return (await r.query(text)).recordset;
  };
  const one = async (text, params) => (await rows(text, params))[0] || null;
  const exec = async (proc, inputs, outputs = []) => {
    await connected;
    const r = pool.request();
    for (const [k, t, v] of inputs) r.input(k, t, v === undefined || v === '' ? null : v);
    for (const [k, t] of outputs) r.output(k, t);
    return (await r.execute('dbo.' + proc)).output;
  };
  const h = fn => async (req, res) => {
    try { await fn(req, res); } catch (e) {
      const n = e.number || (e.originalError && e.originalError.info && e.originalError.info.number);
      res.status(n >= 50000 ? 400 : 500).json({ error: e.message, code: n });
    }
  };
  const INT = sql.Int, VC = sql.VarChar, DT = sql.Date, DT2 = sql.DateTime2;
  const date = s => (s ? new Date(String(s).slice(0, 10) + 'T00:00:00Z') : null);
  const stamp = s => (s ? new Date(String(s).length === 16 ? s + ':00Z' : s + 'Z') : null);
  const num = v => (v === undefined || v === null || v === '' ? null : Number(v));

  // ---- login (no token needed) ----
  router.post('/login', h(async (req, res) => {
    const { username, password } = req.body || {};
    if (!username || !password) return res.status(400).json({ error: 'Enter your username and password.' });
    await connected;
    const r = pool.request();
    r.input('username', VC(50), String(username));
    r.input('password', VC(100), String(password));
    const u = (await r.execute('dbo.sp_app_login')).recordset[0];
    if (!u) return res.status(401).json({ error: 'Wrong username or password.' });
    const token = sign({ uid: u.user_id, exp: Date.now() + 8 * 3600 * 1000, u });
    res.json({ token, user: u });
  }));

  // ---- everything below needs a token ----
  router.use((req, res, next) => {
    const p = verify((req.headers.authorization || '').replace(/^Bearer /, ''));
    if (!p) return res.status(401).json({ error: 'Please sign in again.' });
    req.user = p.u;
    next();
  });
  const writer = (req, res, next) =>
    WRITER_ROLES.includes(req.user.role_id) ? next() : res.status(403).json({ error: 'Your role has read-only access.' });

  router.get('/me', (req, res) => res.json(req.user));

  // ---- dashboard ----
  router.get('/dashboard', h(async (req, res) => {
    const [kpi, firs, summonsOpen, custody, recent, byCategory, due, workload, alerts, hearings] = await Promise.all([
      one('SELECT open_cases, unassigned_cases FROM v_analytics_kpis'),
      one('SELECT COUNT(*) AS n FROM firs'),
      one("SELECT COUNT(*) AS n FROM summons WHERE status = 'Issued'"),
      one("SELECT COUNT(*) AS n FROM custody_records WHERE status = 'In Custody'"),
      rows('SELECT TOP 5 fir_id, fir_label, category_name, sections, registered_at, case_id, case_status FROM v_fir_register ORDER BY registered_at DESC, fir_id DESC'),
      rows('SELECT category_name, incident_count FROM v_analytics_incidents_by_category ORDER BY incident_count DESC'),
      rows(`SELECT TOP 5 s.summons_id, p.full_name, cp.role_in_case, cp.case_id, s.appear_by,
                   DATEDIFF(DAY, CAST(SYSDATETIME() AS DATE), s.appear_by) AS days_left,
                   (SELECT COUNT(*) FROM summons s2 WHERE s2.participant_id = s.participant_id) AS times_called
            FROM summons s JOIN case_participants cp ON cp.participant_id = s.participant_id
            JOIN persons p ON p.person_id = cp.person_id
            WHERE s.status = 'Issued' ORDER BY s.appear_by, s.summons_id`),
      rows('SELECT TOP 5 full_name, open_cases FROM v_officer_workload WHERE open_cases > 0 ORDER BY open_cases DESC, full_name'),
      rows(`SELECT TOP 5 v.custody_id, v.case_id, p.full_name, v.deadline_state, v.hours_left
            FROM v_custody_status v JOIN persons p ON p.person_id = v.person_id
            WHERE v.status = 'In Custody' ORDER BY v.current_deadline`),
      rows("SELECT TOP 5 hearing_id, case_id, court_name, hearing_date, purpose, days_until FROM v_court_calendar WHERE status = 'Scheduled' ORDER BY hearing_date")
    ]);
    res.json({
      kpis: { firs: firs.n, open_cases: kpi.open_cases, summons_pending: summonsOpen.n, in_custody: custody.n, unassigned: kpi.unassigned_cases },
      recentFirs: recent, byCategory, summonsDue: due, workload, custodyAlerts: alerts, hearings
    });
  }));

  // ---- lists ----
  router.get('/incidents', h(async (req, res) => {
    res.json(await rows(`
      SELECT i.incident_id, i.occurred_at, i.reported_at, i.incident_status_id, ist.status_name, cc.category_name,
             ps.station_name, i.station_id, l.address, pc.full_name AS complainant,
             f.fir_id, CONCAT(f.fir_no, '/', f.fir_year) AS fir_label, ci.case_id, i.review_reason
      FROM incidents i
      JOIN incident_statuses ist ON ist.incident_status_id = i.incident_status_id
      JOIN crime_categories cc ON cc.category_id = i.category_id
      JOIN police_stations ps ON ps.station_id = i.station_id
      JOIN locations l ON l.location_id = i.location_id
      LEFT JOIN persons pc ON pc.person_id = i.complainant_id
      LEFT JOIN firs f ON f.incident_id = i.incident_id
      LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
      ORDER BY i.reported_at DESC, i.incident_id DESC`));
  }));

  router.get('/fir', h(async (req, res) => {
    res.json(await rows(`SELECT fir_id, fir_label, station_name, category_name, sections, registered_at, registered_by_name,
                                incident_id, case_id, case_status, delay_reason
                         FROM v_fir_register ORDER BY registered_at DESC, fir_id DESC`));
  }));

  router.get('/register', h(async (req, res) => {
    res.json(await rows(`SELECT entry_no, entry_year, incident_id, station_name, category_name, reported_at, entered_at, reason
                         FROM v_daily_register ORDER BY entry_year DESC, entry_no DESC`));
  }));

  const CASE_SELECT = `
    SELECT c.case_id, c.status_id, cs.status_name, c.opened_at, c.closed_at, c.closure_outcome,
           inc.incident_id, inc.category_name, inc.station_name, inc.station_id, inc.address,
           f.fir_id, CONCAT(f.fir_no, '/', f.fir_year) AS fir_label, f.narrative,
           po.full_name AS primary_officer
    FROM cases c
    JOIN case_statuses cs ON cs.status_id = c.status_id
    OUTER APPLY (SELECT TOP 1 i.incident_id, cc.category_name, ps.station_name, ps.station_id, l.address
                 FROM case_incidents ci
                 JOIN incidents i ON i.incident_id = ci.incident_id
                 JOIN crime_categories cc ON cc.category_id = i.category_id
                 JOIN police_stations ps ON ps.station_id = i.station_id
                 JOIN locations l ON l.location_id = i.location_id
                 WHERE ci.case_id = c.case_id
                 ORDER BY CASE WHEN ci.link_type = 'Original' THEN 0 ELSE 1 END, i.incident_id) inc
    LEFT JOIN firs f ON f.incident_id = inc.incident_id
    OUTER APPLY (SELECT TOP 1 o.full_name FROM case_assignments a JOIN officers o ON o.officer_id = a.officer_id
                 WHERE a.case_id = c.case_id AND a.assignment_type = 'Primary'
                   AND (a.end_date IS NULL OR a.end_date >= CAST(SYSDATETIME() AS DATE))
                 ORDER BY a.assignment_id DESC) po`;

  router.get('/cases', h(async (req, res) => {
    res.json(await rows(CASE_SELECT + ' ORDER BY c.case_id DESC'));
  }));

  router.get('/cases/:id', h(async (req, res) => {
    const p = { id: num(req.params.id) };
    const c = await one(CASE_SELECT + ' WHERE c.case_id = @id', p);
    if (!c) return res.status(404).json({ error: 'Case not found.' });
    const [sections, participants, summons, custody, remands, reports, hearings, evidence, updates, assignments] = await Promise.all([
      rows(`SELECT ls.law, ls.section_no, ls.offence_title, ls.is_cognizable, ls.is_bailable
            FROM fir_sections fs JOIN legal_sections ls ON ls.section_id = fs.section_id WHERE fs.fir_id = @fid`, { fid: c.fir_id }),
      rows(`SELECT cp.participant_id, cp.person_id, p.full_name, cp.role_in_case,
                   ISNULL(sc.times_called, 0) AS times_called, ISNULL(sc.times_appeared, 0) AS times_appeared,
                   ISNULL(sc.times_not_appeared, 0) AS times_not_appeared, ISNULL(sc.waiting, 0) AS waiting, sc.last_summons_on
            FROM case_participants cp JOIN persons p ON p.person_id = cp.person_id
            LEFT JOIN v_summons_count sc ON sc.participant_id = cp.participant_id
            WHERE cp.case_id = @id ORDER BY cp.participant_id`, p),
      rows(`SELECT s.summons_id, s.participant_id, p.full_name, cp.role_in_case, s.issued_on, s.appear_by, s.reason,
                   s.status, s.appeared_on, s.note, o.full_name AS issued_by_name
            FROM summons s JOIN case_participants cp ON cp.participant_id = s.participant_id
            JOIN persons p ON p.person_id = cp.person_id JOIN officers o ON o.officer_id = s.issued_by
            WHERE cp.case_id = @id ORDER BY s.summons_id DESC`, p),
      rows(`SELECT v.custody_id, v.participant_id, p.full_name, v.station_name, v.arrested_at, v.must_release_by, v.remand_days,
                   v.current_deadline, v.status, v.ended_at, v.hours_held, v.hours_left, v.deadline_state, cr.grounds, cr.end_note
            FROM v_custody_status v JOIN persons p ON p.person_id = v.person_id
            JOIN custody_records cr ON cr.custody_id = v.custody_id
            WHERE v.case_id = @id ORDER BY v.custody_id DESC`, p),
      rows(`SELECT r.remand_id, r.custody_id, r.remand_from, r.days_granted, r.remand_until, r.magistrate, r.order_note, r.court_id
            FROM custody_remands r JOIN custody_records c ON c.custody_id = r.custody_id
            JOIN case_participants cp ON cp.participant_id = c.participant_id
            WHERE cp.case_id = @id ORDER BY r.remand_id`, p),
      rows(`SELECT fr.report_id, fr.report_type, fr.prepared_at, po.full_name AS prepared_by_name, fr.checked_at,
                   co.full_name AS checked_by_name, fr.magistrate_decision, fr.decided_on, fr.decision_note, fr.is_current,
                   fr.summary, v.report_state
            FROM final_reports fr JOIN v_final_reports v ON v.report_id = fr.report_id
            JOIN officers po ON po.officer_id = fr.prepared_by LEFT JOIN officers co ON co.officer_id = fr.checked_by
            WHERE fr.case_id = @id ORDER BY fr.report_id DESC`, p),
      rows(`SELECT h.hearing_id, h.hearing_date, h.purpose, h.status, h.outcome_note, c.court_name, h.previous_hearing_id
            FROM court_hearings h JOIN courts c ON c.court_id = h.court_id
            WHERE h.case_id = @id ORDER BY h.hearing_date DESC, h.hearing_id DESC`, p),
      rows(`SELECT e.evidence_id, e.description, e.disposition_status, e.collected_at, o.full_name AS holder
            FROM evidence e JOIN officers o ON o.officer_id = e.current_holder_id WHERE e.case_id = @id ORDER BY e.evidence_id`, p),
      rows(`SELECT u.update_id, u.updated_at, u.update_note, o.full_name AS officer_name
            FROM investigation_updates u JOIN officers o ON o.officer_id = u.officer_id
            WHERE u.case_id = @id ORDER BY u.updated_at DESC, u.update_id DESC`, p),
      rows(`SELECT a.assignment_type, a.start_date, a.end_date, o.full_name, r.rank_name
            FROM case_assignments a JOIN officers o ON o.officer_id = a.officer_id JOIN ranks r ON r.rank_id = o.rank_id
            WHERE a.case_id = @id ORDER BY a.assignment_id DESC`, p)
    ]);
    res.json({ case: c, sections, participants, summons, custody, remands, reports, hearings, evidence, updates, assignments });
  }));

  router.get('/summons', h(async (req, res) => {
    res.json(await rows(`
      SELECT s.summons_id, cp.case_id, p.full_name, cp.role_in_case, s.issued_on, s.appear_by, s.reason, s.status,
             s.appeared_on, o.full_name AS issued_by_name,
             (SELECT COUNT(*) FROM summons s2 WHERE s2.participant_id = s.participant_id) AS times_called
      FROM summons s JOIN case_participants cp ON cp.participant_id = s.participant_id
      JOIN persons p ON p.person_id = cp.person_id JOIN officers o ON o.officer_id = s.issued_by
      ORDER BY CASE WHEN s.status = 'Issued' THEN 0 ELSE 1 END, s.appear_by DESC, s.summons_id DESC`));
  }));

  router.get('/custody', h(async (req, res) => {
    res.json(await rows(`
      SELECT v.custody_id, v.case_id, p.full_name, v.station_name, v.arrested_at, v.must_release_by, v.remand_days,
             v.current_deadline, v.status, v.ended_at, v.hours_held, v.hours_left, v.deadline_state, cr.grounds
      FROM v_custody_status v JOIN persons p ON p.person_id = v.person_id
      JOIN custody_records cr ON cr.custody_id = v.custody_id
      ORDER BY CASE WHEN v.status = 'In Custody' THEN 0 ELSE 1 END, v.arrested_at DESC`));
  }));

  router.get('/court', h(async (req, res) => {
    res.json(await rows(`SELECT hearing_id, case_id, court_name, court_type, hearing_date, purpose, status, days_until, outcome_note
                         FROM v_court_calendar ORDER BY CASE WHEN status = 'Scheduled' THEN 0 ELSE 1 END, hearing_date`));
  }));

  router.get('/evidence', h(async (req, res) => {
    res.json(await rows(`SELECT e.evidence_id, e.case_id, e.description, e.disposition_status, e.collected_at, o.full_name AS holder
                         FROM evidence e JOIN officers o ON o.officer_id = e.current_holder_id ORDER BY e.evidence_id DESC`));
  }));

  router.get('/officers', h(async (req, res) => {
    res.json(await rows(`
      SELECT o.officer_id, o.full_name, o.badge_number, r.rank_name, r.rank_level, ps.station_name, o.duty_status, m.full_name AS reports_to,
             ISNULL(w.open_cases, 0) AS open_cases
      FROM officers o JOIN ranks r ON r.rank_id = o.rank_id JOIN police_stations ps ON ps.station_id = o.station_id
      LEFT JOIN officers m ON m.officer_id = o.reports_to_officer_id
      LEFT JOIN v_officer_workload w ON w.officer_id = o.officer_id
      ORDER BY r.rank_level DESC, o.full_name`));
  }));

  router.get('/audit', h(async (req, res) => {
    if (![1, 2, 5].includes(req.user.role_id)) return res.status(403).json({ error: 'Only Admin, Commander and Auditor can open the audit log.' });
    res.json(await rows('SELECT TOP 300 log_id, username, action, table_name, record_id, logged_at FROM v_auditor_activity ORDER BY log_id DESC'));
  }));

  router.get('/lookups', h(async (req, res) => {
    const [stations, courts, sections, officers, categories] = await Promise.all([
      rows('SELECT station_id, station_name FROM police_stations ORDER BY station_name'),
      rows('SELECT court_id, court_name, court_type FROM courts ORDER BY court_name'),
      rows('SELECT section_id, law, section_no, offence_title, is_cognizable, is_bailable FROM legal_sections ORDER BY law, section_no'),
      rows('SELECT o.officer_id, o.full_name, r.rank_name, o.station_id, o.duty_status FROM officers o JOIN ranks r ON r.rank_id = o.rank_id ORDER BY o.full_name'),
      rows('SELECT category_id, category_name FROM crime_categories ORDER BY category_name')
    ]);
    res.json({ stations, courts, sections, officers, categories });
  }));

  // ---- actions (the acting officer is always the signed-in user) ----
  const me = req => req.user.officer_id;

  router.post('/incidents/:id/review', writer, h(async (req, res) => {
    const b = req.body, ids = Array.isArray(b.section_ids) ? b.section_ids.join(',') : b.section_ids;
    const out = await exec('sp_review_incident', [
      ['incident_id', INT, num(req.params.id)], ['outcome', VC(30), b.outcome], ['reviewed_by', INT, me(req)],
      ['reason', VC(500), b.reason], ['duplicate_of_incident_id', INT, num(b.duplicate_of)],
      ['station_id', INT, num(b.station_id)], ['section_ids', VC(200), ids], ['fir_narrative', VC(1000), b.narrative]
    ], [['case_id', INT]]);
    res.json({ ok: true, case_id: out.case_id });
  }));

  router.post('/cases/:id/assign', writer, h(async (req, res) => {
    const b = req.body, today = new Date().toISOString().slice(0, 10);
    await exec('sp_assign_officer', [
      ['case_id', INT, num(req.params.id)], ['officer_id', INT, num(b.officer_id)], ['assignment_type', VC(20), b.assignment_type],
      ['start_date', DT, date(b.start_date || today)], ['end_date', DT, date(b.end_date)], ['assigned_by', INT, me(req)], ['leave_id', INT, null]
    ]);
    res.json({ ok: true });
  }));

  router.post('/cases/:id/status', writer, h(async (req, res) => {
    const b = req.body;
    await exec('sp_change_case_status', [
      ['case_id', INT, num(req.params.id)], ['new_status', VC(40), b.new_status], ['changed_by', INT, me(req)],
      ['note', VC(1000), b.note], ['closure_outcome', VC(30), b.closure_outcome]
    ]);
    res.json({ ok: true });
  }));

  router.post('/cases/:id/summons', writer, h(async (req, res) => {
    const b = req.body;
    const own = await one('SELECT 1 AS ok FROM case_participants WHERE participant_id = @p AND case_id = @c', { p: num(b.participant_id), c: num(req.params.id) });
    if (!own) return res.status(400).json({ error: 'That person is not a participant of this case.' });
    const out = await exec('sp_issue_summons', [
      ['participant_id', INT, num(b.participant_id)], ['issued_by', INT, me(req)], ['appear_by', DT, date(b.appear_by)],
      ['reason', VC(300), b.reason], ['issued_on', DT, date(b.issued_on)]
    ], [['summons_id', INT]]);
    res.json({ ok: true, summons_id: out.summons_id });
  }));

  router.post('/summons/:id/outcome', writer, h(async (req, res) => {
    const b = req.body;
    await exec('sp_record_summons_outcome', [
      ['summons_id', INT, num(req.params.id)], ['outcome', VC(20), b.outcome], ['recorded_by', INT, me(req)],
      ['appeared_on', DT, date(b.appeared_on)], ['note', VC(300), b.note]
    ]);
    res.json({ ok: true });
  }));

  router.post('/custody', writer, h(async (req, res) => {
    const b = req.body;
    const out = await exec('sp_start_custody', [
      ['participant_id', INT, num(b.participant_id)], ['arrested_by', INT, me(req)], ['grounds', VC(300), b.grounds],
      ['station_id', INT, num(b.station_id) || req.user.station_id], ['arrested_at', DT2, stamp(b.arrested_at)]
    ], [['custody_id', INT]]);
    res.json({ ok: true, custody_id: out.custody_id });
  }));

  router.post('/custody/:id/remand', writer, h(async (req, res) => {
    const b = req.body;
    const out = await exec('sp_grant_remand', [
      ['custody_id', INT, num(req.params.id)], ['days', INT, num(b.days)], ['recorded_by', INT, me(req)],
      ['magistrate', VC(100), b.magistrate], ['order_note', VC(300), b.order_note], ['court_id', INT, num(b.court_id)]
    ], [['remand_id', INT]]);
    res.json({ ok: true, remand_id: out.remand_id });
  }));

  router.post('/custody/:id/end', writer, h(async (req, res) => {
    const b = req.body;
    await exec('sp_end_custody', [
      ['custody_id', INT, num(req.params.id)], ['outcome', VC(30), b.outcome], ['ended_by', INT, me(req)],
      ['ended_at', DT2, stamp(b.ended_at)], ['note', VC(300), b.note]
    ]);
    res.json({ ok: true });
  }));

  router.post('/cases/:id/final-reports', writer, h(async (req, res) => {
    const b = req.body;
    const out = await exec('sp_prepare_final_report', [
      ['case_id', INT, num(req.params.id)], ['report_type', VC(20), b.report_type], ['prepared_by', INT, me(req)], ['summary', VC(1000), b.summary]
    ], [['report_id', INT]]);
    res.json({ ok: true, report_id: out.report_id });
  }));

  router.post('/final-reports/:id/check', writer, h(async (req, res) => {
    await exec('sp_check_final_report', [['report_id', INT, num(req.params.id)], ['checked_by', INT, me(req)]]);
    res.json({ ok: true });
  }));

  router.post('/final-reports/:id/decision', writer, h(async (req, res) => {
    const b = req.body;
    await exec('sp_record_magistrate_decision', [
      ['report_id', INT, num(req.params.id)], ['decision', VC(10), b.decision], ['recorded_by', INT, me(req)],
      ['decided_on', DT, date(b.decided_on)], ['note', VC(300), b.note], ['court_id', INT, num(b.court_id)]
    ]);
    res.json({ ok: true });
  }));

  router.post('/cases/:id/hearings', writer, h(async (req, res) => {
    const b = req.body;
    const out = await exec('sp_schedule_hearing', [
      ['case_id', INT, num(req.params.id)], ['court_id', INT, num(b.court_id)], ['hearing_date', DT, date(b.hearing_date)],
      ['purpose', VC(20), b.purpose], ['scheduled_by', INT, me(req)]
    ], [['hearing_id', INT]]);
    res.json({ ok: true, hearing_id: out.hearing_id });
  }));

  router.post('/hearings/:id/outcome', writer, h(async (req, res) => {
    const b = req.body;
    const out = await exec('sp_record_hearing_outcome', [
      ['hearing_id', INT, num(req.params.id)], ['outcome', VC(20), b.outcome], ['recorded_by', INT, me(req)],
      ['note', VC(300), b.note], ['next_date', DT, date(b.next_date)]
    ], [['next_hearing_id', INT]]);
    res.json({ ok: true, next_hearing_id: out.next_hearing_id });
  }));

  app.use('/api', router);
};
