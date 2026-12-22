import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, Confirm, useData, Loading, fmtDate, fmtDT, today } from '../ui';
import PrintDocuments from '../PrintDocuments';

const caseLink = r => r.case_id ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : '';
const opts = (list, v, l) => (list || []).map(x => ({ value: x[v], label: typeof l === 'function' ? l(x) : x[l] }));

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

export function Summons({ perms }) {
  const s = useData('/summons');
  const [printId, setPrintId] = useState(null);
  if (!s.data) return <Loading state={s} />;
  const canPrint = Boolean(perms && ['summons.issue', 'summons.approve', 'station.read', 'subdivision.read', 'district.read'].some(c => perms.has(c)));
  return (
    <>
      <Card title="All Summons">
        <Table rows={s.data} cols={[
          { h: '#', k: 'summons_id' }, { h: 'Person', f: r => <span><b>{r.full_name}</b> <span className="muted small">({r.role_in_case})</span></span> },
          { h: 'Case', f: caseLink }, { h: 'Station', k: 'station_name' },
          { h: 'Issued', f: r => fmtDate(r.issued_on) }, { h: 'Appear by', f: r => fmtDate(r.appear_by) },
          { h: 'Times called', f: r => r.times_called + '×' }, { h: 'Issued by', k: 'issued_by_name' },
          { h: 'Result', f: r => <Pill>{r.status}</Pill> },
          ...(canPrint ? [{ h: '', f: r => <button className="btn sm ghost" onClick={() => setPrintId(r.summons_id)}>Print Summons</button> }] : [])
        ]} />
      </Card>
      {printId && <PrintDocuments docType="summons" docId={printId} onClose={() => setPrintId(null)} />}
    </>
  );
}

export function Custody({ perms }) {
  const s = useData('/custody');
  const [printId, setPrintId] = useState(null);
  if (!s.data) return <Loading state={s} />;
  const canPrint = Boolean(perms && ['custody.view_board', 'custody.supervise', 'arrest.record', 'station.read', 'subdivision.read', 'district.read'].some(c => perms.has(c)));
  return (
    <>
      <Card title="Custody & Remand (24h s.61 / 15-Day Limit s.167)">
        <p className="muted small" style={{ marginTop: 0 }}>
          Police custody is limited to 24 hours. Only a Magistrate can grant physical remand (up to 15 days total). Overdue custody is flagged for the SHO and SDPO.
        </p>
        <Table rows={s.data} cols={[
          { h: 'Person', f: r => <b>{r.full_name}</b> }, { h: 'Case', f: caseLink }, { h: 'Station', k: 'station_name' },
          { h: 'Arrested', f: r => fmtDT(r.arrested_at) }, { h: 'Deadline', f: r => fmtDT(r.current_deadline) },
          { h: 'Remand days', k: 'remand_days' }, { h: 'Held (h)', k: 'hours_held' },
          { h: 'State', f: r => <Pill>{r.deadline_state}</Pill> }, { h: 'Status', f: r => <Pill>{r.status}</Pill> },
          ...(canPrint ? [{ h: '', f: r => <button className="btn sm ghost" onClick={() => setPrintId(r.custody_id)}>Print Custody Sheet</button> }] : [])
        ]} />
      </Card>
      {printId && <PrintDocuments docType="custody" docId={printId} onClose={() => setPrintId(null)} />}
    </>
  );
}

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

export function Evidence({ user, perms }) {
  const s = useData('/evidence');
  const lk = useData('/lookups');
  const [modal, setModal] = useState(null);
  const [msg, setMsg] = useState('');
  if (!s.data || !lk.data) return <Loading state={s.error ? s : lk} />;

  const canDisp = Boolean(perms && (perms.has('evidence.custody') || perms.has('evidence.collect')));
  const canXfer = Boolean(perms && (perms.has('evidence.custody') || perms.has('evidence.collect') || perms.has('case.assign')));
  const canCases = Boolean(perms && (perms.has('case.update_diary') || perms.has('station.read') || perms.has('subdivision.read') || perms.has('district.read')));
  const done = (ok, text) => { setModal(null); if (ok) { setMsg(text); s.reload(); } };

  return (
    <>
      {msg && <div className="ok">{msg}</div>}
      <Card title={`Evidence & Chain of Custody (${s.data.length})`}>
        <Table rows={s.data} cols={[
          { h: '#', k: 'evidence_id' },
          { h: 'Case', f: r => canCases ? caseLink(r) : `Case ${r.case_id}` },
          { h: 'Station', k: 'station_name' },
          { h: 'Item', k: 'description' },
          { h: 'Collected', f: r => fmtDT(r.collected_at) },
          { h: 'Holder', k: 'holder' },
          { h: 'Status', f: r => <Pill>{r.disposition_status}</Pill> },
          { h: '', f: r => ['In Custody', 'In Lab'].includes(r.disposition_status) && (canXfer || canDisp) ? (
            <div className="row-actions">
              {canXfer && <button className="btn sm gold" onClick={() => setModal({ k: 'xfer', row: r })}>Transfer</button>}
              {canDisp && <button className="btn sm ghost" onClick={() => setModal({ k: 'disp', row: r })}>Disposition</button>}
            </div>
          ) : '' }
        ]} />
      </Card>
      {modal?.k === 'xfer' && (
        <FormModal title={`Transfer Evidence #${modal.row.evidence_id}`} sub={`${modal.row.description} (Current holder: ${modal.row.holder})`} submit="Record Handover"
          fields={[
            { name: 'to_officer_id', label: 'Receiving Active Officer *', type: 'select', required: true, options: opts(lk.data.officers.filter(o => o.duty_status === 'Active' && o.officer_id !== modal.row.current_holder_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.station_name})`) },
            { name: 'authorized_by', label: 'SHO Authorization (required if holder is On Leave)', type: 'select', options: opts(lk.data.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 4), 'officer_id', o => `${o.full_name} (${o.designation_name || o.rank_name})`) },
            { name: 'reason', label: 'Reason for Handover *', type: 'textarea', required: true }
          ]}
          initial={{ authorized_by: modal.row.current_holder_id !== user?.officer_id && perms?.has('case.assign') ? user.officer_id : '' }}
          onSubmit={v => api('/evidence/' + modal.row.evidence_id + '/transfer', { method: 'POST', body: { ...v, from_officer_id: modal.row.current_holder_id } })}
          onClose={ok => done(ok, 'Evidence handover recorded.')} />
      )}
      {modal?.k === 'disp' && (
        <FormModal title={`Update Evidence #${modal.row.evidence_id} Disposition`} sub={modal.row.description} submit="Save Disposition"
          fields={[{ name: 'new_status', label: 'New Disposition Status', type: 'select', required: true, options: ['In Lab', 'Sent to Court', 'Returned', 'Destroyed'].map(x => ({ value: x, label: x })) }]}
          onSubmit={v => api('/evidence/' + modal.row.evidence_id + '/disposition', { method: 'POST', body: v })}
          onClose={ok => done(ok, 'Evidence disposition updated.')} />
      )}
    </>
  );
}

export const Audit = () => <List path="/audit" title="Audit Log (Latest 300 — Append-Only)"
  cols={[
    { h: '#', k: 'log_id' }, { h: 'User', f: r => r.username || 'system' },
    { h: 'Post', f: r => r.post_code ? <Pill>{r.post_code}</Pill> : '-' },
    { h: 'Action', k: 'action' }, { h: 'Table', k: 'table_name' }, { h: 'Record', k: 'record_id' },
    { h: 'Old / New JSON', f: r => (r.old_value || r.new_value) ? (
      <details className="small"><summary style={{ cursor: 'pointer', color: '#112B4F', fontWeight: 600 }}>Inspect diff</summary>
        {r.old_value && <div style={{ marginTop: 4 }}><b>Old:</b> <code style={{ wordBreak: 'break-all' }}>{r.old_value}</code></div>}
        {r.new_value && <div style={{ marginTop: 4 }}><b>New:</b> <code style={{ wordBreak: 'break-all' }}>{r.new_value}</code></div>}
      </details>
    ) : '-' },
    { h: 'When', f: r => fmtDT(r.logged_at) }
  ]} />;

function LeaveHistoryCard({ refreshKey }) {
  const lv = useData('/leaves', [refreshKey]);
  if (!lv.data) return <Loading state={lv} />;
  return (
    <Card title={`Officer Leave & Temporary Cover History (${lv.data.length})`}>
      <p className="muted small" style={{ marginTop: 0 }}>
        Starting leave assigns Temporary Cover across the officer's open cases automatically; ending leave restores Active duty and closes cover assignments without deleting history.
      </p>
      <Table rows={lv.data} empty="No leave records in scope." cols={[
        { h: '#', k: 'leave_id' },
        { h: 'Officer', f: r => <span><b>{r.officer_name}</b> <span className="muted small">({r.rank_name})</span></span> },
        { h: 'Station', k: 'station_name' },
        { h: 'From', f: r => fmtDate(r.from_date) },
        { h: 'To', f: r => fmtDate(r.to_date) },
        { h: 'Reason', k: 'reason', cls: 'small' },
        { h: 'Approved By', k: 'approved_by_name' },
        { h: 'Current Duty', f: r => <Pill>{r.duty_status}</Pill> }
      ]} />
    </Card>
  );
}

export function Officers({ user, perms }) {
  const s = useData('/officers');
  const [q, setQ] = useState('');
  const [modal, setModal] = useState(null);
  const [msg, setMsg] = useState('');
  const [lvTick, setLvTick] = useState(0);
  if (!s.data) return <Loading state={s} />;

  const canLeave = Boolean(perms && (perms.has('case.assign') || perms.has('case.reassign')));
  const canViewLeaves = Boolean(perms && (canLeave || perms.has('station.read') || perms.has('subdivision.read') || perms.has('district.read')));
  const rows = s.data.filter(o => !q || JSON.stringify(o).toLowerCase().includes(q.toLowerCase()));
  const activePeers = off => s.data.filter(o => o.duty_status === 'Active' && o.officer_id !== off.officer_id);
  const done = (ok, text) => { setModal(null); if (ok) { setMsg(text); s.reload(); setLvTick(t => t + 1); } };

  const inTenDays = () => {
    const d = new Date();
    d.setDate(d.getDate() + 10);
    return d.toISOString().slice(0, 10);
  };

  return (
    <>
      {msg && <div className="ok">{msg}</div>}
      <Card title={`Officers, Ranks & Designations (${rows.length})`} action={<input style={{ width: 220 }} placeholder="Search..." value={q} onChange={e => setQ(e.target.value)} />}>
        <Table rows={rows} cols={[
          { h: 'Name', f: r => <b>{r.full_name}</b> },
          { h: 'Rank', f: r => <span>{r.rank_name} <span className="muted small">({r.rank_code}{r.is_gazetted ? ' · Gazetted' : ''})</span></span> },
          { h: 'Designation', f: r => <Pill>{r.designation_name || '-'}</Pill> },
          { h: 'Branch', k: 'branch' },
          { h: 'Station', f: r => <span>{r.station_name}<div className="muted small">{r.sub_division_name}</div></span> },
          { h: 'Reports to', k: 'reports_to' },
          { h: 'Open cases', k: 'open_cases' },
          { h: 'Duty', f: r => <Pill>{r.duty_status}</Pill> },
          ...(canLeave ? [{ h: '', f: r => (
            r.duty_status === 'Active' && r.officer_id !== user?.officer_id
              ? <button className="btn sm ghost" onClick={() => setModal({ k: 'startLeave', row: r })}>Start Leave</button>
              : r.duty_status === 'On Leave'
                ? <button className="btn sm gold" onClick={() => setModal({ k: 'endLeave', row: r })}>End Leave</button>
                : ''
          ) }] : [])
        ]} />
      </Card>

      {canViewLeaves && <LeaveHistoryCard refreshKey={lvTick} />}

      {modal?.k === 'startLeave' && (
        <FormModal title={`Register Leave & Temporary Cover — ${modal.row.full_name}`}
          sub="Sets officer status to On Leave and assigns an Active cover officer across all open cases."
          submit="Approve Leave & Assign Cover"
          initial={{ from_date: today(), to_date: inTenDays(), reason: 'Annual / medical leave' }}
          fields={[
            { name: 'from_date', label: 'From Date', type: 'date', required: true },
            { name: 'to_date', label: 'To Date', type: 'date', required: true },
            { name: 'cover_officer_id', label: 'Temporary Cover Officer (Active)', type: 'select', required: true,
              options: opts(activePeers(modal.row), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.station_name})`) },
            { name: 'reason', label: 'Leave Reason', type: 'textarea', required: true }
          ]}
          onSubmit={v => api('/officers/' + modal.row.officer_id + '/leave', { method: 'POST', body: v })}
          onClose={ok => done(ok, `Leave registered and temporary cover assigned for ${modal.row.full_name}.`)} />
      )}

      {modal?.k === 'endLeave' && (
        <Confirm title={`End Leave — ${modal.row.full_name}`}
          text={`Return ${modal.row.full_name} to Active duty and close Temporary Cover assignments for this leave?`}
          onYes={() => api('/officers/' + modal.row.officer_id + '/leave/end', { method: 'POST', body: {} })}
          onClose={ok => done(ok, `${modal.row.full_name} returned to Active duty.`)} />
      )}
    </>
  );
}
