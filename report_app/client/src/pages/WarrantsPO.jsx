import { useEffect, useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, useData, Loading, fmtDate, today } from '../ui';

const box = { background: '#FDECEC', border: '2px solid #B42318', color: '#7A1010', borderRadius: 8, padding: '12px 14px', margin: '0 0 14px' };

export function PoAlert({ alerts }) {
  if (!alerts || !alerts.length) return null;
  return (
    <div style={box} role="alert">
      <div style={{ fontWeight: 800, fontSize: 16 }}>ACTIVE PROCLAIMED OFFENDER (CrPC s.87)</div>
      {alerts.map(a => (
        <div key={a.po_id} className="small" style={{ marginTop: 6 }}>
          <b>{a.full_name}</b> · CNIC {a.national_id} · FIR {a.fir_label || '-'} (Case {a.case_id}, {a.station_name || 'station n/a'})<br />
          Court: {a.court_name} · Proclaimed {fmtDate(a.proclamation_date)}. Do not release; inform the SHO / IO of the case.
        </div>
      ))}
    </div>
  );
}

export function CasePoBanner({ caseId }) {
  const [alerts, setAlerts] = useState([]);
  useEffect(() => { api('/cases/' + caseId + '/watchlist').then(setAlerts).catch(() => setAlerts([])); }, [caseId]);
  return <PoAlert alerts={alerts} />;
}

export function CnicCheck() {
  const [cnic, setCnic] = useState('');
  const [res, setRes] = useState(null);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const digits = cnic.replace(/\D/g, '');
  async function check(e) {
    e.preventDefault(); setErr(''); setRes(null); setBusy(true);
    try { setRes(await api('/watchlist/check?cnic=' + encodeURIComponent(cnic))); }
    catch (ex) { setErr(ex.message); }
    finally { setBusy(false); }
  }
  return (
    <Card title="CNIC Watch-List Check (Proclaimed Offenders)">
      <form onSubmit={check} style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
        <input value={cnic} onChange={e => setCnic(e.target.value)} placeholder="35202-1000004-5" inputMode="numeric" style={{ flex: '1 1 220px' }} />
        <button className="btn gold" disabled={busy || digits.length !== 13}>{busy ? 'Checking...' : 'Check CNIC'}</button>
      </form>
      {err && <div className="err" style={{ marginTop: 8 }}>{err}</div>}
      {res && (res.listed
        ? <div style={{ marginTop: 10 }}><PoAlert alerts={res.alerts} /></div>
        : <div className="ok" style={{ marginTop: 10 }}>No Active proclaimed-offender record for {res.cnic}.</div>)}
      <p className="note" style={{ marginBottom: 0 }}>Read-only check against records entered by authorised officers. A clear result is not a certificate of good character.</p>
    </Card>
  );
}

export default function WarrantsPO({ user, perms }) {
  const canView = perms.has('warrant.view');
  const w = useData(canView ? '/warrants' : null);
  const po = useData(canView ? '/proclaimed-offenders' : null);
  const lk = useData(canView ? '/lookups' : null);
  const [modal, setModal] = useState(null);
  const [msg, setMsg] = useState('');
  if (!canView) return <CnicCheck />;
  if (!w.data || !po.data || !lk.data) return <Loading state={w.error ? w : po.error ? po : lk} />;
  const L = lk.data;
  const canRec = perms.has('warrant.record'), canPo = perms.has('po.record');
  const done = (ok, text) => { setModal(null); if (ok) { setMsg(text); w.reload(); po.reload(); } };
  const opt = (list, v, l) => (list || []).map(x => ({ value: x[v], label: l(x) }));
  const stOpt = a => a.map(x => ({ value: x, label: x }));

  return (
    <>
      {msg && <div className="ok">{msg}</div>}
      <CnicCheck />
      <Card title={`Arrest Warrants (${w.data.length})`} action={canRec && <button className="btn gold sm" onClick={() => setModal({ k: 'warrant' })}>+ Record Warrant</button>}>
        <p className="note" style={{ marginTop: 0 }}>Warrants are issued by courts; police only record them. Records are never deleted, only their status changes.</p>
        <Table rows={w.data} empty="No warrants recorded in your scope." cols={[
          { h: '#', k: 'warrant_id' },
          { h: 'Accused', f: r => <span><b>{r.full_name}</b><div className="muted small">{r.national_id || 'No CNIC'}</div></span> },
          { h: 'Case / FIR', f: r => <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}{r.fir_label ? ' · FIR ' + r.fir_label : ''}</a> },
          { h: 'Court', k: 'court_name' },
          { h: 'Type', f: r => <Pill kind={r.warrant_type === 'Non-Bailable' ? 'red' : 'amber'}>{r.warrant_type}</Pill> },
          { h: 'Issued', f: r => fmtDate(r.issued_on) },
          { h: 'Status', f: r => <Pill kind={r.status === 'Active' ? 'red' : 'green'}>{r.status}</Pill> },
          { h: '', f: r => r.status === 'Active' ? (
            <div className="row-actions">
              {canRec && <button className="btn sm" onClick={() => setModal({ k: 'wstatus', row: r })}>Update</button>}
              {canPo && r.warrant_type === 'Non-Bailable' && !r.has_active_po && <button className="btn sm gold" onClick={() => setModal({ k: 'po', row: r })}>Record PO</button>}
            </div>) : '' }
        ]} />
      </Card>
      <Card title={`Proclaimed Offenders (Ishtihari) (${po.data.length})`}>
        <Table rows={po.data} empty="No proclaimed offenders in your scope." cols={[
          { h: '#', k: 'po_id' },
          { h: 'Name', f: r => <span><b>{r.full_name}</b><div className="muted small">{r.national_id || 'No CNIC'}</div></span> },
          { h: 'Case / FIR', f: r => <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}{r.fir_label ? ' · FIR ' + r.fir_label : ''}</a> },
          { h: 'Court', k: 'court_name' },
          { h: 'Proclaimed', f: r => fmtDate(r.proclamation_date) },
          { h: 'Status', f: r => <Pill kind={r.po_status === 'Active PO' ? 'red' : 'green'}>{r.po_status}</Pill> },
          { h: 's.88 Note', k: 'section_88_note', cls: 'small' },
          { h: '', f: r => (canPo && r.po_status === 'Active PO') ? <button className="btn sm" onClick={() => setModal({ k: 'postatus', row: r })}>Update</button> : '' }
        ]} />
      </Card>

      {modal?.k === 'warrant' && (
        <FormModal title="Record Arrest Warrant" sub="Enter a warrant already issued by a court." submit="Save Warrant"
          initial={{ warrant_type: 'Non-Bailable', issued_on: today() }}
          fields={[
            { name: 'participant_id', label: 'Suspect', type: 'select', required: true, options: opt(L.suspects, 'participant_id', s => `${s.full_name} (Case ${s.case_id})`) },
            { name: 'court_id', label: 'Issuing Court', type: 'select', required: true, options: opt(L.courts, 'court_id', c => c.court_name) },
            { name: 'warrant_type', label: 'Warrant Type', type: 'select', required: true, options: stOpt(['Bailable', 'Non-Bailable']) },
            { name: 'issued_on', label: 'Issued On', type: 'date', required: true },
            { name: 'note', label: 'Note', type: 'textarea' }
          ]}
          onSubmit={v => {
            const s = (L.suspects || []).find(x => String(x.participant_id) === String(v.participant_id));
            return api('/cases/' + (s ? s.case_id : 0) + '/warrants', { method: 'POST', body: v });
          }}
          onClose={ok => done(ok, 'Warrant recorded.')} />
      )}
      {modal?.k === 'wstatus' && (
        <FormModal title={`Update Warrant #${modal.row.warrant_id}`} sub={`${modal.row.full_name}: record what happened (court order or arrest).`} submit="Save"
          fields={[
            { name: 'new_status', label: 'New Status', type: 'select', required: true, options: stOpt(['Executed', 'Recalled', 'Expired']) },
            { name: 'note', label: 'Note / Order Reference', type: 'textarea' }
          ]}
          onSubmit={v => api('/warrants/' + modal.row.warrant_id + '/status', { method: 'POST', body: v })}
          onClose={ok => done(ok, 'Warrant status updated.')} />
      )}
      {modal?.k === 'po' && (
        <FormModal title={`Record Proclaimed Offender: ${modal.row.full_name}`} sub="CrPC s.87 proclamation ordered by the court after a Non-Bailable warrant." submit="Save PO Record"
          initial={{ proclamation_date: today() }}
          fields={[
            { name: 'proclamation_date', label: 'Proclamation Date', type: 'date', required: true },
            { name: 'section_88_note', label: 'Attachment of Property (s.88) Note', type: 'textarea' }
          ]}
          onSubmit={v => api('/cases/' + modal.row.case_id + '/proclaimed-offenders', { method: 'POST', body: { ...v, participant_id: modal.row.participant_id } })}
          onClose={ok => done(ok, 'Proclaimed offender recorded.')} />
      )}
      {modal?.k === 'postatus' && (
        <FormModal title={`Update PO #${modal.row.po_id}: ${modal.row.full_name}`} sub="Record the outcome." submit="Save"
          fields={[{ name: 'new_status', label: 'New Status', type: 'select', required: true, options: stOpt(['Arrested', 'Surrendered', 'Cancelled']) }]}
          onSubmit={v => api('/proclaimed-offenders/' + modal.row.po_id + '/status', { method: 'POST', body: v })}
          onClose={ok => done(ok, 'PO status updated.')} />
      )}
    </>
  );
}