// Member C (C2): warrants, proclaimed offenders and the CNIC watch-list check.
module.exports = function mountWatchlist(router, ctx) {
  const { rows, one, exec, canAny, h, me, num, date, scopeFilter, canReadCase, INT, VC, DT } = ctx;

  const normCnic = s => {
    const d = String(s || '').replace(/\D/g, '');
    return d.length === 13 ? `${d.slice(0, 5)}-${d.slice(5, 12)}-${d.slice(12)}` : null;
  };

  // Active proclaimed-offender check for one CNIC (Lahore-wide, so a Beat Officer sees it too).
  router.get('/watchlist/check', canAny(['watchlist.check', 'warrant.view']), h(async (req, res) => {
    const cnic = normCnic(req.query.cnic);
    if (!cnic) return res.status(400).json({ error: 'CNIC must have 13 digits (e.g. 35202-1000004-5).' });
    const alerts = await rows(`SELECT po_id, full_name, national_id, case_id, fir_label, station_name, court_name,
                                      proclamation_date, section_88_note
                               FROM v_watchlist WHERE national_id = @cnic AND po_status = 'Active PO'
                               ORDER BY proclamation_date DESC`, { cnic });
    res.json({ cnic, listed: alerts.length > 0, alerts });
  }));

  // Active POs among the suspects of one case (also catches the same person listed in another case).
  router.get('/cases/:id/watchlist', canAny(['warrant.view', 'watchlist.check']), h(async (req, res) => {
    const id = num(req.params.id);
    if (!(await canReadCase(req, id))) return res.status(404).json({ error: 'Case not found or outside your visibility scope.' });
    res.json(await rows(`SELECT DISTINCT w.po_id, w.full_name, w.national_id, w.case_id, w.fir_label, w.station_name,
                                w.court_name, w.proclamation_date, w.section_88_note
                         FROM v_watchlist w
                         JOIN case_participants cp ON cp.person_id = w.person_id AND cp.case_id = @id AND cp.role_in_case = 'Suspect'
                         WHERE w.po_status = 'Active PO'`, { id }));
  }));

  router.get('/warrants', canAny(['warrant.view']), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'v.station_id', 'v.sub_division_id', 'v.district_id');
    res.json(await rows(`SELECT v.* FROM v_arrest_warrants v WHERE ${sc.sql} ORDER BY v.issued_on DESC, v.warrant_id DESC`, sc.params));
  }));

  router.get('/proclaimed-offenders', canAny(['warrant.view']), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'v.station_id', 'v.sub_division_id', 'v.district_id');
    res.json(await rows(`SELECT v.* FROM v_watchlist v WHERE ${sc.sql} ORDER BY v.proclamation_date DESC, v.po_id DESC`, sc.params));
  }));

  router.post('/cases/:id/warrants', canAny(['warrant.record']), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_record_warrant', [
      ['officer_id', INT, me(req)], ['case_id', INT, num(req.params.id)], ['participant_id', INT, num(b.participant_id)],
      ['court_id', INT, num(b.court_id)], ['warrant_type', VC(25), b.warrant_type],
      ['issued_on', DT, date(b.issued_on)], ['note', VC(400), b.note || null]
    ], [['warrant_id', INT]]);
    res.json({ ok: true, warrant_id: out.warrant_id });
  }));

  router.post('/warrants/:id/status', canAny(['warrant.record']), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_update_warrant_status', [
      ['officer_id', INT, me(req)], ['warrant_id', INT, num(req.params.id)],
      ['new_status', VC(20), b.new_status], ['note', VC(400), b.note || null]
    ]);
    res.json({ ok: true });
  }));

  router.post('/cases/:id/proclaimed-offenders', canAny(['po.record']), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_record_po_declaration', [
      ['officer_id', INT, me(req)], ['case_id', INT, num(req.params.id)], ['participant_id', INT, num(b.participant_id)],
      ['proclamation_date', DT, date(b.proclamation_date)], ['section_88_note', VC(400), b.section_88_note || null]
    ], [['po_id', INT]]);
    res.json({ ok: true, po_id: out.po_id });
  }));

  router.post('/proclaimed-offenders/:id/status', canAny(['po.record']), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_update_po_status', [
      ['officer_id', INT, me(req)], ['po_id', INT, num(req.params.id)], ['new_status', VC(20), b.new_status]
    ]);
    res.json({ ok: true });
  }));
};