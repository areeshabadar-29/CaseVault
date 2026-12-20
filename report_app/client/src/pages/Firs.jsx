import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, useData, Loading, fmtDT } from '../ui';
import PrintDocuments from '../PrintDocuments';

export default function Firs({ perms }) {
  const s = useData('/fir');
  const [q, setQ] = useState('');
  const [bookRow, setBookRow] = useState(null);
  const [printFirId, setPrintFirId] = useState(null);
  const [msg, setMsg] = useState('');
  if (!s.data) return <Loading state={s} />;

  const canBook = perms?.has('fir.record_register');
  const canPrintFir = perms?.has('fir.view') || perms?.has('station.read') || perms?.has('subdivision.read') || perms?.has('district.read');
  const canCases = perms?.has('case.update_diary') || perms?.has('station.read') || perms?.has('subdivision.read') || perms?.has('district.read');
  const rows = s.data.filter(r => !q || JSON.stringify(r).toLowerCase().includes(q.toLowerCase()));

  return (
    <>
      {msg && <div className="ok">{msg}</div>}
      <Card title="First Information Reports (CrPC s.154)" action={<input style={{ width: 240 }} placeholder="Search..." value={q} onChange={e => setQ(e.target.value)} />}>
        <p className="muted small" style={{ marginTop: 0 }}>An FIR is registered under the SHO's authority when a cognizable complaint is opened from the Complaints & Incidents page. Station Clerks (Moharrir) enter approved FIRs in the station FIR register book. FIRs are never deleted.</p>
        <Table rows={rows} cols={[
          { h: 'FIR no', f: r => <b>{r.fir_label}</b> },
          { h: 'Station', k: 'station_name' },
          { h: 'Offence', k: 'category_name' },
          { h: 'Sections', k: 'sections' },
          { h: 'Registered', f: r => fmtDT(r.registered_at) },
          { h: 'Register Book', f: r => r.register_book_no ? <Pill kind="green">{r.register_book_no}</Pill> : <Pill kind="amber">Pending Entry</Pill> },
          { h: 'Case', f: r => (r.case_id && canCases) ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : (r.case_id ? `Case ${r.case_id}` : '') },
          { h: 'Status', f: r => <Pill>{r.case_status}</Pill> },
          { h: '', f: r => (
            <div className="row-actions">
              {canPrintFir && <button className="btn sm ghost" onClick={() => setPrintFirId(r.fir_id)}>Print FIR</button>}
              {(canBook && !r.register_recorded_at) ? <button className="btn sm" onClick={() => setBookRow(r)}>Enter in Book</button> : ''}
            </div>
          ) }
        ]} />
      </Card>
      {printFirId && <PrintDocuments docType="fir" docId={printFirId} query="by=fir" onClose={() => setPrintFirId(null)} />}
      {bookRow && (
        <FormModal title={`Enter FIR ${bookRow.fir_label} in Register Book`} sub="Moharrir register book entry after SHO FIR authorization." submit="Save Entry"
          initial={{ register_book_no: `FIR-REG-${new Date().getFullYear()}-${String(bookRow.fir_id).padStart(3, '0')}` }}
          fields={[{ name: 'register_book_no', label: 'FIR Register Book No *', required: true }]}
          onSubmit={v => api('/fir/' + bookRow.fir_id + '/register-entry', { method: 'POST', body: v })}
          onClose={ok => { setBookRow(null); if (ok) { setMsg(`FIR ${bookRow.fir_label} entered in register book.`); s.reload(); } }} />
      )}
    </>
  );
}
