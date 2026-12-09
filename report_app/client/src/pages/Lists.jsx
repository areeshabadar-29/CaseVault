import { useState } from 'react';
import { Card, Table, Pill, useData, Loading, fmtDate, fmtDT } from '../ui';

const caseLink = r => r.case_id ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : '';

function List({ path, title, note, cols }) {
  const s = useData(path);
  if (!s.data) return <Loading state={s} />;
  return <Card title={title}>{note && <p className="muted small" style={{ marginTop: 0 }}>{note}</p>}<Table rows={s.data} cols={cols} /></Card>;
}

export const Register = () => <List path="/register" title="Daily Register — Roznamcha (CrPC s.155)"
  note="Non-cognizable offences and reports not opened as FIRs are entered here and referred to the Magistrate."
  cols={[
    { h: 'Entry', f: r => <b>{r.daily_register_no || `${r.entry_no}/${r.entry_year}`}</b> },
    { h: 'Incident', k: 'incident_id' }, { h: 'Station', k: 'station_name' }, { h: 'Category', k: 'category_name' },
    { h: 'Reported', f: r => fmtDT(r.reported_at) },
    { h: 'Magistrate Referral', f: r => r.referred_to_magistrate ? <Pill kind="amber">{r.referred_court_name || 'Referred'}</Pill> : 'No' },
    { h: 'Reason', k: 'reason', cls: 'small' }
  ]} />;

export const Summons = () => <List path="/summons" title="All Summons"
  cols={[
    { h: '#', k: 'summons_id' }, { h: 'Person', f: r => <span><b>{r.full_name}</b> <span className="muted small">({r.role_in_case})</span></span> },
    { h: 'Case', f: caseLink }, { h: 'Station', k: 'station_name' },
    { h: 'Issued', f: r => fmtDate(r.issued_on) }, { h: 'Appear by', f: r => fmtDate(r.appear_by) },
    { h: 'Times called', f: r => r.times_called + '×' }, { h: 'Issued by', k: 'issued_by_name' },
    { h: 'Result', f: r => <Pill>{r.status}</Pill> }
  ]} />;

export const Custody = () => <List path="/custody" title="Custody & Remand (24h s.61 / 15-Day Limit s.167)"
  note="Police custody is limited to 24 hours. Only a Magistrate can grant physical remand (up to 15 days total). Overdue custody is flagged for the SHO and SDPO."
  cols={[
    { h: 'Person', f: r => <b>{r.full_name}</b> }, { h: 'Case', f: caseLink }, { h: 'Station', k: 'station_name' },
    { h: 'Arrested', f: r => fmtDT(r.arrested_at) }, { h: 'Deadline', f: r => fmtDT(r.current_deadline) },
    { h: 'Remand days', k: 'remand_days' }, { h: 'Held (h)', k: 'hours_held' },
    { h: 'State', f: r => <Pill>{r.deadline_state}</Pill> }, { h: 'Status', f: r => <Pill>{r.status}</Pill> }
  ]} />;

export const Bail = () => <List path="/bail" title="Court Bail Register"
  note="Bail status is separate from investigation status. Only court decisions are recorded here; the system never grants bail."
  cols={[
    { h: '#', k: 'bail_id' }, { h: 'Case', f: caseLink }, { h: 'FIR', k: 'fir_label' },
    { h: 'Accused', f: r => <b>{r.accused_name}</b> }, { h: 'Offence', k: 'category_name' },
    { h: 'Type', k: 'bail_type' }, { h: 'Court', k: 'court_name' },
    { h: 'Applied', f: r => fmtDate(r.application_date) },
    { h: 'Court Decision', f: r => <Pill kind={r.decision === 'Granted' ? 'green' : r.decision === 'Rejected' ? 'red' : 'amber'}>{r.decision}</Pill> },
    { h: 'Conditions', k: 'conditions_note', cls: 'small' }
  ]} />;

export const Flags = () => <List path="/flags" title="Advisory System Flags"
  note="The system flags delays, statutory limits, and caseload overload, always naming the responsible designation. It never acts or decides automatically."
  cols={[
    { h: 'Severity', f: r => <Pill kind={r.severity === 'Critical' ? 'red' : r.severity === 'High' ? 'amber' : 'green'}>{r.severity}</Pill> },
    { h: 'Flag', f: r => <b>{r.flag_type}</b> },
    { h: 'Action Designation', f: r => <Pill kind="amber">{r.action_designation}</Pill> },
    { h: 'Station', k: 'station_name' },
    { h: 'Sub-Division', k: 'sub_division_name' },
    { h: 'Case', f: caseLink },
    { h: 'Details', k: 'message', cls: 'small' },
    { h: 'Flagged', f: r => fmtDT(r.flagged_at) }
  ]} />;

export const Court = () => <List path="/court" title="Court Calendar"
  cols={[
    { h: 'Date', f: r => <b>{fmtDate(r.hearing_date)}</b> }, { h: 'Case', f: caseLink }, { h: 'Station', k: 'station_name' },
    { h: 'Court', f: r => <span>{r.court_name}<div className="muted small">{r.court_type}</div></span> },
    { h: 'Purpose', k: 'purpose' }, { h: 'In', f: r => r.days_until == null ? '' : r.days_until + ' day(s)' },
    { h: 'Status', f: r => <Pill>{r.status}</Pill> }, { h: 'Outcome', k: 'outcome_note', cls: 'small' }
  ]} />;

export const Evidence = () => <List path="/evidence" title="Evidence"
  cols={[
    { h: '#', k: 'evidence_id' }, { h: 'Case', f: caseLink }, { h: 'Station', k: 'station_name' },
    { h: 'Item', k: 'description' }, { h: 'Collected', f: r => fmtDT(r.collected_at) },
    { h: 'Holder', k: 'holder' }, { h: 'Status', f: r => <Pill>{r.disposition_status}</Pill> }
  ]} />;

export const Audit = () => <List path="/audit" title="Audit Log (Latest 300)"
  cols={[
    { h: '#', k: 'log_id' }, { h: 'User', f: r => r.username || 'system' }, { h: 'Action', k: 'action' },
    { h: 'Table', k: 'table_name' }, { h: 'Record', k: 'record_id' }, { h: 'When', f: r => fmtDT(r.logged_at) }
  ]} />;

export function Officers() {
  const s = useData('/officers');
  const [q, setQ] = useState('');
  if (!s.data) return <Loading state={s} />;
  const rows = s.data.filter(o => !q || JSON.stringify(o).toLowerCase().includes(q.toLowerCase()));
  return (
    <Card title={`Officers, Ranks & Designations (${rows.length})`} action={<input style={{ width: 220 }} placeholder="Search..." value={q} onChange={e => setQ(e.target.value)} />}>
      <Table rows={rows} cols={[
        { h: 'Name', f: r => <b>{r.full_name}</b> },
        { h: 'Rank', f: r => <span>{r.rank_name} <span className="muted small">({r.rank_code}{r.is_gazetted ? ' · Gazetted' : ''})</span></span> },
        { h: 'Designation', f: r => <Pill>{r.designation_name || '-'}</Pill> },
        { h: 'Branch', k: 'branch' },
        { h: 'Station', f: r => <span>{r.station_name}<div className="muted small">{r.sub_division_name}</div></span> },
        { h: 'Reports to', k: 'reports_to' },
        { h: 'Open cases', k: 'open_cases' },
        { h: 'Duty', f: r => <Pill>{r.duty_status}</Pill> }
      ]} />
    </Card>
  );
}
