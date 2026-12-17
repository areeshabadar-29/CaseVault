// routes_fyp_b.js - FYP Member B API Module (Citizen E-Tag Tracker, Art. 18-A, Challan SLA, AI Legal & Case Graph)
// Mounted via a single line in report_app/api.js before requireAuth so public read-only routes work without a token,
// while authenticated Member B routes explicitly attach requireAuth + RBAC middleware.

module.exports = function mountFypB(router, ctx) {
  const { sql, rows, exec, execRows, h, requireAuth, canAny, scopeFilter, me, canReadCase, num } = ctx;
  const INT = sql.Int, TINYINT = sql.TinyInt, VC = sql.VarChar;

  // Member B error wrapper: maps SQL authorization/self-approval errors (50413, 50414, 50416) to HTTP 403
  const hb = fn => async (req, res) => {
    try { await fn(req, res); } catch (e) {
      const n = e.number || (e.originalError && e.originalError.info && e.originalError.info.number);
      const status = [50360, 50361, 50402, 50413, 50414, 50416].includes(n) ? 403 : (n >= 50000 ? 400 : 500);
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
  // Task B1: Unauthenticated, strictly read-only Citizen E-Tag & CNIC/PIN Tracker
  // =====================================================================
  router.post('/public/track', publicTrackLimiter, h(async (req, res) => {
    const b = req.body || {};
    const etag = String(b.etag_code ?? b.etag ?? '').trim().toUpperCase();
    const cred = String(b.cnic_last4_or_pin ?? b.credential ?? b.pin ?? b.cnic ?? '').trim();

    if (!etag || !cred) {
      return res.status(400).json({
        error: 'Enter both your Complaint E-Tag and CNIC last 4 digits (or 6-digit receipt PIN).'
      });
    }
    if (etag.length > 30 || cred.length > 30) {
      return res.status(404).json({
        error: 'No matching complaint record found. Please verify your E-Tag and CNIC last 4 digits or 6-digit PIN.'
      });
    }

    const list = await execRows('sp_track_citizen_etag', [
      ['etag_code', VC(30), etag],
      ['cnic_last4_or_pin', VC(30), cred]
    ]);

    if (!list || list.length === 0) {
      return res.status(404).json({
        error: 'No matching complaint record found. Please verify your E-Tag and CNIC last 4 digits or 6-digit PIN.'
      });
    }

    const r = list[0];
    return res.json({
      etag_code: r.etag_code,
      station_name: r.station_name,
      filing_date: r.filing_date,
      incident_status: r.incident_status,
      fir_no: r.fir_no || null,
      case_status: r.case_status || null,
      assigned_io_name: r.assigned_io_name || null,
      assigned_io_rank: r.assigned_io_rank || null,
      next_court_hearing_date: r.next_court_hearing_date || null
    });
  }));

  // =====================================================================
  // Task B2: Article 18-A Police Order 2002 — Change of Investigation Board
  // =====================================================================
  const canBoardDecideRow = (user, perms, row) => {
    if (!row || row.status !== 'Pending') return false;
    const oid = user.officer_id;
    const rank = Number(user.rank_level || 0);
    if (oid === row.requested_by || oid === row.from_officer_id || oid === row.to_officer_id) return false;
    if (row.transfer_number === 1) {
      return rank >= 7 && (perms.has('case.reassign') || perms.has('finalreport.approve'));
    }
    if (row.transfer_number === 2) {
      return rank >= 9 && (perms.has('case.reassign') || perms.has('finalreport.approve'));
    }
    if (row.transfer_number === 3) {
      return rank === 11 && perms.has('district.read');
    }
    return false;
  };

  // GET /api/cases/:id/transfers — list Art. 18-A transfer history & board state for a case
  router.get('/cases/:id/transfers', requireAuth,
    canAny(['case.update_diary', 'station.read', 'subdivision.read', 'district.read']),
    hb(async (req, res) => {
      const caseId = num(req.params.id);
      if (!(await canReadCase(req, caseId))) {
        return res.status(404).json({ error: 'Case not found or outside your station / assignment scope.' });
      }
      const list = await rows(`
        SELECT transfer_id, case_id, transfer_number, board_level, requested_by_party, reason,
               from_officer_id, from_officer_name, from_officer_rank,
               to_officer_id, to_officer_name, to_officer_rank,
               status, requested_by, requested_by_name, requested_at,
               decided_by, decided_by_name, decided_by_rank, decided_at, decision_note
        FROM v_investigation_transfers
        WHERE case_id = @cid
        ORDER BY transfer_number ASC, transfer_id ASC`, { cid: caseId });

      const approvedCount = list.filter(x => x.status === 'Approved').length;
      const hasPending = list.some(x => x.status === 'Pending');
      const nextNum = approvedCount < 3 ? approvedCount + 1 : null;
      const nextBoard = nextNum === 1 ? 'SP Investigation' : nextNum === 2 ? 'DIG Investigation' : nextNum === 3 ? 'IGP' : null;

      const enriched = list.map(x => ({
        ...x,
        can_decide: canBoardDecideRow(req.user, req.perms, x)
      }));

      res.json({
        case_id: caseId,
        approved_count: approvedCount,
        has_pending: hasPending,
        next_transfer_number: nextNum,
        next_board_level: nextBoard,
        transfers: enriched
      });
    })
  );

  // POST /api/cases/:id/transfers — file an Article 18-A Change of Investigation request
  router.post('/cases/:id/transfers', requireAuth,
    canAny(['case.assign', 'case.reassign', 'case.status', 'case.update_diary', 'finalreport.forward', 'finalreport.review', 'finalreport.approve']),
    hb(async (req, res) => {
      const caseId = num(req.params.id);
      if (!(await canReadCase(req, caseId))) {
        return res.status(404).json({ error: 'Case not found or outside your station / assignment scope.' });
      }
      const b = req.body || {};
      const out = await exec('sp_request_investigation_transfer', [
        ['case_id', INT, caseId],
        ['requested_by_party', VC(20), b.requested_by_party],
        ['reason', VC(500), b.reason],
        ['requested_by', INT, me(req)],
        ['to_officer_id', INT, num(b.to_officer_id)]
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

  // GET /api/transfers/pending — Pending Art. 18-A Standing Board queue for SP Inv / DIG Inv / IGP dashboards
  router.get('/transfers/pending', requireAuth,
    canAny(['case.reassign', 'finalreport.approve', 'district.read']),
    hb(async (req, res) => {
      const sc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
      const list = await rows(`
        SELECT transfer_id, case_id, fir_label, category_name, priority, case_status,
               station_name, sub_division_name,
               transfer_number, board_level, requested_by_party, reason,
               from_officer_id, from_officer_name, from_officer_rank,
               to_officer_id, to_officer_name, to_officer_rank,
               status, requested_by, requested_by_name, requested_at
        FROM v_investigation_transfers
        WHERE status = 'Pending' AND ${sc.sql}
        ORDER BY transfer_number DESC, requested_at ASC`, sc.params);

      const enriched = list.map(x => ({
        ...x,
        can_decide: canBoardDecideRow(req.user, req.perms, x)
      }));
      res.json(enriched);
    })
  );

  // POST /api/transfers/:id/decide — Standing Board approves or rejects an Art. 18-A transfer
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
};
