import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, Confirm, useData, Loading, fmtDate, fmtDT, today } from '../ui';

const TABS = ['Overview', 'FIR', 'Participants & Summons', 'Custody & Remand', 'Final Report', 'Court', 'Evidence', 'Updates'];
const opts = (list, v, l) => list.map(x => ({ value: x[v], label: typeof l === 'function' ? l(x) : x[l] }));

export default function CaseDetail({ id, user, writer }) {
  const s = useData('/cases/' + id);
  const lk = useData('/lookups');
  const [tab, setTab] = useState('Overview');
  const [modal, setModal] = useState(null);
  const [msg, setMsg] = useState('');
  if (!s.data || !lk.data) return <Loading state={s.error ? s : lk} />;
  const d = s.data, c = d.case, L = lk.data;
  const post = (path, body) => api(path, { method: 'POST', body });
  const open = (m) => setModal(m);
  const close = ok => { setModal(null); if (ok) { setMsg('Saved.'); s.reload(); } };
  const caseId = c.case_id;
  const suspects = d.participants.filter(p => p.role_in_case === 'Suspect');
  const inCustody = d.custody.some(x => x.status === 'In Custody');

  const forms = {
    assign: <FormModal title="Assign an officer" sub={'Case ' + caseId} submit="Assign" onClose={close}
      fields={[{ name: 'officer_id', label: 'Officer', type: 'select', required: true, options: opts(L.officers, 'officer_id', o => o.full_name + ' (' + o.rank_name + ')') },
        { name: 'assignment_type', label: 'Role on the case', type: 'select', required: true, options: [{ value: 'Primary', label: 'Primary investigator' }, { value: 'Support', label: 'Support' }] },
        { name: 'start_date', label: 'Start date', type: 'date' }]}
      initial={{ start_date: today() }} onSubmit={v => post('/cases/' + caseId + '/assign', v)} />,
    status: <FormModal title="Change case status" sub={'Case ' + caseId + ', now ' + c.status_name} submit="Change status" onClose={close}
      fields={[{ name: 'new_status', label: 'New status', type: 'select', required: true, options: ['Under Investigation', 'On Hold', 'Closed', 'Reopened'].map(x => ({ value: x, label: x })) },
        { name: 'closure_outcome', label: 'Closure outcome (only when closing)', type: 'select', options: ['Solved', 'Unsolved', 'Withdrawn', 'Insufficient Evidence'].map(x => ({ value: x, label: x })) },
        { name: 'note', label: 'Note', type: 'textarea', required: true }]}
      onSubmit={v => post('/cases/' + caseId + '/status', v)} />,
    summons: <FormModal title="Issue summons" sub="Calls a participant to appear. Only a supervisor or an officer assigned to the case can issue it." submit="Issue summons" onClose={close}
      fields={[{ name: 'participant_id', label: 'Person', type: 'select', required: true, options: opts(d.participants, 'participant_id', p => p.full_name + ' (' + p.role_in_case + ')') },
        { name: 'appear_by', label: 'Appear by', type: 'date', required: true }, { name: 'reason', label: 'Reason', type: 'textarea', required: true }]}
      onSubmit={v => post('/cases/' + caseId + '/summons', v)} />,
    outcome: m => <FormModal title="Record summons result" sub={m.full_name + ', summons #' + m.summons_id} submit="Save result" onClose={close}
      fields={[{ name: 'outcome', label: 'Result', type: 'select', required: true, options: ['Appeared', 'Did Not Appear', 'Cancelled'].map(x => ({ value: x, label: x })) },
        { name: 'appeared_on', label: 'Date appeared (if appeared)', type: 'date' }, { name: 'note', label: 'Note', type: 'textarea' }]}
      onSubmit={v => post('/summons/' + m.summons_id + '/outcome', v)} />,
    custody: <FormModal title="Start custody" sub="Records the arrest of a suspect. The 24 hour limit (CrPC s.61) starts now unless an earlier arrest time is given." submit="Start custody" onClose={close}
      fields={[{ name: 'participant_id', label: 'Suspect', type: 'select', required: true, options: opts(suspects, 'participant_id', p => p.full_name) },
        { name: 'grounds', label: 'Grounds of arrest', type: 'textarea', required: true },
        { name: 'arrested_at', label: 'Arrest time (leave empty for now)', type: 'datetime' }]}
      onSubmit={v => post('/custody', v)} />,
    remand: m => <FormModal title="Record magistrate remand" sub={m.full_name + '. Total remand cannot pass 15 days (CrPC s.167).'} submit="Record remand" onClose={close}
      fields={[{ name: 'days', label: 'Days granted (1 to 15)', type: 'number', required: true }, { name: 'court_id', label: 'Court', type: 'select', options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'magistrate', label: 'Magistrate', placeholder: 'Name of the magistrate' }, { name: 'order_note', label: 'Order note', type: 'textarea' }]}
      onSubmit={v => post('/custody/' + m.custody_id + '/remand', v)} />,
    endCustody: m => <FormModal title="End custody" sub={m.full_name} submit="End custody" onClose={close}
      fields={[{ name: 'outcome', label: 'Outcome', type: 'select', required: true, options: [{ value: 'Released', label: 'Released' }, { value: 'Sent to Judicial Custody', label: 'Sent to judicial custody' }] },
        { name: 'note', label: 'Note', type: 'textarea' }]}
      onSubmit={v => post('/custody/' + m.custody_id + '/end', v)} />,
    report: <FormModal title="Prepare final report (CrPC s.173)" sub="Challan, cancellation or untraced. A supervisor of rank Inspector or above must check it before the case can be closed." submit="Prepare report" onClose={close}
      fields={[{ name: 'report_type', label: 'Type', type: 'select', required: true, options: ['Challan', 'Cancellation', 'Untraced'].map(x => ({ value: x, label: x })) },
        { name: 'summary', label: 'Summary', type: 'textarea', required: true }]}
      onSubmit={v => post('/cases/' + caseId + '/final-reports', v)} />,
    check: m => <Confirm title="Check this report" text={'Confirm that you have checked the ' + m.report_type + ' report #' + m.report_id + '.'} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/check', {})} />,
    decision: m => <FormModal title="Magistrate decision" sub={m.report_type + ' report #' + m.report_id} submit="Save decision" onClose={close}
      fields={[{ name: 'decision', label: 'Decision', type: 'select', required: true, options: [{ value: 'Accepted', label: 'Accepted' }, { value: 'Rejected', label: 'Rejected' }] },
        { name: 'court_id', label: 'Court', type: 'select', options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'decided_on', label: 'Decided on', type: 'date' }, { name: 'note', label: 'Note', type: 'textarea' }]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/decision', v)} />,
    hearing: <FormModal title="Schedule hearing" sub={'Case ' + caseId} submit="Schedule" onClose={close}
      fields={[{ name: 'court_id', label: 'Court', type: 'select', required: true, options: opts(L.courts, 'court_id', x => x.court_name + ' (' + x.court_type + ')') },
        { name: 'hearing_date', label: 'Date', type: 'date', required: true },
        { name: 'purpose', label: 'Purpose', type: 'select', required: true, options: ['Remand', 'Bail', 'Final Report', 'Trial', 'Judgment', 'Other'].map(x => ({ value: x, label: x })) }]}
      onSubmit={v => post('/cases/' + caseId + '/hearings', v)} />,
    hearingOutcome: m => <FormModal title="Record hearing outcome" sub={m.court_name + ', ' + fmtDate(m.hearing_date) + ', ' + m.purpose} submit="Save outcome" onClose={close}
      fields={[{ name: 'outcome', label: 'Outcome', type: 'select', required: true, options: ['Held', 'Adjourned', 'Cancelled'].map(x => ({ value: x, label: x })) },
        { name: 'next_date', label: 'Next hearing date (only if adjourned)', type: 'date' }, { name: 'note', label: 'What happened', type: 'textarea', required: true }]}
      onSubmit={v => post('/hearings/' + m.hearing_id + '/outcome', v)} />
  };
  const form = modal && (typeof forms[modal.k] === 'function' ? forms[modal.k](modal.row) : forms[modal.k]);
  const btn = (label, k, row, cls = 'btn sm') => writer && <button className={cls} onClick={() => open({ k, row })}>{label}</button>;

  return (
    <>
      <Card>
        <div className="case-head">
          <div>
            <h2 className="serif">Case {caseId} · {c.category_name}</h2>
            <div className="muted small">{c.fir_label ? 'FIR ' + c.fir_label + ' · ' : ''}{c.station_name} · {c.address}</div>
          </div>
          <div><Pill>{c.status_name}</Pill> <span style={{ marginLeft: 10 }}>Investigating officer: <b>{c.primary_officer || 'not assigned'}</b></span></div>
        </div>
      </Card>
      {msg && <div className="ok">{msg}</div>}
      <div className="tabs">{TABS.map(t => <button key={t} className={'tab' + (tab === t ? ' on' : '')} onClick={() => setTab(t)}>{t}</button>)}</div>

      {tab === 'Overview' && (<>
        <Card title="Case details" action={<div className="row-actions">{btn('Assign officer', 'assign', null)}{btn('Change status', 'status', null, 'btn sm ghost')}</div>}>
          <div className="kv">
            <div><small>Status</small><Pill>{c.status_name}</Pill></div><div><small>Opened</small>{fmtDT(c.opened_at)}</div>
            <div><small>Closed</small>{c.closed_at ? fmtDT(c.closed_at) + ' (' + c.closure_outcome + ')' : '-'}</div>
            <div><small>Offence</small>{c.category_name}</div><div><small>Station</small>{c.station_name}</div><div><small>Incident</small>#{c.incident_id}</div>
          </div>
        </Card>
        <Card title="Assigned officers">
          <Table rows={d.assignments} empty="No officer assigned yet." cols={[{ h: 'Officer', f: r => <b>{r.full_name}</b> }, { h: 'Rank', k: 'rank_name' }, { h: 'Role', k: 'assignment_type' },
            { h: 'From', f: r => fmtDate(r.start_date) }, { h: 'To', f: r => r.end_date ? fmtDate(r.end_date) : 'Current' }]} />
        </Card>
      </>)}

      {tab === 'FIR' && (
        <Card title={c.fir_label ? 'First Information Report ' + c.fir_label : 'First Information Report'}>
          {c.fir_label ? (<>
            <p>{c.narrative}</p>
            <Table rows={d.sections} empty="No sections recorded." cols={[{ h: 'Law', k: 'law' }, { h: 'Section', k: 'section_no' }, { h: 'Offence', k: 'offence_title' },
              { h: 'Cognizable', f: r => <Pill kind={r.is_cognizable ? 'green' : 'amber'}>{r.is_cognizable ? 'Yes' : 'No'}</Pill> },
              { h: 'Bailable', f: r => <Pill kind={r.is_bailable ? 'green' : 'red'}>{r.is_bailable ? 'Yes' : 'No'}</Pill> }]} />
          </>) : <div className="empty">No FIR is linked to this case.</div>}
        </Card>)}

      {tab === 'Participants & Summons' && (<>
        <Card title="Participants" action={btn('Issue summons', 'summons', null, 'btn sm')}>
          <Table rows={d.participants} cols={[{ h: 'Person', f: r => <b>{r.full_name}</b> }, { h: 'Role', k: 'role_in_case' }, { h: 'Times summoned', k: 'times_called' },
            { h: 'Appeared', k: 'times_appeared' }, { h: 'Did not appear', k: 'times_not_appeared' }, { h: 'Waiting', k: 'waiting' }, { h: 'Last summons', f: r => fmtDate(r.last_summons_on) }]} />
        </Card>
        <Card title="Summons history">
          <Table rows={d.summons} empty="No summons issued." cols={[{ h: '#', k: 'summons_id' }, { h: 'Person', f: r => <span>{r.full_name} <span className="muted small">({r.role_in_case})</span></span> },
            { h: 'Issued', f: r => fmtDate(r.issued_on) }, { h: 'Appear by', f: r => fmtDate(r.appear_by) }, { h: 'By', k: 'issued_by_name' }, { h: 'Reason', k: 'reason', cls: 'small' },
            { h: 'Result', f: r => <Pill>{r.status}</Pill> }, { h: '', f: r => r.status === 'Issued' ? btn('Record result', 'outcome', r) : '' }]} />
        </Card>
      </>)}

      {tab === 'Custody & Remand' && (<>
        <Card title="Custody" action={btn('Start custody', 'custody', null)}>
          <p className="note" style={{ marginTop: 0 }}>Police custody is limited to 24 hours (CrPC s.61). A magistrate can extend it by remand, up to 15 days in total (s.167). Overdue custody is flagged for the supervisor.</p>
          <Table rows={d.custody} empty="No custody records." cols={[{ h: 'Suspect', f: r => <b>{r.full_name}</b> }, { h: 'Arrested', f: r => fmtDT(r.arrested_at) },
            { h: 'Deadline', f: r => fmtDT(r.current_deadline) }, { h: 'Remand days', k: 'remand_days' }, { h: 'Grounds', k: 'grounds', cls: 'small' },
            { h: 'State', f: r => <Pill>{r.deadline_state}</Pill> }, { h: 'Status', f: r => <Pill>{r.status}</Pill> },
            { h: '', f: r => r.status === 'In Custody' ? <div className="row-actions">{btn('Remand', 'remand', r)}{btn('End', 'endCustody', r, 'btn sm ghost')}</div> : '' }]} />
        </Card>
        <Card title="Remand orders">
          <Table rows={d.remands} empty="No remand granted." cols={[{ h: 'From', f: r => fmtDT(r.remand_from) }, { h: 'Days', k: 'days_granted' }, { h: 'Until', f: r => fmtDT(r.remand_until) },
            { h: 'Magistrate', k: 'magistrate' }, { h: 'Order', k: 'order_note', cls: 'small' }]} />
        </Card>
      </>)}

      {tab === 'Final Report' && (
        <Card title="Final reports (CrPC s.173)" action={btn('Prepare report', 'report', null)}>
          <p className="note" style={{ marginTop: 0 }}>A case can be closed only with a checked final report that the magistrate has not rejected{inCustody ? ', and while no suspect is in custody.' : '.'} The checker must be a supervisor of rank Inspector or above.</p>
          <Table rows={d.reports} empty="No final report yet." cols={[{ h: '#', k: 'report_id' }, { h: 'Type', k: 'report_type' }, { h: 'Prepared', f: r => <span>{fmtDate(r.prepared_at)}<div className="muted small">{r.prepared_by_name}</div></span> },
            { h: 'Checked', f: r => r.checked_at ? <span>{fmtDate(r.checked_at)}<div className="muted small">{r.checked_by_name}</div></span> : <Pill kind="amber">Not checked</Pill> },
            { h: 'Magistrate', f: r => <span><Pill>{r.magistrate_decision}</Pill>{r.decided_on && <div className="muted small">{fmtDate(r.decided_on)}</div>}</span> },
            { h: 'Current', f: r => r.is_current ? 'Yes' : 'No' }, { h: 'Summary', k: 'summary', cls: 'small' },
            { h: '', f: r => <div className="row-actions">{!r.checked_at && btn('Check', 'check', r)}{r.checked_at && r.magistrate_decision === 'Pending' && btn('Decision', 'decision', r, 'btn sm ghost')}</div> }]} />
        </Card>)}

      {tab === 'Court' && (
        <Card title="Hearings" action={btn('Schedule hearing', 'hearing', null)}>
          <Table rows={d.hearings} empty="No hearings scheduled." cols={[{ h: 'Date', f: r => <b>{fmtDate(r.hearing_date)}</b> }, { h: 'Court', k: 'court_name' }, { h: 'Purpose', k: 'purpose' },
            { h: 'Status', f: r => <Pill>{r.status}</Pill> }, { h: 'Outcome', k: 'outcome_note', cls: 'small' },
            { h: '', f: r => r.status === 'Scheduled' ? btn('Record outcome', 'hearingOutcome', r) : '' }]} />
        </Card>)}

      {tab === 'Evidence' && (
        <Card title="Evidence"><Table rows={d.evidence} empty="No evidence collected." cols={[{ h: '#', k: 'evidence_id' }, { h: 'Item', k: 'description' },
          { h: 'Collected', f: r => fmtDT(r.collected_at) }, { h: 'Holder', k: 'holder' }, { h: 'Status', f: r => <Pill>{r.disposition_status}</Pill> }]} /></Card>)}

      {tab === 'Updates' && (
        <Card title="Investigation updates"><Table rows={d.updates} empty="No updates." cols={[{ h: 'When', f: r => fmtDT(r.updated_at) }, { h: 'Officer', k: 'officer_name' }, { h: 'Update', k: 'update_note' }]} /></Card>)}

      {form}
    </>
  );
}
