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
  const canSubPros   = has('prosecution.submit');
  const canProsRev   = has('prosecution.review');
  const canProsFile  = has('prosecution.file_court');
  const canJudDisp   = has('case.judicial_dispose');
  const canMagDec    = hasAny('finalreport.forward', 'finalreport.review', 'finalreport.approve', 'prosecution.file_court');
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
  const xferData = xfer.data || { transfers: [], approved_count: 0, decided_tiers: 0, has_pending: false, next_transfer_number: 1, next_board_level: 'District Standing Board (DIG Inv)' };
  const xferList = xferData.transfers || [];
  const prosReviews = d.prosecutionReviews || [];
  const suspects = d.participants.filter(p => p.role_in_case === 'Suspect');
  const inCustody = d.custody.some(x => x.status === 'In Custody');
  const shosAndAbove = L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 4);
  const spOfficers   = L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 7);

  // Bail is tracked per suspect (never as whole-case status); judicial verdicts use Record Judicial Disposition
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

    statement: <FormModal title="Record s.161 Statement / Attach Certified s.164 Confession" sub="CrPC s.161 statements are recorded by the assigned IO. CrPC s.164 confessions are recorded solely by a Judicial Magistrate — police only log/attach the certified judicial record." submit="Save statement" onClose={close}
      initial={{ statement_type: 'Witness-161' }}
      fields={[
        { name: 'participant_id', label: 'Participant', type: 'select', required: true, options: opts(d.participants, 'participant_id', p => p.full_name + ' (' + p.role_in_case + ')') },
        { name: 'statement_type', label: 'Statement Type', type: 'select', required: true, options: [
          { value: 'Witness-161', label: 'Witness-161 (Police IO under CrPC s.161)' },
          { value: 'Suspect-161', label: 'Suspect-161 (Police IO under CrPC s.161)' },
          { value: 'Complainant-161', label: 'Complainant-161 (Police IO under CrPC s.161)' },
          { value: 'Confession-164', label: 'Confession-164 (Recorded by Judicial Magistrate — Police Logs Certified Copy)' }
        ] },
        { name: 'court_id', label: 'Court (required for Confession-164 unless Magistrate named)', type: 'select', options: opts(L.courts, 'court_id', x => `${x.court_name} (${x.court_type})`) },
        { name: 'magistrate_name', label: 'Judicial Magistrate Name (required for Confession-164 unless Court selected)', placeholder: 'e.g. Judicial Magistrate Section 30, Lahore' },
        { name: 'magistrate_order_ref', label: 'Certified Magistrate Order / Exhibit Ref (for s.164)', placeholder: 'e.g. S164-JM-2026-041' },
        { name: 'statement_text', label: 'Statement text / certified summary', type: 'textarea', required: true, voice: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/statements', v)} />,

    custody: <FormModal title="Start custody (Arrest / Lock-Up Entry)" sub="Police custody is limited to 24 hours (CrPC s.61) before production before a Magistrate." submit="Record arrest" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Suspect', type: 'select', required: true, options: opts(suspects, 'participant_id', p => p.full_name) },
        { name: 'grounds', label: 'Grounds of arrest *', type: 'textarea', required: true },
        { name: 'lockup_register_no', label: 'Lock-Up Register No (optional — auto-generated if blank)', placeholder: 'e.g. LKUP-1-2026-0014' },
        { name: 'arrested_at', label: 'Arrest time (leave empty for now)', type: 'datetime' },
        { name: 'delay_exception_reason', label: 'CrPC s.61 Journey / Exception Note (optional)', placeholder: 'Only if lawful transit exception applies' }
      ]}
      onSubmit={v => post('/custody', v)} />,

    production: m => <FormModal title="Record Magistrate Production (s.61)" sub={m.full_name + ' — log production before Area Magistrate within 24 hours'} submit="Save production" onClose={close}
      fields={[
        { name: 'court_id', label: 'Magistrate Court', type: 'select', required: true, options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'production_note', label: 'Production Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/custody/' + m.custody_id + '/production', v)} />,

    remand: m => <FormModal title="Record Magistrate Remand Order (CrPC s.167)" sub={m.full_name + '. Police cannot grant remand: Magistrate/Court AND verified Court Order No are mandatory (max 15 days total physical remand).'} submit="Record remand order" onClose={close}
      initial={{ order_date: today(), remand_type: 'Physical Remand', court_id: (L.courts && L.courts[0]?.court_id) || 1 }}
      fields={[
        { name: 'days', label: 'Days granted (1 to 15) *', type: 'number', required: true },
        { name: 'remand_type', label: 'Remand Type', type: 'select', required: true, options: [{ value: 'Physical Remand', label: 'Physical Remand (Police Custody)' }, { value: 'Judicial Remand', label: 'Judicial Remand' }] },
        { name: 'court_id', label: 'Authorizing Magistrate Court *', type: 'select', required: true, options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'magistrate', label: 'Magistrate Name *', required: true, placeholder: 'e.g. Judicial Magistrate Section 30 Lahore' },
        { name: 'court_order_no', label: 'Verified Court Order No *', required: true, placeholder: 'e.g. REM-JM-2026-0118' },
        { name: 'order_date', label: 'Order Authorization Date', type: 'date' },
        { name: 'order_note', label: 'Magistrate Order Terms', type: 'textarea' }
      ]}
      onSubmit={v => post('/custody/' + m.custody_id + '/remand', v)} />,

    endCustody: m => <FormModal title="End Police Custody" sub={m.full_name} submit="End custody" onClose={close}
      initial={{ outcome: 'Sent to Judicial Custody', release_type: 'Judicial Custody Transfer' }}
      fields={[
        { name: 'outcome', label: 'Outcome', type: 'select', required: true, options: [{ value: 'Released', label: 'Released' }, { value: 'Sent to Judicial Custody', label: 'Sent to Judicial Custody (Prison)' }] },
        { name: 'release_type', label: 'Legal Basis / Release Type', type: 'select', options: ['Judicial Custody Transfer', 'Court Bail', 'Personal Bond s.169', 'Discharge by Magistrate', 'Other Lawful Release'].map(x => ({ value: x, label: x })) },
        { name: 'judicial_prison_name', label: 'Receiving Prison / Jail (if Judicial Custody)', placeholder: 'e.g. District Jail (Camp Jail), Lahore / Central Jail Kot Lakhpat' },
        { name: 'jail_warrant_no', label: 'Jail Warrant No (if Judicial Custody)', placeholder: 'e.g. JW-LHR-2026-091' },
        { name: 'note', label: 'Order / Release Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/custody/' + m.custody_id + '/end', v)} />,

    bailApp: <FormModal title="Record Bail Application" sub="Records a court bail petition for one specific suspect (does not alter case status). Courts decide bail exclusively." submit="Record application" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Accused (Suspect)', type: 'select', required: true, options: opts(suspects, 'participant_id', p => p.full_name) },
        { name: 'bail_type', label: 'Bail Type', type: 'select', required: true, options: [{ value: 'Pre-arrest', label: 'Pre-arrest' }, { value: 'Post-arrest', label: 'Post-arrest' }] },
        { name: 'court_id', label: 'Court', type: 'select', required: true, options: opts(L.courts, 'court_id', x => `${x.court_name} (${x.court_type})`) },
        { name: 'application_date', label: 'Application Date', type: 'date' },
        { name: 'conditions_note', label: 'Notes', type: 'textarea' }
      ]}
      initial={{ application_date: today() }} onSubmit={v => post('/cases/' + caseId + '/bail', v)} />,

    bailDec: m => <FormModal title="Record Court Bail Decision" sub={`${m.accused_name} · ${m.bail_type} bail at ${m.court_name} (updates only this suspect's bail state)`} submit="Save court order" onClose={close}
      fields={[
        { name: 'decision', label: 'Court Decision', type: 'select', required: true, options: [{ value: 'Granted', label: 'Granted (by Court)' }, { value: 'Rejected', label: 'Rejected (by Court)' }] },
        { name: 'decided_on', label: 'Decided On', type: 'date', required: true },
        { name: 'court_order_no', label: 'Court Bail Order No', placeholder: 'e.g. BAIL-ASJ-2026-304' },
        { name: 'judge_name', label: 'Presiding Judge / Magistrate', placeholder: 'e.g. Additional Sessions Judge Lahore' },
        { name: 'surety_amount', label: 'Surety Bond Amount PKR (if Granted)', type: 'number', placeholder: '100000' },
        { name: 'conditions_note', label: 'Court Conditions / Surety Note', type: 'textarea' }
      ]}
      initial={{ decided_on: today() }} onSubmit={v => post('/bail/' + m.bail_id + '/decision', v)} />,

    report: <FormModal title="Prepare Final Report (CrPC s.173)" sub="7-stage statutory pipeline: IO prepares → In-Charge Inv forwards → DSP Inv reviews → SP/DIG Inv approves → Public Prosecutor scrutinizes (PCPSA 2006 s.9) → Filed in Court → Magistrate decides." submit="Prepare report" onClose={close}
      initial={{ report_stage: 'Complete', report_type: 'Challan' }}
      fields={[
        { name: 'report_stage', label: 'Report Stage (CrPC s.173)', type: 'select', required: true,
          options: [{ value: 'Complete', label: 'Complete Report (within 14 days)' }, { value: 'Interim', label: 'Interim Report (days 15–17 window)' }, { value: 'Supplementary', label: 'Supplementary Challan' }] },
        { name: 'report_type', label: 'Outcome Type', type: 'select', required: true,
          options: ['Challan', 'Untraced', 'Cancellation Recommended', 'Insufficient Evidence Against a Suspect'].map(x => ({ value: x, label: x })) },
        { name: 'summary', label: 'Findings summary *', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/final-reports', v)} />,

    forward: m => <Confirm title="Forward Final Report to DSP Investigation" text={`Confirm In-Charge Investigation forwarding of ${m.report_type} report #${m.report_id} to DSP Investigation for review.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/forward', {})} />,
    check:   m => <Confirm title="DSP Investigation Review of Final Report" text={`Confirm DSP Investigation / SP Investigation review of forwarded ${m.report_type} report #${m.report_id}.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/check', {})} />,
    approve: m => <Confirm title="SP / DIG Investigation Final Approval" text={`Confirm SP Investigation / DIG Investigation approval of reviewed ${m.report_type} report #${m.report_id} prior to Public Prosecutor scrutiny.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/approve', {})} />,

    submitPros: m => <FormModal title={`Submit Report #${m.report_id} to Public Prosecutor`} sub="Mandatory statutory scrutiny under Punjab Criminal Prosecution Service Act, 2006 s.9 (3-day window)." submit="Submit for Scrutiny" onClose={close}
      initial={{ prosecutor_id: (L.prosecutors && L.prosecutors[0]?.prosecutor_id) || 1 }}
      fields={[
        { name: 'prosecutor_id', label: 'Assigned Public Prosecutor (ADPP / DDPP)', type: 'select', required: true,
          options: opts(L.prosecutors || [], 'prosecutor_id', p => `${p.full_name} (${p.prosecutor_rank} · ${p.office_name})`) }
      ]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/submit-prosecution', v)} />,

    resubmitPros: m => <FormModal title={`Resubmit Report #${m.report_id} After Corrections`} sub="Appends a new scrutiny cycle preserving full return/correction audit history." submit="Resubmit to Prosecutor" onClose={close}
      initial={{ prosecutor_id: m.prosecutor_id || (L.prosecutors && L.prosecutors[0]?.prosecutor_id) || 1 }}
      fields={[
        { name: 'prosecutor_id', label: 'Public Prosecutor', type: 'select', required: true,
          options: opts(L.prosecutors || [], 'prosecutor_id', p => `${p.full_name} (${p.prosecutor_rank})`) },
        { name: 'correction_note', label: 'Written Summary of Deficiencies Rectified *', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/resubmit-prosecution', v)} />,

    prosReview: m => <FormModal title={`Public Prosecutor Scrutiny — Report #${m.report_id}`} sub={`Cycle #${m.cycle_no || 1} under PCPSA 2006 s.9(5). Return with written defects OR Accept for court filing.`} submit="Record Scrutiny Decision" onClose={close}
      initial={{ decision: 'Accepted for Filing' }}
      fields={[
        { name: 'decision', label: 'Prosecutor Decision', type: 'select', required: true, options: [{ value: 'Accepted for Filing', label: 'Accepted for Filing in Court' }, { value: 'Returned for Correction', label: 'Returned for Correction (Defects Found)' }] },
        { name: 'deficiencies_note', label: 'Deficiencies (required if Returned for Correction)', type: 'textarea' },
        { name: 'review_remarks', label: 'Scrutiny Remarks', type: 'textarea' }
      ]}
      onSubmit={v => post('/prosecution/' + m.review_id + '/review', v)} />,

    fileCourt: m => <FormModal title={`File Report #${m.report_id} in Competent Court`} sub="Records official court institution timestamp (used for 14-day CrPC s.173 SLA compliance)." submit="File in Court" onClose={close}
      initial={{ court_id: (L.courts && L.courts[0]?.court_id) || 1, court_filing_no: `DPP-LHR-${new Date().getFullYear()}-${String(m.report_id).padStart(4, '0')}` }}
      fields={[
        { name: 'court_id', label: 'Competent Court', type: 'select', required: true, options: opts(L.courts, 'court_id', ct => `${ct.court_name} (${ct.court_type})`) },
        { name: 'court_filing_no', label: 'Court Filing / Institution No *', required: true },
        { name: 'filing_note', label: 'Filing Note (optional)', type: 'textarea' }
      ]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/file-court', v)} />,

    decision: m => <FormModal title="Record Magistrate Decision" sub={m.report_type + ' report #' + m.report_id + ' (Court Ref: ' + (m.court_filing_no || 'Filed') + ')'} submit="Save court decision" onClose={close}
      fields={[
        { name: 'decision', label: 'Magistrate Decision', type: 'select', required: true, options: [{ value: 'Accepted', label: 'Accepted' }, { value: 'Rejected', label: 'Rejected' }] },
        { name: 'court_id', label: 'Court', type: 'select', options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'judicial_order_no', label: 'Magistrate Order No', placeholder: 'e.g. JM-LHR-2026-0215' },
        { name: 'decided_on', label: 'Decided on', type: 'date' },
        { name: 'note', label: 'Magistrate Order Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/decision', v)} />,

    judicialDisp: <FormModal title="Record Certified Judicial Disposition / Trial Outcome" sub={`Case ${caseId} — courts decide verdicts exclusively; records court case number, judgment summary, and optional per-suspect outcome.`} submit="Save Judicial Disposition" onClose={close}
      initial={{ disposition_status: 'Under Trial', court_id: (L.courts && L.courts[0]?.court_id) || 1, judgment_date: today() }}
      fields={[
        { name: 'disposition_status', label: 'Judicial Status / Verdict *', type: 'select', required: true,
          options: ['Under Trial', 'Cancelled by Magistrate', 'Acquitted', 'Convicted', 'Disposed by Court'].map(x => ({ value: x, label: x })) },
        { name: 'court_id', label: 'Competent Court *', type: 'select', required: true, options: opts(L.courts, 'court_id', ct => `${ct.court_name} (${ct.court_type})`) },
        { name: 'court_case_no', label: 'Certified Court Case / Judgment No *', required: true, placeholder: 'e.g. SC-LHR-2026-884' },
        { name: 'judgment_date', label: 'Order / Judgment Date', type: 'date' },
        { name: 'participant_id', label: 'Specific Accused (optional — updates individual suspect outcome)', type: 'select', options: opts(suspects, 'participant_id', p => p.full_name) },
        { name: 'suspect_outcome', label: 'Individual Suspect Outcome (optional)', type: 'select', options: ['Pending Trial', 'Discharged', 'Acquitted', 'Convicted', 'Compounded', 'Proceedings Dropped'].map(x => ({ value: x, label: x })) },
        { name: 'judgment_summary', label: 'Certified Court Order / Judgment Summary *', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/judicial-disposition', v)} />,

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
      title="Request Change of Investigation (Art. 18A)"
      sub={`Case ${caseId} · Tier #${xferData.next_transfer_number || '-'} will be routed to ${xferData.next_board_level || 'Standing Board'} (Punjab-amended Police Order 2002 Art. 18A; incoming IO rank must be >= outgoing IO rank).`}
      submit="Submit Art. 18A Application"
      onClose={close}
      fields={[
        { name: 'requested_by_party', label: 'Requested By Party', type: 'select', required: true,
          options: ['Complainant', 'Accused', 'Officer'].map(x => ({ value: x, label: x })) },
        { name: 'to_officer_id', label: 'Proposed Incoming Primary IO (optional; rank >= current IO)', type: 'select',
          options: opts(L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 3 && o.officer_id !== c.primary_officer_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.branch} · ${o.station_name})`) },
        { name: 'reason', label: 'Written Grounds for Transfer Application *', type: 'textarea', required: true, placeholder: 'State specific grounds alleging bias, delay, or need for impartial investigation...' }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/transfers', v)} />,

    recommendTransfer: m => <FormModal
      title={`Art. 18A Standing Board Recommendation — Tier #${m.transfer_number}`}
      sub={`${m.board_name || m.board_level} (Chair: ${m.chairperson_name || '-'}). Required prior to ${m.competent_authority_title || m.competent_authority_role} final speaking order.`}
      submit="Record Recommendation"
      onClose={close}
      initial={{ recommendation: 'Recommend Approve' }}
      fields={[
        { name: 'recommendation', label: 'Standing Board Recommendation', type: 'select', required: true,
          options: [{ value: 'Recommend Approve', label: 'Recommend Approve — Transfer Investigation' }, { value: 'Recommend Reject', label: 'Recommend Reject — Retain Current IO' }] },
        { name: 'recommendation_note', label: 'Written Board Deliberation Findings *', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/transfers/' + m.transfer_id + '/recommend', v)} />,

    decideTransfer: m => <FormModal
      title={`Art. 18A Competent Authority Speaking Order — Tier #${m.transfer_number}`}
      sub={`Authority: ${m.competent_authority_title || m.competent_authority_role} · Board Recommendation: ${m.board_recommendation}. Self-approval is prohibited.`}
      submit="Issue Speaking Order"
      onClose={close}
      initial={{ decision: 'Approved', to_officer_id: m.to_officer_id || '' }}
      fields={[
        { name: 'decision', label: 'Final Speaking Order', type: 'select', required: true,
          options: [{ value: 'Approved', label: 'Approved — Atomically Transfer Primary IO' }, { value: 'Rejected', label: 'Rejected — Retain Current IO' }] },
        { name: 'to_officer_id', label: 'Incoming Primary IO (required if Approved; rank >= outgoing IO)', type: 'select',
          options: opts(L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 3 && o.officer_id !== m.from_officer_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.branch} · ${o.station_name})`) },
        { name: 'decision_note', label: 'Official Speaking Order & Reasons *', type: 'textarea', required: true, placeholder: 'Enter official Competent Authority speaking order...' }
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
        <Card title="Participants & Individual Suspect Status (Separate from Case Status)" action={<div className="row-actions">{btn(canSuspect, 'Identify Suspect', 'suspect', null, 'btn sm gold')}{btn(canSummons, 'Issue summons', 'summons')}</div>}>
          <Table rows={d.participants} cols={[
            { h: 'Person', f: r => <span><b>{r.full_name}</b>{r.alias ? <div className="muted small">Alias: {r.alias}</div> : ''}</span> },
            { h: 'Role', k: 'role_in_case' },
            { h: 'Custody State', f: r => r.role_in_case === 'Suspect' ? <Pill kind={r.custody_state === 'Police Custody' ? 'red' : r.custody_state === 'Judicial Custody' ? 'amber' : 'grey'}>{r.custody_state || 'Not Arrested'}</Pill> : '-' },
            { h: 'Bail State', f: r => r.role_in_case === 'Suspect' ? <Pill kind={(r.bail_state || '').includes('Granted') ? 'green' : r.bail_state === 'Rejected' ? 'red' : r.bail_state === 'Pending' ? 'amber' : 'grey'}>{r.bail_state || 'None'}</Pill> : '-' },
            { h: 'Judicial Outcome', f: r => r.judicial_outcome ? <span><Pill kind={r.judicial_outcome === 'Convicted' ? 'red' : r.judicial_outcome === 'Acquitted' ? 'green' : 'blue'}>{r.judicial_outcome}</Pill>{r.judicial_order_no ? <div className="muted small">{r.judicial_order_no}</div> : ''}</span> : '-' },
            { h: 'Summons (Called / App)', f: r => `${r.times_called} / ${r.times_appeared}` }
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
        <Card title="Statements (CrPC s.161 Police IO vs. CrPC s.164 Judicial Magistrate)" action={btn(canStmt, 'Record / Attach Statement', 'statement')}>
          <p className="note" style={{ marginTop: 0 }}>s.161 statements are recorded by the assigned Police IO. CrPC s.164 judicial confessions are recorded solely by a Judicial Magistrate — CaseVault explicitly distinguishes the recording authority from the officer who logged the certified record.</p>
          <Table rows={d.statements} empty="No statements recorded yet." cols={[
            { h: '#', k: 'statement_id' },
            { h: 'Type & Recording Authority', f: r => (
              <div>
                <Pill kind={r.statement_type === 'Confession-164' ? 'red' : 'blue'}>{r.statement_type || 'Witness-161'}</Pill>
                <div className="small"><b>{r.recorded_by_authority || (r.statement_type === 'Confession-164' ? 'Judicial Magistrate (CrPC s.164)' : 'Police IO (CrPC s.161)')}</b></div>
                {(r.magistrate_name || r.court_name) && <div className="small">{[r.magistrate_name, r.court_name].filter(Boolean).join(' · ')}{r.magistrate_order_ref ? ` (Ref: ${r.magistrate_order_ref})` : ''}</div>}
              </div>
            ) },
            { h: 'Person', f: r => <span><b>{r.participant_name}</b> <span className="muted small">({r.role_in_case})</span></span> },
            { h: 'Logged By (IO)', f: r => <span>{r.recorded_by_name} <span className="muted small">({r.recorded_by_rank})</span></span> },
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
          <p className="note" style={{ marginTop: 0 }}>Police custody is limited to 24 hours (CrPC s.61). Only a Magistrate can extend it by remand (verified court order required, max 15 days total under s.167). Late custody is flagged and audited, never concealed.</p>
          <Table rows={d.custody} empty="No custody records." cols={[
            { h: 'Suspect & Lock-Up Ref', f: r => <span><b>{r.full_name}</b>{r.lockup_register_no && <div className="muted small">{r.lockup_register_no}</div>}</span> },
            { h: 'Arrested', f: r => fmtDT(r.arrested_at) },
            { h: 'Deadline', f: r => fmtDT(r.current_deadline) }, { h: 'Remand', f: r => `${r.remand_days}/15d` },
            { h: 'Produced / Exit', f: r => (
              <div>
                {r.produced_before_magistrate_at ? <div className="small">Prod: {fmtDT(r.produced_before_magistrate_at)} ({r.production_court})</div> : <span className="muted small">Not produced yet</span>}
                {r.judicial_prison_name && <div className="small"><b>Jail:</b> {r.judicial_prison_name} {r.jail_warrant_no ? `(${r.jail_warrant_no})` : ''}</div>}
                {r.release_type && <div className="muted small">{r.release_type}</div>}
              </div>
            ) },
            { h: 'State & Status', f: r => <div><Pill>{r.deadline_state}</Pill> <Pill>{r.status}</Pill></div> },
            { h: '', f: r => (
              <div className="row-actions">
                {canPrintCus && <button className="btn sm ghost" onClick={() => setPrintDoc({ type: 'custody', id: r.custody_id })}>Print Sheet</button>}
                {r.status === 'In Custody' && <>
                  {btn(canProd, 'Production', 'production', r, 'btn sm gold')}
                  {btn(canRemand, 'Remand', 'remand', r)}
                  {btn(canEndCust, 'End', 'endCustody', r, 'btn sm ghost')}
                </>}
              </div>
            ) }
          ]} />
        </Card>
        <Card title="Verified Magistrate Remand Orders (CrPC s.167)">
          <Table rows={d.remands} empty="No remand granted." cols={[
            { h: 'Order No & Date', f: r => <span><b>{r.court_order_no || '-'}</b><div className="muted small">{fmtDate(r.order_date)} · {r.remand_type || 'Physical Remand'}</div></span> },
            { h: 'From → Until', f: r => `${fmtDT(r.remand_from)} → ${fmtDT(r.remand_until)}` },
            { h: 'Days', k: 'days_granted' },
            { h: 'Magistrate / Court', f: r => <span>{r.magistrate || '-'}{r.court_name ? <div className="muted small">{r.court_name}</div> : ''}</span> },
            { h: 'Order', k: 'order_note', cls: 'small' }
          ]} />
        </Card>
      </>)}

      {tab === 'Bail Records' && (
        <Card title="Court Bail Records (Per-Suspect — Separate from Investigation Status)" action={btn(canBail && suspects.length > 0, 'Record Bail Application', 'bailApp')}>
          <p className="note" style={{ marginTop: 0 }}>Only court bail outcomes are recorded here per individual accused. CaseVault never grants or denies bail; non-bailable offences may still receive court bail under CrPC s.497/498.</p>
          <Table rows={d.bail} empty="No bail petitions recorded." cols={[
            { h: '#', k: 'bail_id' }, { h: 'Accused', f: r => <b>{r.accused_name}</b> }, { h: 'Type', k: 'bail_type' },
            { h: 'Court & Judge', f: r => <span>{r.court_name}{r.judge_name ? <div className="muted small">{r.judge_name}</div> : ''}</span> },
            { h: 'Applied', f: r => fmtDate(r.application_date) },
            { h: 'Court Decision & Order', f: r => (
              <div>
                <Pill kind={r.decision === 'Granted' ? 'green' : r.decision === 'Rejected' ? 'red' : 'amber'}>{r.decision}</Pill>
                {r.court_order_no && <div className="small">Ref: <b>{r.court_order_no}</b></div>}
                {r.surety_amount != null && <div className="muted small">Surety: PKR {Number(r.surety_amount).toLocaleString()}</div>}
              </div>
            ) },
            { h: 'Decided On', f: r => fmtDate(r.decided_on) }, { h: 'Conditions', k: 'conditions_note', cls: 'small' },
            { h: '', f: r => r.decision === 'Pending' ? btn(canBail, 'Record Court Decision', 'bailDec', r) : '' }
          ]} />
        </Card>)}

      {tab === 'Final Report' && (<>
        <Card title="Final Reports (CrPC s.173) & 7-Stage Prosecution Pipeline" action={btn(canPrepFR, 'Prepare Final Report', 'report')}>
          <p className="note" style={{ marginTop: 0 }}>
            Strict 7-Stage Pipeline: <b>1. IO Prepares</b> → <b>2. In-Charge Inv Forwards</b> → <b>3. DSP Inv Reviews</b> → <b>4. SP/DIG Inv Approves</b> → <b>5. Public Prosecutor Scrutiny (PCPSA 2006 s.9)</b> → <b>6. Filed in Competent Court</b> → <b>7. Magistrate Judicial Order</b>. No stage may be bypassed.{inCustody ? ' Closing is blocked while a suspect is in custody.' : ''}
          </p>
          <Table rows={d.reports} empty="No final report yet." cols={[
            { h: '#', f: r => <span><b>#{r.report_id}</b><div className="muted small">{r.report_stage || 'Complete'}</div></span> },
            { h: 'Type', k: 'report_type' },
            { h: 'Police Chain (IO → IC → DSP → SP)', f: r => (
              <div className="small">
                <div>1. IO: <b>{r.prepared_by_name}</b> ({fmtDate(r.prepared_at)})</div>
                <div>2. Fwd: {r.forwarded_at ? `${r.forwarded_by_name} (${fmtDate(r.forwarded_at)})` : <Pill kind="amber">Pending IC Inv</Pill>}</div>
                <div>3. Rev: {r.checked_at ? `${r.checked_by_name} (${fmtDate(r.checked_at)})` : <Pill kind="grey">Pending DSP Inv</Pill>}</div>
                <div>4. App: {r.approved_at ? `${r.approved_by_name} (${fmtDate(r.approved_at)})` : <Pill kind="grey">Pending SP/DIG</Pill>}</div>
              </div>
            ) },
            { h: '5–6. Public Prosecutor & Court Filing', f: r => (
              <div className="small">
                <Pill kind={r.prosecution_status === 'Filed in Court' ? 'green' : r.prosecution_status === 'Returned for Correction' ? 'red' : r.prosecution_status === 'Under Scrutiny' ? 'amber' : 'blue'}>{r.prosecution_status || 'Not Submitted'}</Pill>
                {r.prosecutor_name && <div>{r.prosecutor_name}</div>}
                {r.court_submitted_at && <div><b>Filed:</b> {fmtDate(r.court_submitted_at)} ({r.court_filing_no})</div>}
              </div>
            ) },
            { h: '7. Magistrate', f: r => <span><Pill kind={r.magistrate_decision === 'Accepted' ? 'green' : r.magistrate_decision === 'Rejected' ? 'red' : 'amber'}>{r.magistrate_decision}</Pill>{r.decided_on && <div className="muted small">{fmtDate(r.decided_on)}{r.judicial_order_no ? ` · ${r.judicial_order_no}` : ''}</div>}</span> },
            { h: '', f: r => {
              const openRev = prosReviews.find(pr => pr.report_id === r.report_id && pr.status === 'Under Scrutiny');
              return (
                <div className="row-actions">
                  {canPrintChl && <button className="btn sm ghost" onClick={() => setPrintDoc({ type: 'challan', id: r.report_id })}>Print</button>}
                  {r.is_current && !r.forwarded_at && btn(canFwdFR, 'Forward (IC Inv)', 'forward', r)}
                  {r.is_current && r.forwarded_at && !r.checked_at && btn(canRevFR, 'Review (DSP Inv)', 'check', r)}
                  {r.is_current && r.checked_at && !r.approved_at && btn(canAppFR, 'Approve (SP/DIG)', 'approve', r, 'btn sm gold')}
                  {r.is_current && r.approved_at && r.prosecution_status === 'Not Submitted' && btn(canSubPros, 'Send to Prosecutor', 'submitPros', r, 'btn sm gold')}
                  {r.is_current && r.prosecution_status === 'Returned for Correction' && btn(canSubPros || canPrepFR, 'Resubmit Fixed', 'resubmitPros', r, 'btn sm gold')}
                  {r.is_current && openRev && btn(canProsRev, 'Prosecutor Scrutiny', 'prosReview', openRev, 'btn sm gold')}
                  {r.is_current && r.prosecution_status === 'Accepted for Filing' && btn(canProsFile, 'File in Court', 'fileCourt', r, 'btn sm')}
                  {r.is_current && r.court_submitted_at && r.magistrate_decision === 'Pending' && btn(canMagDec, 'Magistrate Order', 'decision', r, 'btn sm ghost')}
                </div>
              );
            } }
          ]} />
        </Card>
        <Card title={`Public Prosecutor Scrutiny Audit Trail (PCPSA 2006 s.9 · ${prosReviews.length} cycle(s))`}>
          <Table rows={prosReviews} empty="No prosecution scrutiny submissions yet." cols={[
            { h: 'Cycle', f: r => <b>#{r.cycle_no}</b> },
            { h: 'Prosecutor', f: r => <span><b>{r.prosecutor_name}</b> <span className="muted small">({r.prosecutor_rank})</span></span> },
            { h: 'Submitted / 3d Due', f: r => <span>{fmtDT(r.submitted_at)}<div className="muted small">Due: {fmtDT(r.scrutiny_due_at)}</div></span> },
            { h: 'Status', f: r => <Pill kind={r.status === 'Filed in Court' ? 'green' : r.status === 'Returned for Correction' ? 'red' : 'amber'}>{r.status}</Pill> },
            { h: 'Deficiencies / Corrections / Court Ref', f: r => (
              <div className="small">
                {r.deficiencies_note && <div><b>Defects:</b> {r.deficiencies_note}</div>}
                {r.correction_note && <div><b>Corrections:</b> {r.correction_note}</div>}
                {r.review_remarks && <div><b>Remarks:</b> {r.review_remarks}</div>}
                {r.court_filing_no && <div><b>Court Filing:</b> {r.court_filing_no} at {r.court_name} ({fmtDT(r.filed_in_court_at)})</div>}
              </div>
            ) }
          ]} />
        </Card>
      </>)}

      {tab === 'Court' && (<>
        <Card title="Certified Judicial Disposition & Trial Record" action={btn(canJudDisp, 'Record Judicial Disposition', 'judicialDisp', null, 'btn sm gold')}>
          <p className="note" style={{ marginTop: 0 }}>Completing a police investigation never determines guilt. Trial outcomes (Under Trial, Cancelled by Magistrate, Acquitted, Convicted, Disposed by Court) are recorded solely against certified court orders after formal court filing.</p>
          {c.court_case_no ? (
            <div className="kv">
              <div><small>Judicial Status</small><Pill>{c.status_name}</Pill></div>
              <div><small>Court Case / Order No</small><b>{c.court_case_no}</b></div>
              <div><small>Court</small><b>{c.judicial_court_name || '-'}</b></div>
              <div><small>Judgment / Order Date</small>{fmtDate(c.judgment_date)}</div>
              <div><small>Judgment Summary</small>{c.judgment_summary}</div>
            </div>
          ) : <div className="empty">No certified judicial disposition recorded yet.</div>}
        </Card>
        <Card title="Court Hearings" action={btn(canHearing, 'Schedule Hearing', 'hearing')}>
          <Table rows={d.hearings} empty="No hearings scheduled." cols={[
            { h: 'Date', f: r => <b>{fmtDate(r.hearing_date)}</b> }, { h: 'Court', k: 'court_name' }, { h: 'Purpose', k: 'purpose' },
            { h: 'Status', f: r => <Pill>{r.status}</Pill> }, { h: 'Outcome', k: 'outcome_note', cls: 'small' },
            { h: '', f: r => r.status === 'Scheduled' ? btn(canHearing, 'Record outcome', 'hearingOutcome', r) : '' }
          ]} />
        </Card>
      </>)}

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
          title="Change of Investigation Standing Boards (Police Order 2002, Art. 18A — Lahore Capital City)"
          action={
            <div className="row-actions">
              <Pill kind={(xferData.decided_tiers || 0) >= 3 ? 'red' : 'blue'}>Review Tiers Used: {xferData.decided_tiers || 0} / 3</Pill>
              {xferData.next_board_level && !xferData.has_pending && (
                <Pill kind="amber">Next Tier: {xferData.next_board_level}</Pill>
              )}
              {!isClosed && !xferData.has_pending && (xferData.decided_tiers || 0) < 3 && btn(canReqXfer, '+ Request Change of Investigation', 'requestTransfer', null, 'btn sm gold')}
            </div>
          }
        >
          <p className="note" style={{ marginTop: 0 }}>
            Under <b>Punjab-amended Police Order 2002 Article 18A (Capital City District Lahore)</b>, each application is deliberated by a 3-member <b>Standing Board</b> before the Competent Authority issues a written speaking order:
            <b> Tier 1</b> District Standing Board (SP Chair + 2 DSPs) → <b>DIG Investigation</b> (7 working days);
            <b> Tier 2</b> Regional/Capital Board (SP Chair + 2 SPs) → <b>CCPO Lahore</b> exercising RPO powers (7 working days);
            <b> Tier 3</b> Provincial Standing Review Board (DIG Chair + 2 SP+) → <b>IGP Punjab</b> (30 days). Escalation follows prior decisions and incoming IO rank must be &ge; outgoing IO rank.
          </p>
          <Table
            rows={xferList}
            empty="No Change of Investigation applications filed for this case."
            cols={[
              { h: 'Tier #', f: r => <b>Tier #{r.transfer_number}</b> },
              { h: '3-Member Standing Board', f: r => (
                <div>
                  <Pill kind={r.transfer_number === 3 ? 'red' : r.transfer_number === 2 ? 'amber' : 'blue'}>{r.board_name || r.board_level}</Pill>
                  {r.chairperson_name && <div className="muted small">Chair: {r.chairperson_name} · {r.member_1_name}, {r.member_2_name}</div>}
                  {r.due_by_date && <div className="small">Due: {fmtDate(r.due_by_date)} ({r.statutory_days || 7}d)</div>}
                </div>
              ) },
              { h: 'Board Recommendation', f: r => r.board_recommendation
                ? <div><Pill kind={r.board_recommendation === 'Recommend Approve' ? 'green' : 'red'}>{r.board_recommendation}</Pill><div className="muted small">{r.board_recommended_by_name}: {r.board_recommendation_note}</div></div>
                : <Pill kind="amber">Awaiting Board Recommendation</Pill> },
              { h: 'IO Change', f: r => <span>{r.from_officer_name || 'Unassigned'} ({r.from_officer_rank || '-'}) → <b>{r.to_officer_name || 'Board to Assign'}</b></span> },
              { h: 'Status', f: r => <Pill kind={r.status === 'Approved' ? 'green' : r.status === 'Rejected' ? 'red' : 'amber'}>{r.status}</Pill> },
              { h: 'Competent Authority Order', f: r => r.decided_by_name
                ? <span><b>{r.decided_by_name}</b> ({r.decided_by_rank})<div className="muted small">{fmtDate(r.decided_at)}{r.decision_note ? ' · ' + r.decision_note : ''}</div></span>
                : <span className="muted small">Awaiting {r.competent_authority_title || r.competent_authority_role}</span> },
              { h: '', f: r => (
                <div className="row-actions">
                  {r.can_recommend && btn(true, 'Board Recommendation', 'recommendTransfer', r, 'btn sm')}
                  {r.can_decide && btn(true, `Final Order (${r.competent_authority_role})`, 'decideTransfer', r, 'btn sm gold')}
                </div>
              ) }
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
