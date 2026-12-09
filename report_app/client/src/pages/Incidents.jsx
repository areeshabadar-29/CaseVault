import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, useData, Loading, fmtDT } from '../ui';

function ComplaintModal({ user, lookups, onClose }) {
  const [cat, setCat] = useState(lookups.categories[0]?.category_id || '');
  const [loc, setLoc] = useState(lookups.locations.find(l => l.station_id === user.station_id)?.location_id || lookups.locations[0]?.location_id || '');
  const [occ, setOcc] = useState(new Date(Date.now() - 3600000).toISOString().slice(0, 16));
  const [secs, setSecs] = useState([]);
  const [summary, setSummary] = useState('');
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  const picked = lookups.sections.filter(s => secs.includes(s.section_id));
  const cognizable = picked.some(s => s.is_cognizable);

  async function go(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try {
      await api('/incidents', { method: 'POST', body: {
        category_id: cat, location_id: loc, station_id: user.station_id,
        occurred_at: occ, complaint_summary: summary, section_ids: secs
      } });
      onClose(true);
    } catch (ex) { setErr(ex.message); setBusy(false); }
  }

  return (
    <div className="scrim" onMouseDown={e => e.target === e.currentTarget && onClose(false)}>
      <form className="modal" style={{ width: 'min(680px,100%)' }} onSubmit={go}>
        <h3 className="serif">Record New Complaint (Muharrir / Duty Officer)</h3>
        <div className="sub">Station: {user.station_name}. Cognizable classification is derived strictly from the legal sections, never from the complaint title.</div>
        <label className="f">Crime Category<span className="ctl">
          <select value={cat} onChange={e => setCat(e.target.value)} required>
            {lookups.categories.map(c => <option key={c.category_id} value={c.category_id}>{c.category_name}{c.is_serious ? ' (Serious)' : ''}</option>)}
          </select></span></label>
        <label className="f">Location<span className="ctl">
          <select value={loc} onChange={e => setLoc(e.target.value)} required>
            {lookups.locations.map(l => <option key={l.location_id} value={l.location_id}>{l.area_name} — {l.address} ({l.station_name})</option>)}
          </select></span></label>
        <label className="f">Occurrence Time<span className="ctl">
          <input type="datetime-local" value={occ} onChange={e => setOcc(e.target.value)} required /></span></label>
        <label className="f">Applicable Legal Sections<span className="ctl">
          {lookups.sections.map(s => (
            <span className="check" key={s.section_id}>
              <input type="checkbox" checked={secs.includes(s.section_id)}
                onChange={e => setSecs(e.target.checked ? [...secs, s.section_id] : secs.filter(x => x !== s.section_id))} />
              <span><b>{s.law} {s.section_no}</b> {s.offence_title} <Pill kind={s.is_cognizable ? 'green' : 'amber'}>{s.is_cognizable ? 'Cognizable' : 'Non-cognizable'}</Pill></span>
            </span>))}</span></label>
        {picked.length > 0 && (
          <div className={cognizable ? 'ok' : 'err'}>
            {cognizable ? 'Cognizable offence (s.154): ready for SHO FIR registration.' : 'Non-cognizable only: will go to Daily Register (s.155) and Magistrate referral.'}
          </div>
        )}
        <label className="f">Complaint Summary *<span className="ctl"><textarea required value={summary} onChange={e => setSummary(e.target.value)} /></span></label>
        {err && <div className="err">{err}</div>}
        <div className="foot">
          <button type="button" className="btn ghost" onClick={() => onClose(false)}>Cancel</button>
          <button className="btn" disabled={busy}>{busy ? 'Recording...' : 'Record Complaint'}</button>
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
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const opening = outcome === 'Case Opened';
  const picked = lookups.sections.filter(s => secs.includes(s.section_id));
  const cognizable = picked.some(s => s.is_cognizable);

  async function go(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try {
      await api('/incidents/' + incident.incident_id + '/review', { method: 'POST', body: {
        outcome, reason, duplicate_of: dup, section_ids: opening ? secs : null, narrative: opening ? narr : null, station_id: incident.station_id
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
          <label className="f">Sections of Law (FIR under CrPC s.154)<span className="ctl">
            {lookups.sections.map(s => (
              <span className="check" key={s.section_id}>
                <input type="checkbox" checked={secs.includes(s.section_id)}
                  onChange={e => setSecs(e.target.checked ? [...secs, s.section_id] : secs.filter(x => x !== s.section_id))} />
                <span><b>{s.law} {s.section_no}</b> {s.offence_title} <Pill kind={s.is_cognizable ? 'green' : 'amber'}>{s.is_cognizable ? 'Cognizable' : 'Non-cognizable'}</Pill> <Pill kind={s.is_bailable ? 'green' : 'red'}>{s.is_bailable ? 'Bailable' : 'Non-bailable'}</Pill></span>
              </span>))}</span></label>
          {picked.length > 0 && <div className={cognizable ? 'ok' : 'err'}>{cognizable ? 'At least one cognizable offence: FIR can be registered under SHO authority.' : 'All chosen sections are non-cognizable: cannot register an FIR; use Non-Cognizable (s.155).'}</div>}
          <label className="f">FIR Narrative<span className="ctl"><textarea value={narr} onChange={e => setNarr(e.target.value)} /></span></label>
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

export default function Incidents({ user }) {
  const s = useData('/incidents');
  const lk = useData('/lookups');
  const [st, setSt] = useState('');
  const [review, setReview] = useState(null);
  const [adding, setAdding] = useState(false);
  const [done, setDone] = useState('');
  if (!s.data || !lk.data) return <Loading state={s.error ? s : lk} />;

  const canReport  = [6, 2, 7, 8, 9].includes(user.role_id);
  const canCommand = [2, 7, 8, 9].includes(user.role_id);

  const statuses = [...new Set(s.data.map(i => i.status_name))];
  const rows = s.data.filter(i => !st || i.status_name === st);

  return (
    <>
      {done && <div className="ok">{done}</div>}
      <Card title={`Complaints & Incidents (${rows.length})`} action={
        <div className="row-actions">
          {canReport && <button className="btn sm" onClick={() => setAdding(true)}>Record Complaint</button>}
          <select style={{ width: 220 }} value={st} onChange={e => setSt(e.target.value)}>
            <option value="">All statuses</option>{statuses.map(x => <option key={x}>{x}</option>)}
          </select>
        </div>}>
        <Table rows={rows} cols={[
          { h: '#', f: r => <b>{r.incident_id}</b> },
          { h: 'Offence', k: 'category_name' },
          { h: 'Where', f: r => <span>{r.address}<div className="muted small">{r.station_name}</div></span> },
          { h: 'Complainant', k: 'complainant' },
          { h: 'Reported', f: r => fmtDT(r.reported_at) },
          { h: 'FIR / Daily Reg', f: r => r.fir_label && r.fir_label !== '/' ? <b>FIR {r.fir_label}</b> : (r.daily_register_no || '') },
          { h: 'Case', f: r => r.case_id ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : '' },
          { h: 'Status', f: r => <Pill>{r.status_name}</Pill> },
          { h: '', f: r => canCommand && r.incident_status_id <= 2 ? <button className="btn sm" onClick={() => setReview(r)}>SHO Review</button> : '' }
        ]} />
      </Card>
      {adding && <ComplaintModal user={user} lookups={lk.data}
        onClose={ok => { setAdding(false); if (ok) { setDone('Complaint recorded.'); s.reload(); } }} />}
      {review && <ReviewModal incident={review} incidents={s.data} lookups={lk.data}
        onClose={ok => { setReview(null); if (ok) { setDone('Decision saved for incident #' + review.incident_id + '.'); s.reload(); } }} />}
    </>
  );
}
