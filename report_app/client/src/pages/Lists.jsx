import { useState } from 'react';
import { Card, Table, Pill, useData, Loading, fmtDate, fmtDT } from '../ui';

const caseLink = r => r.case_id ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : '';

function List({ path, title, note, cols }) {
  const s = useData(path);
  if (!s.data) return <Loading state={s} />;
  return <Card title={title}>{note && <p className="muted small" style={{ marginTop: 0 }}>{note}</p>}<Table rows={s.data} cols={cols} /></Card>;
}

export const Register = () => <List path="/register" title="Daily register (CrPC s.155)"
  note="Reports that are not opened as a case are entered here, with the reason."
  cols={[{ h: 'Entry', f: r => <b>{r.entry_no}/{r.entry_year}</b> }, { h: 'Incident', k: 'incident_id' }, { h: 'Station', k: 'station_name' }, { h: 'Category', k: 'category_name' },
    { h: 'Reported', f: r => fmtDT(r.reported_at) }, { h: 'Entered', f: r => fmtDT(r.entered_at) }, { h: 'Reason', k: 'reason' }]} />;

export const Summons = () => <List path="/summons" title="All summons"
  cols={[{ h: '#', k: 'summons_id' }, { h: 'Person', f: r => <span><b>{r.full_name}</b> <span className="muted small">({r.role_in_case})</span></span> }, { h: 'Case', f: caseLink },
    { h: 'Issued', f: r => fmtDate(r.issued_on) }, { h: 'Appear by', f: r => fmtDate(r.appear_by) }, { h: 'Times called', f: r => r.times_called + '×' },
    { h: 'Issued by', k: 'issued_by_name' }, { h: 'Result', f: r => <Pill>{r.status}</Pill> }]} />;

export const Custody = () => <List path="/custody" title="Custody (24 hours, then magistrate remand)"
  note="Police custody is limited to 24 hours. Only a magistrate can extend it by remand (up to 15 days in total). Overdue custody is flagged, not hidden."
  cols={[{ h: 'Person', f: r => <b>{r.full_name}</b> }, { h: 'Case', f: caseLink }, { h: 'Station', k: 'station_name' }, { h: 'Arrested', f: r => fmtDT(r.arrested_at) },
    { h: 'Deadline', f: r => fmtDT(r.current_deadline) }, { h: 'Remand days', k: 'remand_days' }, { h: 'Held (h)', k: 'hours_held' },
    { h: 'State', f: r => <Pill>{r.deadline_state}</Pill> }, { h: 'Status', f: r => <Pill>{r.status}</Pill> }]} />;

export const Court = () => <List path="/court" title="Court calendar"
  cols={[{ h: 'Date', f: r => <b>{fmtDate(r.hearing_date)}</b> }, { h: 'Case', f: caseLink }, { h: 'Court', f: r => <span>{r.court_name}<div className="muted small">{r.court_type}</div></span> },
    { h: 'Purpose', k: 'purpose' }, { h: 'In', f: r => r.days_until == null ? '' : r.days_until + ' day(s)' }, { h: 'Status', f: r => <Pill>{r.status}</Pill> }, { h: 'Outcome', k: 'outcome_note', cls: 'small' }]} />;

export const Evidence = () => <List path="/evidence" title="Evidence"
  cols={[{ h: '#', k: 'evidence_id' }, { h: 'Case', f: caseLink }, { h: 'Item', k: 'description' }, { h: 'Collected', f: r => fmtDT(r.collected_at) },
    { h: 'Holder', k: 'holder' }, { h: 'Status', f: r => <Pill>{r.disposition_status}</Pill> }]} />;

export const Audit = () => <List path="/audit" title="Audit log (latest 300)"
  cols={[{ h: '#', k: 'log_id' }, { h: 'User', f: r => r.username || 'system' }, { h: 'Action', k: 'action' }, { h: 'Table', k: 'table_name' }, { h: 'Record', k: 'record_id' }, { h: 'When', f: r => fmtDT(r.logged_at) }]} />;

export function Officers() {
  const s = useData('/officers');
  const [q, setQ] = useState('');
  if (!s.data) return <Loading state={s} />;
  const rows = s.data.filter(o => !q || JSON.stringify(o).toLowerCase().includes(q.toLowerCase()));
  return (
    <Card title="Officers and ranks" action={<input style={{ width: 220 }} placeholder="Search..." value={q} onChange={e => setQ(e.target.value)} />}>
      <Table rows={rows} cols={[{ h: 'Name', f: r => <b>{r.full_name}</b> }, { h: 'Rank', k: 'rank_name' }, { h: 'Badge', k: 'badge_number' }, { h: 'Station', k: 'station_name' },
        { h: 'Reports to', k: 'reports_to' }, { h: 'Open cases', k: 'open_cases' }, { h: 'Duty', f: r => <Pill>{r.duty_status}</Pill> }]} />
    </Card>
  );
}
