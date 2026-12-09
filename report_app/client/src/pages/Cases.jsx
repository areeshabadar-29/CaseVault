import { useState } from 'react';
import { Card, Table, Pill, useData, Loading, fmtDate } from '../ui';

export default function Cases() {
  const s = useData('/cases');
  const [st, setSt] = useState('');
  if (!s.data) return <Loading state={s} />;
  const statuses = [...new Set(s.data.map(c => c.status_name))];
  const rows = s.data.filter(c => !st || c.status_name === st);
  return (
    <Card title="Cases" action={
      <select style={{ width: 200 }} value={st} onChange={e => setSt(e.target.value)}>
        <option value="">All statuses</option>{statuses.map(x => <option key={x}>{x}</option>)}
      </select>}>
      <Table rows={rows} onRow={r => { window.location.hash = '#/case/' + r.case_id; }} cols={[
        { h: 'Case', f: r => <b>Case {r.case_id}</b> }, { h: 'FIR', k: 'fir_label' }, { h: 'Offence', k: 'category_name' },
        { h: 'Station', k: 'station_name' }, { h: 'Primary officer', f: r => r.primary_officer || <span className="muted">None</span> },
        { h: 'Opened', f: r => fmtDate(r.opened_at) }, { h: 'Status', f: r => <Pill>{r.status_name}</Pill> }]} />
    </Card>
  );
}
