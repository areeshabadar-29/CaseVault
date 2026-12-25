import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, useData, Loading, fmtDT } from '../ui';

export function ReportIncidentModal({ user, lookups, onClose }) {
  const stationAreas = lookups.areas.filter(a => a.station_id === user.station_id);
  const areaChoices = stationAreas.length ? stationAreas : lookups.areas;

  const [complainantName, setComplainantName] = useState('');
  const [nationalId, setNationalId] = useState('');
  const [cat, setCat] = useState(lookups.categories[0]?.category_id || '');
  const [areaId, setAreaId] = useState(areaChoices[0]?.area_id || '');
  const [address, setAddress] = useState('');
  const [occ, setOcc] = useState(new Date(Date.now() - 1800000).toISOString().slice(0, 16));
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  async function go(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try {
      const r = await api('/incidents', {
        method: 'POST',
        body: {
          category_id: Number(cat),
          area_id: Number(areaId),
          address,
          occurred_at: occ,
          complainant_name: complainantName || null,
          national_id: nationalId || null
        }
      });
      onClose(true, r);
    } catch (ex) { setErr(ex.message); setBusy(false); }
  }

  return (
    <div className="scrim" onMouseDown={e => e.target === e.currentTarget && onClose(false)}>
      <form className="modal" style={{ width: 'min(620px,100%)' }} onSubmit={go}>
        <h3 className="serif">Report New Incident (Front Desk)</h3>
        <div className="sub">Station: {user.station_name}. Leave complainant name & CNIC blank for an anonymous complaint. SHO reviews and decides FIR registration.</div>
        <div className="grid" style={{ gridTemplateColumns: '1fr 1fr', gap: 12 }}>
          <label className="f">Complainant Name (optional)<span className="ctl">
            <input placeholder="e.g. Muhammad Usman (blank = anonymous)" value={complainantName} onChange={e => setComplainantName(e.target.value)} /></span></label>
          <label className="f">CNIC / National ID (optional)<span className="ctl">
            <input placeholder="e.g. 35202-1234567-1" value={nationalId} onChange={e => setNationalId(e.target.value)} /></span></label>
        </div>
        <label className="f">Crime Type *<span className="ctl">
          <select value={cat} onChange={e => setCat(e.target.value)} required>
            {lookups.categories.map(c => <option key={c.category_id} value={c.category_id}>{c.category_name}{c.is_serious ? ' (Serious)' : ''}</option>)}
          </select></span></label>
        <label className="f">Area (Beat / Locality) *<span className="ctl">
          <select value={areaId} onChange={e => setAreaId(e.target.value)} required>
            {areaChoices.map(a => <option key={a.area_id} value={a.area_id}>{a.area_name} ({a.station_name})</option>)}
          </select></span></label>
        <label className="f">Exact Address / Landmark *<span className="ctl">
          <input required placeholder="e.g. Liberty Market Roundabout, Main Boulevard Gulberg" value={address} onChange={e => setAddress(e.target.value)} /></span></label>
        <label className="f">Occurrence Time *<span className="ctl">
          <input type="datetime-local" value={occ} onChange={e => setOcc(e.target.value)} required /></span></label>
        {err && <div className="err">{err}</div>}
        <div className="foot">
          <button type="button" className="btn ghost" onClick={() => onClose(false)}>Cancel</button>
          <button className="btn gold" disabled={busy}>{busy ? 'Submitting...' : 'Submit Incident Report'}</button>
        </div>
      </form>
    </div>
  );
}

function ReviewModal({ incident, incidents, lookups, onClose }) {
  const [outcome, setOutcome] = useState('Case Opened');
  const [reason, setReason] = useState('');
  const [dup, setDup] = useState('');
  const [secs, setSecs] = useState([]);
  const [narr, setNarr] = useState(incident.complaint_summary || '');
  const [delayReason, setDelayReason] = useState('');
  const [aiBusy, setAiBusy] = useState(false);
  const [aiRes, setAiRes] = useState(null);
  const [aiErr, setAiErr] = useState('');
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const opening = outcome === 'Case Opened';
  const picked = lookups.sections.filter(s => secs.includes(s.section_id));
  const cognizable = picked.some(s => s.is_cognizable);

  async function suggestSections() {
    setAiErr('');
    setAiBusy(true);
    try {
      const sampleText = (narr || '').trim() || `${incident.category_name || ''} at ${incident.address || ''}`.trim();
      const res = await api('/ai/suggest-sections', {
        method: 'POST',
        body: { text: sampleText, category_name: incident.category_name }
      });
      setAiRes(res);
    } catch (ex) {
      setAiErr(ex.message);
    } finally {
      setAiBusy(false);
    }
  }

  const toggleSec = id => setSecs(prev => prev.includes(id) ? prev.filter(x => x !== id) : [...prev, id]);

  async function go(e) {
    e.preventDefault(); setErr('');
    if (opening && !cognizable) {
      setErr('Select at least one cognizable legal section (CrPC Second Schedule) before registering an FIR under s.154.');
      return;
    }
    setBusy(true);
    try {
      await api('/incidents/' + incident.incident_id + '/review', { method: 'POST', body: {
        outcome, reason, duplicate_of: dup, section_ids: opening ? secs : null, narrative: opening ? narr : null,
        delay_reason: opening ? (delayReason || null) : null, station_id: incident.station_id
      } });
      onClose(true);
    } catch (ex) { setErr(ex.message); setBusy(false); }
  }

  return (
    <div className="scrim" onMouseDown={e => e.target === e.currentTarget && onClose(false)}>
      <form className="modal" style={{ width: 'min(680px,100%)' }} onSubmit={go}>
        <h3 className="serif">SHO Review — Incident #{incident.incident_id}</h3>
        <div className="sub">{incident.category_name} at {incident.address} ({incident.station_name}). Reported {fmtDT(incident.reported_at)}</div>
        <label className="f">Decision<span className="ctl">
          <select value={outcome} onChange={e => setOutcome(e.target.value)}>
            <option>Case Opened</option>
            <option>Non-Cognizable (s.155)</option>
            <option>Duplicate</option>
            <option>No Investigation Required</option>
            <option>Invalid</option>
          </select></span></label>
        {opening ? (<>
          <label className="f">FIR Narrative<span className="ctl"><textarea placeholder="Describe crime facts (English or Roman-Urdu, e.g. snatched motorbike at gunpoint)..." value={narr} onChange={e => setNarr(e.target.value)} /></span></label>
          <div className="cv-ai-box">
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
              <div>
                <b style={{ color: '#112B4F', fontSize: 13.5 }}>Human-in-the-Loop Legal Section Assistant</b>
                <div className="small muted">Advisory only — SHO confirms legal classification.</div>
              </div>
              <button type="button" className="btn sm gold" disabled={aiBusy} onClick={suggestSections}>
                {aiBusy ? 'Analyzing...' : 'Suggest PPC Sections (AI Assist)'}
              </button>
            </div>
            {aiErr && <div className="err" style={{ marginTop: 8, marginBottom: 0 }}>{aiErr}</div>}
            {aiRes && (
              <div style={{ marginTop: 10 }}>
                <div className="small" style={{ color: '#8A5A00', fontWeight: 600, marginBottom: 6 }}>
                  {aiRes.disclaimer} ({aiRes.mode === 'hybrid-gemini-refined' ? 'Hybrid Gemini + Deterministic' : '100% Offline Deterministic Engine'})
                </div>
                {aiRes.suggestions?.length ? aiRes.suggestions.map(sg => {
                  const chosen = secs.includes(sg.section_id);
                  return (
                    <div key={sg.section_id} className="cv-ai-item">
                      <div style={{ flex: 1 }}>
                        <div>
                          <b>{sg.section_code}</b> — {sg.offence_title}{' '}
                          <Pill kind={sg.is_cognizable ? 'green' : 'amber'}>{sg.is_cognizable ? 'Cognizable' : 'Non-cognizable'}</Pill>{' '}
                          <Pill kind={sg.is_bailable ? 'green' : 'red'}>{sg.is_bailable ? 'Bailable' : 'Non-bailable'}</Pill>{' '}
                          <Pill kind="blue">{Math.round((sg.confidence || 0) * 100)}% match</Pill>
                        </div>
                        <div className="small muted" style={{ marginTop: 3 }}>
                          {sg.explanation}
                          {sg.matched_terms?.length > 0 && <> · Terms: <b>{sg.matched_terms.join(', ')}</b></>}
                        </div>
                      </div>
                      <button type="button" className={'btn sm ' + (chosen ? '' : 'ghost')} onClick={() => toggleSec(sg.section_id)}>
                        {chosen ? '✓ Selected' : '+ Apply'}
                      </button>
                    </div>
                  );
                }) : (
                  <div className="small muted">No keyword matches found in narrative. Try adding crime details (e.g. pistol, snatching, chori, qatal, abduction, cheque dishonour).</div>
                )}
              </div>
            )}
          </div>
          <label className="f">Delay Explanation (required if &gt;24h after complaint, optional otherwise)<span className="ctl"><input placeholder="State lawful reason if FIR registration was delayed beyond 24 hours..." value={delayReason} onChange={e => setDelayReason(e.target.value)} /></span></label>
          <label className="f">Sections of Law (FIR under CrPC s.154 — at least one cognizable section required)<span className="ctl">
            {lookups.sections.map(s => (
              <span className="check" key={s.section_id}>
                <input type="checkbox" checked={secs.includes(s.section_id)}
                  onChange={() => toggleSec(s.section_id)} />
                <span><b>{s.law} {s.section_no}</b> {s.offence_title} <Pill kind={s.is_cognizable ? 'green' : 'amber'}>{s.is_cognizable ? 'Cognizable' : 'Non-cognizable'}</Pill> <Pill kind={s.is_bailable ? 'green' : 'red'}>{s.is_bailable ? 'Bailable' : 'Non-bailable'}</Pill></span>
              </span>))}</span></label>
          {picked.length > 0 && <div className={cognizable ? 'ok' : 'err'}>{cognizable ? 'At least one cognizable offence: FIR can be registered under SHO authority.' : 'All chosen sections are non-cognizable: cannot register an FIR; use Non-Cognizable (s.155).'}</div>}
        </>) : (<>
          {outcome === 'Duplicate' && (
            <label className="f">Duplicate of incident<span className="ctl">
              <select required value={dup} onChange={e => setDup(e.target.value)}>
                <option value="">Choose the original...</option>
                {incidents.filter(i => i.incident_id !== incident.incident_id).slice(0, 50).map(i => <option key={i.incident_id} value={i.incident_id}>#{i.incident_id} {i.category_name}, {i.address}</option>)}
              </select></span></label>)}
          <label className="f">Reason *<span className="ctl"><textarea required value={reason} onChange={e => setReason(e.target.value)} /></span></label>
        </>)}
        {err && <div className="err">{err}</div>}
        <div className="foot">
          <button type="button" className="btn ghost" onClick={() => onClose(false)}>Cancel</button>
          <button className="btn" disabled={busy}>{busy ? 'Saving...' : opening ? 'Register FIR and Open Case' : 'Save Decision'}</button>
        </div>
      </form>
    </div>
  );
}

function EtagReceiptModal({ receipt, stationName, onClose }) {
  return (
    <div className="scrim" onMouseDown={e => e.target === e.currentTarget && onClose()}>
      <div className="modal cv-etag-receipt" style={{ width: 'min(520px,100%)' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', borderBottom: '2px solid #C8963E', paddingBottom: 10, marginBottom: 14 }}>
          <div>
            <div className="small muted" style={{ letterSpacing: '.08em', textTransform: 'uppercase' }}>Punjab Police · Lahore District</div>
            <h3 className="serif" style={{ margin: '2px 0 0' }}>Citizen Complaint E-Tag Receipt</h3>
          </div>
          <Pill kind="amber">Shown Once</Pill>
        </div>
        <div className="cv-etag-box">
          <div>
            <small>Complaint E-Tag</small>
            <strong style={{ fontSize: 22, letterSpacing: '.04em', color: '#112B4F' }}>{receipt.etag_code}</strong>
          </div>
          <div>
            <small>One-Time 6-Digit PIN</small>
            <strong style={{ fontSize: 22, letterSpacing: '.14em', color: '#8A5A00' }}>{receipt.etag_pin}</strong>
          </div>
        </div>
        <div className="kv" style={{ gridTemplateColumns: '1fr 1fr', marginTop: 14 }}>
          <div><small>Incident #</small><b>#{receipt.incident_id}</b></div>
          <div><small>Police Station</small><b>{stationName}</b></div>
          <div><small>Issued At</small><b>{fmtDT(receipt.etag_issued_at)}</b></div>
          <div><small>Public Tracker</small><b>#/track/{receipt.etag_code}</b></div>
        </div>
        <div className="note" style={{ marginTop: 14 }}>
          <b>Important:</b> Hand or print this receipt for the citizen. The 6-digit PIN is stored as a one-way salted SHA-256 hash and cannot be retrieved again. Citizens can track live progress at <b>Track Complaint Status via E-Tag</b> using this E-Tag and 6-digit receipt PIN.
        </div>
        <div className="foot" style={{ marginTop: 16 }}>
          <button type="button" className="btn ghost" onClick={() => window.print()}>Print Receipt</button>
          <button type="button" className="btn" onClick={onClose}>Done</button>
        </div>
      </div>
    </div>
  );
}

export default function Incidents({ user, perms }) {
  const s = useData('/incidents');
  const lk = useData('/lookups');
  const [st, setSt] = useState('');
  const [review, setReview] = useState(null);
  const [urgent, setUrgent] = useState(null);
  const [adding, setAdding] = useState(false);
  const [receipt, setReceipt] = useState(null);
  const [done, setDone] = useState('');
  if (!s.data || !lk.data) return <Loading state={s.error ? s : lk} />;

  const canReport = perms?.has('incident.report');
  const canUrgent = perms?.has('incident.forward_urgent');
  const canReview = perms?.has('incident.review');
  const canCases  = perms?.has('case.update_diary') || perms?.has('station.read') || perms?.has('subdivision.read') || perms?.has('district.read');

  const statuses = [...new Set(s.data.map(i => i.status_name))];
  const rows = s.data.filter(i => !st || i.status_name === st);

  return (
    <>
      {done && <div className="ok">{done}</div>}
      <Card title={`Complaints & Incidents (${rows.length})`} action={
        <div className="row-actions">
          {canReport && <button className="btn gold sm" onClick={() => setAdding(true)}>+ Report incident</button>}
          <select style={{ width: 220 }} value={st} onChange={e => setSt(e.target.value)}>
            <option value="">All statuses</option>{statuses.map(x => <option key={x}>{x}</option>)}
          </select>
        </div>}>
        <Table rows={rows} cols={[
          { h: '#', f: r => <span><b>{r.incident_id}</b> {r.is_urgent ? <Pill kind="red">URGENT</Pill> : ''}</span> },
          { h: 'E-Tag', f: r => r.etag_code ? <code style={{ fontSize: 12, color: '#112B4F', fontWeight: 600 }}>{r.etag_code}</code> : <span className="muted">—</span> },
          { h: 'Offence', k: 'category_name' },
          { h: 'Where', f: r => <span>{r.address}<div className="muted small">{r.area_name ? r.area_name + ' · ' : ''}{r.station_name}</div></span> },
          { h: 'Complainant', f: r => r.complainant || <span className="muted">Anonymous</span> },
          { h: 'Reported', f: r => fmtDT(r.reported_at) },
          { h: 'FIR / Daily Reg', f: r => r.fir_label && r.fir_label !== '/' ? <b>FIR {r.fir_label}</b> : (r.daily_register_no || '') },
          { h: 'Case', f: r => (r.case_id && canCases) ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : (r.case_id ? `Case ${r.case_id}` : '') },
          { h: 'Status', f: r => <Pill>{r.status_name}</Pill> },
          { h: '', f: r => (
            <div className="row-actions">
              {canUrgent && r.incident_status_id <= 2 && !r.is_urgent && <button className="btn sm gold" onClick={() => setUrgent(r)}>Forward Urgent</button>}
              {canReview && r.incident_status_id <= 2 && <button className="btn sm" onClick={() => setReview(r)}>SHO Review</button>}
            </div>
          ) }
        ]} />
      </Card>
      {adding && <ReportIncidentModal user={user} lookups={lk.data}
        onClose={(ok, res) => {
          setAdding(false);
          if (ok) {
            const id = typeof res === 'object' ? res.incident_id : res;
            setDone(`Incident #${id} reported and queued for SHO review.${res?.etag_code ? ` E-Tag ${res.etag_code} issued.` : ''}`);
            if (res && res.etag_code && res.etag_pin) setReceipt(res);
            s.reload();
          }
        }} />}
      {receipt && <EtagReceiptModal receipt={receipt} stationName={user.station_name} onClose={() => setReceipt(null)} />}
      {urgent && <FormModal title={`Forward Urgent to SHO — Incident #${urgent.incident_id}`} sub={`${urgent.category_name} at ${urgent.address}`} submit="Flag Urgent & Notify SHO"
        fields={[{ name: 'note', label: 'Urgency Note for SHO *', type: 'textarea', required: true }]}
        onSubmit={v => api('/incidents/' + urgent.incident_id + '/urgent', { method: 'POST', body: v })}
        onClose={ok => { setUrgent(null); if (ok) { setDone(`Incident #${urgent.incident_id} flagged urgent for the SHO.`); s.reload(); } }} />}
      {review && <ReviewModal incident={review} incidents={s.data} lookups={lk.data}
        onClose={ok => { setReview(null); if (ok) { setDone('Decision saved for incident #' + review.incident_id + '.'); s.reload(); } }} />}
    </>
  );
}
