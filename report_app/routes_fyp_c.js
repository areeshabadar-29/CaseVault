// routes_fyp_c.js  (Member C API routes). C1 now; C2 and C3 add routes below.
module.exports = function mountFypC(router, ctx) {
  require('./routes_fyp_c_watchlist')(router, ctx);
  require('./routes_fyp_c_integrity')(router, ctx);
  const { rows, one, exec, canAny, h, me, num, scopeFilter, canReadMedia, isOpsSummaryOnly, INT, VC } = ctx;

  const PFSA_READ  = ['evidence.custody', 'evidence.collect', 'case.update_diary', 'station.read', 'subdivision.read', 'district.read'];
  const PFSA_WRITE = ['evidence.custody', 'evidence.collect'];
  const hidden = res => res.status(404).json({ error: 'Not found or outside your visibility scope.' });

  // ---- C1: PFSA forensic lab requests ----
  router.get('/cases/:id/pfsa', canAny(PFSA_READ), h(async (req, res) => {
    if (isOpsSummaryOnly && await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
    const cid = num(req.params.id);
    if (!(await canReadMedia(req, cid))) return hidden(res);
    res.json(await rows('SELECT * FROM v_pfsa_requests WHERE case_id = @id ORDER BY pfsa_request_id DESC', { id: cid }));
  }));

  router.get('/pfsa', canAny(['evidence.custody', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (isOpsSummaryOnly && await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
    const sc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
    res.json(await rows(
      `SELECT TOP 100 * FROM v_pfsa_requests WHERE ${sc.sql}
       ORDER BY CASE WHEN status = 'Report Received' THEN 1 ELSE 0 END, pfsa_request_id DESC`, sc.params));
  }));

  router.post('/cases/:id/pfsa', canAny(PFSA_WRITE), h(async (req, res) => {
    const cid = num(req.params.id), b = req.body || {};
    if (!(await canReadMedia(req, cid))) return hidden(res);
    const ev = await one('SELECT case_id FROM evidence WHERE evidence_id = @e', { e: num(b.evidence_id) });
    if (!ev || ev.case_id !== cid) return res.status(400).json({ error: 'That evidence item does not belong to this case.' });
    const out = await exec('sp_create_pfsa_request', [
      ['evidence_id', INT, num(b.evidence_id)], ['lab_division', VC(40), b.lab_division],
      ['parcel_seal_no', VC(60), b.parcel_seal_no], ['dispatched_by', INT, me(req)]
    ], [['pfsa_request_id', INT]]);
    res.json({ ok: true, pfsa_request_id: out.pfsa_request_id });
  }));

  const loadRequest = async (req, res) => {
    const r = await one('SELECT pfsa_request_id, case_id FROM pfsa_lab_requests WHERE pfsa_request_id = @id', { id: num(req.params.id) });
    if (!r || !(await canReadMedia(req, r.case_id))) { hidden(res); return null; }
    return r;
  };

  router.post('/pfsa/:id/status', canAny(PFSA_WRITE), h(async (req, res) => {
    const r = await loadRequest(req, res); if (!r) return;
    await exec('sp_update_pfsa_status', [
      ['pfsa_request_id', INT, r.pfsa_request_id], ['new_status', VC(30), (req.body || {}).new_status], ['officer_id', INT, me(req)]
    ]);
    res.json({ ok: true });
  }));

  router.post('/pfsa/:id/report', canAny(PFSA_WRITE), h(async (req, res) => {
    const r = await loadRequest(req, res); if (!r) return;
    const b = req.body || {};
    await exec('sp_record_pfsa_report', [
      ['pfsa_request_id', INT, r.pfsa_request_id], ['pfsa_report_no', VC(60), b.pfsa_report_no],
      ['result_summary', VC(1000), b.result_summary], ['officer_id', INT, me(req)]
    ]);
    res.json({ ok: true });
  }));
};