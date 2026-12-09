import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, useData, Loading, fmtDT } from '../ui';

function ReviewModal({ incident, incidents, lookups, onClose }) {
  const [outcome, setOutcome] = useState('Case Opened');
  const [reason, setReason] = useState('');
  const [dup, setDup] = useState('');
  const [secs, setSecs] = useState([]);
  const [narr, setNarr] = useState('');
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const opening = outcome === 'Case Opened';
  const picked = lookups.sections.filter(s => secs.includes(s.section_id));
  const cognizable = picked.some(s => s.is_cognizable);
  async function go(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try {
      await api('/incidents/' + incident.incident_id + '/review', { method: 'POST', body: {
        outcome, reason, duplicate_of: dup, section_ids: opening ? secs : null, narrative: opening ? narr : null, station_id: incident.station_id } });
      onClose(true);
    } catch (ex) { setErr(ex.message); setBusy(false); }
  }
  return (
    <div className="scrim" onMouseDown={e => e.target === e.currentTarget && onClose(false)}>
      <form className="modal" style={{ width: 'min(680px,100%)' }} onSubmit={go}>
        <h3 className="serif">Review incident #{incident.incident_id}</h3>
        <div className="sub">{incident.category_name} at {incident.address} ({incident.station_name}). Reported {fmtDT(incident.reported_at)}</div>
        <label className="f">Decision<span className="ctl">
          <select value={outcome} onChange={e => setOutcome(e.target.value)}>
            <option>Case Opened</option><option>Duplicate</option><option>No Investigation Required</option><option>Invalid</option>
          </select></span></label>
        {opening ? (<>
          <label className="f">Sections of law (FIR)<span className="ctl">
            {lookups.sections.map(s => (
              <span className="check" key={s.section_id}>
                <input type="checkbox" checked={secs.includes(s.section_id)}
                  onChange={e => setSecs(e.target.checked ? [...secs, s.section_id] : secs.filter(x => x !== s.section_id))} />
                <span><b>{s.law} {s.section_no}</b> {s.offence_title} <Pill kind={s.is_cognizable ? 'green' : 'amber'}>{s.is_cognizable ? 'Cognizable' : 'Non-cognizable'}</Pill> <Pill kind={s.is_bailable ? 'green' : 'red'}>{s.is_bailable ? 'Bailable' : 'Non-bailable'}</Pill></span>
              </span>))}</span></label>
          {picked.length > 0 && <div className={cognizable ? 'ok' : 'err'}>{cognizable ? 'At least one cognizable offence: the FIR can be registered.' : 'All chosen sections are non-cognizable: an FIR cannot be registered.'}</div>}
          <label className="f">Narrative (what the complainant states)<span className="ctl"><textarea value={narr} onChange={e => setNarr(e.target.value)} /></span></label>
        </>) : (<>
          {outcome === 'Duplicate' && (
            <label className="f">Duplicate of incident<span className="ctl">
              <select required value={dup} onChange={e => setDup(e.target.value)}>
                <option value="">Choose the original...</option>
                {incidents.filter(i => i.incident_id !== incident.incident_id).map(i => <option key={i.incident_id} value={i.incident_id}>#{i.incident_id} {i.category_name}, {i.address}</option>)}
              </select></span></label>)}
          <label className="f">Reason *<span className="ctl"><textarea required value={reason} onChange={e => setReason(e.target.value)} /></span></label>
        </>)}
        {err && <div className="err">{err}</div>}
        <div className="foot">
          <button type="button" className="btn ghost" onClick={() => onClose(false)}>Cancel</button>
          <button className="btn" disabled={busy}>{busy ? 'Saving...' : opening ? 'Register FIR and open case' : 'Save decision'}</button>
        </div>
      </form>
    </div>
  );
}

export default function Incidents({ writer }) {
  const s = useData('/incidents');
  const lk = useData('/lookups');
  const [st, setSt] = useState('');
  const [review, setReview] = useState(null);
  const [done, setDone] = useState('');
  if (!s.data || !lk.data) return <Loading state={s.error ? s : lk} />;
  const statuses = [...new Set(s.data.map(i => i.status_name))];
  const rows = s.data.filter(i => !st || i.status_name === st);
  return (
    <>
      {done && <div className="ok">{done}</div>}
      <Card title="Incidents" action={
        <select style={{ width: 220 }} value={st} onChange={e => setSt(e.target.value)}>
          <option value="">All statuses</option>{statuses.map(x => <option key={x}>{x}</option>)}
        </select>}>
        <Table rows={rows} cols={[
          { h: '#', f: r => <b>{r.incident_id}</b> }, { h: 'Offence', k: 'category_name' }, { h: 'Where', f: r => <span>{r.address}<div className="muted small">{r.station_name}</div></span> },
          { h: 'Complainant', k: 'complainant' }, { h: 'Reported', f: r => fmtDT(r.reported_at) },
          { h: 'FIR', f: r => r.fir_label && r.fir_label !== '/' ? r.fir_label : '' },
          { h: 'Case', f: r => r.case_id ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : '' },
          { h: 'Status', f: r => <Pill>{r.status_name}</Pill> },
          { h: '', f: r => writer && r.incident_status_id <= 2 ? <button className="btn sm" onClick={() => setReview(r)}>Review</button> : '' }]} />
      </Card>
      {review && <ReviewModal incident={review} incidents={s.data} lookups={lk.data}
        onClose={ok => { setReview(null); if (ok) { setDone('Decision saved for incident #' + review.incident_id + '.'); s.reload(); } }} />}
    </>
  );
}
