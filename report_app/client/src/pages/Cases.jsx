import { useState } from 'react';
import { Card, Table, Pill, useData, Loading, fmtDate } from '../ui';

export default function Cases({ user }) {
  const [mine, setMine] = useState(user && user.role_id === 3);
  const s = useData('/cases' + (mine ? '?mine=1' : ''));
  const [st, setSt] = useState('');
  if (!s.data) return <Loading state={s} />;
  const statuses = [...new Set(s.data.map(c => c.status_name))];
  const rows = s.data.filter(c => !st || c.status_name === st);
  return (
    <Card title={`Cases (${rows.length})`} action={
      <div className="row-actions">
        {user && user.role_id === 3 && (
          <label className="small" style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <input type="checkbox" checked={mine} onChange={e => setMine(e.target.checked)} /> My assigned cases only
          </label>
        )}
        <select style={{ width: 220 }} value={st} onChange={e => setSt(e.target.value)}>
          <option value="">All statuses</option>{statuses.map(x => <option key={x}>{x}</option>)}
        </select>
      </div>}>
      <Table rows={rows} onRow={r => { window.location.hash = '#/case/' + r.case_id; }} cols={[
        { h: 'Case', f: r => <b>Case {r.case_id}</b> },
        { h: 'FIR', k: 'fir_label' },
        { h: 'Offence', k: 'category_name' },
        { h: 'Priority', f: r => <Pill kind={r.priority === 'Critical' ? 'red' : r.priority === 'High' ? 'amber' : 'green'}>{r.priority}</Pill> },
        { h: 'Station', k: 'station_name' },
        { h: 'SHO', k: 'sho_name' },
        { h: 'Primary IO', f: r => r.primary_officer || <span className="muted">Unassigned</span> },
        { h: 'Opened', f: r => fmtDate(r.opened_at) },
        { h: 'Status', f: r => <Pill>{r.status_name}</Pill> }
      ]} />
    </Card>
  );
}
