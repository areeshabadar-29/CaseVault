import { useState } from 'react';
import { Card, Table, Pill, useData, Loading, fmtDate } from '../ui';

export default function Cases({ perms }) {
  const fullRead = Boolean(perms && (perms.has('station.read') || perms.has('subdivision.read') || perms.has('district.read')));
  const isIO = Boolean(perms && perms.has('case.update_diary'));
  const canToggleMine = fullRead && isIO;

  const [mine, setMine] = useState(!fullRead);
  const s = useData('/cases' + (mine || !fullRead ? '?mine=1' : ''));
  const [st, setSt] = useState('');
  if (!s.data) return <Loading state={s} />;

  const statuses = [...new Set(s.data.map(c => c.status_name))];
  const rows = s.data.filter(c => !st || c.status_name === st);
  const heading = fullRead ? `Cases (${rows.length})` : `My Assigned Cases (${rows.length})`;

  return (
    <Card title={heading} action={
      <div className="row-actions">
        {canToggleMine && (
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
