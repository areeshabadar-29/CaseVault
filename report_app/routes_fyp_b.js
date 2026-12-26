// routes_fyp_b.js - FYP Member B API Module (Citizen E-Tag Tracker, Art. 18-A, Challan SLA, AI Legal & Case Graph)
// Mounted via a single line in report_app/api.js before requireAuth so public read-only routes work without a token,
// while authenticated Member B routes explicitly attach requireAuth + RBAC middleware.

module.exports = function mountFypB(router, ctx) {
  const { sql, rows, one, exec, execRows, h, requireAuth, canAny, scopeFilter, me, canReadCase, isOpsSummaryOnly, num, date } = ctx;
  const INT = sql.Int, TINYINT = sql.TinyInt, VC = sql.VarChar, DT = sql.Date;

  // Member B error wrapper: maps SQL authorization/self-approval errors to HTTP 403
  const hb = fn => async (req, res) => {
    try { await fn(req, res); } catch (e) {
      const n = e.number || (e.originalError && e.originalError.info && e.originalError.info.number);
      const msg = String(e.message || '');
      const isAuthErr = [50360, 50361, 50402, 50413, 50414, 50416, 50607].includes(n)
        || /^(Permission denied|Scope denied|Authority denied|Assignment denied|Competent Authority denied|Conflict of interest)/i.test(msg);
      const status = isAuthErr ? 403 : (n >= 50000 ? 400 : 500);
      res.status(status).json({ error: e.message, code: n });
    }
  };

  // ---- Sliding-window rate limiter for public citizen lookup (zero external dependencies) ----
  const RATE_WINDOW_MS = 60 * 1000;
  const RATE_MAX_REQ = 20;
  const buckets = new Map();

  const publicTrackLimiter = (req, res, next) => {
    const ip = req.ip || req.socket?.remoteAddress || 'unknown';
    const now = Date.now();
    const cutoff = now - RATE_WINDOW_MS;

    let hits = buckets.get(ip);
    if (!hits) {
      hits = [];
      buckets.set(ip, hits);
    }
    while (hits.length && hits[0] <= cutoff) hits.shift();

    if (hits.length >= RATE_MAX_REQ) {
      const retrySec = Math.max(1, Math.ceil((hits[0] + RATE_WINDOW_MS - now) / 1000));
      res.setHeader('Retry-After', String(retrySec));
      return res.status(429).json({
        error: `Too many lookup attempts. Please wait ${retrySec} second(s) and try again.`
      });
    }

    hits.push(now);

    if (buckets.size > 500) {
      for (const [k, arr] of buckets.entries()) {
        if (!arr.length || arr[arr.length - 1] <= cutoff) buckets.delete(k);
      }
    }
    return next();
  };

  // =====================================================================
  // Task B1 (Hardened in Phase 2): Unauthenticated, strictly read-only Citizen E-Tag + 6-Digit PIN Tracker
  // =====================================================================
  router.post('/public/track', publicTrackLimiter, h(async (req, res) => {
    const b = req.body || {};
    const etag = String(b.etag_code ?? b.etag ?? '').trim().toUpperCase();
    const pin = String(b.pin ?? b.cnic_last4_or_pin ?? b.credential ?? '').trim();
    const GENERIC_ERR = 'No matching complaint record found. Please verify your Complaint E-Tag and 6-digit receipt PIN.';

    if (!etag || !pin) {
      return res.status(400).json({
        error: 'Enter both your Complaint E-Tag and 6-digit receipt PIN.'
      });
    }
    if (etag.length > 30 || pin.length > 30) {
      return res.status(404).json({ error: GENERIC_ERR });
    }

    const list = await execRows('sp_track_citizen_etag', [
      ['etag_code', VC(30), etag],
      ['pin', VC(30), pin]
    ]);

    if (!list || list.length === 0) {
      return res.status(404).json({ error: GENERIC_ERR });
    }

    const r = list[0];
    return res.json({
      etag_code: r.etag_code,
      station_name: r.station_name,
      filing_date: r.filing_date,
      incident_status: r.incident_status,
      fir_no: r.fir_no || null,
      case_status: r.case_status || null
    });
  }));

  // =====================================================================
  // Task B2: Article 18A Police Order 2002 (Punjab Amendment — Capital City Lahore Standing Boards)
  //   Tier 1: District Standing Board (SP Chair + 2 DSPs)          -> DIG Investigation (7d)
  //   Tier 2: Regional / Capital Standing Board (SP Chair + 2 SPs) -> CCPO Lahore / CPO (7d)
  //   Tier 3: Provincial Standing Review Board (DIG Chair + 2 SP+) -> IGP Punjab / PPO (30d)
  // =====================================================================
  const userPostCodes = user => {
    const set = new Set();
    if (user?.designation_code) set.add(user.designation_code);
    for (const p of (user?.positions || [])) {
      if (p.short_code) set.add(p.short_code);
    }
    return set;
  };

  const canBoardRecommendRow = (user, row) => {
    if (!row || row.status !== 'Pending' || row.board_recommendation) return false;
    const oid = user.officer_id;
    if (oid === row.requested_by || oid === row.from_officer_id || oid === row.to_officer_id) return false;
    return [row.chairperson_officer_id, row.member_1_officer_id, row.member_2_officer_id].includes(oid);
  };

  const canBoardDecideRow = (user, perms, row) => {
    if (!row || row.status !== 'Pending' || !row.board_recommendation) return false;
    const oid = user.officer_id;
    const rank = Number(user.rank_level || 0);
    const posts = userPostCodes(user);
    if (oid === row.requested_by || oid === row.board_recommended_by || oid === row.from_officer_id || oid === row.to_officer_id) return false;
    if (row.transfer_number === 1) return posts.has('DIG_INV');
    if (row.transfer_number === 2) return posts.has('CPO');
    if (row.transfer_number === 3) return rank === 11 && posts.has('IGP');
    return false;
  };

  // GET /api/transfers/boards — Capital City Lahore Article 18A Standing Boards roster
  router.get('/transfers/boards', requireAuth, hb(async (req, res) => {
    res.json(await rows(`
      SELECT b.board_id, b.board_tier, b.board_name, b.competent_authority_role, b.competent_authority_title,
             b.statutory_days, b.deadline_unit, b.legal_reference, b.is_active,
             b.chairperson_officer_id, ch.full_name AS chairperson_name, crk.short_code AS chairperson_rank,
             b.member_1_officer_id, m1.full_name AS member_1_name, m1rk.short_code AS member_1_rank,
             b.member_2_officer_id, m2.full_name AS member_2_name, m2rk.short_code AS member_2_rank
      FROM transfer_standing_boards b
      JOIN officers ch ON ch.officer_id = b.chairperson_officer_id JOIN ranks crk ON crk.rank_id = ch.rank_id
      JOIN officers m1 ON m1.officer_id = b.member_1_officer_id    JOIN ranks m1rk ON m1rk.rank_id = m1.rank_id
      JOIN officers m2 ON m2.officer_id = b.member_2_officer_id    JOIN ranks m2rk ON m2rk.rank_id = m2.rank_id
      WHERE b.is_active = 1
      ORDER BY b.board_tier ASC`));
  }));

  // GET /api/cases/:id/transfers — list Art. 18A transfer history & Standing Board state for a case
  router.get('/cases/:id/transfers', requireAuth,
    canAny(['case.update_diary', 'station.read', 'subdivision.read', 'district.read']),
    hb(async (req, res) => {
      const caseId = num(req.params.id);
      if (isOpsSummaryOnly && await isOpsSummaryOnly(req)) {
        return res.status(403).json({ error: 'Operations command has summary-only case visibility; use GET /api/cases/:id/summary.' });
      }
      if (!(await canReadCase(req, caseId))) {
        return res.status(404).json({ error: 'Case not found or outside your station / assignment scope.' });
      }
      const list = await rows(`
        SELECT transfer_id, case_id, transfer_number, board_level, board_id, board_name,
               chairperson_officer_id, chairperson_name, member_1_officer_id, member_1_name, member_2_officer_id, member_2_name,
               competent_authority_role, competent_authority_title, statutory_days, deadline_unit, due_by_date, is_overdue,
               previous_transfer_id, previous_io_rank_level,
               board_recommendation, board_recommendation_note, board_recommended_by, board_recommended_by_name, board_recommended_at,
               requested_by_party, reason,
               from_officer_id, from_officer_name, from_officer_rank,
               to_officer_id, to_officer_name, to_officer_rank,
               status, requested_by, requested_by_name, requested_at,
               decided_by, decided_by_name, decided_by_rank, decided_at, decision_note
        FROM v_investigation_transfers
        WHERE case_id = @cid
        ORDER BY transfer_number ASC, transfer_id ASC`, { cid: caseId });

      const decidedRows = list.filter(x => x.status === 'Approved' || x.status === 'Rejected');
      const maxDecidedTier = decidedRows.length ? Math.max(...decidedRows.map(x => Number(x.transfer_number))) : 0;
      const approvedCount = list.filter(x => x.status === 'Approved').length;
      const hasPending = list.some(x => x.status === 'Pending');
      const nextNum = maxDecidedTier < 3 ? maxDecidedTier + 1 : null;
      const nextBoard = nextNum === 1 ? 'District Standing Board (DIG Inv)' : nextNum === 2 ? 'Regional Standing Board (CCPO Lahore)' : nextNum === 3 ? 'Standing Review Board (IGP Punjab)' : null;

      const enriched = list.map(x => ({
        ...x,
        can_recommend: canBoardRecommendRow(req.user, x),
        can_decide: canBoardDecideRow(req.user, req.perms, x)
      }));

      res.json({
        case_id: caseId,
        approved_count: approvedCount,
        decided_tiers: maxDecidedTier,
        has_pending: hasPending,
        next_transfer_number: nextNum,
        next_board_level: nextBoard,
        transfers: enriched
      });
    })
  );

  // POST /api/cases/:id/transfers — file an Article 18A Change of Investigation application
  router.post('/cases/:id/transfers', requireAuth,
    canAny(['case.assign', 'case.reassign', 'case.status', 'case.update_diary', 'finalreport.forward', 'finalreport.review', 'finalreport.approve']),
    hb(async (req, res) => {
      const caseId = num(req.params.id);
      if (isOpsSummaryOnly && await isOpsSummaryOnly(req)) {
        return res.status(403).json({ error: 'Operations command has summary-only case visibility; use GET /api/cases/:id/summary.' });
      }
      if (!(await canReadCase(req, caseId))) {
        return res.status(404).json({ error: 'Case not found or outside your station / assignment scope.' });
      }
      const b = req.body || {};
      const out = await exec('sp_request_investigation_transfer', [
        ['case_id', INT, caseId],
        ['requested_by_party', VC(20), b.requested_by_party],
        ['reason', VC(500), b.reason],
        ['requested_by', INT, me(req)],
        ['to_officer_id', INT, num(b.to_officer_id)],
        ['filed_date', DT, date ? date(b.filed_date) : null]
      ], [
        ['transfer_id', INT],
        ['transfer_number', TINYINT],
        ['board_level', VC(40)]
      ]);
      res.json({
        ok: true,
        transfer_id: out.transfer_id,
        transfer_number: out.transfer_number,
        board_level: out.board_level
      });
    })
  );

  // POST /api/transfers/:id/recommend — Standing Board member/chairperson records formal written recommendation
  router.post('/transfers/:id/recommend', requireAuth, hb(async (req, res) => {
    const transferId = num(req.params.id);
    const b = req.body || {};
    await exec('sp_record_board_recommendation', [
      ['transfer_id', INT, transferId],
      ['recommendation', VC(25), b.recommendation],
      ['recommended_by', INT, me(req)],
      ['recommendation_note', VC(500), b.recommendation_note]
    ]);
    res.json({ ok: true, transfer_id: transferId, recommendation: b.recommendation });
  }));

  // GET /api/transfers/pending — Pending Art. 18A Standing Board & Competent Authority queue
  router.get('/transfers/pending', requireAuth,
    canAny(['case.reassign', 'finalreport.approve', 'district.read', 'subdivision.read']),
    hb(async (req, res) => {
      const sc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
      const list = await rows(`
        SELECT transfer_id, case_id, fir_label, category_name, priority, case_status,
               station_name, sub_division_name,
               transfer_number, board_level, board_id, board_name,
               chairperson_officer_id, chairperson_name, member_1_officer_id, member_1_name, member_2_officer_id, member_2_name,
               competent_authority_role, competent_authority_title, statutory_days, deadline_unit, due_by_date, is_overdue,
               board_recommendation, board_recommendation_note, board_recommended_by, board_recommended_by_name, board_recommended_at,
               requested_by_party, reason,
               from_officer_id, from_officer_name, from_officer_rank,
               to_officer_id, to_officer_name, to_officer_rank,
               status, requested_by, requested_by_name, requested_at
        FROM v_investigation_transfers
        WHERE status = 'Pending' AND ${sc.sql}
        ORDER BY transfer_number DESC, requested_at ASC`, sc.params);

      const enriched = list.map(x => ({
        ...x,
        can_recommend: canBoardRecommendRow(req.user, x),
        can_decide: canBoardDecideRow(req.user, req.perms, x)
      }));
      res.json(enriched);
    })
  );

  // POST /api/transfers/:id/decide — Competent Authority issues final speaking order after Standing Board recommendation
  router.post('/transfers/:id/decide', requireAuth, hb(async (req, res) => {
    const transferId = num(req.params.id);
    const b = req.body || {};
    await exec('sp_decide_investigation_transfer', [
      ['transfer_id', INT, transferId],
      ['decision', VC(20), b.decision],
      ['decided_by', INT, me(req)],
      ['decision_note', VC(500), b.decision_note],
      ['to_officer_id', INT, num(b.to_officer_id)]
    ]);
    res.json({ ok: true, transfer_id: transferId, decision: b.decision });
  }));

  // =====================================================================
  // Task B3: Official Printable Police Documents (FIR, Summons, Challan, Custody) + QR
  // Respects existing RBAC — Beat Officer & Front Desk Officer are strictly denied (HTTP 403).
  // =====================================================================

  // Helper: fetch authentic Punjab Police station/circle/division/district header + E-Tag tracker snapshot
  const getHeaderAndEtag = async (stationId, incidentId) => {
    const [hdr, etagRow] = await Promise.all([
      one(`SELECT province_name, district_name, division_name, division_hq_address,
                  sub_division_name, sdpo_office_address,
                  station_id, station_name, station_address, station_phone,
                  sho_ops_name, ic_inv_name
           FROM v_lahore_command_hierarchy
           WHERE station_id = @st`, { st: stationId }),
      incidentId
        ? one(`SELECT ce.etag_code, vt.filing_date, vt.incident_status, vt.fir_no,
                      vt.case_status
               FROM v_incident_etags ce
               LEFT JOIN v_citizen_case_tracker vt ON vt.etag_code = ce.etag_code
               WHERE ce.incident_id = @inc`, { inc: incidentId })
        : Promise.resolve(null)
    ]);
    return {
      header: hdr || {
        province_name: 'Punjab',
        district_name: 'Lahore',
        division_name: 'Lahore Division',
        sub_division_name: 'Lahore Circle',
        station_name: 'Lahore Police Station'
      },
      etag_code: etagRow?.etag_code || null,
      tracker: etagRow || null
    };
  };

  // 1. Print FIR Copy (CrPC s.154) — by case_id (or ?by=fir for fir_id)
  router.get('/print/fir/:id', requireAuth,
    canAny(['fir.view', 'case.update_diary', 'station.read', 'subdivision.read', 'district.read'],
      'Permission denied: Beat Officers and Front Desk Officers cannot print FIR or case files.'),
    hb(async (req, res) => {
      const id = num(req.params.id);
      const byFir = req.query.by === 'fir';
      const fir = await one(`
        SELECT f.fir_id, f.station_id, f.incident_id, f.fir_no, f.fir_year,
               CONCAT(f.fir_no, '/', f.fir_year) AS fir_label,
               f.registered_at, f.delay_reason, f.narrative,
               f.register_book_no, f.register_recorded_at,
               reg.full_name AS registered_by_name, reg.badge_number AS registered_by_badge, rrk.rank_name AS registered_by_rank,
               clk.full_name AS clerk_name,
               i.occurred_at, i.reported_at, cc.category_name, cc.is_serious,
               l.address AS occurrence_address, a.area_name,
               pc.full_name AS complainant_name, pc.national_id AS complainant_cnic,
               ci.case_id, co.status_name AS case_status, co.priority,
               co.is_cognizable, co.is_bailable, co.sho_name, co.primary_officer
        FROM firs f
        JOIN incidents i           ON i.incident_id = f.incident_id
        JOIN crime_categories cc   ON cc.category_id = i.category_id
        JOIN locations l           ON l.location_id = i.location_id
        JOIN areas a               ON a.area_id = l.area_id
        LEFT JOIN persons pc       ON pc.person_id = i.complainant_id
        JOIN officers reg          ON reg.officer_id = f.registered_by
        JOIN ranks rrk             ON rrk.rank_id = reg.rank_id
        LEFT JOIN officers clk     ON clk.officer_id = f.register_recorded_by
        LEFT JOIN case_incidents ci ON ci.incident_id = f.incident_id AND ci.link_type = 'Original'
        LEFT JOIN v_case_overview co ON co.case_id = ci.case_id
        WHERE ${byFir ? 'f.fir_id = @id' : 'ci.case_id = @id'}`, { id });

      if (!fir) return res.status(404).json({ error: 'FIR record not found.' });

      // Enforce geographic / assigned-case scope
      const hasCaseRead = req.perms.has('case.update_diary') || req.perms.has('station.read') || req.perms.has('subdivision.read') || req.perms.has('district.read');
      if (hasCaseRead && fir.case_id) {
        if (!(await canReadCase(req, fir.case_id))) {
          return res.status(404).json({ error: 'FIR not found or outside your scope.' });
        }
      } else {
        // Moharrir (fir.view only): must be own station
        if (fir.station_id !== req.user.station_id) {
          return res.status(404).json({ error: 'FIR not found or outside your station scope.' });
        }
      }

      const [sections, meta] = await Promise.all([
        rows(`SELECT ls.law, ls.section_no, ls.offence_title, ls.is_cognizable, ls.is_bailable
              FROM fir_sections fs JOIN legal_sections ls ON ls.section_id = fs.section_id
              WHERE fs.fir_id = @fid ORDER BY ls.law, ls.section_no`, { fid: fir.fir_id }),
        getHeaderAndEtag(fir.station_id, fir.incident_id)
      ]);

      res.json({ doc_type: 'fir', ...meta, fir, sections });
    })
  );

  // 2. Print Summons Notice (CrPC s.68 / s.160) — by summons_id
  router.get('/print/summons/:id', requireAuth,
    canAny(['summons.issue', 'summons.approve', 'station.read', 'subdivision.read', 'district.read'],
      'Permission denied: Beat Officers and Front Desk Officers cannot print Summons notices.'),
    hb(async (req, res) => {
      if (isOpsSummaryOnly && await isOpsSummaryOnly(req)) {
        return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
      }
      const summonsId = num(req.params.id);
      const sm = await one(`
        SELECT s.summons_id, s.participant_id, s.issued_on, s.appear_by, s.reason, s.status, s.appeared_on, s.note,
               cp.case_id, cp.role_in_case,
               p.full_name AS recipient_name, p.national_id AS recipient_cnic,
               iss.full_name AS issued_by_name, iss.badge_number AS issued_by_badge, irk.rank_name AS issued_by_rank,
               (SELECT COUNT(*) FROM summons s2 WHERE s2.participant_id = s.participant_id) AS times_called,
               co.fir_label, co.category_name, co.sections, co.station_id, co.incident_id, co.primary_officer
        FROM summons s
        JOIN case_participants cp ON cp.participant_id = s.participant_id
        JOIN persons p            ON p.person_id = cp.person_id
        JOIN officers iss         ON iss.officer_id = s.issued_by
        JOIN ranks irk            ON irk.rank_id = iss.rank_id
        JOIN v_case_overview co   ON co.case_id = cp.case_id
        WHERE s.summons_id = @sid`, { sid: summonsId });

      if (!sm || !(await canReadCase(req, sm.case_id))) {
        return res.status(404).json({ error: 'Summons record not found or outside your scope.' });
      }

      const meta = await getHeaderAndEtag(sm.station_id, sm.incident_id);
      res.json({ doc_type: 'summons', ...meta, summons: sm });
    })
  );

  // 3. Print Challan / Final Report Cover (CrPC s.173) — by report_id (or ?by=case for case_id)
  router.get('/print/challan/:id', requireAuth,
    canAny(['case.update_diary', 'finalreport.prepare', 'finalreport.forward', 'finalreport.review', 'finalreport.approve', 'station.read', 'subdivision.read', 'district.read'],
      'Permission denied: Beat Officers and Front Desk Officers cannot print Challan / Final Reports.'),
    hb(async (req, res) => {
      if (isOpsSummaryOnly && await isOpsSummaryOnly(req)) {
        return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
      }
      const id = num(req.params.id);
      const byCase = req.query.by === 'case';
      const rep = await one(`
        SELECT TOP 1
               fr.report_id, fr.case_id, fr.report_type, fr.report_stage, fr.summary, fr.is_current,
               fr.prepared_at, po.full_name AS prepared_by_name, po.badge_number AS prepared_by_badge, prk.rank_name AS prepared_by_rank,
               fr.forwarded_at, fo.full_name AS forwarded_by_name, frk.rank_name AS forwarded_by_rank,
               fr.checked_at, cho.full_name AS checked_by_name, crk.rank_name AS checked_by_rank,
               fr.approved_at, ao.full_name AS approved_by_name, ark.rank_name AS approved_by_rank,
               fr.submitted_to_prosecution_at, fr.prosecution_status, fr.prosecution_reviewed_at,
               pr.full_name AS prosecutor_name, pr.prosecutor_rank, pr.office_name AS prosecutor_office,
               fr.court_submitted_at, fr.court_filing_no, fr.judicial_order_no,
               fr.magistrate_decision, fr.decided_on, fr.decision_note,
               ct.court_name, ct.court_type, ct.city AS court_city,
               co.fir_label, co.category_name, co.sections, co.priority, co.status_name AS case_status,
               co.opened_at, co.station_id, co.incident_id, co.address AS occurrence_address
        FROM final_reports fr
        JOIN v_case_overview co  ON co.case_id = fr.case_id
        JOIN officers po         ON po.officer_id = fr.prepared_by
        JOIN ranks prk           ON prk.rank_id = po.rank_id
        LEFT JOIN officers fo    ON fo.officer_id = fr.forwarded_by
        LEFT JOIN ranks frk      ON frk.rank_id = fo.rank_id
        LEFT JOIN officers cho   ON cho.officer_id = fr.checked_by
        LEFT JOIN ranks crk      ON crk.rank_id = cho.rank_id
        LEFT JOIN officers ao    ON ao.officer_id = fr.approved_by
        LEFT JOIN ranks ark      ON ark.rank_id = ao.rank_id
        LEFT JOIN prosecutors pr ON pr.prosecutor_id = fr.prosecutor_id
        LEFT JOIN courts ct      ON ct.court_id = fr.court_id
        WHERE ${byCase ? 'fr.case_id = @id' : 'fr.report_id = @id'}
        ORDER BY fr.is_current DESC, fr.report_id DESC`, { id });

      if (!rep || !(await canReadCase(req, rep.case_id))) {
        return res.status(404).json({ error: 'Final report / Challan not found or outside your scope.' });
      }

      const [participants, meta] = await Promise.all([
        rows(`SELECT p.full_name, p.national_id, cp.role_in_case
              FROM case_participants cp JOIN persons p ON p.person_id = cp.person_id
              WHERE cp.case_id = @cid ORDER BY cp.role_in_case, p.full_name`, { cid: rep.case_id }),
        getHeaderAndEtag(rep.station_id, rep.incident_id)
      ]);

      res.json({ doc_type: 'challan', ...meta, report: rep, participants });
    })
  );

  // 4. Print 24-Hour Magistrate Production & Remand Sheet (CrPC s.61 / s.167) — by custody_id
  router.get('/print/custody/:id', requireAuth,
    canAny(['custody.view_board', 'custody.supervise', 'arrest.record', 'station.read', 'subdivision.read', 'district.read'],
      'Permission denied: Beat Officers and Front Desk Officers cannot print Custody & Remand sheets.'),
    hb(async (req, res) => {
      const custodyId = num(req.params.id);
      const cust = await one(`
        SELECT cr.custody_id, cr.participant_id, cr.station_id, cr.arrested_at, cr.must_release_by,
               cr.grounds, cr.status, cr.ended_at, cr.end_note,
               cr.produced_before_magistrate_at, cr.production_note,
               pct.court_name AS production_court, pct.court_type AS production_court_type,
               arr.full_name AS arrested_by_name, arr.badge_number AS arrested_by_badge, ark.rank_name AS arrested_by_rank,
               endr.full_name AS ended_by_name,
               v.case_id, v.remand_days, v.current_deadline, v.hours_held, v.hours_left, v.deadline_state,
               p.full_name AS suspect_name, p.national_id AS suspect_cnic,
               co.fir_label, co.category_name, co.sections, co.incident_id, co.primary_officer, co.sho_name
        FROM custody_records cr
        JOIN v_custody_status v  ON v.custody_id = cr.custody_id
        JOIN persons p           ON p.person_id = v.person_id
        JOIN officers arr        ON arr.officer_id = cr.arrested_by
        JOIN ranks ark           ON ark.rank_id = arr.rank_id
        LEFT JOIN officers endr  ON endr.officer_id = cr.ended_by
        LEFT JOIN courts pct     ON pct.court_id = cr.production_court_id
        JOIN v_case_overview co  ON co.case_id = v.case_id
        WHERE cr.custody_id = @id`, { id: custodyId });

      if (!cust) return res.status(404).json({ error: 'Custody record not found.' });

      // CDO (custody.view_board only) is scoped to own station; IO/command use canReadCase
      const hasFullOrIoCase = req.perms.has('case.update_diary') || req.perms.has('station.read') || req.perms.has('subdivision.read') || req.perms.has('district.read');
      if (hasFullOrIoCase) {
        if (!(await canReadCase(req, cust.case_id))) {
          return res.status(404).json({ error: 'Custody record not found or outside your scope.' });
        }
      } else if (cust.station_id !== req.user.station_id) {
        return res.status(404).json({ error: 'Custody record not found or outside your station lock-up scope.' });
      }

      const [remands, meta] = await Promise.all([
        rows(`SELECT rm.remand_id, rm.remand_from, rm.days_granted, rm.remand_until, rm.magistrate,
                     rm.court_order_no, rm.order_date, rm.remand_type, rm.order_note,
                     ct.court_name
              FROM custody_remands rm
              LEFT JOIN courts ct ON ct.court_id = rm.court_id
              WHERE rm.custody_id = @id
              ORDER BY rm.remand_from ASC, rm.remand_id ASC`, { id: custodyId }),
        getHeaderAndEtag(cust.station_id, cust.incident_id)
      ]);

      res.json({ doc_type: 'custody', ...meta, custody: cust, remands });
    })
  );

  // =====================================================================
  // Task B4: 14-Day Challan SLA Compliance Scorecard (CrPC Section 173(1))
  // Scoped by logged-in officer's Station / Sub-Division / District / Province.
  // =====================================================================
  router.get('/analytics/challan-sla', requireAuth,
    canAny(
      ['station.read', 'subdivision.read', 'district.read', 'analytics.station', 'analytics.subdivision', 'analytics.district'],
      'Permission denied: 14-Day Challan SLA scorecard is restricted to station, circle, division, district, and provincial oversight designations.'
    ),
    hb(async (req, res) => {
      const sc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
      const all = await rows(`
        SELECT case_id, fir_id, fir_label, fir_registered_at, challan_due_at, case_status, priority, category_name,
               station_id, station_name, sub_division_id, sub_division_name,
               division_id, division_name, district_id,
               primary_officer_id, primary_officer, primary_officer_rank,
               report_id, report_type, report_stage, prepared_at, approved_at,
               submitted_to_prosecution_at, prosecution_status, court_submitted_at, challan_submitted_at,
               court_filing_no, prosecutor_name, magistrate_decision,
               first_filed_report_id, first_filed_stage, first_court_submitted_at, first_filed_days_since_fir,
               interim_filed_on_time, statutory_deadline_met, is_statutorily_overdue,
               days_to_prepare, days_since_fir, elapsed_days_since_fir, sla_band, sla_code
        FROM v_challan_sla_scorecard
        WHERE ${sc.sql}`, sc.params);

      const initBucket = () => ({
        total_cases: 0,
        submitted_on_time: 0,
        submitted_late: 0,
        under_prosecution: 0,
        returned_prosecutor: 0,
        open_on_track: 0,
        interim_window: 0,
        overdue: 0
      });

      const addTo = (b, r) => {
        b.total_cases += 1;
        if (r.sla_code === 'SUBMITTED_ON_TIME') b.submitted_on_time += 1;
        else if (r.sla_code === 'SUBMITTED_LATE') b.submitted_late += 1;
        else if (r.sla_code === 'UNDER_PROSECUTION') b.under_prosecution += 1;
        else if (r.sla_code === 'RETURNED_PROSECUTOR') b.returned_prosecutor += 1;
        else if (r.sla_code === 'OPEN_ON_TRACK') b.open_on_track += 1;
        else if (r.sla_code === 'INTERIM_WINDOW') b.interim_window += 1;
        else b.overdue += 1;
      };

      const finishBucket = b => {
        const submitted = b.submitted_on_time + b.submitted_late;
        const compliant = b.submitted_on_time + b.open_on_track;
        return {
          ...b,
          submitted_total: submitted,
          submitted_on_time_pct: submitted > 0 ? Number(((100 * b.submitted_on_time) / submitted).toFixed(1)) : null,
          compliance_pct: b.total_cases > 0 ? Number(((100 * compliant) / b.total_cases).toFixed(1)) : 0
        };
      };

      const summaryRaw = initBucket();
      const divMap = new Map();
      const stnMap = new Map();
      const ioMap = new Map();

      for (const r of all) {
        addTo(summaryRaw, r);

        const dKey = r.division_id || 0;
        if (!divMap.has(dKey)) {
          divMap.set(dKey, { division_id: r.division_id, division_name: r.division_name || 'Lahore District', ...initBucket() });
        }
        addTo(divMap.get(dKey), r);

        const sKey = r.station_id;
        if (!stnMap.has(sKey)) {
          stnMap.set(sKey, { station_id: r.station_id, station_name: r.station_name, division_name: r.division_name, ...initBucket() });
        }
        addTo(stnMap.get(sKey), r);

        if (r.primary_officer_id) {
          const oKey = r.primary_officer_id;
          if (!ioMap.has(oKey)) {
            ioMap.set(oKey, {
              officer_id: r.primary_officer_id,
              officer_name: r.primary_officer,
              rank_code: r.primary_officer_rank,
              station_name: r.station_name,
              ...initBucket()
            });
          }
          addTo(ioMap.get(oKey), r);
        }
      }

      const by_division = [...divMap.values()]
        .map(finishBucket)
        .sort((a, b) => (b.overdue - a.overdue) || (a.compliance_pct - b.compliance_pct));

      const by_station = [...stnMap.values()]
        .map(finishBucket)
        .sort((a, b) => (b.overdue - a.overdue) || (a.compliance_pct - b.compliance_pct));

      const io_rates = [...ioMap.values()]
        .map(b => {
          const fin = finishBucket(b);
          const onTimePct = fin.submitted_total > 0 ? fin.submitted_on_time_pct : fin.compliance_pct;
          return { ...fin, on_time_rate_pct: onTimePct };
        })
        .sort((a, b) => (b.total_cases - a.total_cases) || (b.on_time_rate_pct - a.on_time_rate_pct))
        .slice(0, 15);

      const delayRank = code => (code === 'OVERDUE' ? 0 : code === 'INTERIM_WINDOW' ? 1 : code === 'SUBMITTED_LATE' ? 2 : 3);
      const top_delayed_cases = all
        .filter(r => r.sla_code === 'OVERDUE' || r.sla_code === 'INTERIM_WINDOW' || r.sla_code === 'SUBMITTED_LATE')
        .sort((a, b) => (delayRank(a.sla_code) - delayRank(b.sla_code)) || (b.days_since_fir - a.days_since_fir))
        .slice(0, 12)
        .map(r => ({
          case_id: r.case_id,
          fir_label: r.fir_label,
          fir_registered_at: r.fir_registered_at,
          station_name: r.station_name,
          division_name: r.division_name,
          category_name: r.category_name,
          priority: r.priority,
          case_status: r.case_status,
          primary_officer: r.primary_officer || 'Unassigned',
          days_since_fir: r.days_since_fir,
          sla_band: r.sla_band,
          sla_code: r.sla_code
        }));

      res.json({
        scope: req.user.visibility_scope || 'Station',
        summary: finishBucket(summaryRaw),
        by_division,
        by_station,
        top_delayed_cases,
        io_rates
      });
    })
  );

  // =====================================================================
  // Task B5: Human-in-the-Loop AI PPC Legal Section Recommender & Gang Link Graph
  // Works 100% offline via deterministic keyword scoring; optionally refines
  // explanations if GEMINI_API_KEY is present in .env. SHO remains 100% in charge.
  // =====================================================================
  const escapeRx = s => String(s).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

  router.post('/ai/suggest-sections', requireAuth,
    canAny(['incident.review', 'incident.report', 'station.read', 'subdivision.read', 'district.read']),
    hb(async (req, res) => {
      const b = req.body || {};
      const rawText = String(b.text ?? b.narrative ?? b.complaint_summary ?? '').trim();
      const catHint = String(b.category_name ?? '').trim().toLowerCase();

      if (!rawText && !catHint) {
        return res.status(400).json({ error: 'Enter incident narrative or complaint text to suggest applicable legal sections.' });
      }

      const normText = (' ' + rawText.toLowerCase().replace(/[^a-z0-9\s-]/g, ' ').replace(/\s+/g, ' ') + ' ');
      const kwRows = await rows(`
        SELECT ls.section_id, ls.law, ls.section_no, ls.offence_title, ls.is_cognizable, ls.is_bailable,
               k.keyword_term, k.language_tag, CAST(k.weight AS FLOAT) AS weight
        FROM legal_sections ls
        LEFT JOIN legal_section_keywords k ON k.section_id = ls.section_id
        ORDER BY ls.section_id, k.weight DESC`);

      const bySec = new Map();
      for (const r of kwRows) {
        if (!bySec.has(r.section_id)) {
          bySec.set(r.section_id, {
            section_id: r.section_id,
            law: r.law,
            section_no: r.section_no,
            section_code: `${r.law} ${r.section_no}`,
            offence_title: r.offence_title,
            is_cognizable: Boolean(r.is_cognizable),
            is_bailable: Boolean(r.is_bailable),
            score: 0,
            matched_terms: []
          });
        }
        const entry = bySec.get(r.section_id);
        if (!r.keyword_term) continue;
        const term = String(r.keyword_term).toLowerCase().trim();
        if (!term) continue;

        const exactRx = new RegExp(`(?:^|[\\s-])${escapeRx(term)}(?:$|[\\s-])`, 'i');
        if (exactRx.test(normText)) {
          entry.score += Number(r.weight || 1) * 1.25;
          entry.matched_terms.push(r.keyword_term);
        } else if (term.length >= 4 && normText.includes(term)) {
          entry.score += Number(r.weight || 1) * 0.9;
          entry.matched_terms.push(r.keyword_term);
        }
      }

      // Mild category affinity boost when SHO modal passes category_name
      if (catHint) {
        const catTokens = catHint.split(/\s+/).filter(w => w.length >= 4);
        for (const entry of bySec.values()) {
          const titleLow = entry.offence_title.toLowerCase();
          if (catTokens.some(w => titleLow.includes(w))) {
            entry.score += 1.4;
          }
        }
      }

      const ranked = [...bySec.values()]
        .filter(e => e.score > 0)
        .sort((a, b2) => (b2.score - a.score) || (b2.matched_terms.length - a.matched_terms.length) || (Number(b2.is_cognizable) - Number(a.is_cognizable)) || (a.section_id - b2.section_id))
        .slice(0, 3);

      const topScore = ranked.length ? ranked[0].score : 1;
      const suggestions = ranked.map(e => {
        // Calibrated deterministic confidence between 0.35 and 0.96
        const rawConf = Math.min(0.96, 0.32 + (e.score / Math.max(topScore, 7.5)) * 0.56 + Math.min(0.08, e.matched_terms.length * 0.025));
        const terms = [...new Set(e.matched_terms)];
        return {
          section_id: e.section_id,
          law: e.law,
          section_no: e.section_no,
          section_code: e.section_code,
          offence_title: e.offence_title,
          is_cognizable: e.is_cognizable,
          is_bailable: e.is_bailable,
          confidence: Number(rawConf.toFixed(2)),
          matched_terms: terms,
          explanation: terms.length
            ? `Matched crime indicators (${terms.join(', ')}) aligned with ${e.section_code} (${e.offence_title}).`
            : `Aligned with offence category "${catHint}" under ${e.section_code} (${e.offence_title}).`
        };
      });

      let mode = 'deterministic-offline';

      // Optional Gemini explanation refinement ONLY when GEMINI_API_KEY is explicitly configured
      if (process.env.GEMINI_API_KEY && suggestions.length > 0 && typeof fetch === 'function') {
        try {
          const ctrl = new AbortController();
          const timer = setTimeout(() => ctrl.abort(), 3500);
          const prompt = `You are an advisory legal assistant for Punjab Police (Lahore). Return ONLY a JSON array of ${suggestions.length} concise one-sentence explanations matching these pre-selected Pakistani legal sections for the incident "${rawText.slice(0, 400)}": ${suggestions.map(s => `${s.section_code} (${s.offence_title})`).join('; ')}. Do not add new sections.`;
          const gRes = await fetch(
            `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${encodeURIComponent(process.env.GEMINI_API_KEY)}`,
            {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              signal: ctrl.signal,
              body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }] })
            }
          );
          clearTimeout(timer);
          if (gRes.ok) {
            const gj = await gRes.json();
            const txt = gj?.candidates?.[0]?.content?.parts?.[0]?.text || '';
            const m = txt.match(/\[[\s\S]*\]/);
            if (m) {
              const arr = JSON.parse(m[0]);
              if (Array.isArray(arr) && arr.length === suggestions.length) {
                arr.forEach((line, idx) => {
                  if (typeof line === 'string' && line.trim()) suggestions[idx].explanation = line.trim();
                });
                mode = 'hybrid-gemini-refined';
              }
            }
          }
        } catch {
          // Graceful offline fallback — deterministic explanations remain intact
        }
      }

      res.json({
        mode,
        disclaimer: 'Advisory only — SHO confirms legal classification.',
        suggestions
      });
    })
  );

  // GET /api/cases/:id/graph — Interactive Gang / Case-Link & Shared-Suspect Graph Data
  router.get('/cases/:id/graph', requireAuth,
    canAny(['case.update_diary', 'station.read', 'subdivision.read', 'district.read']),
    hb(async (req, res) => {
      const caseId = num(req.params.id);
      if (isOpsSummaryOnly && await isOpsSummaryOnly(req)) {
        return res.status(403).json({ error: 'Operations command has summary-only case visibility; use GET /api/cases/:id/summary.' });
      }
      if (!(await canReadCase(req, caseId))) {
        return res.status(404).json({ error: 'Case not found or outside your scope.' });
      }

      const [focal, directLinks, focalSuspects] = await Promise.all([
        one(`SELECT case_id, fir_label, category_name, priority, status_name, station_id, station_name, sub_division_name
             FROM v_case_overview WHERE case_id = @cid`, { cid: caseId }),
        rows(`SELECT cl.link_id, cl.case_id_1, cl.case_id_2, cl.link_type, cl.status, cl.coordination_note
              FROM case_links cl
              WHERE (cl.case_id_1 = @cid OR cl.case_id_2 = @cid) AND cl.status <> 'Disproved'`, { cid: caseId }),
        rows(`SELECT DISTINCT p.person_id, p.full_name, p.national_id
              FROM case_participants cp
              JOIN persons p ON p.person_id = cp.person_id
              WHERE cp.case_id = @cid AND cp.role_in_case = 'Suspect' AND p.is_placeholder = 0`, { cid: caseId })
      ]);

      if (!focal) return res.status(404).json({ error: 'Case not found.' });

      // Find all other cases sharing any focal suspect (by person_id OR normalized CNIC)
      let sharedSuspectRows = [];
      if (focalSuspects.length > 0) {
        const pids = focalSuspects.map(s => s.person_id);
        sharedSuspectRows = await rows(`
          SELECT DISTINCT cp.case_id, p.person_id, p.full_name, p.national_id
          FROM case_participants cp
          JOIN persons p ON p.person_id = cp.person_id
          WHERE cp.role_in_case = 'Suspect'
            AND p.is_placeholder = 0
            AND (
              p.person_id IN (${pids.map((_, i) => '@p' + i).join(',')})
              OR (p.national_id IS NOT NULL AND REPLACE(REPLACE(p.national_id, '-', ''), ' ', '') IN (
                SELECT REPLACE(REPLACE(p2.national_id, '-', ''), ' ', '')
                FROM persons p2
                WHERE p2.person_id IN (${pids.map((_, i) => '@p' + i).join(',')}) AND p2.national_id IS NOT NULL
              ))
            )`, Object.fromEntries(pids.map((v, i) => ['p' + i, v])));
      }

      const relatedCaseIds = new Set([caseId]);
      for (const l of directLinks) {
        relatedCaseIds.add(l.case_id_1);
        relatedCaseIds.add(l.case_id_2);
      }
      for (const sr of sharedSuspectRows) {
        relatedCaseIds.add(sr.case_id);
      }

      const cidList = [...relatedCaseIds].slice(0, 18);
      const caseMetaRows = await rows(`
        SELECT co.case_id, co.fir_label, co.category_name, co.priority, co.status_name,
               co.station_id, co.station_name, co.sub_division_name, dv.division_name
        FROM v_case_overview co
        JOIN police_stations ps ON ps.station_id = co.station_id
        LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
        LEFT JOIN police_divisions dv ON dv.division_id = sd.division_id
        WHERE co.case_id IN (${cidList.map((_, i) => '@c' + i).join(',')})`,
        Object.fromEntries(cidList.map((v, i) => ['c' + i, v])));

      const nodeMap = new Map();
      const edges = [];
      const edgeKeys = new Set();

      const addEdge = e => {
        const k = `${e.kind}|${e.source}|${e.target}|${e.label || ''}`;
        if (!edgeKeys.has(k)) {
          edgeKeys.add(k);
          edges.push({ id: `e${edges.length + 1}`, ...e });
        }
      };

      // Case nodes + involved Police Station nodes
      for (const c of caseMetaRows) {
        const cNodeId = `case-${c.case_id}`;
        nodeMap.set(cNodeId, {
          id: cNodeId,
          kind: 'case',
          is_focal: c.case_id === caseId,
          case_id: c.case_id,
          label: `Case ${c.case_id}`,
          sublabel: c.fir_label ? `FIR ${c.fir_label} · ${c.category_name}` : c.category_name,
          fir_label: c.fir_label,
          category_name: c.category_name,
          priority: c.priority,
          status_name: c.status_name,
          station_id: c.station_id,
          station_name: c.station_name,
          division_name: c.division_name
        });

        const stNodeId = `station-${c.station_id}`;
        if (!nodeMap.has(stNodeId)) {
          nodeMap.set(stNodeId, {
            id: stNodeId,
            kind: 'station',
            station_id: c.station_id,
            label: c.station_name.replace(/ Police Station$/i, ' PS'),
            sublabel: c.division_name || c.sub_division_name || 'Lahore',
            station_name: c.station_name,
            division_name: c.division_name
          });
        }
        addEdge({ kind: 'station', source: cNodeId, target: stNodeId, label: 'Jurisdiction' });
      }

      // Explicit case_links edges
      for (const l of directLinks) {
        const sId = `case-${l.case_id_1}`;
        const tId = `case-${l.case_id_2}`;
        if (nodeMap.has(sId) && nodeMap.has(tId)) {
          addEdge({
            kind: 'case_link',
            source: sId,
            target: tId,
            label: l.link_type,
            status: l.status,
            note: l.coordination_note
          });
        }
      }

      // Shared Suspect nodes & edges (connects suspects present on focal case and any other case)
      const suspectCases = new Map();
      for (const sr of sharedSuspectRows) {
        if (!nodeMap.has(`case-${sr.case_id}`)) continue;
        const pKey = sr.person_id;
        if (!suspectCases.has(pKey)) {
          suspectCases.set(pKey, {
            person_id: sr.person_id,
            full_name: sr.full_name,
            cnic: sr.national_id,
            cases: new Set()
          });
        }
        suspectCases.get(pKey).cases.add(sr.case_id);
      }

      for (const s of suspectCases.values()) {
        const pNodeId = `suspect-${s.person_id}`;
        const sharedCount = s.cases.size;
        nodeMap.set(pNodeId, {
          id: pNodeId,
          kind: 'suspect',
          person_id: s.person_id,
          label: s.full_name,
          sublabel: s.cnic ? `CNIC ${s.cnic}` : 'Suspect',
          cnic: s.cnic,
          shared_across_cases: sharedCount
        });
        for (const cid of s.cases) {
          addEdge({
            kind: 'shared_suspect',
            source: pNodeId,
            target: `case-${cid}`,
            label: sharedCount > 1 ? 'Shared Suspect' : 'Suspect'
          });
        }
      }

      const nodes = [...nodeMap.values()];
      res.json({
        focal_case_id: caseId,
        nodes,
        edges,
        stats: {
          case_count: nodes.filter(n => n.kind === 'case').length,
          suspect_count: nodes.filter(n => n.kind === 'suspect').length,
          station_count: nodes.filter(n => n.kind === 'station').length,
          link_count: directLinks.length
        }
      });
    })
  );
};
