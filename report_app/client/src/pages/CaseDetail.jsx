import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, Confirm, useData, Loading, fmtDate, fmtDT, today } from '../ui';

const TABS = [
  'Overview', 'FIR', 'Participants & Summons', 'Statements (s.161)',
  'Custody & Remand', 'Bail Records', 'Final Report', 'Court',
  'Related Cases', 'JIT / Team', 'Evidence', 'Updates'
];
const opts = (list, v, l) => list.map(x => ({ value: x[v], label: typeof l === 'function' ? l(x) : x[l] }));

export default function CaseDetail({ id, user }) {
  const s = useData('/cases/' + id);
  const lk = useData('/lookups');
  const [tab, setTab] = useState('Overview');
  const [modal, setModal] = useState(null);
  const [msg, setMsg] = useState('');
  if (!s.data || !lk.data) return <Loading state={s.error ? s : lk} />;

  const d = s.data, c = d.case, L = lk.data;
  const rid = user.role_id;
  const isCommand  = [2, 7, 8, 9].includes(rid); // SHO, SDPO, SP, DPO/CPO
  const isInvest   = [2, 3, 7, 8, 9].includes(rid);
  const isSDPOPlus = [7, 8, 9].includes(rid);

  const post = (path, body) => api(path, { method: 'POST', body });
  const open = m => setModal(m);
  const close = ok => { setModal(null); if (ok) { setMsg('Saved.'); s.reload(); } };
  const caseId = c.case_id;
  const suspects = d.participants.filter(p => p.role_in_case === 'Suspect');
  const inCustody = d.custody.some(x => x.status === 'In Custody');
  const shosAndAbove = L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 5);
  const spOfficers   = L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 7);

  const statusChoices = isCommand
    ? ['Investigation In Progress', 'Suspect Identified', 'Arrested', 'Awaiting Court Proceedings',
       'Challan Submitted', 'Untraced', 'Cancellation Recommended', 'On Hold', 'Under Investigation', 'Closed', 'Reopened']
    : ['Investigation In Progress', 'Suspect Identified', 'Arrested', 'Awaiting Court Proceedings',
       'Challan Submitted', 'Untraced', 'Cancellation Recommended', 'On Hold', 'Under Investigation'];

  const forms = {
    assign: <FormModal title="Assign Investigation Officer" sub={'Case ' + caseId + ' (SHO authority required; ASI+ normal, SI+ serious, Inspector+/JIT for Murder)'} submit="Assign" onClose={close}
      fields={[
        { name: 'officer_id', label: 'Officer', type: 'select', required: true, options: opts(L.officers.filter(o => o.duty_status === 'Active'), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.branch} · ${o.station_name})`) },
        { name: 'assignment_type', label: 'Role on case', type: 'select', required: true, options: [{ value: 'Primary', label: 'Primary Investigation Officer (IO)' }, { value: 'Support', label: 'Support Officer' }] },
        { name: 'start_date', label: 'Start date', type: 'date' }
      ]}
      initial={{ start_date: today() }} onSubmit={v => post('/cases/' + caseId + '/assign', v)} />,

    status: <FormModal title="Change case status" sub={'Case ' + caseId + ', currently ' + c.status_name} submit="Save status" onClose={close}
      fields={[
        { name: 'new_status', label: 'New status', type: 'select', required: true, options: statusChoices.map(x => ({ value: x, label: x })) },
        ...(isCommand ? [{ name: 'closure_outcome', label: 'Closure outcome (only when closing)', type: 'select', options: ['Solved', 'Unsolved', 'Withdrawn', 'Insufficient Evidence'].map(x => ({ value: x, label: x })) }] : []),
        { name: 'note', label: 'Note', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/status', v)} />,

    summons: <FormModal title="Issue summons" sub="Calls a participant to appear. Only the SHO, SDPO, SP, or an assigned IO can issue it." submit="Issue summons" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Person', type: 'select', required: true, options: opts(d.participants, 'participant_id', p => p.full_name + ' (' + p.role_in_case + ')') },
        { name: 'appear_by', label: 'Appear by', type: 'date', required: true },
        { name: 'reason', label: 'Reason', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/summons', v)} />,

    outcome: m => <FormModal title="Record summons result" sub={m.full_name + ', summons #' + m.summons_id} submit="Save result" onClose={close}
      fields={[
        { name: 'outcome', label: 'Result', type: 'select', required: true, options: ['Appeared', 'Did Not Appear', 'Cancelled'].map(x => ({ value: x, label: x })) },
        { name: 'appeared_on', label: 'Date appeared (if appeared)', type: 'date' },
        { name: 'note', label: 'Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/summons/' + m.summons_id + '/outcome', v)} />,

    statement: <FormModal title="Record Statement (CrPC s.161)" sub="Statements are immutable once recorded; corrections are added as new statements." submit="Save statement" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Participant', type: 'select', required: true, options: opts(d.participants, 'participant_id', p => p.full_name + ' (' + p.role_in_case + ')') },
        { name: 'statement_text', label: 'Statement text / summary', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/statements', v)} />,

    custody: <FormModal title="Start custody (Arrest)" sub="Police custody is limited to 24 hours (CrPC s.61) before production before a Magistrate." submit="Record arrest" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Suspect', type: 'select', required: true, options: opts(suspects, 'participant_id', p => p.full_name) },
        { name: 'grounds', label: 'Grounds of arrest', type: 'textarea', required: true },
        { name: 'arrested_at', label: 'Arrest time (leave empty for now)', type: 'datetime' }
      ]}
      onSubmit={v => post('/custody', v)} />,

    remand: m => <FormModal title="Record Magistrate remand" sub={m.full_name + '. Total physical remand cannot exceed 15 days (CrPC s.167).'} submit="Record remand" onClose={close}
      fields={[
        { name: 'days', label: 'Days granted (1 to 15)', type: 'number', required: true },
        { name: 'court_id', label: 'Court', type: 'select', options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'magistrate', label: 'Magistrate', placeholder: 'Name of Magistrate' },
        { name: 'order_note', label: 'Order note', type: 'textarea' }
      ]}
      onSubmit={v => post('/custody/' + m.custody_id + '/remand', v)} />,

    endCustody: m => <FormModal title="End police custody" sub={m.full_name} submit="End custody" onClose={close}
      fields={[
        { name: 'outcome', label: 'Outcome', type: 'select', required: true, options: [{ value: 'Released', label: 'Released' }, { value: 'Sent to Judicial Custody', label: 'Sent to judicial custody' }] },
        { name: 'note', label: 'Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/custody/' + m.custody_id + '/end', v)} />,

    bailApp: <FormModal title="Record Bail Application" sub="Records a court bail petition. Bail is decided exclusively by courts; the application never grants bail." submit="Record application" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Accused (Suspect)', type: 'select', required: true, options: opts(suspects, 'participant_id', p => p.full_name) },
        { name: 'bail_type', label: 'Bail Type', type: 'select', required: true, options: [{ value: 'Pre-arrest', label: 'Pre-arrest' }, { value: 'Post-arrest', label: 'Post-arrest' }] },
        { name: 'court_id', label: 'Court', type: 'select', required: true, options: opts(L.courts, 'court_id', x => `${x.court_name} (${x.court_type})`) },
        { name: 'application_date', label: 'Application Date', type: 'date' },
        { name: 'conditions_note', label: 'Notes', type: 'textarea' }
      ]}
      initial={{ application_date: today() }} onSubmit={v => post('/cases/' + caseId + '/bail', v)} />,

    bailDec: m => <FormModal title="Record Court Bail Decision" sub={`${m.accused_name} · ${m.bail_type} bail at ${m.court_name}`} submit="Save court order" onClose={close}
      fields={[
        { name: 'decision', label: 'Court Decision', type: 'select', required: true, options: [{ value: 'Granted', label: 'Granted (by Court)' }, { value: 'Rejected', label: 'Rejected (by Court)' }] },
        { name: 'decided_on', label: 'Decided On', type: 'date', required: true },
        { name: 'conditions_note', label: 'Court Conditions / Surety Note', type: 'textarea' }
      ]}
      initial={{ decided_on: today() }} onSubmit={v => post('/bail/' + m.bail_id + '/decision', v)} />,

    report: <FormModal title="Prepare Final Report (CrPC s.173)" sub="IO prepares the report; SHO forwards it; SDPO (DSP or above) reviews it; Magistrate decides." submit="Prepare report" onClose={close}
      fields={[
        { name: 'report_type', label: 'Outcome Type', type: 'select', required: true,
          options: ['Challan', 'Untraced', 'Cancellation Recommended', 'Insufficient Evidence Against a Suspect'].map(x => ({ value: x, label: x })) },
        { name: 'summary', label: 'Findings summary', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/final-reports', v)} />,

    forward: m => <Confirm title="Forward Final Report to SDPO" text={`Confirm SHO forwarding of ${m.report_type} report #${m.report_id} to the circle SDPO for review.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/forward', {})} />,
    check: m => <Confirm title="SDPO Review of Final Report" text={`Confirm SDPO (DSP+) review of ${m.report_type} report #${m.report_id}.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/check', {})} />,

    decision: m => <FormModal title="Record Magistrate Decision" sub={m.report_type + ' report #' + m.report_id} submit="Save court decision" onClose={close}
      fields={[
        { name: 'decision', label: 'Magistrate Decision', type: 'select', required: true, options: [{ value: 'Accepted', label: 'Accepted' }, { value: 'Rejected', label: 'Rejected' }] },
        { name: 'court_id', label: 'Court', type: 'select', options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'decided_on', label: 'Decided on', type: 'date' },
        { name: 'note', label: 'Magistrate Order Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/decision', v)} />,

    hearing: <FormModal title="Schedule Court Hearing" sub={'Case ' + caseId} submit="Schedule" onClose={close}
      fields={[
        { name: 'court_id', label: 'Court', type: 'select', required: true, options: opts(L.courts, 'court_id', x => x.court_name + ' (' + x.court_type + ')') },
        { name: 'hearing_date', label: 'Date', type: 'date', required: true },
        { name: 'purpose', label: 'Purpose', type: 'select', required: true, options: ['Remand', 'Bail', 'Final Report', 'Trial', 'Judgment', 'Other'].map(x => ({ value: x, label: x })) }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/hearings', v)} />,

    hearingOutcome: m => <FormModal title="Record Hearing Outcome" sub={m.court_name + ', ' + fmtDate(m.hearing_date) + ', ' + m.purpose} submit="Save outcome" onClose={close}
      fields={[
        { name: 'outcome', label: 'Outcome', type: 'select', required: true, options: ['Held', 'Adjourned', 'Cancelled'].map(x => ({ value: x, label: x })) },
        { name: 'next_date', label: 'Next hearing date (only if adjourned)', type: 'date' },
        { name: 'note', label: 'What happened', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/hearings/' + m.hearing_id + '/outcome', v)} />,

    link: <FormModal title="Link Related Case (IO Coordination)" sub="Separate FIRs are never merged. Link related cases for gang/pattern tracking and IO coordination." submit="Link cases" onClose={close}
      fields={[
        { name: 'related_case_id', label: 'Related Case ID', type: 'number', required: true },
        { name: 'link_type', label: 'Link Type', type: 'select', required: true, options: ['Same Gang', 'Same Pattern', 'Same Suspect', 'Same Weapon', 'IO Coordination', 'Related Offence'].map(x => ({ value: x, label: x })) },
        { name: 'status', label: 'Link Status', type: 'select', required: true, options: (isCommand ? ['Active', 'Confirmed'] : ['Active']).map(x => ({ value: x, label: x })) },
        { name: 'coordination_note', label: 'IO Coordination Note', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/links', v)} />,

    team: <FormModal title="Add Specialized Team / JIT Member" sub="Allowed for High or Critical priority cases only. Requires both SHO and SP-level approval." submit="Add member" onClose={close}
      fields={[
        { name: 'team_type', label: 'Team Type', type: 'select', required: true, options: [{ value: 'JIT', label: 'JIT (Joint Investigation Team)' }, { value: 'Specialized Team', label: 'Specialized Team' }] },
        { name: 'officer_id', label: 'Officer', type: 'select', required: true, options: opts(L.officers.filter(o => o.duty_status === 'Active'), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.station_name})`) },
        { name: 'team_role', label: 'Role in Team', required: true, placeholder: 'e.g. JIT Lead, Co-Investigator, Forensics Liaison' },
        { name: 'sho_approved_by', label: 'SHO Approval', type: 'select', required: true, options: opts(shosAndAbove, 'officer_id', o => `${o.full_name} (${o.designation_name || o.rank_name})`) },
        { name: 'sp_approved_by', label: 'SP-Level Approval (SP+)', type: 'select', required: true, options: opts(spOfficers, 'officer_id', o => `${o.full_name} (${o.rank_name})`) },
        { name: 'note', label: 'Order Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/teams', v)} />
  };

  const form = modal && (typeof forms[modal.k] === 'function' ? forms[modal.k](modal.row) : forms[modal.k]);
  const btn = (allowed, label, k, row, cls = 'btn sm') => allowed && <button className={cls} onClick={() => open({ k, row })}>{label}</button>;

  return (
    <>
      <Card>
        <div className="case-head">
          <div>
            <h2 className="serif">Case {caseId} · {c.category_name}</h2>
            <div className="muted small">
              {c.fir_label ? 'FIR ' + c.fir_label + ' · ' : ''}{c.station_name}{c.sub_division_name ? ' · ' + c.sub_division_name : ''} · {c.address}
            </div>
          </div>
          <div style={{ display: 'flex', gap: 8, alignItems: 'center', flexWrap: 'wrap' }}>
            <Pill kind={c.priority === 'Critical' ? 'red' : c.priority === 'High' ? 'amber' : 'green'}>{c.priority} Priority</Pill>
            <Pill kind={c.is_cognizable ? 'green' : 'amber'}>{c.is_cognizable ? 'Cognizable' : 'Non-cognizable'}</Pill>
            <Pill kind={c.is_bailable ? 'green' : 'red'}>{c.is_bailable ? 'Bailable' : 'Non-bailable'}</Pill>
            <Pill>{c.status_name}</Pill>
          </div>
        </div>
      </Card>
      {msg && <div className="ok">{msg}</div>}
      <div className="tabs">{TABS.map(t => <button key={t} className={'tab' + (tab === t ? ' on' : '')} onClick={() => setTab(t)}>{t}</button>)}</div>

      {tab === 'Overview' && (<>
        <Card title="Case details" action={<div className="row-actions">{btn(isCommand, 'Assign IO', 'assign')}{btn(isInvest, 'Change status', 'status', null, 'btn sm ghost')}</div>}>
          <div className="kv">
            <div><small>Status</small><Pill>{c.status_name}</Pill></div>
            <div><small>Priority</small><Pill kind={c.priority === 'Critical' ? 'red' : c.priority === 'High' ? 'amber' : 'green'}>{c.priority}</Pill></div>
            <div><small>Responsible SHO</small><b>{c.sho_name || '-'}</b></div>
            <div><small>Assigned IO</small><b>{c.primary_officer || 'Not assigned'}</b></div>
            <div><small>Sections</small>{c.sections || '-'}</div>
            <div><small>Bail Outcome</small>{c.latest_bail_decision ? <Pill>{c.latest_bail_decision}</Pill> : 'None recorded'}</div>
            <div><small>Opened</small>{fmtDT(c.opened_at)}</div>
            <div><small>Closed</small>{c.closed_at ? fmtDT(c.closed_at) + ' (' + c.closure_outcome + ')' : '-'}</div>
            <div><small>Station / Circle</small>{c.station_name} ({c.sub_division_name || 'Lahore'})</div>
          </div>
        </Card>
        <Card title="Assigned Officers (History Preserved)">
          <Table rows={d.assignments} empty="No officer assigned yet." cols={[
            { h: 'Officer', f: r => <b>{r.full_name}</b> }, { h: 'Rank', k: 'rank_name' }, { h: 'Branch', k: 'branch' },
            { h: 'Role', k: 'assignment_type' }, { h: 'From', f: r => fmtDate(r.start_date) },
            { h: 'To', f: r => r.end_date ? fmtDate(r.end_date) : 'Current' }
          ]} />
        </Card>
      </>)}

      {tab === 'FIR' && (
        <Card title={c.fir_label ? 'First Information Report ' + c.fir_label + ' (CrPC s.154)' : 'First Information Report'}>
          {c.fir_label ? (<>
            <p>{c.narrative}</p>
            <Table rows={d.sections} empty="No sections recorded." cols={[
              { h: 'Law', k: 'law' }, { h: 'Section', k: 'section_no' }, { h: 'Offence', k: 'offence_title' },
              { h: 'Cognizable', f: r => <Pill kind={r.is_cognizable ? 'green' : 'amber'}>{r.is_cognizable ? 'Yes' : 'No'}</Pill> },
              { h: 'Bailable', f: r => <Pill kind={r.is_bailable ? 'green' : 'red'}>{r.is_bailable ? 'Yes' : 'No'}</Pill> }
            ]} />
          </>) : <div className="empty">No FIR is linked to this case.</div>}
        </Card>)}

      {tab === 'Participants & Summons' && (<>
        <Card title="Participants" action={btn(isInvest, 'Issue summons', 'summons')}>
          <Table rows={d.participants} cols={[
            { h: 'Person', f: r => <b>{r.full_name}</b> }, { h: 'Role', k: 'role_in_case' }, { h: 'Times summoned', k: 'times_called' },
            { h: 'Appeared', k: 'times_appeared' }, { h: 'Did not appear', k: 'times_not_appeared' },
            { h: 'Waiting', k: 'waiting' }, { h: 'Last summons', f: r => fmtDate(r.last_summons_on) }
          ]} />
        </Card>
        <Card title="Summons history">
          <Table rows={d.summons} empty="No summons issued." cols={[
            { h: '#', k: 'summons_id' }, { h: 'Person', f: r => <span>{r.full_name} <span className="muted small">({r.role_in_case})</span></span> },
            { h: 'Issued', f: r => fmtDate(r.issued_on) }, { h: 'Appear by', f: r => fmtDate(r.appear_by) },
            { h: 'By', k: 'issued_by_name' }, { h: 'Reason', k: 'reason', cls: 'small' },
            { h: 'Result', f: r => <Pill>{r.status}</Pill> },
            { h: '', f: r => r.status === 'Issued' ? btn(isInvest, 'Record result', 'outcome', r) : '' }
          ]} />
        </Card>
      </>)}

      {tab === 'Statements (s.161)' && (
        <Card title="Witness & Accused Statements (CrPC s.161)" action={btn(isInvest, 'Record s.161 Statement', 'statement')}>
          <Table rows={d.statements} empty="No s.161 statements recorded yet." cols={[
            { h: '#', k: 'statement_id' }, { h: 'Section', k: 'section_ref' },
            { h: 'Person', f: r => <span><b>{r.participant_name}</b> <span className="muted small">({r.role_in_case})</span></span> },
            { h: 'Recorded By (IO)', f: r => <span>{r.recorded_by_name} <span className="muted small">({r.recorded_by_rank})</span></span> },
            { h: 'Date', f: r => fmtDT(r.recorded_at) },
            { h: 'Summary', k: 'summary', cls: 'small' }
          ]} />
        </Card>)}

      {tab === 'Custody & Remand' && (<>
        <Card title="Custody (24-Hour Limit s.61)" action={btn(isInvest && suspects.length > 0, 'Record Arrest', 'custody')}>
          <p className="note" style={{ marginTop: 0 }}>Police custody is limited to 24 hours (CrPC s.61). Only a Magistrate can extend it by remand, up to 15 days total (s.167). Overdue custody is flagged for the SHO and SDPO.</p>
          <Table rows={d.custody} empty="No custody records." cols={[
            { h: 'Suspect', f: r => <b>{r.full_name}</b> }, { h: 'Arrested', f: r => fmtDT(r.arrested_at) },
            { h: 'Deadline', f: r => fmtDT(r.current_deadline) }, { h: 'Remand days', k: 'remand_days' },
            { h: 'Grounds', k: 'grounds', cls: 'small' }, { h: 'State', f: r => <Pill>{r.deadline_state}</Pill> },
            { h: 'Status', f: r => <Pill>{r.status}</Pill> },
            { h: '', f: r => r.status === 'In Custody' ? <div className="row-actions">{btn(isInvest, 'Remand', 'remand', r)}{btn(isInvest, 'End', 'endCustody', r, 'btn sm ghost')}</div> : '' }
          ]} />
        </Card>
        <Card title="Magistrate Remand Orders">
          <Table rows={d.remands} empty="No remand granted." cols={[
            { h: 'From', f: r => fmtDT(r.remand_from) }, { h: 'Days', k: 'days_granted' }, { h: 'Until', f: r => fmtDT(r.remand_until) },
            { h: 'Magistrate', k: 'magistrate' }, { h: 'Order', k: 'order_note', cls: 'small' }
          ]} />
        </Card>
      </>)}

      {tab === 'Bail Records' && (
        <Card title="Court Bail Records (Separate from Investigation Status)" action={btn(isInvest && suspects.length > 0, 'Record Bail Application', 'bailApp')}>
          <p className="note" style={{ marginTop: 0 }}>Only court bail outcomes are recorded here. CaseVault never grants or denies bail. Bail court orders can be recorded for any offence including Murder.</p>
          <Table rows={d.bail} empty="No bail petitions recorded." cols={[
            { h: '#', k: 'bail_id' }, { h: 'Accused', f: r => <b>{r.accused_name}</b> }, { h: 'Type', k: 'bail_type' },
            { h: 'Court', k: 'court_name' }, { h: 'Applied', f: r => fmtDate(r.application_date) },
            { h: 'Court Decision', f: r => <Pill kind={r.decision === 'Granted' ? 'green' : r.decision === 'Rejected' ? 'red' : 'amber'}>{r.decision}</Pill> },
            { h: 'Decided On', f: r => fmtDate(r.decided_on) }, { h: 'Conditions', k: 'conditions_note', cls: 'small' },
            { h: '', f: r => r.decision === 'Pending' ? btn(isInvest, 'Record Court Decision', 'bailDec', r) : '' }
          ]} />
        </Card>)}

      {tab === 'Final Report' && (
        <Card title="Final Reports (CrPC s.173)" action={btn(isInvest, 'Prepare Final Report', 'report')}>
          <p className="note" style={{ marginTop: 0 }}>
            Workflow: IO prepares final report → SHO forwards → SDPO (DSP or above) reviews → Magistrate decision is recorded.
            An officer cannot review or approve their own report.{inCustody ? ' Closing is blocked while a suspect is in custody.' : ''}
          </p>
          <Table rows={d.reports} empty="No final report yet." cols={[
            { h: '#', k: 'report_id' }, { h: 'Type', k: 'report_type' },
            { h: 'Prepared (IO)', f: r => <span>{fmtDate(r.prepared_at)}<div className="muted small">{r.prepared_by_name}</div></span> },
            { h: 'Forwarded (SHO)', f: r => r.forwarded_at ? <span>{fmtDate(r.forwarded_at)}<div className="muted small">{r.forwarded_by_name}</div></span> : <Pill kind="amber">Not forwarded</Pill> },
            { h: 'Reviewed (SDPO)', f: r => r.checked_at ? <span>{fmtDate(r.checked_at)}<div className="muted small">{r.checked_by_name}</div></span> : <Pill kind="amber">Awaiting SDPO</Pill> },
            { h: 'Magistrate', f: r => <span><Pill>{r.magistrate_decision}</Pill>{r.decided_on && <div className="muted small">{fmtDate(r.decided_on)}</div>}</span> },
            { h: 'Summary', k: 'summary', cls: 'small' },
            { h: '', f: r => (
              <div className="row-actions">
                {!r.forwarded_at && !r.checked_at && btn(isCommand, 'Forward (SHO)', 'forward', r)}
                {!r.checked_at && btn(isSDPOPlus, 'Review (SDPO)', 'check', r)}
                {r.checked_at && r.magistrate_decision === 'Pending' && btn(isCommand, 'Magistrate Order', 'decision', r, 'btn sm ghost')}
              </div>
            ) }
          ]} />
        </Card>)}

      {tab === 'Court' && (
        <Card title="Court Hearings" action={btn(isInvest, 'Schedule Hearing', 'hearing')}>
          <Table rows={d.hearings} empty="No hearings scheduled." cols={[
            { h: 'Date', f: r => <b>{fmtDate(r.hearing_date)}</b> }, { h: 'Court', k: 'court_name' }, { h: 'Purpose', k: 'purpose' },
            { h: 'Status', f: r => <Pill>{r.status}</Pill> }, { h: 'Outcome', k: 'outcome_note', cls: 'small' },
            { h: '', f: r => r.status === 'Scheduled' ? btn(isInvest, 'Record outcome', 'hearingOutcome', r) : '' }
          ]} />
        </Card>)}

      {tab === 'Related Cases' && (
        <Card title="Linked Cases & IO Coordination (FIRs Never Merged)" action={btn(isInvest, 'Link Related Case', 'link')}>
          <Table rows={d.links} empty="No linked cases." cols={[
            { h: 'Related Case', f: r => <a className="link" href={'#/case/' + r.related_case_id}><b>Case {r.related_case_id}</b></a> },
            { h: 'Link Type', k: 'link_type' },
            { h: 'Status', f: r => <Pill>{r.status}</Pill> },
            { h: 'Linked By', k: 'linked_by_name' },
            { h: 'Approved By', k: 'approved_by_name' },
            { h: 'Coordination Note', k: 'coordination_note', cls: 'small' }
          ]} />
        </Card>)}

      {tab === 'JIT / Team' && (
        <Card title="Specialized Team / JIT (High & Critical Priority Only)" action={btn(isCommand && ['High', 'Critical'].includes(c.priority), 'Add JIT / Team Member', 'team')}>
          <p className="note" style={{ marginTop: 0 }}>Constituting a Specialized Team or JIT requires a High or Critical priority case and both SHO and SP-level approval.</p>
          <Table rows={d.teams} empty="No specialized team or JIT constituted for this case." cols={[
            { h: 'Type', f: r => <Pill kind="amber">{r.team_type}</Pill> },
            { h: 'Officer', f: r => <b>{r.officer_name}</b> },
            { h: 'Rank', k: 'rank_name' },
            { h: 'Team Role', k: 'team_role' },
            { h: 'SHO Approval', k: 'sho_approver_name' },
            { h: 'SP Approval', k: 'sp_approver_name' },
            { h: 'Formed', f: r => fmtDate(r.formed_at) },
            { h: 'Note', k: 'note', cls: 'small' }
          ]} />
        </Card>)}

      {tab === 'Evidence' && (
        <Card title="Evidence">
          <Table rows={d.evidence} empty="No evidence collected." cols={[
            { h: '#', k: 'evidence_id' }, { h: 'Item', k: 'description' },
            { h: 'Collected', f: r => fmtDT(r.collected_at) }, { h: 'Holder', k: 'holder' },
            { h: 'Status', f: r => <Pill>{r.disposition_status}</Pill> }
          ]} />
        </Card>)}

      {tab === 'Updates' && (
        <Card title="Investigation Updates">
          <Table rows={d.updates} empty="No updates." cols={[
            { h: 'When', f: r => fmtDT(r.updated_at) }, { h: 'Officer', k: 'officer_name' }, { h: 'Update', k: 'update_note' }
          ]} />
        </Card>)}

      {form}
    </>
  );
}
