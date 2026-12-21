import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, Confirm, useData, Loading, fmtDate, fmtDT, today } from '../ui';
import { MediaAttachModal, AttachmentViewer } from '../MediaTools';
import PfsaPanel from './PfsaPanel';
import PrintDocuments from '../PrintDocuments';
import CaseLinkGraph from '../CaseLinkGraph';
import { CasePoBanner } from './WarrantsPO';

const opts = (list, v, l) => list.map(x => ({ value: x[v], label: typeof l === 'function' ? l(x) : x[l] }));

export default function CaseDetail({ id, user, perms, activeCode }) {
  const isOpsCmd = ['SDPO', 'SP_OPS', 'DIG_OPS'].includes(activeCode);
  const s = useData(isOpsCmd ? ('/cases/' + id + '/summary') : ('/cases/' + id));
  const xfer = useData(isOpsCmd ? null : ('/cases/' + id + '/transfers'));
  const lk = useData(isOpsCmd ? null : '/lookups');
  const [tab, setTab] = useState('Overview');
  const [modal, setModal] = useState(null);
  const [printDoc, setPrintDoc] = useState(null);
  const [msg, setMsg] = useState('');

  if (isOpsCmd || s.data?.summary_only) {
    if (!s.data) return <Loading state={s} />;
    const c = s.data.case;
    return (
      <Card
        title={`Case ${c.case_id} — Summary View`}
        action={<a className="btn sm ghost" href="#/cases">Back to Case Summaries</a>}
      >
        <p className="note" style={{ marginTop: 0 }}>
          Operations Command ({user?.designation_name || activeCode}) has read-only summary visibility under Police Order 2002 dual-wing separation. Investigation diaries, s.161 statements, participant names, evidence, and final reports are restricted to the Investigation Wing.
        </p>
        <div className="grid g3" style={{ marginTop: 12 }}>
          <div className="card" style={{ marginBottom: 0 }}>
            <div className="muted small">Case ID</div>
            <div style={{ fontSize: 18, fontWeight: 700, marginTop: 4 }}>Case {c.case_id}</div>
          </div>
          <div className="card" style={{ marginBottom: 0 }}>
            <div className="muted small">Station</div>
            <div style={{ fontSize: 16, fontWeight: 600, marginTop: 4 }}>{c.station_name}</div>
            {c.sub_division_name && <div className="muted small">{c.sub_division_name}</div>}
          </div>
          <div className="card" style={{ marginBottom: 0 }}>
            <div className="muted small">Status</div>
            <div style={{ marginTop: 6 }}><Pill>{c.status_name}</Pill></div>
          </div>
          <div className="card" style={{ marginBottom: 0 }}>
            <div className="muted small">Offence / Category</div>
            <div style={{ fontSize: 16, fontWeight: 600, marginTop: 4 }}>{c.category_name}</div>
          </div>
          <div className="card" style={{ marginBottom: 0 }}>
            <div className="muted small">Opened Date</div>
            <div style={{ fontSize: 16, fontWeight: 600, marginTop: 4 }}>{fmtDT(c.opened_at)}</div>
          </div>
        </div>
      </Card>
    );
  }

  if (!s.data || !lk.data) return <Loading state={s.error ? s : lk} />;

  const d = s.data, c = d.case, L = lk.data;
  const has = code => Boolean(perms && perms.has(code));
  const hasAny = (...codes) => codes.some(code => has(code));

  const canAssign    = hasAny('case.assign', 'case.reassign');
  const canClose     = has('case.close');
  const canStatus    = hasAny('case.status', 'case.close', 'case.update_diary');
  const canDiary     = has('case.update_diary');
  const canSuspect   = has('suspect.identify');
  const canSummons   = hasAny('summons.issue', 'summons.approve');
  const canStmt      = has('statement.record');
  const canArrest    = hasAny('arrest.record', 'custody.record_entry', 'custody.supervise');
  const canProd      = hasAny('custody.record_production', 'custody.supervise');
  const canRemand    = hasAny('remand.apply', 'custody.supervise');
  const canEndCust   = hasAny('arrest.record', 'custody.record_exit', 'custody.supervise');
  const canBail      = hasAny('bail.record', 'finalreport.review');
  const canPrepFR    = has('finalreport.prepare');
  const canFwdFR     = has('finalreport.forward');
  const canRevFR     = has('finalreport.review');
  const canAppFR     = has('finalreport.approve');
  const canMagDec    = hasAny('finalreport.forward', 'finalreport.review', 'finalreport.approve');
  const canHearing   = hasAny('hearing.record', 'case.status');
  const canLink      = hasAny('case.link', 'case.status');
  const canTeam      = has('team.create');
  const canConfirmLk = hasAny('case.status', 'case.reassign');
  const canCollect   = has('evidence.collect');
  const canEvidAct   = hasAny('evidence.custody', 'evidence.collect');
  const canEvidXfer  = hasAny('evidence.custody', 'evidence.collect', 'case.assign');
  const canReqXfer   = hasAny('case.assign', 'case.reassign', 'case.status', 'case.update_diary', 'finalreport.forward', 'finalreport.review', 'finalreport.approve');
  const canPrintFir  = hasAny('fir.view', 'case.update_diary', 'station.read', 'subdivision.read', 'district.read');
  const canPrintSmn  = hasAny('summons.issue', 'summons.approve', 'station.read', 'subdivision.read', 'district.read');
  const canPrintChl  = hasAny('case.update_diary', 'finalreport.prepare', 'finalreport.forward', 'finalreport.review', 'finalreport.approve', 'station.read', 'subdivision.read', 'district.read');
  const canPrintCus  = hasAny('custody.view_board', 'custody.supervise', 'arrest.record', 'station.read', 'subdivision.read', 'district.read');

  const post = (path, body) => api(path, { method: 'POST', body });
  const open = m => setModal(m);
  const close = ok => { setModal(null); if (ok) { setMsg('Saved.'); s.reload(); xfer.reload(); } };
  const caseId = c.case_id;
  const xferData = xfer.data || { transfers: [], approved_count: 0, has_pending: false, next_transfer_number: 1, next_board_level: 'SP Investigation' };
  const xferList = xferData.transfers || [];
  const suspects = d.participants.filter(p => p.role_in_case === 'Suspect');
  const inCustody = d.custody.some(x => x.status === 'In Custody');
  const shosAndAbove = L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 4);
  const spOfficers   = L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 7);

  const statusChoices = canClose
    ? ['Investigation In Progress', 'Suspect Identified', 'Arrested', 'Awaiting Court Proceedings',
       'Challan Submitted', 'Untraced', 'Cancellation Recommended', 'On Hold', 'Under Investigation', 'Closed', 'Reopened']
    : ['Investigation In Progress', 'Suspect Identified', 'Arrested', 'Awaiting Court Proceedings',
       'Challan Submitted', 'Untraced', 'Cancellation Recommended', 'On Hold', 'Under Investigation'];

  const forms = {
    assign: <FormModal title="Assign / Reassign Investigation Officer" sub={'Case ' + caseId + ' (ASI+ normal, SI+ serious, Inspector+/JIT for Murder)'} submit="Assign" onClose={close}
      fields={[
        { name: 'officer_id', label: 'Officer (ASI or above)', type: 'select', required: true, options: opts(L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 3), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.branch} · ${o.station_name})`) },
        { name: 'assignment_type', label: 'Role on case', type: 'select', required: true, options: [{ value: 'Primary', label: 'Primary Investigation Officer (IO)' }, { value: 'Support', label: 'Support Officer' }] },
        { name: 'start_date', label: 'Start date', type: 'date' }
      ]}
      initial={{ start_date: today() }} onSubmit={v => post('/cases/' + caseId + '/assign', v)} />,

    status: <FormModal title="Change case status" sub={'Case ' + caseId + ', currently ' + c.status_name} submit="Save status" onClose={close}
      fields={[
        { name: 'new_status', label: 'New status', type: 'select', required: true, options: statusChoices.map(x => ({ value: x, label: x })) },
        ...(canClose ? [{ name: 'closure_outcome', label: 'Closure outcome (only when closing)', type: 'select', options: ['Solved', 'Unsolved', 'Withdrawn', 'Insufficient Evidence'].map(x => ({ value: x, label: x })) }] : []),
        { name: 'note', label: 'Note', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/status', v)} />,

    diary: <FormModal title="Add Case Diary Update (Zimni)" sub={'Case ' + caseId + ' — assigned Investigation Officer diary entry'} submit="Save diary entry" onClose={close}
      fields={[{ name: 'update_note', label: 'Investigation Diary Note *', type: 'textarea', required: true }]}
      onSubmit={v => post('/cases/' + caseId + '/diary', v)} />,

    suspect: <FormModal title="Identify Suspect" sub={'Case ' + caseId + ' — link or register suspect on this assigned case'} submit="Record suspect" onClose={close}
      fields={[
        { name: 'full_name', label: 'Suspect Full Name *', required: true },
        { name: 'national_id', label: 'CNIC / National ID (optional)' },
        { name: 'alias', label: 'Alias / Known As (optional)' }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/suspects', v)} />,

    summons: <FormModal title="Issue summons" sub="Calls a participant to appear. Requires assigned IO (summons.issue) or in-scope SHO (summons.approve)." submit="Issue summons" onClose={close}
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

    statement: <FormModal title="Record Statement (CrPC s.161 / s.164)" sub="Assigned IO only. Statements are immutable once recorded; Confession-164 requires naming a Magistrate or Court." submit="Save statement" onClose={close}
      initial={{ statement_type: 'Witness-161' }}
      fields={[
        { name: 'participant_id', label: 'Participant', type: 'select', required: true, options: opts(d.participants, 'participant_id', p => p.full_name + ' (' + p.role_in_case + ')') },
        { name: 'statement_type', label: 'Statement Type', type: 'select', required: true, options: [
          { value: 'Witness-161', label: 'Witness-161 (CrPC s.161)' },
          { value: 'Suspect-161', label: 'Suspect-161 (CrPC s.161)' },
          { value: 'Complainant-161', label: 'Complainant-161 (CrPC s.161)' },
          { value: 'Confession-164', label: 'Confession-164 (CrPC s.164 — Magistrate/Court required)' }
        ] },
        { name: 'court_id', label: 'Court (required for Confession-164 unless Magistrate named)', type: 'select', options: opts(L.courts, 'court_id', x => `${x.court_name} (${x.court_type})`) },
        { name: 'magistrate_name', label: 'Magistrate Name (required for Confession-164 unless Court selected)', placeholder: 'e.g. Judicial Magistrate Section 30, Lahore' },
       { name: 'statement_text', label: 'Statement text / summary', type: 'textarea', required: true, voice: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/statements', v)} />,

    custody: <FormModal title="Start custody (Arrest / Lock-Up Entry)" sub="Police custody is limited to 24 hours (CrPC s.61) before production before a Magistrate." submit="Record arrest" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Suspect', type: 'select', required: true, options: opts(suspects, 'participant_id', p => p.full_name) },
        { name: 'grounds', label: 'Grounds of arrest', type: 'textarea', required: true },
        { name: 'arrested_at', label: 'Arrest time (leave empty for now)', type: 'datetime' }
      ]}
      onSubmit={v => post('/custody', v)} />,

    production: m => <FormModal title="Record Magistrate Production (s.61)" sub={m.full_name + ' — log production before Area Magistrate within 24 hours'} submit="Save production" onClose={close}
      fields={[
        { name: 'court_id', label: 'Magistrate Court', type: 'select', required: true, options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'production_note', label: 'Production Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/custody/' + m.custody_id + '/production', v)} />,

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

    report: <FormModal title="Prepare Final Report (CrPC s.173)" sub="Assigned IO prepares the report; In-Charge Investigation forwards it; DSP Investigation reviews it; SP / DIG Investigation approves; Magistrate decides." submit="Prepare report" onClose={close}
      fields={[
        { name: 'report_type', label: 'Outcome Type', type: 'select', required: true,
          options: ['Challan', 'Untraced', 'Cancellation Recommended', 'Insufficient Evidence Against a Suspect'].map(x => ({ value: x, label: x })) },
        { name: 'summary', label: 'Findings summary', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/final-reports', v)} />,

    forward: m => <Confirm title="Forward Final Report to DSP Investigation" text={`Confirm In-Charge Investigation forwarding of ${m.report_type} report #${m.report_id} to DSP Investigation for review.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/forward', {})} />,
    check:   m => <Confirm title="DSP Investigation Review of Final Report" text={`Confirm DSP Investigation / SP Investigation review of ${m.report_type} report #${m.report_id}.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/check', {})} />,
    approve: m => <Confirm title="SP / DIG Investigation Final Approval" text={`Confirm SP Investigation / DIG Investigation district approval of reviewed ${m.report_type} report #${m.report_id}.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/approve', {})} />,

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
        { name: 'status', label: 'Link Status', type: 'select', required: true, options: (canConfirmLk ? ['Active', 'Confirmed'] : ['Active']).map(x => ({ value: x, label: x })) },
        { name: 'coordination_note', label: 'IO Coordination Note', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/links', v)} />,

    team: <FormModal title="Add Specialized Team / JIT Member" sub="Allowed for High or Critical priority cases only. Requires SHO and SP (team.create) approval." submit="Add member" onClose={close}
      fields={[
        { name: 'team_type', label: 'Team Type', type: 'select', required: true, options: [{ value: 'JIT', label: 'JIT (Joint Investigation Team)' }, { value: 'Specialized Team', label: 'Specialized Team' }] },
        { name: 'officer_id', label: 'Officer', type: 'select', required: true, options: opts(L.officers.filter(o => o.duty_status === 'Active'), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.station_name})`) },
        { name: 'team_role', label: 'Role in Team', required: true, placeholder: 'e.g. JIT Lead, Co-Investigator, Forensics Liaison' },
        { name: 'sho_approved_by', label: 'SHO Approval', type: 'select', required: true, options: opts(shosAndAbove, 'officer_id', o => `${o.full_name} (${o.designation_name || o.rank_name})`) },
        { name: 'sp_approved_by', label: 'SP-Level Approval (SP+)', type: 'select', required: true, options: opts(spOfficers, 'officer_id', o => `${o.full_name} (${o.rank_name})`) },
        { name: 'note', label: 'Order Note', type: 'textarea' }
      ]}
      initial={{ sp_approved_by: user.officer_id }}
      onSubmit={v => post('/cases/' + caseId + '/teams', v)} />,

    collectEvid: <FormModal title="Collect Physical Evidence" sub={'Case ' + caseId + ' — assigned IO becomes initial holder in chain of custody.'} submit="Collect evidence" onClose={close}
      fields={[
        { name: 'description', label: 'Evidence Description *', type: 'textarea', required: true, placeholder: 'e.g. Sealed CCTV hard drive recovered from Liberty Market shop #14' },
        { name: 'location_id', label: 'Collection Location (optional)', type: 'select', options: opts(L.locations.filter(l => l.station_id === c.station_id), 'location_id', l => `${l.area_name} — ${l.address}`) }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/evidence', v)} />,

    transferEvid: m => <FormModal title={`Transfer Evidence #${m.evidence_id}`} sub={`${m.description} (Current holder: ${m.holder}). Chain of custody is immutable.`} submit="Record handover" onClose={close}
      fields={[
        { name: 'to_officer_id', label: 'Receiving Active Officer *', type: 'select', required: true, options: opts(L.officers.filter(o => o.duty_status === 'Active' && o.officer_id !== m.current_holder_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.designation_name || o.branch} · ${o.station_name})`) },
        { name: 'authorized_by', label: 'SHO Authorization (required if holder is On Leave)', type: 'select', options: opts(shosAndAbove, 'officer_id', o => `${o.full_name} (${o.designation_name || o.rank_name})`) },
        { name: 'reason', label: 'Reason for Handover *', type: 'textarea', required: true }
      ]}
      initial={{ authorized_by: m.current_holder_id !== user.officer_id && canAssign ? user.officer_id : '' }}
      onSubmit={v => post('/evidence/' + m.evidence_id + '/transfer', { ...v, from_officer_id: m.current_holder_id })} />,

    dispEvid: m => <FormModal title={`Update Evidence #${m.evidence_id} Disposition`} sub={m.description} submit="Save disposition" onClose={close}
      fields={[{ name: 'new_status', label: 'New Disposition Status', type: 'select', required: true, options: ['In Lab', 'Sent to Court', 'Returned', 'Destroyed'].map(x => ({ value: x, label: x })) }]}
      onSubmit={v => post('/evidence/' + m.evidence_id + '/disposition', v)} />,

    attachEvid: m => <MediaAttachModal caseId={caseId} targetKind="evidence" targetId={m.evidence_id}
      targetLabel={`Evidence #${m.evidence_id}: ${m.description}`} defaultMode="upload" onClose={close} />,

    attachStmt: m => <MediaAttachModal caseId={caseId} targetKind="statement" targetId={m.statement_id}
      targetLabel={`s.161 Statement #${m.statement_id} (${m.participant_name})`} defaultMode="record" onClose={close} />,

    requestTransfer: <FormModal
      title="Request Change of Investigation (Art. 18-A)"
      sub={`Case ${caseId} · Transfer #${xferData.next_transfer_number || '-'} will be routed to ${xferData.next_board_level || 'Board'} Standing Board (max 3 transfers under Police Order 2002 Art. 18-A).`}
      submit="Submit Art. 18-A Request"
      onClose={close}
      fields={[
        { name: 'requested_by_party', label: 'Requested By Party', type: 'select', required: true,
          options: ['Complainant', 'Accused', 'Officer'].map(x => ({ value: x, label: x })) },
        { name: 'to_officer_id', label: 'Proposed Incoming Primary IO (optional; Board may choose)', type: 'select',
          options: opts(L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 3 && o.officer_id !== c.primary_officer_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.branch} · ${o.station_name})`) },
        { name: 'reason', label: 'Grounds / Reason for Transfer Request', type: 'textarea', required: true, placeholder: 'State specific grounds alleging bias, delay, or need for impartial investigation...' }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/transfers', v)} />,

    decideTransfer: m => <FormModal
      title={`Art. 18-A Standing Board Decision — Transfer #${m.transfer_number}`}
      sub={`Board: ${m.board_level} · Case ${caseId} · Requested by ${m.requested_by_party} (${m.requested_by_name}). Self-approval is prohibited.`}
      submit="Record Board Order"
      onClose={close}
      initial={{ decision: 'Approved', to_officer_id: m.to_officer_id || '' }}
      fields={[
        { name: 'decision', label: 'Board Order', type: 'select', required: true,
          options: [{ value: 'Approved', label: 'Approved — Atomically Transfer Primary IO' }, { value: 'Rejected', label: 'Rejected — Retain Current IO' }] },
        { name: 'to_officer_id', label: 'Incoming Primary IO (required if Approved; ASI+ / SI+ serious / Insp+ Murder)', type: 'select',
          options: opts(L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 3 && o.officer_id !== m.from_officer_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.branch} · ${o.station_name})`) },
        { name: 'decision_note', label: 'Standing Board Order / Reason', type: 'textarea', required: true, placeholder: 'Enter official Standing Board order remarks...' }
      ]}
      onSubmit={v => post('/transfers/' + m.transfer_id + '/decide', v)} />
  };

  const form = modal && (typeof forms[modal.k] === 'function' ? forms[modal.k](modal.row) : forms[modal.k]);
  const btn = (allowed, label, k, row, cls = 'btn sm') => allowed && <button className={cls} onClick={() => open({ k, row })}>{label}</button>;

  const switchTab = t => { setTab(t); setModal(null); };

  // Compute live progress across the 5 real Pakistani police investigation stages
  const hasFir       = Boolean(c.fir_label);
  const hasInvWork   = Boolean(c.primary_officer) && ((d.statements?.length || 0) + (d.evidence?.length || 0) + (d.updates?.length || 0) > 0);
  const hasCustody   = (d.custody?.length || 0) > 0 || (d.bail?.length || 0) > 0;
  const hasReport    = (d.reports?.length || 0) > 0;
  const isClosed     = c.status_name === 'Closed';
  const hasCourt     = (d.hearings?.length || 0) > 0 || ['Challan Submitted', 'Awaiting Court Proceedings', 'Closed'].includes(c.status_name);
  const activeStage  = isClosed ? 5 : hasCourt ? 4 : hasReport ? 3 : hasCustody ? 2 : hasFir ? 1 : 0;

  const stages = [
    { idx: 0, title: 'FIR Registered',   sub: c.fir_label ? `FIR ${c.fir_label} (s.154)` : 'CrPC s.154',     target: 'FIR',              done: hasFir,     tabs: ['FIR'] },
    { idx: 1, title: 'Investigation',    sub: c.primary_officer ? `IO: ${c.primary_officer}` : 'Unassigned', target: 'Statements (s.161)', done: hasInvWork && activeStage > 1, tabs: ['Overview', 'Participants & Summons', 'Statements (s.161)', 'Evidence', 'Related Cases', 'JIT / Team', 'Change of Investigation (Art. 18-A)', 'Updates'] },
    { idx: 2, title: 'Arrest & Custody', sub: inCustody ? 'In Custody (24h/15d)' : `${d.custody?.length || 0} custody · ${d.bail?.length || 0} bail`, target: 'Custody & Remand', done: hasCustody && !inCustody && activeStage > 2, tabs: ['Custody & Remand', 'Bail Records'] },
    { idx: 3, title: 'Challan / s.173',  sub: hasReport ? `${d.reports[0].report_type} (${d.reports[0].magistrate_decision})` : 'Awaiting s.173', target: 'Final Report', done: hasReport && activeStage > 3, tabs: ['Final Report'] },
    { idx: 4, title: 'Court & Closure',  sub: isClosed ? `Closed (${c.closure_outcome || 'Done'})` : `${d.hearings?.length || 0} hearings`, target: 'Court', done: isClosed, tabs: ['Court'] }
  ];

  const dossierGroups = [
    {
      group: 'Case File',
      items: [
        { id: 'Overview',   label: 'Overview' },
        { id: 'FIR',        label: 'FIR (s.154)',       cnt: d.sections?.length || 0 },
        { id: 'Updates',    label: 'Case Diary',        cnt: d.updates?.length || 0 }
      ]
    },
    {
      group: 'Investigation',
      items: [
        { id: 'Participants & Summons', label: 'Participants & Summons', cnt: (d.participants?.length || 0) + (d.summons?.length || 0) },
        { id: 'Statements (s.161)',     label: 'Statements (s.161)',     cnt: d.statements?.length || 0 },
        { id: 'Evidence',               label: 'Evidence & Media',       cnt: d.evidence?.length || 0 },
        { id: 'Related Cases',          label: 'Related Cases',          cnt: d.links?.length || 0 },
        { id: 'JIT / Team',             label: 'JIT / Team',             cnt: d.teams?.length || 0 },
        { id: 'Change of Investigation (Art. 18-A)', label: 'Change of Inv. (Art. 18-A)', cnt: xferList.length, alert: xferData.has_pending }
      ]
    },
    {
      group: 'Custody & Court',
      items: [
        { id: 'Custody & Remand', label: 'Custody & Remand',     cnt: d.custody?.length || 0, alert: inCustody },
        { id: 'Bail Records',     label: 'Bail Records',         cnt: d.bail?.length || 0 },
        { id: 'Final Report',     label: 'Final Report (s.173)', cnt: d.reports?.length || 0 },
        { id: 'Court',            label: 'Court Calendar',       cnt: d.hearings?.length || 0 }
      ]
    }
  ];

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

        <div className="cv-stepper" aria-label="Case lifecycle progress">
          {stages.map(st => {
            const isActive = !st.done && st.idx === activeStage;
            const isSelected = st.tabs.includes(tab);
            return (
              <button
                key={st.idx}
                type="button"
                className={'cv-step' + (st.done ? ' done' : '') + (isActive ? ' active' : '') + (isSelected ? ' selected' : '')}
                onClick={() => switchTab(st.target)}
                title={`Jump to ${st.title}`}
              >
                <span className="cv-step-dot">{st.done ? '✓' : st.idx + 1}</span>
                <span className="cv-step-txt">
                  <span className="cv-step-title">{st.title}</span>
                  <span className="cv-step-sub">{st.sub}</span>
                </span>
              </button>
            );
          })}
        </div>
      </Card>
      {msg && <div className="ok">{msg}</div>}

      <div className="tabs">{TABS.map(t => <button key={t} className={'tab' + (tab === t ? ' on' : '')} onClick={() => { setTab(t); setModal(null); }}>{t}</button>)}</div>

      <CasePoBanner caseId={caseId} />

      <div className="cv-dossier">
        <nav className="cv-dossier-rail" aria-label="Case dossier sections">
          {dossierGroups.map(g => (
            <div key={g.group}>
              <div className="cv-dossier-grp">{g.group}</div>
              {g.items.map(it => (
                <button
                  key={it.id}
                  type="button"
                  className={'cv-dossier-btn' + (tab === it.id ? ' on' : '')}
                  onClick={() => switchTab(it.id)}
                >
                  <span>{it.label}</span>
                  {it.cnt > 0 && (
                    <span className={'cv-dossier-cnt' + (it.alert ? ' alert' : '')}>{it.cnt}</span>
                  )}
                </button>
              ))}
            </div>
          ))}
        </nav>

        <div className="cv-dossier-main">
          <div className="cv-dossier-panel" key={tab}>
      <CasePoBanner caseId={caseId} />
      {tab === 'Overview' && (<>
        <Card title="Case details" action={<div className="row-actions">{c.fir_label && canPrintFir && <button className="btn sm ghost" onClick={() => setPrintDoc({ type: 'fir', id: caseId })}>Print FIR</button>}{btn(canAssign, 'Assign / Reassign IO', 'assign')}{btn(canDiary, 'Add Diary Note', 'diary', null, 'btn sm gold')}{btn(canStatus, 'Change status', 'status', null, 'btn sm ghost')}</div>}>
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
        <Card
          title={c.fir_label ? 'First Information Report ' + c.fir_label + ' (CrPC s.154)' : 'First Information Report'}
          action={c.fir_label && canPrintFir && <button className="btn sm gold" onClick={() => setPrintDoc({ type: 'fir', id: caseId })}>Print FIR</button>}
        >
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
        <Card title="Participants" action={<div className="row-actions">{btn(canSuspect, 'Identify Suspect', 'suspect', null, 'btn sm gold')}{btn(canSummons, 'Issue summons', 'summons')}</div>}>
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
            { h: '', f: r => (
              <div className="row-actions">
                {canPrintSmn && <button className="btn sm ghost" onClick={() => setPrintDoc({ type: 'summons', id: r.summons_id })}>Print Summons</button>}
                {r.status === 'Issued' ? btn(canSummons, 'Record result', 'outcome', r) : ''}
              </div>
            ) }
          ]} />
        </Card>
      </>)}

      {tab === 'Statements (s.161)' && (
        <Card title="Statements (CrPC s.161 & s.164)" action={btn(canStmt, 'Record Statement', 'statement')}>
          <p className="note" style={{ marginTop: 0 }}>s.161 / s.164 text statements and attached voice audio recordings are immutable once saved and protected with a SHA-256 integrity hash. CrPC s.164 confessions require a named Magistrate or Court.</p>
          <Table rows={d.statements} empty="No statements recorded yet." cols={[
            { h: '#', k: 'statement_id' },
            { h: 'Type & Section', f: r => (
              <div>
                <Pill kind={r.statement_type === 'Confession-164' ? 'red' : 'blue'}>{r.statement_type || 'Witness-161'}</Pill>
                <div className="muted small">{r.section_ref}</div>
                {(r.magistrate_name || r.court_name) && <div className="small"><b>Magistrate/Court:</b> {[r.magistrate_name, r.court_name].filter(Boolean).join(' · ')}</div>}
              </div>
            ) },
            { h: 'Person', f: r => <span><b>{r.participant_name}</b> <span className="muted small">({r.role_in_case})</span></span> },
            { h: 'Recorded By (IO)', f: r => <span>{r.recorded_by_name} <span className="muted small">({r.recorded_by_rank})</span></span> },
            { h: 'Date', f: r => fmtDT(r.recorded_at) },
            { h: 'Summary & Audio Recordings', f: r => {
              const atts = (d.attachments || []).filter(a => a.statement_id === r.statement_id);
              return (
                <div>
                  <div className="small">{r.summary || r.statement_text}</div>
                  {atts.map(a => <AttachmentViewer key={a.attachment_id} item={a} />)}
                </div>
              );
            } },
            { h: '', f: r => btn(canStmt, '+ Audio / File', 'attachStmt', r, 'btn sm gold') }
          ]} />
        </Card>)}

      {tab === 'Custody & Remand' && (<>
        <Card title="Custody (24-Hour Limit s.61)" action={btn(canArrest && suspects.length > 0, 'Record Arrest', 'custody')}>
          <p className="note" style={{ marginTop: 0 }}>Police custody is limited to 24 hours (CrPC s.61). Only a Magistrate can extend it by remand, up to 15 days total (s.167). Overdue custody is flagged for the SHO and SDPO.</p>
          <Table rows={d.custody} empty="No custody records." cols={[
            { h: 'Suspect', f: r => <b>{r.full_name}</b> }, { h: 'Arrested', f: r => fmtDT(r.arrested_at) },
            { h: 'Deadline', f: r => fmtDT(r.current_deadline) }, { h: 'Remand days', k: 'remand_days' },
            { h: 'Produced', f: r => r.produced_before_magistrate_at ? <span>{fmtDT(r.produced_before_magistrate_at)}<div className="muted small">{r.production_court}</div></span> : 'Not yet' },
            { h: 'State', f: r => <Pill>{r.deadline_state}</Pill> },
            { h: 'Status', f: r => <Pill>{r.status}</Pill> },
            { h: '', f: r => (
              <div className="row-actions">
                {canPrintCus && <button className="btn sm ghost" onClick={() => setPrintDoc({ type: 'custody', id: r.custody_id })}>Print Custody Sheet</button>}
                {r.status === 'In Custody' && <>
                  {btn(canProd, 'Production', 'production', r, 'btn sm gold')}
                  {btn(canRemand, 'Remand', 'remand', r)}
                  {btn(canEndCust, 'End', 'endCustody', r, 'btn sm ghost')}
                </>}
              </div>
            ) }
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
        <Card title="Court Bail Records (Separate from Investigation Status)" action={btn(canBail && suspects.length > 0, 'Record Bail Application', 'bailApp')}>
          <p className="note" style={{ marginTop: 0 }}>Only court bail outcomes are recorded here. CaseVault never grants or denies bail. Bail court orders can be recorded for any offence including Murder.</p>
          <Table rows={d.bail} empty="No bail petitions recorded." cols={[
            { h: '#', k: 'bail_id' }, { h: 'Accused', f: r => <b>{r.accused_name}</b> }, { h: 'Type', k: 'bail_type' },
            { h: 'Court', k: 'court_name' }, { h: 'Applied', f: r => fmtDate(r.application_date) },
            { h: 'Court Decision', f: r => <Pill kind={r.decision === 'Granted' ? 'green' : r.decision === 'Rejected' ? 'red' : 'amber'}>{r.decision}</Pill> },
            { h: 'Decided On', f: r => fmtDate(r.decided_on) }, { h: 'Conditions', k: 'conditions_note', cls: 'small' },
            { h: '', f: r => r.decision === 'Pending' ? btn(canBail, 'Record Court Decision', 'bailDec', r) : '' }
          ]} />
        </Card>)}

      {tab === 'Final Report' && (
        <Card title="Final Reports (CrPC s.173)" action={btn(canPrepFR, 'Prepare Final Report', 'report')}>
          <p className="note" style={{ marginTop: 0 }}>
            Workflow: Assigned IO prepares final report → In-Charge Investigation forwards → DSP Investigation reviews → SP / DIG Investigation approves → Magistrate decision is recorded.
            An officer cannot review or approve their own report.{inCustody ? ' Closing is blocked while a suspect is in custody.' : ''}
          </p>
          <Table rows={d.reports} empty="No final report yet." cols={[
            { h: '#', k: 'report_id' }, { h: 'Type', k: 'report_type' },
            { h: 'Prepared (IO)', f: r => <span>{fmtDate(r.prepared_at)}<div className="muted small">{r.prepared_by_name}</div></span> },
            { h: 'Forwarded (IC Inv)', f: r => r.forwarded_at ? <span>{fmtDate(r.forwarded_at)}<div className="muted small">{r.forwarded_by_name}</div></span> : <Pill kind="amber">Not forwarded</Pill> },
            { h: 'Reviewed (DSP Inv)', f: r => r.checked_at ? <span>{fmtDate(r.checked_at)}<div className="muted small">{r.checked_by_name}</div></span> : <Pill kind="amber">Awaiting DSP Inv</Pill> },
            { h: 'Approved (SP/DIG Inv)', f: r => r.approved_at ? <span>{fmtDate(r.approved_at)}<div className="muted small">{r.approved_by_name}</div></span> : <Pill kind="grey">Pending Approval</Pill> },
            { h: 'Magistrate', f: r => <span><Pill>{r.magistrate_decision}</Pill>{r.decided_on && <div className="muted small">{fmtDate(r.decided_on)}</div>}</span> },
            { h: '', f: r => (
              <div className="row-actions">
                {canPrintChl && <button className="btn sm ghost" onClick={() => setPrintDoc({ type: 'challan', id: r.report_id })}>Print Challan</button>}
                {!r.forwarded_at && !r.checked_at && btn(canFwdFR, 'Forward (IC Inv)', 'forward', r)}
                {!r.checked_at && btn(canRevFR, 'Review (DSP Inv)', 'check', r)}
                {r.checked_at && !r.approved_at && btn(canAppFR, 'Approve (SP/DIG Inv)', 'approve', r, 'btn sm gold')}
                {r.checked_at && r.magistrate_decision === 'Pending' && btn(canMagDec, 'Magistrate Order', 'decision', r, 'btn sm ghost')}
              </div>
            ) }
          ]} />
        </Card>)}

      {tab === 'Court' && (
        <Card title="Court Hearings" action={btn(canHearing, 'Schedule Hearing', 'hearing')}>
          <Table rows={d.hearings} empty="No hearings scheduled." cols={[
            { h: 'Date', f: r => <b>{fmtDate(r.hearing_date)}</b> }, { h: 'Court', k: 'court_name' }, { h: 'Purpose', k: 'purpose' },
            { h: 'Status', f: r => <Pill>{r.status}</Pill> }, { h: 'Outcome', k: 'outcome_note', cls: 'small' },
            { h: '', f: r => r.status === 'Scheduled' ? btn(canHearing, 'Record outcome', 'hearingOutcome', r) : '' }
          ]} />
        </Card>)}

      {tab === 'Related Cases' && (<>
        <CaseLinkGraph caseId={caseId} />
        <Card title="Linked Cases & IO Coordination (FIRs Never Merged)" action={btn(canLink, 'Link Related Case', 'link')}>
          <Table rows={d.links} empty="No linked cases." cols={[
            { h: 'Related Case', f: r => <a className="link" href={'#/case/' + r.related_case_id}><b>Case {r.related_case_id}</b></a> },
            { h: 'Link Type', k: 'link_type' },
            { h: 'Status', f: r => <Pill>{r.status}</Pill> },
            { h: 'Linked By', k: 'linked_by_name' },
            { h: 'Approved By', k: 'approved_by_name' },
            { h: 'Coordination Note', k: 'coordination_note', cls: 'small' }
          ]} />
        </Card>
      </>)}

      {tab === 'JIT / Team' && (
        <Card title="Specialized Team / JIT (High & Critical Priority Only)" action={btn(canTeam && ['High', 'Critical'].includes(c.priority), 'Add JIT / Team Member', 'team')}>
          <p className="note" style={{ marginTop: 0 }}>Constituting a Specialized Team or JIT requires a High or Critical priority case and both SHO and SP (team.create) approval.</p>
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
        <Card title="Evidence & Chain of Custody" action={btn(canCollect, '+ Collect Evidence', 'collectEvid', null, 'btn sm gold')}>
          <p className="note" style={{ marginTop: 0 }}>Physical exhibit records and attached digital files (photos, forensic PDFs, CCTV clips, and live voice notes) are immutable and SHA-256 hashed.</p>
          <Table rows={d.evidence} empty="No evidence collected." cols={[
            { h: '#', k: 'evidence_id' },
            { h: 'Item & Digital Attachments', f: r => {
              const atts = (d.attachments || []).filter(a => a.evidence_id === r.evidence_id);
              return (
                <div>
                  <div>{r.description}</div>
                  {atts.map(a => <AttachmentViewer key={a.attachment_id} item={a} />)}
                </div>
              );
            } },
            { h: 'Collected', f: r => fmtDT(r.collected_at) }, { h: 'Holder', k: 'holder' },
            { h: 'Status', f: r => <Pill>{r.disposition_status}</Pill> },
            { h: '', f: r => (
              <div className="row-actions">
                {btn(canEvidAct, '+ Upload / Audio', 'attachEvid', r, 'btn sm gold')}
                {['In Custody', 'In Lab'].includes(r.disposition_status) && btn(canEvidXfer, 'Transfer', 'transferEvid', r, 'btn sm')}
                {['In Custody', 'In Lab'].includes(r.disposition_status) && btn(canEvidAct, 'Disposition', 'dispEvid', r, 'btn sm ghost')}
              </div>
            ) }
          ]} />
        </Card>)}

      {tab === 'Evidence' && <PfsaPanel caseId={caseId} evidence={d.evidence} perms={perms} />}
      {tab === 'Change of Investigation (Art. 18-A)' && (
        <Card
          title="Change of Investigation Board (Police Order 2002, Article 18-A)"
          action={
            <div className="row-actions">
              <Pill kind={xferData.approved_count >= 3 ? 'red' : 'blue'}>Approved Transfers: {xferData.approved_count} / 3</Pill>
              {xferData.next_board_level && !xferData.has_pending && (
                <Pill kind="amber">Next Board: {xferData.next_board_level}</Pill>
              )}
              {!isClosed && !xferData.has_pending && xferData.approved_count < 3 && btn(canReqXfer, '+ Request Change of Investigation', 'requestTransfer', null, 'btn sm gold')}
            </div>
          }
        >
          <p className="note" style={{ marginTop: 0 }}>
            Under <b>Police Order 2002 Article 18-A</b>, investigation may be changed at most 3 times:
            <b> 1st</b> by the District Standing Board (<b>SP Investigation</b>, rank ≥ 7),
            <b> 2nd</b> by the Regional/Capital Board (<b>DIG Investigation</b>, rank ≥ 9), and
            <b> 3rd</b> only by the Provincial Board (<b>IGP</b>, rank 11). Self-approval is blocked and serious-offence / Murder rank rules are enforced atomically.
          </p>
          <Table
            rows={xferList}
            empty="No Change of Investigation requests filed for this case."
            cols={[
              { h: 'Transfer #', f: r => <b>#{r.transfer_number}</b> },
              { h: 'Standing Board', f: r => <Pill kind={r.transfer_number === 3 ? 'red' : r.transfer_number === 2 ? 'amber' : 'blue'}>{r.board_level}</Pill> },
              { h: 'Requested By', f: r => <span><b>{r.requested_by_party}</b><div className="muted small">Logged by {r.requested_by_name} · {fmtDate(r.requested_at)}</div></span> },
              { h: 'IO Change', f: r => <span>{r.from_officer_name || 'Unassigned'} → <b>{r.to_officer_name || 'Board to Assign'}</b></span> },
              { h: 'Reason', k: 'reason', cls: 'small' },
              { h: 'Status', f: r => <Pill kind={r.status === 'Approved' ? 'green' : r.status === 'Rejected' ? 'red' : 'amber'}>{r.status}</Pill> },
              { h: 'Board Order', f: r => r.decided_by_name
                ? <span><b>{r.decided_by_name}</b> ({r.decided_by_rank})<div className="muted small">{fmtDate(r.decided_at)}{r.decision_note ? ' · ' + r.decision_note : ''}</div></span>
                : <span className="muted small">Awaiting {r.board_level}</span> },
              { h: '', f: r => r.can_decide ? btn(true, 'Decide (Board)', 'decideTransfer', r, 'btn sm gold') : '' }
            ]}
          />
        </Card>
      )}

      {tab === 'Updates' && (
        <Card title="Investigation Updates & Case Diary" action={btn(canDiary, 'Add Diary Note', 'diary', null, 'btn sm gold')}>
          <Table rows={d.updates} empty="No updates." cols={[
            { h: 'When', f: r => fmtDT(r.updated_at) }, { h: 'Officer', k: 'officer_name' }, { h: 'Update', k: 'update_note' }
          ]} />
        </Card>)}
          </div>
        </div>
      </div>

      {form}
      {printDoc && <PrintDocuments docType={printDoc.type} docId={printDoc.id} query={printDoc.query || ''} onClose={() => setPrintDoc(null)} />}
    </>
  );
}
