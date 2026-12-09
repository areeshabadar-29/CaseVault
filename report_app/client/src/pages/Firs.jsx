import { useState } from 'react';
import { Card, Table, Pill, useData, Loading, fmtDT } from '../ui';

export default function Firs() {
  const s = useData('/fir');
  const [q, setQ] = useState('');
  if (!s.data) return <Loading state={s} />;
  const rows = s.data.filter(r => !q || JSON.stringify(r).toLowerCase().includes(q.toLowerCase()));
  return (
    <Card title="First Information Reports (CrPC s.154)" action={<input style={{ width: 240 }} placeholder="Search..." value={q} onChange={e => setQ(e.target.value)} />}>
      <p className="muted small" style={{ marginTop: 0 }}>An FIR is registered under the SHO's authority when a cognizable complaint is opened from the Complaints & Incidents page. FIRs are never deleted.</p>
      <Table rows={rows} cols={[
        { h: 'FIR no', f: r => <b>{r.fir_label}</b> }, { h: 'Station', k: 'station_name' }, { h: 'Offence', k: 'category_name' }, { h: 'Sections', k: 'sections' },
        { h: 'Registered', f: r => fmtDT(r.registered_at) }, { h: 'By', k: 'registered_by_name' },
        { h: 'Case', f: r => r.case_id ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : '' },
        { h: 'Status', f: r => <Pill>{r.case_status}</Pill> },
        { h: 'Delay reason', k: 'delay_reason', cls: 'small' }]} />
    </Card>
  );
}
